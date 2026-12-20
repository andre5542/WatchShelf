# Storyteller support: plan and API mapping

Status: exploration (December 2026). Nothing below is built yet.

## Approach

WatchShelf's watch app never talks to Audiobookshelf. It only talks to the
sidecar (`sidecar/server.js`, one Node file plus ffmpeg), through a dozen small
routes. So the cheapest way to Storyteller is:

- keep the watch app and its sidecar contract as they are, and
- teach the sidecar to read from Storyteller instead of Audiobookshelf
  (a `BACKEND=storyteller` mode, or a separate `server-storyteller.js`).

Storyteller itself stays unchanged. Positions go through Storyteller's
standard v3 progress API, so every other device keeps syncing as before.

The watch side then only needs small changes: app name and id, login screen
wording, and (later) sign-in with Storyteller's device code instead of
typing a username and password.

## Sidecar route mapping

| Sidecar route (watch contract) | Storyteller source |
| --- | --- |
| `POST /login {username,password}` | `POST /api/token` (form: username, password; marked deprecated) or, better, the device-code flow below. Sidecar keeps the token, the watch keeps an opaque session id, as today. |
| `GET /libraries` | Storyteller has one library. Return a single entry. |
| `GET /list` | `GET /api/v2/books`, filtered to books that have an audiobook. Map to `{id: uuid, title, author}`. |
| `GET /continue` | Books with an audiobook progression (from the book list's position data, or `GET /api/v2/books/next-up`). To check which fits best. |
| `GET /authors`, `/series`, `/collections` | `GET /api/v2/creators`, `/api/v2/series`, `/api/v2/collections`, and the book list's `?series=` and `?collection=` filters (an author filter is still to find). |
| `GET /files?item` | `GET /api/v2/books/{id}/listen/manifest.json`: `readingOrder` gives each track's href and duration. Return them in the shape the watch expects (`files:[{ino,duration}]`), using the track index or href as `ino`. |
| `GET /transcode?item&file&start&end` | ffmpeg reads `GET /api/v2/books/{id}/listen/{href}` with `Authorization: Bearer <token>` and a time range, the same way it reads Audiobookshelf today. The listen route supports HTTP Range. |
| `GET /cover?item` | `GET /api/v2/books/{id}/cover?audio&w=...&h=...&format=jpeg`, then resized as today. |
| `GET /progress?item` | `GET /api/v3/books/{id}/progress?format=audiobook`: reference `"<file href>#t=<seconds>"` plus `progression`. Convert to the watch's `{currentTime, duration}` (whole-book seconds) using the track durations. |
| `POST /progress` | `POST /api/v3/books/{id}/progress?format=audiobook` with `{modified, device:{id,name}, progression, references:["<file href>#t=<seconds>"]}`. A 409 means another device saved a newer position: keep the server's, as WatchShelf already does for Audiobookshelf. |

## The one open problem: single-.m4b books

Storyteller's position references name the audiobook's own files with the
time inside that file (`Book.m4b#t=12345.6`). For a book that is one .m4b,
the listen manifest does not list `Book.m4b`: it lists per-chapter files
(`00000-00001.mp3`, ...) that the server cuts on first request. Two ways out:

1. **Mount the audiobook folders read-only into the sidecar** at the same
   path Storyteller uses. The book JSON (`GET /api/v2/books/{id}`) carries
   `audiobook.filepath`, so the sidecar can list the real files, read
   durations with ffprobe, and cut chunks straight from disk. References then
   match Storyteller's exactly. Simplest and fastest; needs the sidecar on the
   same machine as Storyteller.
2. **Use the per-chapter files over HTTP** and convert positions with the
   chapter durations (m4b time = sum of earlier chapters + time in chapter).
   Works from anywhere, but the first request for each chapter makes
   Storyteller transcode the whole chapter, which can be slow, and the
   .m4b's file name still has to come from somewhere (an existing saved
   position, or option 1).

Leaning to option 1, with option 2 as the fallback for multi-file mp3 books,
where the manifest hrefs already are the real file names.

## Sign-in on the watch

Storyteller has a device-code sign-in: `POST /api/v2/device/start` returns a
short `user_code` and a `verification_uri`, the user approves it on their
phone, and `POST /api/v2/device/token` (polled) returns the session. On a
Forerunner 255 Music this avoids typing a URL, username and password with
buttons. First version can keep WatchShelf's username/password login through
the sidecar; device code comes after.

## Forerunner 255 Music

- Device id `fr255m` (already in `manifest.xml`), 260 x 260 round, Connect IQ 5.2.
- About 4 GB for music, shared with songs. At 96 kbps mono, an hour is about 43 MB.
- About 512 KB of app memory for an audio content provider.
- Downloads happen only during a Wi-Fi sync. On the watch, the sidecar must be
  HTTPS on port 443 with a valid certificate (see BUILD.md).

## Done so far

- `sidecar/storyteller.js`: the mapping between Storyteller's answers and the
  watch's shapes (track list from the listen manifest, v3 positions to and
  from whole-book seconds, book lists, groups and filters), with tests in
  `sidecar/test/storyteller.test.js`.
