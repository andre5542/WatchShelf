# What this fork adds to WatchShelf

This fork is [WatchShelf](https://github.com/JediBrooker/WatchShelf), the
Garmin audiobook app for Audiobookshelf, made to play audiobooks from a
[Storyteller](https://github.com/andre5542/storyteller) server instead. The
watch app stays as close to upstream as it can; most of the Storyteller work is
on the server side. Install steps are in
[storyteller-install.md](storyteller-install.md).

**State (December 22, 2026):** an untested alpha. It has run in Garmin's
simulator against a stand-in Storyteller, not yet on a real watch or against a
real server. Each item says the first watch app release that has it
(`watch-v*` pre-releases). Open pull requests are not in any release.

## Storyteller instead of Audiobookshelf

- **No helper with the Storyteller fork:** the
  [Storyteller fork's server image](https://github.com/andre5542/storyteller)
  serves the watch's API itself at `/api/watch` (image from December 20 or
  later). The watch app is unchanged for this; enter the server's address
  followed by `/api/watch`.
- **Storyteller backend in the sidecar** for a standard Storyteller server:
  set `BACKEND=storyteller` and `STORYTELLER_URL`, and the sidecar maps
  Storyteller's audiobooks and positions to what the watch expects. Positions
  go through Storyteller's own sync, so the phone app, the Kindle plugin and
  CrossInk pick up where the watch stopped.

## On the watch

- **Sign in with a code:** the watch shows a short code and the address of the
  server's `/device` page; approve it from your phone and nothing is typed on
  the watch. It comes first in the set-up menu. Needs the Storyteller fork's
  server. (watch-v0.2.0)
- **Default address** `http://storyteller.local:8001/api/watch`. A real watch
  needs an HTTPS address with a valid certificate, so the default mainly suits
  the simulator; pressing Start on the error lets you type another.
  (watch-v0.2.0)

## Store build

- **StoryShelf alpha**, a separate store build for the Forerunner 255 Music
  (`store/`, `store.jungle`), with its own name, listing and
  [privacy note](../PRIVACY.md). (watch-v0.1.0)
- A new store app id, so the owner's Garmin account can publish it.
  (watch-v0.3.0)
- **Forerunner 255S Music** added to the store build. (watch-v0.3.1)
- Every merge to `main` that touches the watch app builds and signs the store
  package and attaches `watch-app.iq` to the `watch-v<version>` pre-release.
  Uploading it to the Connect IQ Store stays a manual step; see
  [store-release.md](store-release.md).

## Testing

- The app runs in Garmin's simulator as a Forerunner 255 Music, with
  `tools/sim-standin-fonts.py` for the fonts the simulator lacks.
- The sidecar's Storyteller backend has its own tests, run on every pull
  request that touches the sidecar.
- [first-real-watch-test.md](first-real-watch-test.md) is the checklist for
  the first run on a real watch.

## Screenshots

None yet. The code sign-in screen still needs a picture from Garmin's
simulator, which needs the Connect IQ SDK and its device files.
