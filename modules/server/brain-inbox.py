"""Telegram capture bot: each message from Walter becomes a file in the brain's inbox/.

Long polling, so no open port. Telegram keeps a message until it is acknowledged
(the `offset` of the next getUpdates), and that only happens once the note is
committed here. A crash, a reboot or a day offline loses nothing (Telegram keeps
unread messages for 24 hours).

A photo, PDF or other document goes to Paperless first, and the note carries its
caption and the Paperless link. That needs the `paperless_token` credential;
without it the bot takes text only.
"""

import json
import os
import re
import subprocess
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import uuid
from datetime import datetime
from pathlib import Path

CREDENTIALS = Path(os.environ["CREDENTIALS_DIRECTORY"])
TOKEN = (CREDENTIALS / "token").read_text().strip()
USER_ID = int((CREDENTIALS / "user_id").read_text())
REMOTE = os.environ["BRAIN_REMOTE"]
REPO = Path(os.environ["STATE_DIRECTORY"]) / "brain"
API = os.environ.get("TELEGRAM_API", "https://api.telegram.org")

# Paperless: where the bot uploads to, and the address a link in a note uses.
PAPERLESS_TOKEN = (
    (CREDENTIALS / "paperless_token").read_text().strip()
    if (CREDENTIALS / "paperless_token").exists()
    else None
)
PAPERLESS_URL = os.environ.get("PAPERLESS_URL", "http://127.0.0.1:28981")
PAPERLESS_LINK = os.environ.get("PAPERLESS_LINK", "http://home-server:28981")
PAPERLESS_WAIT = int(os.environ.get("PAPERLESS_WAIT", "120"))  # seconds for OCR

POLL = 50  # seconds Telegram holds an empty request open
RETRY = 15
MAX_BYTES = 20 * 1024 * 1024  # what Telegram lets a bot download
# What Paperless reads without Tika. Office files would be rejected there.
READABLE = ("application/pdf", "image/", "text/plain")


class NotStored(Exception):
    """The attachment did not reach Paperless. The message says why, for Walter."""


def log(text):
    print(text, file=sys.stderr, flush=True)


def telegram(method, **params):
    request = urllib.request.Request(
        f"{API}/bot{TOKEN}/{method}",
        data=json.dumps(params).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=POLL + 20) as response:
        return json.load(response)["result"]


def attachment(message):
    """The one file of a message as (file_id, name, mime, size), or None."""
    if "photo" in message:  # the same picture in several sizes, largest last
        photo = message["photo"][-1]
        name = f"telegram-{message['date']}-{message['message_id']}.jpg"
        return photo["file_id"], name, "image/jpeg", photo.get("file_size", 0)
    if "document" in message:
        doc = message["document"]
        return (
            doc["file_id"],
            doc.get("file_name") or f"telegram-{message['date']}-{message['message_id']}",
            doc.get("mime_type", "application/octet-stream"),
            doc.get("file_size", 0),
        )
    return None


def download(file_id):
    path = telegram("getFile", file_id=file_id)["file_path"]
    with urllib.request.urlopen(
        f"{API}/file/bot{TOKEN}/{urllib.parse.quote(path)}", timeout=120
    ) as response:
        return response.read()


def paperless(path, data=None, content_type=None):
    headers = {"Authorization": f"Token {PAPERLESS_TOKEN}", "Accept": "application/json"}
    if content_type:
        headers["Content-Type"] = content_type
    request = urllib.request.Request(f"{PAPERLESS_URL}{path}", data=data, headers=headers)
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def store(name, mime, content, title):
    """Upload one file to Paperless and wait for it. Returns the link to the document."""
    boundary = uuid.uuid4().hex
    safe_name = re.sub(r'["\r\n]', " ", name)
    body = b"".join(
        [
            f"--{boundary}\r\n".encode(),
            b'Content-Disposition: form-data; name="title"\r\n\r\n',
            title.encode() + b"\r\n",
            f"--{boundary}\r\n".encode(),
            f'Content-Disposition: form-data; name="document"; filename="{safe_name}"\r\n'.encode(),
            f"Content-Type: {mime}\r\n\r\n".encode(),
            content,
            f"\r\n--{boundary}--\r\n".encode(),
        ]
    )
    try:
        task = paperless(
            "/api/documents/post_document/", body, f"multipart/form-data; boundary={boundary}"
        )
        deadline = time.monotonic() + PAPERLESS_WAIT
        while time.monotonic() < deadline:
            time.sleep(3)
            tasks = paperless(f"/api/tasks/?task_id={urllib.parse.quote(str(task))}")
            status = tasks[0] if tasks else {}
            if status.get("status") == "SUCCESS" and status.get("related_document"):
                return f"{PAPERLESS_LINK}/documents/{status['related_document']}/details"
            if status.get("status") == "FAILURE":
                result = str(status.get("result") or "Paperless rejected it")
                # Already there: Paperless names the document it has, "… (#12)".
                known = re.search(r"duplicate of .*\(#(\d+)\)", result)
                if known:
                    return f"{PAPERLESS_LINK}/documents/{known.group(1)}/details"
                raise NotStored(result)
    except urllib.error.HTTPError as error:
        raise NotStored(f"Paperless answered {error.code}") from error
    except (OSError, ValueError) as error:
        raise NotStored(f"Paperless unreachable: {error}") from error
    # Accepted, but OCR is still running: it will be in the list soon.
    return f"{PAPERLESS_LINK}/documents"


