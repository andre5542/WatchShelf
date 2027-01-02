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

This keeps the server private. On a real 255S Music, a book downloaded and played this way, but nobody has played a whole book yet.

You need:

- Version 0.3.7 of this app or later
- A Storyteller+ server from December 31, 2026 or later
- The Storyteller+ app on an Android phone, Nightly 2.14.0-b53 or later, with its Tailscale relay on

The watch downloads over its own Wi-Fi, where it cannot find a `.local` name. So before each sync that you start, it asks the phone for the address of the server. This address can change.

1. In step 4, type `http://127.0.0.1:8001` as the address. It is the relay on your phone, and the watch accepts plain `http://` there.
2. If you signed in with an older server, log out on the watch and sign in again. The server then gives the watch a token for downloads.
3. Keep the phone near the watch, and download a book or choose `Sync now`. `Download address` then shows what the phone found, for example `Phone: 192.168.1.20:8001`.

You do not have to type a `Download address`. If you type `storyteller.local:8001`, the watch also asks the phone. The phone only looks for the name `storyteller.local`, not for another `.local` name. If you type an IP address or another name, the watch always uses it and does not ask the phone. To go back, clear the field.

If the phone cannot find the server by its name, set `WATCH_HOME_URL` on the server to its IP address, for example `http://192.168.1.20:8001`. Then sign in again on the watch. The phone tries this address first.

To download away from home:

1. In the relay settings of Storyteller+, turn on `Hotspot`.
2. Turn on the hotspot. It must use 2.4 GHz and WPA2. Before the first time, add it to the watch in Garmin Connect as a Wi-Fi network.
3. On the watch, choose `Sync now`.

When something is missing, the watch [tells you what to do](images/local-name.png). A sync that the watch starts by itself cannot ask the phone. It uses the last address, so choose `Sync now` if it fails.

Plain `http://` is not encrypted, so anyone on the same Wi-Fi could read what the watch sends. That is a token that only fetches audio and exchanges positions. But if you type an address and the server is older, it is the watch's sign-in token.

## 3. Copy the app to the watch (Windows)

1. From [release 0.3.8](https://github.com/andre5542/WatchShelf/releases/tag/watch-v0.3.8), download `watch-app-fr255m.prg` for the 255 Music, or `watch-app-fr255sm.prg` for the 255S Music.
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
