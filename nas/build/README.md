# Build queue

Ordered execution tickets for the architecture in
[`../ARCHITECTURE.md`](../ARCHITECTURE.md). Reference detail lives in
[`../PLAN.md`](../PLAN.md); the decision trail is in [`../issues/`](../issues/).

> **Rewritten 2026-07-26 (second pass).** The original 12 tickets were built around
> expanding the NAS in place and running services on it. The re-grill of
> [ticket 08](../issues/08-media-relocation-and-plan-consolidation.md) inverted both,
> so the queue was rebuilt rather than patched.

## Dependency graph

```
01 inventory + evacuate ──┬───────────────────────────> 05 wipe + rebuild NAS ──┐
                          │                                                       │
                          └─────────────────────────────> 10 import photos        │
                                                              ^                   │
03 secrets (sops-nix) ──> 06 home-server host ──┬─> 07 tailscale                  │
                                                │                                 │
                                                ├─> 14 alerting                   │
                                                │                                 │
                                                └─> 08 GPU + NFS foundation <─────┘
                                                      │
                                    ┌─────────────────┼──────────────────┐
                                    v                 v                  v
                              09 immich ──> 10   11 arr stack      12 jellyfin
                                    │        ^     (needs 04)      (jellyseerr
                                    │        │                      needs 11)
                                    └──> 13 restic 3-2-1

04 usenet signup ──> 11        (independent, manual, do it whenever)
02 upload to Drive             (deferred 2026-10-04 — future improvement, not a gate)

15–19 (added 2026-10-06, not grilled): paperless, homepage, actual, home-assistant,
mealie. All on home-server. 15/17/19 hold data that exists nowhere else, so they
wait for 13. 17 + 18 need one shared answer for HTTPS (tailscale serve?).
20 (added 2026-10-07, not grilled): a Drive-like file service over the `files` share;
same two gates (13, HTTPS).
21 (added and grilled 2026-12-29): manga. Suwayomi on home-server, read on a
jailbroken Kindle over Wi-Fi.
22 (added and grilled 2026-12-29): Yamtrack, the log and backlog of what was
watched, read and played. On home-server, nothing on the NAS.
```

## The tickets

| # | Ticket | Blocked by |
|---|---|---|
| 01 | [Inventory `/volume1` + evacuate to two USB HDDs + `main-pc` (agent-run rsync, NAS-side manifest)](issues/01-inventory-and-evacuate.md) | — |
| 02 | ~~[Upload the evacuation to Google Drive (`rclone crypt`)](issues/02-seed-google-drive-offsite.md)~~ **deferred** | 01 |
| 03 | [Secrets management (sops-nix)](issues/03-secrets-management.md) | — |
| 04 | [Sign up usenet: Eweka + NZBGeek](issues/04-usenet-signup.md) | — |
| 05 | [**Wipe and rebuild the NAS** as pure SHR-1 storage](issues/05-wipe-and-rebuild-nas.md) | 01 |
| 06 | [Stand up the `home-server` NixOS host](issues/06-home-server-host.md) | 03 |
| 07 | [Tailscale overlay](issues/07-tailscale-overlay.md) | 06 |
| 08 | [Laptop GPU + NFS foundation](issues/08-gpu-nfs-foundation.md) | 06, 05 |
| 09 | [Deploy Immich](issues/09-deploy-immich.md) | 08 |
| 10 | [Import the photos from the evacuation copies into Immich](issues/10-import-photos.md) | 09, 01 |
| 11 | [Deploy SABnzbd + the arr stack](issues/11-arr-stack.md) | 08, 04 |
| 12 | [Deploy Jellyfin + Jellyseerr](issues/12-jellyfin-jellyseerr.md) | 08 |
| 13 | [restic 3-2-1 backup service](issues/13-restic-321-service.md) | 09, 06, 03 |
| 14 | [Dead-man alerting](issues/14-alerting.md) | 06 |
| 15 | [Paperless-ngx: document archive](issues/15-paperless-ngx.md) *(deployed 2026-11-01; real use after 13)* | 08, 13 for real use |
| 16 | [Homepage: start page for all services](issues/16-homepage-dashboard.md) *(idea, not grilled)* | 06 |
| 17 | [Actual Budget: household budgeting](issues/17-actual-budget.md) *(idea, not grilled)* | 06, 07, 13 for real use |
| 18 | [Home Assistant: smart home](issues/18-home-assistant.md) *(idea, not grilled)* | 06, 08 |
| 19 | [Mealie: recipes + meal planning](issues/19-mealie.md) *(idea, not grilled)* | 06, 13 for real use |
| 20 | [Drive-like file service (Nextcloud / OpenCloud)](issues/20-file-sync.md) *(idea, not grilled)* | 13 for real use, HTTPS |
| 21 | [Manga: Suwayomi + a jailbroken Kindle](issues/21-manga.md) *(working end to end 2026-12-29)* | 08 |
| 22 | [Yamtrack: media tracker](issues/22-yamtrack.md) *(running since 2026-12-29; backfill templates handed over, lists open)* | 06 |

## Three things not to get wrong

1. **Ticket 05 is irreversible.** It destroys the array. Do not start it until 01
   is green — the USB copy A and the `main-pc` copy C, both checked against a
   manifest hashed on the NAS (no offsite copy: 02 is deferred) — and
   01's **freeze + final delta** has run. Otherwise anything the phones uploaded
   during the evacuation is in no copy.
2. **The mount guard in 08/13.** restic snapshotting an unmounted mountpoint writes
   a near-empty snapshot, and the next `prune` ages out the real history. It is the
   one failure mode in this plan that destroys data silently and on schedule.
3. **The quality profile in 11.** The stock *Ultra-HD* profile allows only 2160p, so
   Sonarr waits forever for 4K TV that mostly doesn't exist on usenet, and reports
   nothing wrong. Custom profile: 1080p allowed, 2160p cutoff.

## Parallelism

01 → 05 (the NAS track) and 03 → 06 (the laptop track) are independent — run
them at the same time. 04 is manual and blocks only 11. The two tracks converge at
08, which needs both a working host and NAS exports.
