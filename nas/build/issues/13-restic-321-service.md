# 13 — restic 3-2-1 backup service on `home-server`

**What to build:** The ongoing backup service via `services.restic.backups` on
`home-server`: a maintained 3-2-1 that takes over from
[01](01-inventory-and-evacuate.md)/[02](02-seed-google-drive-offsite.md)'s one-off
evacuation copies. Both repos are **initialised fresh** here — the evacuation was
a one-off rsync, not restic (revised 2026-10-04).

| Copy | Where | How |
|---|---|---|
| #1 | NAS array | the live Immich managed library |
| #2 | **USB HDD on the ThinkBook** | nightly **pull** from the NAS — fresh repo |
| #3 | **Google Drive** | via rclone, client-side encrypted — fresh repo |

**Google Drive replaces Hetzner** (~€143/yr saved). Ticket 05's original comparison
weighed Hetzner against B2 and disk rotation but **never considered storage already
owned**. Mandatory config, all of it:

- **Your own OAuth client ID** for rclone. The shared default is rate-limited into
  uselessness.
- **`--pack-size 64`** (restic default is 16 MiB). Cuts object count ~4×, which is
  what makes `check` and `prune` tolerable against Drive's paginated, rate-limited
  API.
- **Drive proper, not Google Photos.**
- First run is ~950 GB against Drive's **750 GB/day** cap — expect ≥2 days.

**Scope, tiered:**

- **Photos → full 3-2-1.** The crown jewels. This includes Immich's `backups/`
  folder of nightly DB dumps, which [09](09-deploy-immich.md) puts on the NAS.
- **Documents → full 3-2-1, same as photos.** Paperless ([15](15-paperless-ngx.md)):
  the `documents` share (`/documents`, guard it like `/photos`) plus its DB, which
  is **only** on the NVMe. `services.postgresqlBackup` already dumps it nightly
  to `/var/backup/postgresql/paperless.sql.gz`. Back up that dump and
  `/var/lib/paperless` (search index, secret key), never `/var/lib/postgresql`.
- **Media → excluded.** Re-downloadable; the array is a rotating pool.
- **Laptop app-state → lighter tier, and it is now the *whole* application layer:**
  Immich Postgres, Jellyfin metadata + watch history + users, and the arr databases
  (quality profiles, indexer config, monitored series), and the Enshrouded world
  (`/var/lib/enshrouded/savegame`; the server already zips it to `backups/`
  every 30 min). None of it rebuilds from the flake. **`pg_dump` first, then restic the dump** — never file-snapshot a live DB.
  *(The first-pass plan had these apps on the NAS, where they fell into no tier at
  all. The relocation fixed that by accident; make it deliberate here.)*

**⚠️ The mount guard is not optional.** All bulk data sits behind one NFS mount. If
restic runs against an *unmounted* mountpoint it writes a near-empty snapshot, and
`forget --prune` then ages out the real history on schedule. **That is how people
delete their own backups.** Use the guard from [08](08-gpu-nfs-foundation.md): verify
the mount is live, **abort loudly** otherwise.

**Which USB HDD:** copy #2 needs a disk of its own on the ThinkBook. If it's one
of 01's evacuation disks, reformat it **only after** both repos below have passed a
restore drill — until then the evacuation tree on it is still a copy.

Retention 7d/8w/12m/5y; **prune weekly as a separate, deliberate, logged operation**
— it is the one dangerous space-reclaiming step.

**Blocked by:** 09 (Immich — the library + DB to back up), 06, 03.

**Status:** ready-for-agent. **Scoped 2026-10-07 (Walter):** USB leg now, Drive
leg waits for the Google account decision (see TODO.md "offsite copy").

**Before A is wiped (found 2026-10-07):** ~100 GB of the evacuation is not photos
and was never restored. [10](10-import-photos.md) imported photos only, so
`Anja/{01_Ausbildung,06_Freizeitstuff,07_Rezepte,08_Dokumente}`, the rest of
`Walter`, and `docker/alexandria/books` exist **only on A and C**. Copy B was never
made. Order: restore those from C into a new NAS share `files` (one folder per
person, `files/walter` + `files/anja`, so [20](20-file-sync.md) can adopt it),
verify against 01's manifests, add `files` to the restic scope, **then** wipe A
for the repo. C stays until an offsite copy exists.

**Restored 2026-12-28, narrower than planned (Walter).** The `files` share
exists (exported like `documents`, daily snapshots) and is mounted at `/files`.
Into `files/anja` went `01_Ausbildung`, `04_Media/{Handarbeiten,Musik}`,
`06_Freizeitstuff`, `07_Rezepte`, `08_Dokumente` and `DnD`: 3,254 files, 43 GB,
copied from C and every file checked on the NAS against
`evac-manifest2.full.sha256`, no mismatch. **Not restored, on Walter's word
("we don't need any of those"):** `Walter/3dprint` (28 GB), `Walter/reports`,
`docker/alexandria/books` and `Anja/#recycle` (18 GB). They exist only on A and
C and go when those copies are retired. There is no `files/walter` yet.

