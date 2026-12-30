# How the Storyteller support works

This page started as the plan from December 2026. It now describes what was built and why.

## Two ways to reach Storyteller

The watch app only knows a small set of routes. Upstream, a helper (the sidecar, a Node server with ffmpeg) answers them from Audiobookshelf. This fork keeps the routes and changes what answers them, so the watch app stays close to upstream:

- Storyteller+ answers them itself at `/api/watch`. The code is in `applications/web/src/watch` in [andre5542/storyteller](https://github.com/andre5542/storyteller). It uses Storyteller's own sign-in, database, and ffmpeg, and reads the audio from disk.
- With `BACKEND=storyteller`, the helper answers them from standard Storyteller. The code is in `sidecar/storyteller.js` and `sidecar/storyteller-routes.js`.

## Routes

This table shows what the helper reads from Storyteller.

| Watch route | Storyteller source |
|---|---|
| `POST /login` | `POST /api/token`. The helper keeps the token, and the watch gets a session id. |
| `GET /libraries` | One entry, because Storyteller has one library. |
| `GET /list`, `/continue`, `/authors`, `/series`, `/collections` | `GET /api/v2/books`. The helper keeps the books that have audio and groups them itself. |
| `GET /files` | `GET /api/v2/books/{id}/listen/manifest.json`, which gives each track and its duration. |
| `GET /transcode` | ffmpeg reads `GET /api/v2/books/{id}/listen/{href}` and cuts one part. |
| `GET /cover` | `GET /api/v2/books/{id}/cover?audio&format=jpeg&w=256&h=256` |
| `GET /progress`, `POST /progress` | `/api/v3/books/{id}/progress?format=audiobook` |

A position in Storyteller is a file name and a time, such as `Part%2001.mp3#t=96`. The helper changes it to seconds in the whole book for the watch, and back. If Storyteller answers 409, another device saved a newer position. Then the newer one stays, and the watch reads it at its next sync.

`STORYTELLER_DEVICE_ID` (optional) sets the device id that the helper saves with a position.

## Sign-in with a code

Only Storyteller+ has this. `POST /device/start` gives a short code, and the watch shows it with the address of the server's `/device` page. The watch then asks `POST /device/token` every few seconds until you approve the code on your phone. A code lasts 15 minutes, and then the watch gets a new one.

If the watch has no server address, it asks for one before the code. You type the server's name, and the watch adds `https://` and `/api/watch`. If there is no watch API at that address, the watch tries it without `/api/watch`, because the helper has no such path. It saves the address as its server only when the sign-in succeeds, and until then it only uses it to fill in the keyboard again. If the server gives no code, Start offers to try again, change the address, or use a password.

## Books that are one .m4b file

Storyteller's position names the `.m4b` file, but its manifest lists one file per chapter instead. Storyteller+ reads the file name from disk, so these books work. The helper cannot see the name, so it cannot save a position for such a book until another device saves one.

## Why the watch does not read Storyteller directly

In the simulator, a byte range of an mp3 only played when it started on a frame boundary:

| Download | Result |
|---|---|
| Whole mp3 file, answer 200 | Plays |
| Range that starts on a frame boundary, answer 206 or 200 | Plays |
| Range that starts at any byte, answer 206 or 200 | Rejected with -1005 (media unreadable) |

The watch cannot find a frame boundary in bytes that it did not download. Garmin's player also has no speed control, so the server must change the speed in each part. The full book list can be too big for the watch's memory. For these reasons, the server cuts the parts.

## Limits of the watch

- The Forerunner 255 Music (`fr255m`) has a 260 x 260 round screen and Connect IQ 5.2. The 255S Music (`fr255sm`) has a 218 x 218 screen.
- The app can use 512 KB of memory. In the simulator, it used 75 KB before the first sync.
- An hour of audio at 96 kbps mono is about 43 MB. The 255 Music has about 4 GB for music, and songs share it.
- Downloads only happen during a sync over Wi-Fi.

## Simulator

The simulator needs the libwebkit2gtk-4.1 and libsecret packages on Linux. Without Garmin's fonts, use `tools/sim-standin-fonts.py`. The text is then close to the watch's text, but not the same.

On December 17, 2026, a book of two parts synced and played there with the helper and a stand-in Storyteller. The watch saved its position, and it followed a newer position from another device to the second part.
