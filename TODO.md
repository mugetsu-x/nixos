# TODO

Planned work on this config. Newest context at the top of each item so we do not
have to rediscover it.

## 1. Home infrastructure — NAS + `home-server`

Underway since 2026-10-05; current state and handoff below. Architecture in
[nas/ARCHITECTURE.md](nas/ARCHITECTURE.md), build detail in
[nas/PLAN.md](nas/PLAN.md), ordered queue in [nas/build/](nas/build/README.md) —
read those, not this summary.

**Shape (revised 2026-07-26, second pass).** Two machines: the DS420+ is **pure
storage** — btrfs SHR-1, NFS exports, Tailscale, **zero containers** — and the
repurposed ThinkBook 16p Gen 2 (`home-server`, a second host in this flake) runs
**everything**: SABnzbd + Prowlarr + Radarr + Sonarr, Jellyfin + Jellyseerr,
Immich on the RTX 3060, and the restic 3-2-1. All `oci-containers`, declarative,
secrets via sops-nix.

An earlier version of this plan kept the media stack on the NAS. That rested on
two claims that turned out to be false — hardlinks *do* work over NFS, and the
Celeron *cannot* actually handle the "rare transcode" case (no Plex Pass ⇒ no
hardware transcode at all, and UHD 600 can't tone-map 4K HDR). Both are written up
in [ticket 08](nas/issues/08-media-relocation-and-plan-consolidation.md).

**The array is wiped and rebuilt, not expanded.** The 4 GB SODIMM and the 4 TB
IronWolf are in hand and get fitted during the rebuild. This replaces the old
online-expansion phase 0 and removes the day-long degraded reshape.

**Critical path:** agent-run evacuation from `main-pc` — SHA-256 manifest hashed
on the NAS, plain-tree `rsync` onto a USB HDD (A) + `main-pc`'s NVMe (C) → freeze + final
delta → wipe. Nothing destructive starts until both copies verify against the
manifest. Evacuation (01) **done 2026-10-05** — copies A + C verified, freeze +
final delta run, SMART long test on A passed — so the wipe (05) is unblocked.
Usenet accounts (Eweka + NZBGeek) done 2026-10-05, credentials in
`secrets/home-server.yaml`; secrets (sops-nix) done for main-pc. The
`home-server` host (06) is **installed and running** 2026-10-05 (`home-server`,
192.168.0.73, bound on the router, deployed from main-pc). Uptime and thermals were
ticked 2026-10-06; the plug meter read **4–7 W** idle at the wall on 2026-10-07
(16–19 W while SABnzbd downloads), and the upower shutdown landed the same day,
so 06 is done.
Tailscale (07) done for home-server 2026-10-05 (tailnet owned by
walter@pariggers.com); the NAS joined 2026-10-05, key expiry off on both — 07's
off-LAN and laptop-down checks remain. **NAS rebuilt (05) 2026-10-05:** DSM
7.4.1, SHR-1 over all four disks (5.3 TiB), `data` + `photos` exported to
home-server with squash "Map all users to admin" (write + hardlink tested from
home-server). Resync is *Healthy* and home-server's addresses are bound on the
router; the memory test **passed 2026-10-06** (memtester, 2 loops, 0 failures), so 05 is done (memtester removed from the NAS 2026-10-06).
**08 (GPU + NFS), 11 (arr stack) and 12 (Jellyfin + Jellyseerr) done 2026-10-05;
09 (Immich) deployed and set up 2026-10-06; 10 (photo import) imported 2026-10-07, cleanup left.**

**Handoff, end of 2026-10-06 session.** Running on home-server now: Jellyfin
(`:8096`), Jellyseerr (`:5055`), Radarr (`:7878`), Sonarr (`:8989`), Prowlarr
(`:9696`), SABnzbd (`:8080`), Immich (`:2283`, since 2026-10-06); mounts `/data` + `/photos` from the NAS
(192.168.0.70) with `nas-mount-guard`; podman + GPU toolkit. Code is in
`modules/server/{storage,media,arr,immich}.nix`. Tickets 08, 11, 12 are done; one real
film (Obsession 2026) went request → download → import → Jellyfin.
- **10, the photo import, is imported (2026-10-07).** See 10's "Result".
  - walter 18,430 assets, anja 32,628. Both re-checks found 0 new. The 12
    failures were already 0-byte on the old NAS. Counts reconciled against 01's
    manifests, and every ML/thumbnail/video queue reached 0.
  - The 48 files Anja deleted before the freeze are back in her timeline
    (they were still in copy C). Her call whether to delete them again.
  - Cleanup done 2026-10-07 (Walter): job concurrency back to the defaults,
    main-pc worker stopped, both import API keys deleted.
    **Left for Walter:** UI spot-check, Locked Folder.
- **09, Immich:** deployed 2026-10-06 (`modules/server/immich.nix`, v3.2.4,
  `http://home-server:2283`). Setup is done (storage template, labels
  `walter`/`anja`, partner sharing both ways, CUDA ML, NVENC). The first nightly
  DB dump landed (`/photos/backups/immich-db-backup-20261007T020000-…sql.gz`,
  346 MB). Left: the PC-off fallback test.
  Walter's Pixel 10 backs up via the Immich app since 2026-10-07 (LAN URL
  + tailnet URL, see 09 "Phone backup"). Anja's phone not yet.
