# 22 — Yamtrack (media tracker)

**What to build:** [Yamtrack](https://github.com/FuzzyGrim/Yamtrack) on
`home-server`: one place that records what was watched, read and played
(films, series, anime, manga, games, books, comics, board games), with scores,
status, progress and a history per title.

Added 2026-12-29 as a wish (Walter); **not grilled yet, not started**. The
facts below were read from upstream's README and docs on that day (release
v0.27.0, 2026-12-28); nothing was run.

**Shape (proposal):**
- `modules/server/yamtrack.nix`: the upstream container
  (`ghcr.io/fuzzygrim/yamtrack`) at a pinned tag. nixpkgs 26.05 has neither a
  package nor a module, so there is no native route.
- It needs a Redis next to it (upstream's compose file runs `redis:8-alpine`).
- Database: SQLite, upstream's default and "enough for most personal
  installs". It is one directory, `/yamtrack/db` in the container, so
  `/var/lib/yamtrack` on the NVMe. Postgres is possible (`DB_HOST` and
  friends) but nothing here asks for it.
- Web UI on port 8000, LAN and tailnet only, like everything else.
- `SECRET` (Django's signing key) from sops (`secrets/home-server.yaml`). The
  image reads `SECRET_FILE`, so the key never has to be in the environment.
- Fixed in Nix: `TZ`, `REGISTRATION=False` once the accounts exist. The
  metadata sources (TMDB, MyAnimeList, IGDB, Hardcover, ComicVine) work with
  the keys the image ships.
- Homepage: a tile; check whether Homepage has a widget for it.

**Things that will bite:**
- **Host port 6379 is taken.** Immich's valkey runs on the host network at the
  default port (`modules/server/immich.nix`). A second Redis on the host
  network needs another port and a matching `REDIS_URL`, or the two Yamtrack
  containers get a podman network of their own instead of `--network=host`.
  Sharing Immich's valkey (`REDIS_PREFIX` exists for that) ties two unrelated
  services together; avoid it.
- **Port 8000 inside the container is nginx.** On the host network that is the
  host's port 8000 (free on 2026-12-29); `YAMTRACK_INTERNAL_PORT` moves it.
- **The container writes as `PUID`/`PGID`, default 1000.** The tmpfiles rule
  for `/var/lib/yamtrack` must name that uid (the rule from TODO.md's
  "Gotchas learned"), and the sops secret must be readable by it.
- **The shipped IGDB, Hardcover and ComicVine keys are shared and
  rate-limited.** Upstream recommends own keys for games, books and comics.
  They would go into sops as well (`*_FILE` variants exist for all of them).
- **Trakt import by username needs an own Trakt application** (`TRAKT_API`):
  the shared client id no longer works. The zip export from Trakt's website
  imports without any setup.
- **Private-profile imports (Trakt, AniList) are OAuth with an `https://`
  redirect URI.** That is the same HTTPS question as 17, 18 and 20. Public
  profiles and file imports do not need it.
- **Behind a reverse proxy `URLS` must match the browser's origin exactly**, or
  every form answers `403 Forbidden`. Not needed for plain
  `http://home-server:8000`.
- **Watched state from Jellyfin arrives by webhook**, so Jellyfin needs its
  Webhook plugin pointed at a URL from Yamtrack's settings. Check upstream's
  instructions when building; this was not read in detail.
- **Manga read on the Kindle is invisible to it.** KOReader fetches chapters
  over OPDS and reports nothing back ([21](21-manga.md)). Whether Suwayomi can
  feed Yamtrack at all (through a tracker such as AniList, which Yamtrack can
  import from on a schedule) is unchecked.

**Open questions:**
- Who uses it: Walter only, or an account for Anja too?
- Which media types matter? Films and series from Jellyfin, manga, games,
  books: each has its own source and its own way in.
- Is there history to import (Trakt, MyAnimeList, AniList, Kitsu, Simkl,
  Steam, a CSV)?
- Automatic tracking from Jellyfin: wanted, or is marking by hand the point?
- Release calendar and notifications: Yamtrack sends through Apprise, which
  speaks Telegram. Wanted, and through the bot from [14](14-alerting.md)?
- Does the brain read from it (the API is off by default and "still in
  development")?

**Backup:** `/var/lib/yamtrack` goes into [13](13-restic-321-service.md)'s
`statePaths` in the same change. The tracking history exists nowhere else.
Yamtrack also exports everything to one CSV, which imports back.

**Blocked by:** 06. Nothing on the NAS is involved.

**Status:** idea, not grilled
