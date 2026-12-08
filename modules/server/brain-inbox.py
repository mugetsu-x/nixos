"""Telegram capture bot: each message from Walter becomes a file in the brain's inbox/.

Long polling, so no open port. Telegram keeps a message until it is acknowledged
(the `offset` of the next getUpdates), and that only happens once the note is
committed here. A crash, a reboot or a day offline loses nothing (Telegram keeps
unread messages for 24 hours).
"""

import json
import os
import re
import subprocess
import sys
import time
import unicodedata
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

CREDENTIALS = Path(os.environ["CREDENTIALS_DIRECTORY"])
TOKEN = (CREDENTIALS / "token").read_text().strip()
USER_ID = int((CREDENTIALS / "user_id").read_text())
REMOTE = os.environ["BRAIN_REMOTE"]
REPO = Path(os.environ["STATE_DIRECTORY"]) / "brain"
API = os.environ.get("TELEGRAM_API", "https://api.telegram.org")

POLL = 50  # seconds Telegram holds an empty request open
RETRY = 15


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
    if text == "/start":
        reply = "Ready. Every text you send lands in the inbox."
    elif not text:
        reply = "❌ Not saved: text only for now."
    else:
        save(text, datetime.fromtimestamp(message["date"]))
        reply = "✅" if push() else "✅ Saved on home-server, GitHub push pending."
        if has_file:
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