- `sidecar/storyteller-routes.js`: a Storyteller backend for the sidecar,
  switched on with `BACKEND=storyteller` and `STORYTELLER_URL=https://...`.
  Login, library, list, continue, authors, series, collections, files,
  transcode, cover and progress all answer in the shapes the watch already
  reads. Positions go to Storyteller's standard v3 progress, so other devices
  follow the watch and the watch follows them. `STORYTELLER_DEVICE_ID`
  (optional) sets the device id the positions carry. Without `BACKEND`, the
  sidecar still talks to Audiobookshelf as before.
- `sidecar/test/storyteller-backend.test.js`: end-to-end test against a fake
  Storyteller, including a real ffmpeg chunk. Not yet tried against a real
  Storyteller server.
- Known gap: a book that is one `.m4b` file can't save a position from the
  watch until another device has saved one, because Storyteller's position
  names the `.m4b` file itself and the listen manifest doesn't. The fix is
  option 1 above (read the file name from a read-only library mount).
- The watch app builds for the Forerunner 255 Music (`fr255m`) with Connect
  IQ SDK 9.3.1 on Linux (Dec 17): `monkeyc -f monkey.jungle -d fr255m`
  finishes with BUILD SUCCESSFUL. The only fr255m warning is the launcher
  icon, 65x65 scaled down to the watch's 40x40.
- The app runs in the simulator as a Forerunner 255 Music (Dec 17, Linux,
  under Xvfb): it opens to "No Media", as expected before a sync, using
  75 KB of its 508 KB. The simulator needs the libwebkit2gtk-4.1 and
  libsecret packages. Without Garmin's font pack, `tools/sim-standin-fonts.py`
  points the watch's fonts at open Roboto fonts of the same height, so text
  is close to, not exactly, what the watch shows.
- One-book test in the simulator against a stand-in Storyteller (Dec 17).
  The sidecar ran with `BACKEND=storyteller` in front of a small fake
  server with one two-part book (150 s + 90 s); the watch used a session id
  from the sidecar's `/login` as its API key, plain HTTP allowed.
  - Sync: the library, "Continue listening", the book, speed, then
    "Completed". Both parts were fetched and transcoded.
  - Playback: the book played from the saved spot. On pause the watch saved
    `Part%2001.mp3#t=96` (progression 0.4) to Storyteller's v3 progress.
  - Pull: a newer position set as another device (`Part%2002.mp3#t=60`)
    reached the watch on the next sync. Playback moved to part 2, starting at
    the chunk start (WatchShelf resumes chunk-aligned by design), and the
    watch did not write back an earlier position over it.
  - Not tried: typing the login on the watch, and the real server. The
    "NN% of book" line is the share of the book before the current chunk,
    as in upstream WatchShelf.

## Without the helper (Dec 19 sprint)

Question: can the watch app run with no separate helper, with what it needs
built into Storyteller?

What Storyteller already has: sign-in (`/api/token`, and a device-code
sign-in), the book list (`/api/v2/books`, but every book's full details in
one reply), positions (v3 progress), and the audio files with byte ranges
(`streamPartialFile`). Folders of mp3 or m4a files are served as they are; a
single `.m4b` is split per chapter into the server's codec setting (mp3 by
default). Storyteller already runs ffmpeg for that.

Simulator test, Forerunner 255 Music, raw 64 kbps mp3 parts, scratch copy of
the app asking for byte ranges:

| Download | Result |
| --- | --- |
| Whole mp3 file, 200 | plays |
| Byte range cut on an mp3 frame boundary, 206 | plays |
| Same, 200 | plays |
| Byte range cut at a plain byte offset, 206 or 200 | rejected, -1005 (media unreadable) |

So a 206 reply is fine, but a range has to start on a frame boundary, which
the watch can't work out from bytes it never sees. Storyteller's normal range
replies cut at the exact byte asked for. Plain byte ranges also lose
WatchShelf's playback speed (the helper bakes speed into each chunk; Garmin's
player has no speed control) and only work for mp3.

Options:

1. Byte ranges straight from Storyteller, no server change: fails in the
   simulator as above. Not recommended.
2. Move the helper's routes into the Storyteller fork as new files under
   `/api/watch/...`, using Storyteller's own sign-in, database and ffmpeg and
   reading audio from disk. The watch app stays as it is; only the address
   changes. It also closes the single-`.m4b` gap, since the server knows the
   file name. Roughly 500 lines of TypeScript plus tests, mostly ported from
   the tested `sidecar/storyteller*.js` and the transcode part of
   `sidecar/server.js`. All new files, so upstream merges rarely touch it.
3. Rewrite the watch app to call Storyteller directly, with only a chunk
   endpoint in the fork: the smallest fork change, but the watch app moves
   far from upstream WatchShelf, and the full book list can be too big for
   the watch's memory.

Recommendation: option 2.

## Next steps

1. Run the sidecar with `BACKEND=storyteller` against the real Storyteller
   server and check login, the book list and one chunk.
2. Type the login on the watch in the simulator.
3. New app id and name for the fork.
4. Device-code sign-in on the watch.
5. Close the single-`.m4b` gap.
