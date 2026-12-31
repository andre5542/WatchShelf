# Install on a Forerunner 255 Music or 255S Music

You need an address for your server that the watch accepts, and then the app on the watch. A real watch only accepts an `https://` address on port 443 with a trusted certificate. It refuses self-signed certificates, and plain `http://` for the sign-in, except to the phone itself.

## 1. Prepare the server

If you run the Storyteller+ server image from December 20, 2026 or later, it already has the watch API. Go to step 2.

If you run standard Storyteller, start the helper beside it:

1. On the machine that runs Storyteller, get the helper:

   ```
   git clone https://github.com/andre5542/WatchShelf.git
   cd WatchShelf/sidecar
   cp .env.example .env
   ```

2. Add these two lines to `.env`. The address is Storyteller's address as the helper container sees it, and 8001 is the usual port.

   ```
   BACKEND=storyteller
   STORYTELLER_URL=http://host.docker.internal:8001
   ```

3. Start the helper:

   ```
   docker compose up -d --build
   ```

4. Make sure that `curl http://localhost:8081/health` answers `ok`.

If Storyteller runs in Docker on the same machine, the helper can also join its network in `docker-compose.yml`. Then use the name of the Storyteller container in the address.

## 2. Give the server an HTTPS address

Point a subdomain at the server with your reverse proxy or a Cloudflare Tunnel. [GETTING_STARTED.md](../sidecar/GETTING_STARTED.md) has the steps for nginx, Caddy, Traefik, Apache, and Cloudflare Tunnel.

| Server | Port | Address for the watch |
|---|---|---|
| Storyteller+ | 8001 | `storyteller.yourdomain.com` |
| Helper | 8081 | `watchshelf.yourdomain.com` |

With the helper, Storyteller itself does not have to be public.

The watch adds `https://` itself, and `/api/watch` for Storyteller+. `storyteller.local` does not work, because it has no trusted certificate.

Open the address in your phone's browser, with `/api/watch/health` at the end for Storyteller+, or `/health` for the helper. It must show `ok`.

### Without an HTTPS address (a test)

This keeps the server private, but nobody has played a whole book this way on a 255 yet. On a 255S Music, a download starts. It needs version 0.3.4, the Storyteller+ app on an Android phone, and its Tailscale relay turned on.

1. In step 4, type `http://127.0.0.1:8001` as the address. It is the relay on your phone, and the watch accepts plain `http://` there.
2. After the sign-in, open `StoryShelf alpha` in `Music Providers` again and look at `Download address`. From version 0.3.5, a server that supports it fills in its home address.
3. If it says `Same as sign-in`, choose it and type the address of your server on your home network, for example `192.168.1.20:8001`. The watch adds `http://` before an IP address.

Type the IP address, not a name such as `storyteller.local`. The watch did not reach a `.local` name over Wi-Fi in our test. In your router, reserve the IP address for the server, so that it does not change.

In Docker, the server does not know its home address. Set `WATCH_HOME_URL` to it, with the IP address, for example `http://192.168.1.20:8001`, then sign in again on the watch.

From version 0.3.6, the watch also asks the phone for an address when you choose `Sync now` or download a book. To download away from home:

1. In the relay settings of Storyteller+, turn on `Hotspot`.
2. Turn on the hotspot. Before the first time, add it to the watch in Garmin Connect as a Wi-Fi network.
3. On the watch, choose `Sync now`.

If you typed a `Download address`, clear it first, because a typed address is always used.

If a download fails, correct the address, then choose `Sync now` in the same menu.

Downloads and position syncs then work only on your home Wi-Fi. Plain `http://` is not encrypted, so anyone on that Wi-Fi could read what the watch sends. With a server that supports it, that is a token that only fetches audio and exchanges positions. With an older server, it is the watch's sign-in token.

## 3. Copy the app to the watch (Windows)

1. From [release 0.3.4](https://github.com/andre5542/WatchShelf/releases/tag/watch-v0.3.4), download `watch-app-fr255m.prg` for the 255 Music, or `watch-app-fr255sm.prg` for the 255S Music.
2. Connect the watch to the PC with its USB cable.
3. In File Explorer, open the watch, then Internal Storage, then `GARMIN`, then `APPS`.
4. Copy the file into `APPS`.
5. Disconnect the watch and wait a moment while it installs the app.

The app is named StoryShelf alpha. It has its own app id, so it does not replace a WatchShelf from the store.

## 4. Sign in on the watch

1. On the watch face, hold DOWN to open the music controls.
2. Hold UP for the menu, choose `Music Providers`, then `StoryShelf alpha`.
3. Sign in:
   - With Storyteller+, choose `Sign in with code` and type the address from step 2. The watch shows a short code and the address of your server's `/device` page. Open that page on your phone, sign in to Storyteller, and enter the code.
   - With the helper, choose `Type on watch`. Type the address from step 2, then your Storyteller username and password. The watch does not store the password.

If you install from the store, you can enter the address on your phone first, in `Garmin Connect > StoryShelf alpha > Settings`. Then the watch does not ask for it.

The watch keyboard stops at 32 characters. If your address is longer, the watch lets you add the rest one character at a time. When it is complete, press UP three times from `a` to reach `DONE`, then press Start.

If no code comes, press Start to try again, change the address, or use a password.

## 5. Download a book

1. Choose `Browse library`, then `Continue listening` or `All books`.
2. Choose a book and a speed.

The book downloads over Wi-Fi, so your Wi-Fi must be saved in Garmin Connect. Your position syncs with your other devices at each sync. Playback starts at the beginning of the downloaded part that holds your position, which can be up to about 3 minutes early.
