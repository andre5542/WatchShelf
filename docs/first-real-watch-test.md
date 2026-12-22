# First test on a real watch: checklist

What has only run in the simulator so far, in the order worth trying it on a
Forerunner 255 Music. Each step says what you should see; note the first one
that doesn't match, with the watch's **Last sync** row (see the upstream
notes in the README), and that is enough to go on.

## Before you start

- A Storyteller+ server (github.com/andre5542/storyteller, December 20 or
  later) reachable from the phone the watch is paired with, at an **HTTPS**
  address with a valid certificate. A real watch refuses plain `http://`
  and self-signed certificates, so the default
  `http://storyteller.local:8001/api/watch` only suits the simulator.
  Tailscale Funnel, a Cloudflare tunnel or a reverse proxy with Let's
  Encrypt all work.
- Open `https://<your server>/api/watch/health` on the phone. Anything but an
  error page means the watch can reach it too.
- At least one book on the server with an audiobook (or read-aloud) file.

## 1. Install

Either from the store, once StoryShelf alpha is published, or by cable: copy
`watch-app-fr255m.prg` from the `watch-v0.3.0` release to `GARMIN/APPS` on
the watch (see `docs/storyteller-install.md`, step 3).

- You should see **StoryShelf alpha** among the watch's music providers.

## 2. Sign in with a code

On the watch: Music, StoryShelf alpha, **Sign in with code**. It first tries
the default address; press Start on the error and type yours, ending in
`/api/watch`.

- You should see a short code and the address of your server's `/device`
  page. Open it on the phone, sign in to Storyteller, enter the code.
- Within a few seconds the watch should say it is signed in and list your
  library.

## 3. Download one short book

Pick the shortest book, then sync (Garmin Connect app, or the watch's sync
menu, on Wi-Fi).

- You should see the download progress and then the book under downloaded
  books. Note the time it took and the book's length.

## 4. Play, then check the position elsewhere

Play for two minutes, pause, sync again.

- The Storyteller app or web reader should open that book about two minutes
  in. Then listen a little further on the phone, sync the watch, and the
  watch should pick up the phone's position.

## 5. One long book

Only once 1 to 4 work: a book over 10 hours.

- The download should finish, possibly across several syncs, without
  starting over. Delete it from the watch afterwards and check the space
  comes back.

## What to report

For the first step that didn't match: what you saw instead, the **Last
sync** row, and the server's log lines from that minute (`docker logs` on
the Storyteller container). Leave out your server's address and any
passwords.
