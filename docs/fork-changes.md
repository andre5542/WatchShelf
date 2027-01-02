# What this fork adds to WatchShelf

[WatchShelf](https://github.com/JediBrooker/WatchShelf) is a Garmin audiobook app for Audiobookshelf. This fork makes it play audiobooks from a [Storyteller](https://github.com/andre5542/storyteller) server. The [install steps](storyteller-install.md) are on their own page.

The app is an alpha. It ran in Garmin's simulator with a stand-in Storyteller server. On a real 255S Music, the sign-in and the book list work, and a download starts with a `Download address` (0.3.4). Nobody has played a whole book there yet. A test also sends the watch's requests to the real Storyteller+ server. Each item below names the first release that has it.

## Server

- The Storyteller+ server image, from December 20, 2026 or later, has the watch API at `/api/watch`. It needs no helper.
- With standard Storyteller, the helper in `sidecar/` reads books and positions from Storyteller if you set `BACKEND=storyteller` and `STORYTELLER_URL`.

Both use Storyteller's own position sync, so the phone app, the Kindle plugin, and CrossInk continue where the watch stopped.

## Watch

- `Sign in with code` (0.2.0): the watch shows a short code, and you approve it on the server's `/device` page from your phone. It needs Storyteller+. From 0.3.2, the watch first asks for the server address if it has none, so a new cable install can use it too.
- You only type the server's name (0.3.3). The watch adds `https://` and `/api/watch`. The keyboard of a 255 stops at 32 characters, so the watch asks for the rest of a longer address or password. The default address is gone, because a real watch refuses plain `http://` for the sign-in, except to the phone itself.
- [`Download address`](images/download-address.png) (0.3.4, a test): an optional second address for the same server. The watch uses it for everything that a sync sends, and the sign-in address for the rest. If a download fails, `Last sync failed` shows the part, the address, and the code.
- The server can [send that address](images/home-address-from-server.png) at sign-in (0.3.5, a test), so nobody types it. It also sends a token that only fetches audio and exchanges positions. Syncs to the download address use that token, never the sign-in token. An address you type yourself still wins, except a `.local` name from 0.3.7.
- Just before a sync, the watch asks the Storyteller+ app on the phone [where to download from](images/phone-address.png) (0.3.6, a test). Away from home, that is the phone's hotspot. If the app does not answer, the watch uses the last address. The last row of the menu shows the version, for example `StoryShelf alpha 0.3.6`.
- A typed `.local` name [means "ask the phone"](images/local-name.png) (0.3.7, a test). Before, such a name stopped the watch from asking, and each download failed. If the phone does not answer, finds no server, or the watch needs a new sign-in, the watch says so and does not start the sync. `Download address` shows `Phone:` before an address that the phone found.
- `Play downloaded` shows [the listening time left](images/time-left.png) under each book (0.3.8). At 1.5x, it is the time that you will really listen, not the length of the book. A book that still downloads also shows its percentage, and a book that you finished shows `Finished`. If you listen on another device, the time changes after the next sync.

## Store build

- StoryShelf alpha is a separate build with its own name, [listing](../store/listing.md), and [privacy note](../PRIVACY.md) (0.1.0). Its files are `store/` and `store.jungle`.
- It has its own app id, so the owner's Garmin account can publish it (0.3.0).
- It supports the Forerunner 255 Music, and the Forerunner 255S Music from 0.3.1.
- Each merge to `main` that touches the watch app builds, signs, and [publishes the files on GitHub](store-release.md). You upload them to the store by hand.

## Tests

- `tools/sim-standin-fonts.py` replaces the fonts that Garmin's simulator does not have.
- The helper's Storyteller code has its own tests, which run on each pull request that touches the helper.
- The [first test on a real watch](first-real-watch-test.md) is a checklist.