- **06, the upower low-battery shutdown:** done 2026-10-07. It powers off at
  10 % (`modules/server/headless.nix`), and upower now starts at boot. Not
  drill-tested. Background: under the import the server drew **35.8 W** on
  battery and reached 36 %, about 38 min from flat. Idle on battery is ~2.4 W.
- **Still waiting on Walter:** the private photos
  into the Locked Folder (10), and 07's home-server-down check (**deferred by
  Walter**, do it any time).
- **16, Homepage:** done 2026-10-07, **`http://home-server/`** (Caddy on :80
  proxies to :8082; `modules/server/homepage.nix`). All six widgets verified.
  Caddy on :80 is the seed for 17/18's HTTPS answer.
- **Next build: 13** (restic; must call `nas-mount-guard /data /photos`; skip
  `/var/cache/immich`; Postgres via the dumps in `/photos/backups`), then 14.
  **Agreed with Walter 2026-10-07:** the Drive leg waits for the account
  decision, so 13 builds the USB leg now, in this order:
  1. **Restore the non-photo evac data to the NAS first.** ~100 GB (Anja's
     `08_Dokumente`, `01_Ausbildung`, `06_Freizeitstuff`, `07_Rezepte`, the
     rest of `Walter`, `docker/alexandria/books`) was never put back. 10
     imported photos only, so these exist **only on copies A and C**. Copy from
     C into a new NAS share `files`, **one folder per person**
     (`files/walter`, `files/anja`), and verify against 01's manifests.
  2. Restic covers `/photos` + `files` + the app state in `/var/lib`.
  3. **Then** wipe disk A (2 TB WD) and make it the restic USB target; first
     backup + restore drill.
  4. Keep C (`~/evac` on main-pc) until an offsite copy exists.
  **Step 1 done 2026-12-28, narrower:** only Anja's folders (43 GB, without her
  recycle bin) went into `files/anja`, verified against the manifest. Walter's
  `3dprint` and `reports` and the alexandria books are not wanted (Walter) and
  stay on A and C only. Step 3 changed too: the SanDisk SSD, not A (below).
  Note **copy B was never made** (01's box is unticked), so A and C are the
  only evac copies. Source size today: `/photos/library` 407 GB, DB dumps
  330 MB.
- **15, Paperless-ngx:** deployed 2026-11-01, `http://home-server:28981`
  (`modules/server/paperless.nix`; originals on the new `documents` share at
  `/documents`). Consume folder and search tested end to end. Left: Anja's
  account. **Real documents go in since 2026-12-28** (Walter lifted the block;
  the first 20 are in: 15 payslips, 5 TINETZ consumption files). What is left
  of the rule: until 13's restore drill has passed, the original of every
  document stays where it came from, so Paperless is never its only home.
- **New 2026-10-06, not grilled:** 17 Actual
  Budget, 18 Home Assistant, 19 Mealie (in `nas/build/`). 17/19 hold
  irreplaceable data, so they wait for 13. 17/18 need one shared HTTPS answer
  (tailscale serve?). **20, a Drive-like file service** (Nextcloud vs
  OpenCloud over the `files` share) added 2026-10-07, also not grilled.
- **22, Yamtrack** (the log and backlog of what was watched, read and played):
  grilled, built and deployed 2026-12-29 (`modules/server/yamtrack.nix`),
  `http://home-server:8000`, account made, `/var/lib/yamtrack` in the Drive
  backup since 2026-12-30. Left: the backfill from Walter's Excel
  lists (templates in `~/Documents/yamtrack-backfill/`, parked 2026-12-30:
  Walter enters by hand instead; their finish dates set from his list). Steps and rules in
  [ticket 22](nas/build/issues/22-yamtrack.md).
- **Gotchas learned.** SABnzbd's in-app Restart does not survive in a container:
  `systemctl restart podman-sabnzbd`. A release with a foreign title (e.g.
  "Saplanti") ends as `importBlocked`: Radarr → Activity → Queue → manual import.
  Usenet imports are a rename inside one export, not a hardlink. Arr/SAB settings
  live in `/var/lib/<app>` (backup scope for 13), not in Nix. The apps keep their
  API keys in their own config. **A tmpfiles rule for a container's
  directory must name the uid the container writes as.** Any rebuild that
  changes tmpfiles config re-runs them on live services: Immich's Postgres dir
  was `root` in the rule, so the Enshrouded deploy (2026-10-23, ~42 h, no DB dumps
  on 10-24/25) and the Paperless deploy (2026-11-01) both cut Postgres off from its
  data and Immich returned 500s. Fixed: `999 999`. Since 16, **copies** of the Radarr, Sonarr,
  SABnzbd, Jellyseerr, Jellyfin and Immich keys are in sops for Homepage's
  widgets. Regenerate a key in an app and you must update its sops copy, or
  that widget goes dead.
- **2026-11-20 upgrades.** Prowlarr 3.0, Radarr 7.0, Jellyfin 12.4, Immich
  v3.4.2. **Jellyseerr is now Seerr** (v3.5.2): container `seerr`, config in
  `/var/lib/seerr` owned by 1000:1000, same port `:5055`; the sops key is still
  named `jellyseerr_api_key`. Jellyfin 12 removed the `/emby` routes, so Homepage
  comes from nixpkgs-unstable (2.x) with `version = 2` on the Jellyfin widget.
  Fallback copies on the server, delete when settled: `/var/lib/prowlarr.pre-3.0`,
  `/var/lib/radarr.pre-7.0`, `/var/lib/jellyseerr.pre-seerr`.
- **German dubs for kids movies** (set in the apps, not in Nix): Radarr profile
  **German Kids** (id 8, copy of the default profile with Language = German) and a Seerr
  override rule sending every **Family**-genre movie request to it. Anything else
  keeps the default profile; pick "German Kids" by hand in Radarr for exceptions.
  The profile also requires the custom format "German in title" (min score 100):
  NZBGeek's language metadata alone let an English Moana 2 through. It allows
  SD and 720p too (German releases are often no better) and upgrades from there.
  The default profile (id 7) is now **Beamer Default**: SD upwards, upgrades to
  WEB 2160p. A Radarr release profile "No 3D" (all movies) ignores 3D/SBS releases; a custom
  format cannot do it, it never sees a "3D" placed before the year. **Open:**
  neither altHUB, NZBGeek nor SceneNZBs (checked by hand, not added) has a
  German release of Frozen or The Emperor's New Groove; they stay monitored.

**Renewals:** NZBGeek expires **2027-10-08**, Eweka (15-month plan) ~**2028-01-05**.
altHUB is a **lifetime** licence (bought 2026-11-20, second indexer in Prowlarr,
key in sops as `althub_api_key`): nothing to renew.
Black Friday is the time to look at an NZBGeek lifetime deal and a block account
on a second backbone (not Omicron) for missing articles — see nas/build 04.
Black Friday 2026 (11-27) is the last one before NZBGeek runs out.

### Backups: the Drive leg has its first snapshots, the USB leg has no disk (2026-12-30)

Detail and both step lists: [ticket 13](nas/build/issues/13-restic-321-service.md).

- **Offline (USB leg):** switched off (`usbLeg` in `modules/server/restic.nix`)
  until its disk is there. It went live 2026-12-20 without one and failed every
  night. The `files` share is restored and in the backup scope. Waiting on
  Walter: the SanDisk 1 TB SSD, once its USB adapter arrives; disk A stays an
  evacuation copy.
- **Online (Drive leg):** decided 2026-12-28: `u8509188731@gmail.com`, restic
  repo through rclone. Deployed, repo created, **first upload finished
  2026-12-30 00:53** (467 GiB in 32 hours); the 04:30 run the same night made
  the second snapshot (510 GiB; the 34 GiB new are `files`, Suwayomi and
  Yamtrack, which the first run did not cover yet). The repo password is in
  Google Password Manager and on paper. Left: the check and the restore
  drill (ticket 13, "Drive leg").
- **Alerting (14):** deployed 2026-12-28 (`modules/server/alerting.nix`). A
  failed backup unit sends a Telegram message through the brain-inbox bot; a
  missing success, or a silent server, raises an email from healthchecks.io.
  Left: the checks' schedules, the dead-man proof and the NAS's own
  notifications, in [ticket 14](nas/build/issues/14-alerting.md).

- [ ] **Reminder (Walter, 2026-12-30):** run the Drive check,
  `systemctl start restic-gdrive-check` on home-server, and read its log
  (`journalctl -u restic-gdrive-check`). Its timer fires by itself for the
  first time on 2027-01-02 06:00; either way, look at the result.
- [ ] Then the offsite drill: restore from Drive on main-pc (ticket 13,
  "Drive leg", step 2)

### The offsite copy: history

Deferred 2026-10-04 because the Google account situation is unsettled: the 5 TB
lives on a personal `@gmail.com` account (made because Health/Gemini refuse the
`pariggers.com` Workspace account), not on Workspace as the plan assumed. Until
it's decided which account stays, there is **no offsite copy** — neither the
one-off evacuation upload ([ticket 02](nas/build/issues/02-seed-google-drive-offsite.md))
nor the Drive leg of the restic 3-2-1 ([ticket 13](nas/build/issues/13-restic-321-service.md)).
Revisit once the account is settled; the alternative is a different offsite
target (e.g. B2/Hetzner Storage Box) or a USB disk kept at someone else's house.

**Half-settled 2026-10-05:** `walter@pariggers.com` is permanent (Walter: "100%
not changing away"); the personal `@gmail.com` is the one that may go. So
anything long-lived belongs to pariggers.com (Tailscale does, ticket 07), and the
offsite copy should not land on the gmail account's 5 TB unless that account is
explicitly kept.

**Settled 2026-12-28 (Walter):** the Drive leg goes on `u8509188731@gmail.com`.
The `gdrive` remote on main-pc is that account: 5 TiB, 99 GiB used.

**Interim offsite, agreed 2026-11-04:** a spare **1 TB SATA SSD**, rotated to
another address. It's a stopgap until the Drive leg exists, not a replacement.
Today's backup set is ~510 GB, so it fits for now. Detail and checklist:
[ticket 13, "Interim offsite"](nas/build/issues/13-restic-321-service.md#interim-offsite-rotated-ssd).

**Superseded 2026-12-28:** with the Drive leg running, the SSD is no longer
rotated. It becomes the USB leg's disk on home-server.

- [ ] Buy a bus-powered USB 3 → 2.5" SATA adapter (UASP, ASMedia ASM1153E/ASM235CM)
- [ ] SMART-check the SSD (`smartctl -a`) before trusting it with anything
- [ ] Format it as `restic-usb` and plug it into home-server (ticket 13, USB list)

## Remove the Enshrouded server once Walter stops playing

Set up 2026-10-23 as **temporary**: the only public service on home-server, and
it stays only while someone actually plays. When that ends, undo all of it:

- **Router (A1):** delete the port forward `enshroudedServer` (UDP 15637 →
  192.168.0.73).
- **A1 line:** optionally ask A1 to switch back to CGNAT (private IP). The public
  IPv4 was requested only for this; nothing else uses it — Tailscale works
  without it.
- **Repo:** delete `modules/server/enshrouded.nix` and its import in
  `hosts/home-server.nix`; the `enshrouded-up/-down/-status` aliases in
  `home/modules/shell.nix`; `enshrouded_admin_password` and
  `enshrouded_friend_password` from `secrets/home-server.yaml`
  (`sops secrets/home-server.yaml`); the enshrouded line in CLAUDE.md's layout;
  the "One exception" paragraph in `nas/ARCHITECTURE.md` (Remote access); the
  Enshrouded world in ticket 13's backup scope; and this item.
- **On home-server, after the rebuild** (Nix doesn't delete state):
  save the world first if it's worth keeping (`/var/lib/enshrouded/savegame`),
  then `rm -rf /var/lib/enshrouded` (~8 GB),
  `podman network rm enshrouded`, and `podman image rm
  docker.io/mornedhels/enshrouded-server:1.8.1`. The `enshrouded-isolate`
  iptables chain goes away with the firewall reload on that rebuild; check
  with `iptables -t mangle -S | grep enshrouded` (should print nothing).

## 2. E-book library and download flow

Not started, and put off to a session of its own (Walter, 2026-12-29, at the
end of the manga work). Wants a library plus a way to get books into it. Not
grilled; nothing below is decided except the device.

What that session starts from:
- **The device is settled by section 3:** a Kindle Paperwhite 2024, jailbroken,
  reading with KOReader, which also opens EPUB and browses an OPDS catalog over
  Wi-Fi. So the manga shape (a server with a catalog, picked on the Kindle, no
  cable, no conversion) is the first candidate for books too.
- **Open:** what serves the library (Calibre? Calibre-Web? Kavita?), how books
  get into it, and where it lives on disk (`/data/media/books` is free for it).
- **The cable is not ready.** main-pc cannot open the Kindle over USB without a
  one-off `setfacl` (ticket 21, "Things that will bite"). If the book flow wants
  the cable, the udev rule named there goes into main-pc's config first.
- **Rules for the Kindle** are in ticket 21: no factory reset, no firmware
  update.

## 3. Manga downloader

Suwayomi-Server on home-server, read on the jailbroken Kindle over Wi-Fi.
Everything is in [nas/build/issues/21-manga.md](nas/build/issues/21-manga.md):
the decisions, the jailbreak steps, the test, and what to try if the test
disappoints. Working end to end since 2026-12-29 (`modules/server/suwayomi.nix`):
a chapter downloaded on the server was read on the Kindle. Two small checks are
left in the ticket.

## 4. Monitors and Hyprland behaviour

Mostly done. The physical setup is two Dells: the AW3423DWF ultrawide
(3440x1440 @ 165 Hz) and a P2426H (1920x1080 @ 120 Hz) sitting **below**
it, not to the right. Both are now positioned and rate-pinned explicitly in
`hosts/main-pc/hyprland.conf`, the layout moved from `master` to `dwindle`, and waybar is
pinned to the P2426H only (`"output"` in `hosts/main-pc/waybar.jsonc`).

Still open:

- Workspace-to-monitor pinning (`workspace = 1, monitor:desc:Dell Inc.
  AW3423DWF J2872S3` etc). Today
  workspaces float between outputs.
- `input { follow_mouse = 0 }` is click-to-focus; confirm that is deliberate.
- VRR is now on for the ultrawide, fullscreen-only (`vrr,2`). Watch for OLED flicker in
  games with uneven frame times; if it shows up, cap the in-game frame rate
  (mangohud can) rather than turning VRR off — the flicker comes from the swing,
  not from VRR itself.

## 5. Development setup — DONE

The environment is in place; see the "Development" section of CLAUDE.md.

Shape that landed: **Zed** as the primary editor (declarative, in
`home/modules/zed.nix`), VSCode and Cursor removed. The LSP/formatter list moved
out of the Neovim module into `home/lib/ts-packages.nix`, shared by both editors.
`home/modules/dev.nix` puts node/pnpm/tsc/psql/httpie in the profile as a
baseline; per-project versions come from a flake devShell via direnv.
`templates/nextjs` scaffolds a project (devShell + `.envrc` + Postgres in Docker).

The people-management-app itself is still to be created — the environment is
ready for it, the app is not written.

Still open:

- Zed's agent needs an interactive sign-in on first launch (provider + model).
- No ORM picked yet. Drizzle is the assumed default; decide when the app starts.

## 6. Private laptop — `xps13`

Walter's own machine, no hardening planned (2026-12-08). Installed 2026-11-22: Dell XPS 13 9333 (i7-4510U, 8 GB, 512 GB mSATA, Intel 7260
Wi-Fi, 1080p touch), LUKS-encrypted, same desktop as main-pc without NVIDIA,
gaming, Docker and Zed. Built on main-pc and `nix copy`'d over, like home-server.
The laptop has its own checkout at `~/nixos-config` (Claude Code's skills and
settings are symlinked out of it) and rebuilds itself with `nixre`; main-pc can
also push with `nixos-rebuild switch --flake .#xps13 --target-host root@xps13`.

Checked after first boot: Hyprland at scale 1.25, waybar with battery and
backlight, touchpad and touchscreen detected, zram swap, Wi-Fi, Bluetooth, sound
card, upower (critical action `PowerOff`).

Still open:

- main-pc has not been rebuilt since its dotfiles were split into shared and
  per-host files (`home/dotfiles/hosts/`). Both configs pass
  `Hyprland --verify-config` and a waybar test run, but the first `nixre` on
  main-pc is the real test.
- Not yet tried by hand: suspend on lid close and resume, brightness keys,
  three-finger workspace swipe, Teams call (camera + microphone), Figma.
- Battery is at 57 % of design capacity (4279 of 7560 mAh).
- sshd is on with key-only login from main-pc. Fine at home; revisit if the
  laptop spends time on untrusted networks (firewall it to the LAN, or Tailscale).

## 7. Work laptop — `precision`, the hardening demo

Started 2026-12-04. Dell Precision 7680, owned by work, full rights. Goal: show
internal IT that a NixOS laptop, managed by the company from its own repo, can
meet their security policies, so developers can run NixOS.

**Step 1, base install: done 2026-12-07.** xps13's desktop plus Zed, on a
disko-declared disk (`hosts/precision-disk.nix`: ESP + LUKS2 → LVM → RAM-sized
swap for hibernation + btrfs root), systemd initrd, fwupd, bolt. The work account
is `local.user` (option in `modules/base.nix`, default `rennsemml`). Installed
from main-pc with nixos-anywhere (the passphrase goes in with
`--disk-encryption-keys /tmp/disk.key <file>`; the account has no password until
`passwd wparigger` is run as root, and hypridle locks the screen before that).

Checked over SSH after first boot: no failed units, Hyprland on the Intel GPU,
NVIDIA suspended when idle, LUKS2 with argon2id, swap and resume device, Wi-Fi
scan, Bluetooth, sound card and camera detected.

Walter's hands-on round the same day found no problems. The laptop has its own checkout
at `~/nixos-config`.

**Step 2, Secure Boot: done 2026-12-07** (`modules/secure-boot.nix`). Own keys next to
Dell's and Microsoft's, deployed mode, dbx kept. TPM 2.0 cleared and fully on (the
Dell BIOS has separate "Key Storage" and "Attestation" switches; with them off,
systemd-tpm2-setup fails with 0x185). `fwupdmgr security` passes all of HSI-1 and is a
good page to show IT. With "Allow BIOS Downgrade" off in the BIOS it reports HSI-4, the
top level. What stays red is the kernel: tainted (most likely the NVIDIA module), and no
lockdown, which nixpkgs does not compile in and which would block hibernation and
unsigned modules.

**Step 3, TPM2 + PIN unlock and no autologin: done 2026-12-07** (`hosts/precision.nix`,
with the enrolment commands; `local.autologin` in `modules/login.nix`). Bound to PCR 7,
plus a recovery key: what IT would escrow, like BitLocker's. The typed login password
now also unlocks the keyring. The install passphrase is wiped: the LUKS slots
are recovery key and TPM only.

**Step 4, sleep ends in hibernation: done 2026-12-07** (`modules/hibernate.nix`). Lid or
sleep key suspends, after 30 minutes it hibernates and the PIN is needed again. Tested
with a 1-minute delay on battery. Not tested: hibernating at 5 % battery. An idle laptop
with the lid open only locks, it never sleeps; decide with IT's policy.

**Repo rule.** Lives in this public repo only while it is generic. Before the
first company-specific item (VPN, internal CA, domains, EDR/agent, mapping to
their policy IDs), split it into a private repo IT could own.

**Then: hardening, one module at a time.** Get IT's actual policy list first and
map each item to a module; candidates until then: screen-lock policy, firewall, sshd off or
narrowed, USBGuard/Thunderbolt policy, auditd, kernel hardening, automatic
updates from the repo, Entra ID/LDAP login.

## 8. The brain — AI support structure

Decided 2026-12-07. The plan, its decisions and the build order live in the
private vault, **`~/brain/PLAN.md`**, not here: this repo is public. Read it
before touching anything named `brain`.

**Step 1 (foundation) is built on main-pc** (2026-12-07): `home/modules/brain.nix`
is now Obsidian + the `brain-sync` timer (the GitHub-issue capture is gone), and
the coach's API keys are in `secrets/brain.yaml`, decrypted by
`modules/brain-secrets.nix` and linked to `~/brain/sport/.env`.

**Both laptops were enrolled on 2026-12-08.** To enrol another workstation (or one of
these after a reinstall, which changes its host key), with it on the LAN:

1. From main-pc, read its host key as an age key:
   `ssh-keyscan -t ed25519 <host> | nix run nixpkgs#ssh-to-age`
2. Add that key to `.sops.yaml` (under `keys:` and in the `brain.yaml` rule),
   then `sops updatekeys secrets/brain.yaml`.
3. Add `../modules/brain-secrets.nix` to the imports in `hosts/<host>.nix`.
   Commit and push.
4. On the laptop, clone **before** rebuilding, so the rebuild can link the
   coach's `.env`: `git clone git@github.com:mugetsu-x/brain.git ~/brain` and
   the work repo to `~/workspace/skadii`. Then pull this repo and `nixre`.
5. In `~/brain/sport`: `direnv allow`, `pnpm install`, then `pnpm sync` as the
   test. Open Obsidian once and allow community plugins (the Tasks plugin).

On precision the account is `wparigger`, and it is the company's machine: its
host key will be able to decrypt the personal API keys. Accepted for now
(PLAN.md, "Risks Walter accepted").

**Step 2, the Telegram capture bot: live since 2026-12-08** on home-server
(`modules/server/brain-inbox.nix`, bot `@Walter_taskbot`). It saves text only. Photos
and PDFs to Paperless are no longer blocked on ticket 13 (Walter, 2026-12-28:
the photo stays on the phone, so Paperless is not its only home). Left to switch
it on: a Paperless API token in sops, then `documents = true` in the module.
Logs: `journalctl -u brain-inbox`.

## 9. Home network — fibre line, own router

**State (2026-12-23): hardware ordered, nothing installed, nothing in the repo
yet.** A 1000/1000 Mbit/s fibre line replaces the A1 5G router (ZTE MC888) in the
coming weeks. The fibre box is in the attic, which lies above every room. The
network technician supplies the media converter; router, access point and cables
are ours. Pick this up again once the line is live and the parts are here.

**Ordered 2026-12-23:**

- MikroTik **RB5009UPr+S+IN**: router, 8 ports, powers the access point over the
  cable (PoE), so no separate switch. Seven ports are 1 Gbit/s, one is
  2.5 Gbit/s, plus a 10 Gbit/s SFP+ slot.
- MikroTik **cAP ax** (`cAPGi-5HaxD2HaxD`): one Wi-Fi 6 ceiling access point,
  expected 2026-12-28.
- 5× 20 m Cat 6 FTP patch cable (pure copper, 26 AWG, round); a sixth 20 m
  cable, cable ducts, a short patch cable and a power strip are at home.

**Layout.** Everything sits next to the fibre box in the attic (it stays under
40 °C there).

| RB5009 port | Goes to |
|---|---|
| 1 (2.5 Gbit/s) | media converter (WAN) |
| 2, and a spare run | office: the existing switch (main-pc, Anja's PC, home-server, NAS) |
| 3, 4 | living room: TV, Eufy base |
| 5 (PoE) | cAP ax on a central ceiling (hallway, between office and living room) |
| 6–8 | spare (second access point, other rooms) |

Wi-Fi only for what moves: laptops, phones, printer, 3D printer.

**Cabling.** Ready-made cables through holes in the ceiling, down the wall in a
duct, plugged straight into the devices. No in-wall work, sockets or patch
panel: the flat is rented and this has to be good for about 10 years, not 30.

- [ ] Landlord's written consent for the ceiling holes, before drilling
- [ ] Holes about 16 mm (the plug has to pass), each one sealed airtight again
      (the ceiling under the attic carries the vapour barrier)
- [ ] Measure the runs; none may exceed 20 m
- Office and living room each have an old telephone conduit (multi-pair phone
  cable behind a blank cover, grey ribbed tube). Not used: nobody traced where
  they end. An option if a wall drop is unwanted.

**Ask the provider / technician:**

- [ ] Media converter port: 1 or 2.5 Gbit/s? (1 Gbit/s gives about 940)
- [ ] What our own router needs: PPPoE login, VLAN tag, or plain DHCP
- [ ] Public IPv4 or CGNAT (the Enshrouded forward needs a public address), and
      the IPv6 prefix

**Setup, once it is all here:**

- [ ] Update RouterOS first; start from MikroTik's default firewall and change
      as little as possible. Admin access from the LAN only.
- [ ] Keep the LAN at `192.168.0.0/24`, router on `.1`, with reservations for the
      NAS (`.70`) and home-server (`.73` wired, `.87` Wi-Fi): the NFS exports
      and `modules/server/storage.nix` are pinned to these
- [ ] Same Wi-Fi name and password as the A1 router (`wifi_ssid`, `wifi_psk` in
      `secrets/home-server.yaml`), so home-server's failover and every other
      device reconnect unchanged
- [ ] Forward UDP 15637 → `.73` if Enshrouded is still in use
- [ ] The router's configuration as a script in this repo, applied over SSH from
      main-pc; Wi-Fi password and provider login through sops (public repo).
      Where it lives and how it is applied is still to be designed.
- [ ] cAP ax: managed from the router or configured on its own, to be decided
- [ ] Afterwards: the A1-router comments in `modules/server/networking.nix`, the
      "~15 Mbit/s line" comment in `modules/server/enshrouded.nix`, "Router (A1)"
      in the Enshrouded item above, and CLAUDE.md
- [ ] Retest the Enshrouded disconnects: the working theory was the jittery 5G
      link, which is gone with fibre
- [ ] Decide what happens to the A1 5G line: cancel, or keep as a failover

**Why MikroTik and not UniFi** (the first plan was a UniFi Cloud Gateway Fiber,
a PoE switch and two U7 Lite): 8 ports with PoE in one box instead of 4 plus a
switch, about 375 € instead of 605 €, and the configuration is a text script
that can live here. The price: Wi-Fi 6 instead of 7, the firewall is ours to get
right, updates are manual, and nobody but Walter can operate it. One access
point because the A1 router's single one covers the flat today; expect far rooms
to get a few hundred Mbit/s, not the full line.

**Later, if wanted:** a second access point on a spare port; a separate network
for TV, Eufy and the printers; traffic shaping; a faster switch on the SFP+ slot
for PC ↔ server ↔ NAS.