**State on 2026-12-28: no backup has run yet.** The USB leg
(`modules/server/restic.nix`, written 2026-12-08) went live with the Mealie
rebuild on 2026-12-20. `restic-backups-usb` has failed every night since
2026-12-21 and `restic-usb-prune` on 2026-12-27, both at the guard
(`/mnt/restic-usb unreachable`): no disk is attached and no repo exists. The
`files` share does not exist either (the NAS exports `data`, `photos`,
`documents`). So the only copies besides the live NAS are evacuation copies A
and C, frozen on 2026-10-05. Single copy today: every photo since the freeze,
and the app state on the NVMe.

- Disk: ext4, label `restic-usb`, automounted at `/mnt/restic-usb`, repo in
  `repo/`. Password: `restic_password` in `secrets/home-server.yaml`.
- `restic-backups-usb`, nightly 03:30: `/photos` (without `thumbs` and
  `encoded-video`), `/documents`, `/var/backup/postgresql`, `/var/lib/paperless`,
  the arr, SABnzbd, Seerr and Jellyfin state, the Enshrouded savegame. It runs
  `nas-mount-guard` and `restic-usb-guard` first. It never initialises a repo.
- `restic-usb-prune`, Sundays 05:00: retention 7d/8w/12m/5y, then prune.
- `restic-usb-check`, monthly on the 1st: `check --read-data-subset=5%`, then 10
  random files each from `/documents/media` and `/photos/library` restored and
  compared by hash. The commands were tried on a throwaway local repo.
- `restic-usb <command>` in a root shell uses the same repo and password.

What is left, in order:

1. ~~The `files` share, the restore from `~/evac`, verified.~~ Done 2026-12-28,
   see "Restored" above.
2. ~~Add `/files` to `nasPaths` and to `storage.nix`.~~ Done and deployed
   2026-12-28; both legs and the monthly check's sample cover it. The Drive
   leg's first run began before that, so `/files` is in its second snapshot.
3. Walter: the disk. **Decided 2026-12-28: the SanDisk 1 TB SATA SSD, once its
   USB adapter arrives**, not disk A. A keeps the evacuation tree untouched.
   SMART-check the SSD first (`smartctl -a`), then
   `mkfs.ext4 -L restic-usb /dev/sdX1`. It stays plugged into home-server:
   with Drive as the offsite copy it is copy #2, no longer the rotated disk
   of "Interim offsite" below. ~510 GB of 1 TB to start with; watch the fill
   level.
4. `usbLeg = true` in `restic.nix`, deploy, then on home-server:
   `restic-usb init`, `systemctl start restic-backups-usb` (first run ~450 GB).
5. Mount-guard proof and restore drill (`systemctl start restic-usb-check`,
   plus one real restore of a Paperless document into a scratch folder).
6. Walter: the password into the password manager and on paper:
   `sops -d --extract '["restic_password"]' secrets/home-server.yaml`.
   In Google Password Manager since 2026-12-28 (entry `restic.net`,
   "home-server backup", with a restore note). On paper too (Walter, 2026-12-28).
7. Then `documents = true` in `modules/server/brain-inbox.nix` (Telegram photos
   and PDFs into Paperless; written and tested against a fake Paperless).

The week of failed runs above went unnoticed, which is what alerting (14) is
for. Since 2026-12-28 the leg is switched off (`usbLeg = false`) until step 3,
so it does not report the missing disk every night.

## Drive leg

**Decided 2026-12-28 (Walter):** the account is `u8509188731@gmail.com`, the
format is a restic repo (restic encrypts before upload, so Google sees only
ciphertext; same password as the USB repo). The Drive leg does not wait for the
USB leg or the `files` share: it needs no hardware, and it is the first copy
that covers the data that exists once.

**Written and deployed 2026-12-28, first upload finished 2026-12-30** (`driveLeg = true` in
`modules/server/restic.nix`). Tried
against a local rclone remote named `gdrive`: init, backup, 64 MiB packs,
`check`, sample dump, prune.

- Repo `rclone:gdrive:restic-home-server`. The rclone config is one sops secret,
  `rclone_conf`, the file as rclone wrote it.
- `restic-backups-gdrive`, nightly 04:30, same paths, excludes and mount guard
  as the USB leg. `restic-gdrive-prune` Sundays 07:00, `restic-gdrive-check` on
  the 2nd of the month. `restic-gdrive <command>` in a root shell.
- rclone's default `use_trash` stays on: packs deleted by a prune sit in the
  Drive trash for 30 days, which is the backstop against a mistaken prune.

The login, done 2026-12-28: Google Cloud project `nas-backup-519115` under
`u8509188731@gmail.com`, OAuth client of type *Desktop app*, scope `drive.file`,
app **in production** (*Testing* expires the login after 7 days). Production
mode demands a homepage and a privacy policy URL on the Branding page:
`https://pariggers.com` and `https://pariggers.com/privacy`, authorized domain
`pariggers.com`. The account has 5 TiB, 99 GiB used. `rclone_conf` in sops is
main-pc's `~/.config/rclone/rclone.conf`, byte for byte. To log in again:
`rclone config reconnect gdrive:` on main-pc, then
`jq -Rs . ~/.config/rclone/rclone.conf | sops set --value-stdin secrets/home-server.yaml '["rclone_conf"]'`
and deploy. The login from 2026-11-04 (rclone's shared client ID, which stops
working during 2026, scope `drive`) was kept as `rclone.conf.pre-own-client`
until the first backup was in; deleted 2026-12-30.

