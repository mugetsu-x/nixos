# 21 — Manga: Suwayomi + a jailbroken Kindle

**What to build:** manga downloaded on `home-server` and read on the Kindle.
[Suwayomi-Server](https://github.com/Suwayomi/Suwayomi-Server) downloads the
chapters to the NAS; the Kindle Paperwhite, jailbroken and running
[KOReader](https://koreader.rocks), browses Suwayomi's catalog over home Wi-Fi
and fetches what is picked on the device. No cable, no conversion, nothing on
`main-pc`.

Grilled 2026-12-29 (Walter). English only, one user, manga only (e-books are
TODO.md section 2).

**Shape:**
- `modules/server/suwayomi.nix`: the upstream container at a pinned tag, host
  network, port 4567, no login. Not `services.suwayomi-server`: nixpkgs has
  2.1 (July 2025), which cannot load a current extension.
- Chapters: `/data/media/manga/<source>/<series>/<chapter>.cbz` on the NAS.
  One file per chapter. Not backed up, like films.
- State: `/var/lib/suwayomi` on the NVMe (H2 database, extensions, settings,
  nightly Mihon-format backups in `backups/`).
- Fixed in Nix: the Keiyoushi extension repository, download-as-CBZ, the
  bundled web UI, the port. Everything else (sources, series, update schedule,
  auto-download of new chapters) is set in the web UI.
- Homepage: a "Reading" group with Suwayomi's widget.

**Things that will bite:**
- **A variable in the module overwrites the web UI's value at every start.**
  Changing one of the fixed settings in the UI lasts until the next restart.
- **Never factory-reset the Kindle while updates are blocked.** It ends on an
  "Update Failed" screen that needs a firmware file copied over by hand.
- **A firmware update can remove the jailbreak**, and a later firmware may not
  be jailbreakable. The jailbreak blocks updates by itself; leave that alone.
- **The Kindle reaches the server on home Wi-Fi only** (no Tailscale on it).
  Load it before leaving.
- **Sources break and disappear.** A series that stops updating usually means
  the extension or the site changed: update the extension, or move the series
  to another source in the UI. A series downloaded from two sources is two
  folders.
- **Cloudflare:** some sources need a helper container (FlareSolverr or
  Byparr, `FLARESOLVERR_*` variables). Not installed; add it when a wanted
  source turns out to need it.
- **KOReader has no two-page view for CBZ.** A double-page spread is shown
  shrunk; rotate the Kindle for it.
- **The Kindle's catalog lists library series only.** Suwayomi downloads a
  chapter from a series that was never added to the library, and the Kindle
  then shows nothing: press "Add to library" on the series.
- **Pages inverted on the Kindle** is KOReader's night mode (gear tab), not
  the file.
- **main-pc cannot open the Kindle over USB.** It is MTP-only, and no udev
  rule hands MTP devices to the logged-in user, so Dolphin's `mtp:/` fails
  too. One-off: `sudo setfacl -m u:rennsemml:rw /dev/bus/usb/<bus>/<dev>`
  (numbers from `/sys/bus/usb/devices/1-2/{busnum,devnum}`; gone after a
  replug or a Kindle reboot), then `jmtpfs <dir>` from `nix shell
  nixpkgs#jmtpfs`. Permanent: `services.udev.packages = [ pkgs.libmtp.out ]`.
  Not needed for reading: that is all Wi-Fi.
- **Deleting many files over that cable takes hours.** MTP deletes one object
  per request: 2,100 items took 95 minutes on 2026-12-29. For bulk file work
  use KOReader's SSH server and delete on the Kindle itself.
- **The catalog fetches one chapter at a time.** KOReader has no "download
  all", and its catalog sync does not work here: Suwayomi lists each chapter
  as a sub-page, not a file. A whole series goes over by the one-off copy
  below, or with `suwayomi.koplugin` (50 chapters per tap).
- **Do not read while a big copy to the Kindle runs.** On 2026-12-29 KOReader
  stopped answering and then asked the Kindle's power service for the battery
  state about 450 times a second until it was killed (`kill <pid of
  reader.lua>` over SSH; it came back by itself).
- **The Kindle keeps a `<book>.sdr` folder per book and does not remove it with
  the book.** `documents/` held 364 books and 1,645 of these folders.
- **Pages that slip, each one cut off and continued on the next screen, are
  KOReader's continuous view mode.** A tap scrolls one screen, not one page.
  Bottom menu, View mode: page; long-press it to make it the default, since
  every chapter is its own file. Seen 2026-12-30 in Sakamoto Days.
- **Keep alive can stay in force with its box unticked.** On 2026-12-30 the
  power button no longer put the Kindle to sleep and the box (tools tab, More
  tools, Keep alive) was empty. Ticking it and unticking it again fixed it.
  Probably left over from the big copy the day before, when KOReader was
  killed with Keep alive on.

**The Kindle:** Paperwhite 12th generation (2024, 16 GB). Jailbroken
2026-12-29 on firmware 5.19.3.0.1 with SpiderCat (`jb.sh v2.7.0`); KOReader
installed through KPM. How it was done, for the next time:
1. Airplane mode on. Over USB: no `update*.bin` in the root; dummy files
   until 50 to 90 MB were free, so no firmware update could download while
   Wi-Fi was on. The guide's filler script does not work on MTP Kindles.
2. `https://kindlemodding.org/spidercat/spidercat.azw3` into `documents/`.
   (<https://kindlemodding.org/jailbreaking/> lists the methods per model and
   firmware; Véra, 5.17.1 to 5.20.3.0.2, was the alternative.)
3. Wi-Fi on, open the SpiderCat book, wait for "Restarting Kindle". Success
   leaves `documents/JAILBROKEN.txt`. The jailbreak blocks updates by itself;
   the filler was deleted afterwards.
4. In the Kindle's search bar: `;kpm update`, `;kpm install jobman`,
   `;kpm install koreader`. KOReader then sits in the library like a book.
5. In KOReader's file browser: magnifier, OPDS catalog, add
   `http://home-server:4567/api/opds/v1.2`. If the entry is missing, a book
   is open, or the OPDS plugin is off (tools tab, More tools, Plugin
   management).

Sleep screen: KOReader draws its own while it is open (gear tab, Screen, Sleep
screen: the current cover, one image, a random image from a folder, or reading
progress). A lock screen for the whole Kindle was not installed: the package
list KPM installs from has none, and tweaks from elsewhere can brick it.

Emptied 2026-12-29 for a fresh start: the old Calibre library (364 books and
chapters, 11 GB), its `.sdr` folders, Calibre's metadata and the test chapter
are gone; 581 MB used. Kept: KOReader and its launcher (`documents/KOReader.sh`),
the jailbreak files, the dictionaries, `My Clippings.txt`. One `.sdr` folder
under `documents/Downloads/Items01` ("ADHD 2.0") stayed: a file name in it is
too long to address over MTP.

A whole series at once, as done 2026-12-29 for Sakamoto Days (284 chapters)
and Berserk (403), 6.8 GB in 73 minutes over Wi-Fi:
1. In KOReader: gear tab, Network, SSH server, with "Login without password"
   ticked (no key is on the Kindle). Port 2222; root; an empty password.
   Anyone on the Wi-Fi can log in while it runs: stop it afterwards and untick
   the option. Keep alive (tools tab, More tools) keeps the Kindle awake for
   the copy; untick it afterwards too.
2. On home-server: `tar -chf - <series folders> | ssh -p 2222 root@<kindle>
   'cd /mnt/us/manga && tar xvf -'`. `/mnt/us` is the storage the cable shows;
   `manga/` is outside `documents/`, so Amazon's reader does not index it.
3. The files were renamed on the way to `<position> <chapter name>.cbz`, the
   position (`sourceOrder` in Suwayomi's GraphQL API) zero-padded: on the
   server a series mixes `Official_` and `Unknown_` prefixes, and Berserk has
   16 prologue chapters before chapter 1, so the server's names sort wrongly.
   Done with a folder of links named that way and `tar -h`.
The copies are plain files: nothing is reported back to Suwayomi.

**The test** (decides whether this ticket is done or goes down the ladder):
one real chapter, picked on the Kindle, fetched over Wi-Fi. Judge page-turn
speed and image quality, and whether KOReader's "open next file" at the end of
a chapter makes chapter files read like one book.

**If the test disappoints, in this order:**
1. Shrink the images on the server: Kindle Comic Converter (`kcc` in nixpkgs)
   writes CBZ sized for the screen without Amazon's `kindlegen`.
2. [`suwayomi.koplugin`](https://github.com/LK4D4/suwayomi.koplugin) if picking
   chapters one by one in the catalog is the problem: it fetches in bulk and
   reports read state back. One person's project.
3. Komga on the same folder, if the catalog itself is the problem.
4. The cable route, last: KCC to MOBI needs `kindlegen` (abandoned 2020, only
   on archive.org), this model is MTP-only over USB, firmware 5.19.3.0.1
   renders sideloaded manga badly, and Calibre breaks KCC's output.

**Backup:** `/var/lib/suwayomi` is in [13](13-restic-321-service.md)'s
`statePaths`. The chapters are not: `/data` is replaceable by design.

**Blocked by:** 08 (the `/data` mount).

**Status:** working end to end since 2026-12-29: a chapter downloaded on
home-server was picked and read on the Kindle over Wi-Fi. Left: the two open
boxes below.

- [x] Deployed 2026-12-29; web UI up at `http://home-server:4567`; `/api/opds/v1.2` answers
- [x] Keiyoushi shows under Extensions; MangaDex installed
- [x] A downloaded chapter lands as `/data/media/manga/<source>/<series>/*.cbz`
      (not under a `mangas/` folder, and not in `/var/lib/suwayomi`) —
      2026-12-29: `MangaDex (ALL)/Oyasumi Punpun/[tr] Uploaded by zrubis_Vol.1 Ch.1.cbz`,
      5 MB, owned 1024:100. That one is Turkish: "MangaDex (ALL)" lists every
      language, so pick the English chapters or use the English source.
      Deleted again the same day.
- [x] Kindle jailbroken, KOReader installed — 2026-12-29
- [x] The test above — 2026-12-29: One Piece ch. 1203 (Weeb Central, EN)
      fetched through the catalog and read; "works" (Walter). The fallback
      ladder was not needed.
- [ ] "Open next file" at the end of a chapter, with two chapters of one
      series on the Kindle (not tried in the test)
- [ ] After the first night: `ls /var/lib/suwayomi/backups` has a file

## Decisions (Walter, 2026-12-29)

- **Suwayomi, not a manager on top of it.** Rensaio (formerly Kaizoku.NET) is
  one developer, a release candidate, and publishes only `latest`. Tranga has
  four sources and needs Postgres. Maki and Uchiyomi are six months old.
  Following new chapters matters little; grabbing a whole series matters, and
  Suwayomi does both.
- **Jailbreak + KOReader instead of cable + conversion.** The stock route
  needed `kindlegen`, a picker on `main-pc` that does not exist, and NAS access
  for `main-pc` that does not exist either.
- **No volume bundling.** Suwayomi does not record a chapter's volume and no
  tool maps chapters to volumes; a script plus outside metadata was ruled out
  as a hack.
- **No Komga or Kavita, no anti-bot helper** until something shows the need.
- **The old NAS's Suwayomi config** (evac copies A and C) is not restored.