def git(*args):
    result = subprocess.run(
        ["git", "-C", str(REPO), *args], capture_output=True, text=True, timeout=120
    )
    if result.returncode:
        raise RuntimeError(f"git {args[0]}: {result.stderr.strip()}")
    return result.stdout.strip()


def push():
    """Put local commits on top of the remote and push them. True if all is pushed."""
    try:
        git("fetch", "--quiet")
        try:
            git("rebase", "--quiet", "@{upstream}")
        except RuntimeError:
            git("rebase", "--abort")
            raise
        if git("rev-list", "@{upstream}..HEAD"):
            git("push", "--quiet")
        return True
    except (RuntimeError, subprocess.TimeoutExpired) as error:
        log(f"push failed, will retry: {error}")
        return False


def slug(text):
    text = text.lower()
    for umlaut, ascii_ in (("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")):
        text = text.replace(umlaut, ascii_)
    text = re.sub(r"https?://(www\.)?", "", text)
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    words = re.sub(r"[^a-z0-9]+", "-", text).strip("-")
    return words[:50].rstrip("-") or "note"


def save(text, sent):
    """Write and commit one note. Saving the same message twice changes nothing."""
    note = f"{text}\n\nCaptured {sent:%Y-%m-%d %H:%M:%S} via Telegram\n"
    base = f"{sent:%Y-%m-%d}-{slug(text.splitlines()[0])}"
    inbox = REPO / "inbox"
    inbox.mkdir(exist_ok=True)
    path, n = inbox / f"{base}.md", 2
    while path.exists() and path.read_text() != note:
        path, n = inbox / f"{base}-{n}.md", n + 1
    path.write_text(note)
    git("add", "--", str(path))
    if git("status", "--porcelain", "--", str(path)):
        git("commit", "--quiet", "-m", f"inbox: {path.stem}", "--", str(path))


def handle(message):
    sender = message.get("from", {}).get("id")
    if sender != USER_ID or message["chat"]["type"] != "private":
        log(f"ignored a message from user {sender}")
        return
    text = (message.get("text") or message.get("caption") or "").strip()
    has_file = "text" not in message
    file = attachment(message) if PAPERLESS_TOKEN else None
    problem = None
    if file:
        file_id, name, mime, size = file
        try:
            if size > MAX_BYTES:
                raise NotStored("larger than 20 MB, which is all Telegram hands to a bot")
            if not mime.startswith(READABLE):
                raise NotStored(f"Paperless does not read {mime}")
            title = text.splitlines()[0][:120] if text else Path(name).stem
            try:
                content = download(file_id)
            except (OSError, ValueError, KeyError) as error:
                raise NotStored(f"download from Telegram failed: {error}") from error
            link = store(name, mime, content, title)
            text = f"{text or name}\n\nPaperless: {link}"
            has_file = False
        except NotStored as error:
            problem = str(error)
            log(f"attachment not stored: {problem}")
    if text == "/start":
        reply = "Ready. Text lands in the inbox." + (
            " A photo or PDF goes to Paperless, with a note in the inbox."
            " Send a photo as a file to keep its full resolution."
            if PAPERLESS_TOKEN
            else ""
        )
    elif not text:
        reply = f"❌ Not saved: {problem}." if problem else "❌ Not saved: text only for now."
    else:
        save(text, datetime.fromtimestamp(message["date"]))
        reply = "✅" if push() else "✅ Saved on home-server, GitHub push pending."
        if file and not problem:
            reply += " In Paperless."
        elif problem:
            reply += f" Text only, the attachment was not saved: {problem}."
        elif has_file:
            reply += " Text only: the attachment was not saved."
    try:
        telegram(
            "sendMessage",
            chat_id=message["chat"]["id"],
            text=reply,
            reply_parameters={"message_id": message["message_id"]},
        )
    except OSError as error:  # the note is safe, only the receipt is missing
        log(f"reply failed: {error}")


def main():
    if not (REPO / ".git").exists():
        subprocess.run(["git", "clone", "--quiet", REMOTE, str(REPO)], check=True)
    if (REPO / ".git" / "rebase-merge").exists():  # killed in the middle of one
        git("rebase", "--abort")
    pushed = push()
    offset = 0
    log("listening")
    while True:
        try:
            updates = telegram(
                "getUpdates",
                offset=offset,
                timeout=POLL if pushed else RETRY,
                allowed_updates=["message"],
            )
        except (OSError, ValueError) as error:
            if isinstance(error, urllib.error.HTTPError) and error.code in (401, 404):
                sys.exit("Telegram rejected the bot token")
            log(f"Telegram unreachable, will retry: {error}")
            time.sleep(RETRY)
            continue
        for update in updates:
            if "message" in update:
                handle(update["message"])
            offset = update["update_id"] + 1
        if updates or not pushed:
            pushed = push()


if __name__ == "__main__":
    main()
