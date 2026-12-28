# 14 — Dead-man alerting

**What to build:** Monitoring that actually fires. This was **absent from the
original plan** — ticket 05 asserted "failure fires a notification" and named no
mechanism.

**Why dead-man, not error-triggered.** An unattended box in a cupboard fails
*silently*. A restic job that has been erroring for four months looks exactly like
one that works — the UI is identical: nothing. Alerting on errors only catches
failures that are alive enough to report themselves. **Alert on the absence of
success.**

Every timer pings **healthchecks.io** on completion; a missed ping raises the alarm.
Immediate hard failures additionally push via **ntfy** so you find out the same day.

**Coverage:**

| Signal | Why |
|---|---|
| Nightly restic → USB | copy #2 stopped |
| Nightly restic → Drive | copy #3 stopped |
| Weekly prune | the one dangerous op |
| Monthly `restic check` + sample restore | silent repo corruption |
| **Workspace pool usage threshold** | the repo growing into the quota that runs Gmail |
| NAS btrfs scrub + SMART | bit rot / a dying disk |
| NFS mount health | the dependency every service shares |
| `home-server` reachability | the SPOF itself |

Tokens from sops-nix ([03](03-secrets-management.md)).

**Blocked by:** 06 (home-server host). Extends as later tickets add timers.

**Status:** both halves deployed 2026-12-28 (`modules/server/alerting.nix`).
What is still unproven is in the list below.

**Why now:** the USB leg of 13 failed every night from 2026-12-21 to
2026-12-28 and nobody saw it.

- **Failure → Telegram, not ntfy.** The bot that brain-inbox runs already
  reaches Walter's phone, so no new app and no new account. A watched unit that
  fails starts `notify-failure@<unit>`, which sends "home-server: <unit>
  failed" and the last journal lines.
- **Watched:** each restic leg's backup, prune and check unit (taken from
  `services.restic.backups`, so a new leg is watched by itself) and
  `postgresqlBackup-paperless`. Immich's nightly dump runs inside Immich and
  has no unit: not watched yet.
- **The USB leg is off** (`usbLeg = false` in `restic.nix`) until its disk is
  plugged in. It would otherwise send the same message every night.
- **Dead man → healthchecks.io**, alerts by email. Each watched unit
  that succeeds pings `home-server-<unit>`; `ping-alive` pings
  `home-server-alive` every 10 minutes. Checks are created by their first ping
  (`?create=1`), so the only secret is the project's ping key
  (`healthchecks_ping_key` in sops).

What is left, in order:

1. ~~Deploy and prove the failure half.~~ 2026-12-28: a job that fails on
   purpose (`systemd-run --unit=alert-test -p
   OnFailure=notify-failure@alert-test.service false`) started the notifier
   and the message arrived on Walter's phone.
2. ~~The healthchecks.io account, ping key, email integration.~~ Done
   2026-12-28. `home-server-alive` was made by hand (10 minutes, 20 grace) and
   gets the server's ping. The checks for the backup units appear with each
   unit's first success.
3. In healthchecks.io, set each check's period and grace: nightly backups 1 day
   + a few hours, prune 1 week, check 1 month, `alive` 10 minutes + 20.
4. Prove the dead man: stop a timer, the alarm arrives.
5. NAS side: DSM's own notifications for scrub, SMART and volume state
   (Control Panel → Notification), to an address Walter reads.

- [ ] healthchecks.io checks created for every timer above, with sane grace periods
- [x] Immediate failures push to the phone (Telegram instead of ntfy); delivery tested on a real device — 2026-12-28
- [ ] **Verified by deliberately breaking something** — disable a timer, confirm the alarm actually arrives
- [ ] NAS-side signals (scrub, SMART) wired in — DSM notifications count if they reach you
- [ ] Workspace pool threshold alert live
- [x] Tokens from sops-nix — 2026-12-28

_Gap identified in review; see [05](../../issues/05-backup-topology.md#amendment--second-pass-2026-07-26)._
