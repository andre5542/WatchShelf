# What this fork adds to WatchShelf

[WatchShelf](https://github.com/JediBrooker/WatchShelf) is a Garmin audiobook app for Audiobookshelf. This fork makes it play audiobooks from a [Storyteller](https://github.com/andre5542/storyteller) server. The [install steps](storyteller-install.md) are on their own page.

The app is an untested alpha. It ran in Garmin's simulator with a stand-in Storyteller server, but not on a real watch. A test also sends the watch's requests to the real Storyteller+ server. Each item below names the first release that has it.

## Server

- The Storyteller+ server image, from December 20, 2026 or later, has the watch API at `/api/watch`. It needs no helper.
- With standard Storyteller, the helper in `sidecar/` reads books and positions from Storyteller if you set `BACKEND=storyteller` and `STORYTELLER_URL`.

Both use Storyteller's own position sync, so the phone app, the Kindle plugin, and CrossInk continue where the watch stopped.

## Watch

- `Sign in with code` (0.2.0): the watch shows a short code, and you approve it on the server's `/device` page from your phone. It needs Storyteller+. From 0.3.2, the watch first asks for the server address if it has none, so a new cable install can use it too.
- The default address is `http://storyteller.local:8001/api/watch` (0.2.0). It only works in the simulator, because a real watch needs an HTTPS address. The watch keyboard opens with it, so you can type over it.

## Store build

- StoryShelf alpha is a separate build with its own name, [listing](../store/listing.md), and [privacy note](../PRIVACY.md) (0.1.0). Its files are `store/` and `store.jungle`.
- It has its own app id, so the owner's Garmin account can publish it (0.3.0).
- It supports the Forerunner 255 Music, and the Forerunner 255S Music from 0.3.1.
- Each merge to `main` that touches the watch app builds, signs, and [publishes the files on GitHub](store-release.md). You upload them to the store by hand.

## Tests

- `tools/sim-standin-fonts.py` replaces the fonts that Garmin's simulator does not have.
- The helper's Storyteller code has its own tests, which run on each pull request that touches the helper.
- The [first test on a real watch](first-real-watch-test.md) is a checklist.