What is left, in order:

1. ~~Deploy, `restic-gdrive init`, start the first run.~~ Done 2026-12-28: repo
   created, `restic-backups-gdrive` started by hand at 16:47, no speed cap.
   ~410 GB at about 3.5 MiB/s over its first ten minutes, so a day and a half.
   An interrupted run loses nothing that was uploaded: the 04:30 timer starts
   it again and restic skips what is already there. Watch it with
   `journalctl -fu restic-backups-gdrive`; it is finished when
   `restic-gdrive snapshots` lists one. **Finished 2026-12-30 00:53:** snapshot
   `87a74087`, 466.7 GiB in 32 hours, 455 GiB stored. The 04:30 timer made
   `4d720861` the same night: 510 GiB, 34 GiB added, 3 h 11 min, because it
   found no parent snapshot and read every file: the first run's path list had
   no `/files`, `/var/lib/suwayomi` or `/var/lib/yamtrack` yet, and restic
   only takes a parent with the same paths. Those three are the 34 GiB. So
   the `files` share has been offsite since `4d720861`, not `87a74087`. No
   failed units.
2. `systemctl start restic-gdrive-check`, then the offsite drill: restore from
   Drive on main-pc, which has the same rclone config.
3. ~~The repo password off the machine.~~ In Google Password Manager since
   2026-12-28, and on paper.

- [ ] Nightly restic to both repos from `services.restic.backups`; DBs `pg_dump`'d first
- [ ] **Mount guard proven:** unmount the NFS share, run the job, confirm it aborts instead of snapshotting an empty tree
- [ ] Own OAuth client ID; Drive repo initialised with `--pack-size 64`
- [ ] Retention 7d/8w/12m/5y configured; weekly prune as a separate logged unit
- [ ] Photos full 3-2-1; media excluded; Immich/Jellyfin/arr state in the lighter tier
- [ ] **Hard retention ceiling + Workspace pool alert** — the repo must never grow into the quota that runs Gmail
- [ ] Monthly `restic check --read-data-subset=5%` + sample restore with hash comparison, on **both** repos
- [ ] One real offsite drill completed from Drive to a clean machine
- [ ] **Only then:** 01/02's evacuation copies retired — `gdrive:evac-2026-10` deleted, `~/evac/` on `main-pc` deleted, USB disk reformatted if reused
- [x] Keys stored off the laptop (password manager + printed) — 2026-12-28

## Interim offsite: rotated SSD

> **Superseded 2026-12-28.** The Drive leg is the offsite copy, and the SSD
> becomes the USB leg's disk on home-server (step 3 of the USB list). Kept for
> the reasoning.

**Agreed 2026-11-04 (Walter).** Until the Drive leg exists there is no offsite
copy. A spare **1 TB SATA SSD** on a USB adapter fills the gap. It is kept at
**another address**, not in another room: fire, theft and surges reach the next
room too. Ticket 05 rejected disk rotation as the *primary* offsite because it
depends on discipline. As a stopgap it beats having no copy at all, and it stays
in place alongside Drive later if Walter wants.

- **Size:** today's set is ~510 GB (`/photos/library` 407 GB, `files` ~100 GB,
  `/documents`, dumps, `/var/lib` state). Photos are append-only and restic
  dedups, so history is cheap. Watch the fill level once Anja's phone backs up
  too.
- **Its own restic repo, pulled from the source.** It is a second
  `services.restic.backups` target, never a copy of disk A's repo. Same rule as
  01: copies are independent, so one bad read can't land in both. It uses the
  same mount guard on the source, plus a guard that the SSD itself is mounted.
- **One action per swap:** plug into home-server → one unit runs backup +
  `restic check --read-data-subset` + a small sample restore → notification
  (14) → unplug and take it back. A fixed **monthly** date.
- **SSD, not HDD:** an unpowered consumer SSD slowly loses data. The monthly
  swap powers it up regularly. Don't let it sit unplugged for many months.
- **Encrypted by restic**, so leaving it at someone else's place is fine.
  Restoring needs the repo password, which is in the password manager and on paper.

- [ ] USB 3 → 2.5" SATA adapter bought (bus-powered, UASP, ASMedia ASM1153E/ASM235CM)
- [ ] SSD SMART-checked (`smartctl -a`: power-on hours, wear, reallocated/pending, CRC errors)
- [ ] Repo initialised; swap-in unit runs backup + check + sample restore, notifies, aborts if source or SSD isn't mounted
- [ ] First full backup + restore drill done, SSD moved to its offsite address
- [ ] Monthly swap date set
- [ ] **Then** decide whether this counts as the offsite copy that lets C (`~/evac` on main-pc) go

_Decision detail: [05](../../issues/05-backup-topology.md#amendment--second-pass-2026-07-26)._
