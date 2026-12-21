# Install on a Forerunner 255 Music (Storyteller)

Three parts: run the helper next to Storyteller, give it an HTTPS address,
then copy the app to the watch and sign in.

**With the Storyteller+ server image** (github.com/andre5542/storyteller,
once its watch API is merged) you skip the helper: on the watch, enter your
Storyteller HTTPS address followed by `/api/watch`, for example
`https://storyteller.yourdomain.com/api/watch`, and go to step 3.

The store build (StoryShelf alpha) also signs in with a code, so nothing is
typed on the watch: pick **Sign in with code**, open the address the watch
shows (your server's `/device` page) on your phone, sign in to Storyteller
there and enter the code. It starts from
`http://storyteller.local:8001/api/watch`; if the watch can't reach that,
press Start on the error to type your own address. A real watch needs an
HTTPS address with a valid certificate (see step 2), so the default mainly
suits the simulator.

## 1. Run the helper next to Storyteller (Docker)

On the machine that runs Storyteller:

```
git clone -b claude/project-thread-jdw8ic https://github.com/andre5542/WatchShelf.git
cd WatchShelf/sidecar
cp .env.example .env
```

Edit `.env` and add these two lines, with Storyteller's address as the helper
container sees it (8001 is Storyteller's usual port):

```
BACKEND=storyteller
STORYTELLER_URL=http://host.docker.internal:8001
```

If Storyteller runs in Docker on the same machine, you can instead join its
network in `docker-compose.yml` and use `http://storyteller:8001`.

Then start it:

```
docker compose up -d --build
```

Check it: `curl http://localhost:8081/health` answers `ok`.

## 2. Give the helper an HTTPS address

The watch only accepts an `https://` address with a normal trusted
certificate (plain `http://` or a self-signed certificate fails). Point a new
subdomain on your existing reverse proxy, or a Cloudflare Tunnel, at port
8081, for example `https://watchshelf.yourdomain.com`.
`sidecar/GETTING_STARTED.md` has setups for nginx, Caddy, Traefik, Apache and
Cloudflare Tunnel. Storyteller itself doesn't need to be public.

Check it from your phone's browser: `https://watchshelf.yourdomain.com/health`
shows `ok`.

## 3. Copy the app to the watch (Windows)

1. Plug the watch into the PC with its USB cable.
2. In File Explorer, open the watch (it shows as Forerunner 255 Music), then
   Internal Storage, then `GARMIN`, then `APPS`.
3. Copy `WatchShelf.prg` into `APPS`.
4. Unplug the watch and wait a moment while it installs the app.

If WatchShelf from the Connect IQ Store is already on the watch, remove it
first, because this build uses the same app id.

## 4. Sign in on the watch

1. On the watch face, hold DOWN to open the music controls, hold UP for the
   menu, choose Music Providers, then WatchShelf.
2. Choose Log in.
3. Type the HTTPS address from step 2, then your Storyteller username and
   password. The password isn't stored on the watch.
4. Choose Browse library, then Continue listening or All books, pick a book
   and a speed. It downloads over Wi-Fi, so the watch needs your Wi-Fi saved
   in Garmin Connect.

Positions save to Storyteller's normal progress, so your phone and other
readers pick them up, and the watch picks up theirs at the next sync.
Playback resumes at the start of the downloaded part that holds the saved
spot (up to about 3 minutes early).
