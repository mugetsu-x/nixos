# 22 — Yamtrack (media tracker)

**What to build:** [Yamtrack](https://github.com/FuzzyGrim/Yamtrack) on
`home-server`: the log of what was watched, read and played, and the backlog
of what comes next. Films, series, anime, manga, games, books, comics, board
games; each with status, rating, comment and dates.

Grilled 2026-12-29 (Walter). One user, everything entered by hand or imported
from Walter's own lists. Nothing reports to it.

**Shape:**
- `modules/server/yamtrack.nix`: the upstream container at a pinned tag
  (`0.27.0`), host network, port 8000, login required. nixpkgs 26.05 has
  neither a package nor a module.
- Redis: a native instance of its own (`services.redis.servers.yamtrack`,
  localhost:6380) for the cache and the job queue. Nothing in it is backed up.
- Database: SQLite in `/var/lib/yamtrack` on the NVMe.
- Fixed in Nix: registration closed, a browser login lasts a year, timezone.
  The signing key comes from sops (`yamtrack_secret`).
- Metadata in English (`TMDB_LANG` left at its default). It is one language
  for the whole install and only affects films and series.
- Homepage: a plain tile in "Media". Homepage has no widget for it.
- Reached as `http://home-server:8000` on the LAN and the tailnet. No HTTPS.

**First start:** registration is closed, so the account is made on the server:

```
ssh -t root@home-server podman exec -it -u abc yamtrack python manage.py createsuperuser
```

It asks for a name and a password. Anja's account, if she ever wants one, is
made the same way.

**Things that will bite:**
- **A CSV row with only a title gets the first search hit.** The lookup has
  no year, so a remake or a same-named book is matched wrongly and nothing
  warns. Hence the ID matching under "Backfill".
- **Games, books and comics are looked up with keys the image ships**, shared
  by every install and rate-limited. An import that hits the limit is run
  again: mode "new" only adds what is missing. If that gets tedious, own keys
  (IGDB, Hardcover, ComicVine: three free sign-ups) go into sops; the image
  reads `IGDB_ID`, `IGDB_SECRET`, `HARDCOVER_API` (with the `Bearer ` prefix)
  and `COMICVINE_API`.
- **Changing `yamtrack_secret` logs every browser out.**
- **Host port 6379 is Immich's valkey**, which is why Yamtrack's Redis is on
  6380. On the host network the image also takes 23847 (gunicorn, behind its
  nginx on 8000); the firewall opens only 8000.
- **The image writes as uid 1000** (`PUID`/`PGID` default). The tmpfiles rule
  for `/var/lib/yamtrack` names that uid, as TODO.md's "Gotchas learned" asks.
- **Private-profile imports from Trakt or AniList need `https://`.** Not
  planned; public profiles and file imports work over plain http.

**Backfill** (second part, after the service runs; one media type per session):
1. Claude hands Walter one Excel template per type. Common columns: title,
   year, status, rating, comment, date. Books and comics also get an author.
   Series are one row per show with a "seasons" column ("all", "1-3") and one
   rating for the show; a season rated on its own is a row of its own.
2. Walter fills them. The files stay out of this repo (it is public); he
   names the path when a session starts. German titles are fine.
3. Claude resolves every row to its database ID (year or author decides
   between candidates), through Yamtrack's own search on the server, and shows
   Walter only the uncertain matches.
4. Claude writes Yamtrack's CSV
   ([format](https://fuzzygrim.github.io/Yamtrack/release/media-imports/#yamtrack-csv-format))
   and it is imported in mode "new".

Rules for the lists:
- **Status:** empty means completed; "planning" puts the title on the backlog.
- **Rating:** 1 to 10, halves allowed. That is what Yamtrack stores.
- **Date:** optional. Empty stays empty; a bare year is stored as 1 January of
  that year. Nothing gets the import day.
- **Language:** Yamtrack has no field for it. A German film is found by its
  German title and shown under its English one; anything worth remembering
  about the language goes into the comment.
- **Untested:** whether a show imported as completed fills in its seasons and
  episodes by itself. The first series import starts with one show.

The templates as handed over (2026-12-30):
- **Row 2 is an example.** Its comment reads "example row, delete me"; a row
  that still carries that comment is skipped.
- **Anime has the "seasons" column too.** MyAnimeList, the source for anime,
  lists every season and film as an entry of its own, so a bare show title
  does not say which ones were seen.
- **Only the film and series search returns a year.** For the other types the
  year or author of each candidate comes from its metadata, one lookup per
  candidate (`services.get_media_metadata`); with the shipped keys that is
  where the rate limit will show first.
- **Board games are `media_type` "boardgame", `source` "bgg".** The CSV
  documentation lists neither; `app/models.py` in the image does.
- Checked 2026-12-30: `services.search` answers for all eight types from
  `podman exec -u abc yamtrack python manage.py shell`.

**Backup:** `/var/lib/yamtrack` is in [13](13-restic-321-service.md)'s
`statePaths`. The history exists nowhere else, so until 13's restore drill
has passed: after a big backfill session, download Yamtrack's CSV export
(Settings, Export) to `main-pc`. It imports back completely.

**Later, not built:** release notifications (Yamtrack sends through Apprise,
which speaks Telegram); own metadata keys; a connection to the brain (the API
is off, upstream calls it "still in development").

**Blocked by:** 06. Nothing on the NAS is involved.

**Status:** running since 2026-12-29, with Walter's account, in the Drive backup
since 2026-12-30. Templates handed over 2026-12-30, then parked the same day:
Walter enters the titles by hand in the app instead (about 140 so far).

**Dates of the hand-entered titles (2026-12-30):** the app stamps "completed"
with the moment of entry. Walter gave the real year for each of the 67 entries
and for Mr. Robot, and they were set in the database: a bare year is 1 January
of that year, as in the rules above. Nothing is left on the 1 January 2010
placeholder used in between. "Watched, want to watch again" is two entries
for the same title, one Completed and one Planning (No Country for Old Men,
Cowboy Bebop, Reservoir Dogs). Walter looked the result over in the app the
same day.

- [x] Deployed 2026-12-29; `http://home-server:8000` shows the login page
- [x] Account created (Walter, 2026-12-29)
- [x] One title added by hand is still there after
      `systemctl restart podman-yamtrack` (2026-12-29: two test series with
      five seasons, same counts before and after)
- [x] Homepage lists the tile (2026-12-29, from its API; not looked at in a browser)
- [x] The first backup after the deploy contains `/var/lib/yamtrack`
      (2026-12-30: Drive snapshot `4d720861` lists `db.sqlite3`, 880 KB, with
      its `-shm` and `-wal`; listed, not restored)
- [x] Backfill templates handed over (2026-12-30: eight workbooks in
      `~/Documents/yamtrack-backfill/` on main-pc, one per type, empty)
- [ ] Backfilled: films, series, anime, manga, games, books, comics, board games

## Decisions (Walter, 2026-12-29)

- **Log and backlog now; release notifications later.**
- **All media types, by hand.** No Steam import, and no detour over AniList to
  get manga out of Suwayomi: it would still miss what is read on the Kindle.
- **No Jellyfin webhook.** It logs every play on the server as Walter's, and
  the family watches there too.
- **Starts empty.** No import from another service; the backfill comes from
  Walter's own Excel lists.
- **One account, registration closed, login kept.** Automatic login would put
  anyone on the Wi-Fi into the account.
- **SQLite, a native Redis of its own, plain http.** Postgres, a shared Redis
  and HTTPS were each more machinery for no gain here.
- **The shipped metadata keys until they get in the way.**
- **English metadata.** About 80% of what Walter consumes is in English.
- **The brain stays unconnected.**
