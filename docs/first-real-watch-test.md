# First test on a real watch

On a real Forerunner 255S Music, steps 1 and 2 worked on December 29, 2026, and step 3 failed: the watch showed "Audio download failed (0)". Nobody tried a 255 Music yet. Do these steps in order on either watch. If a step does not match, stop there and [write down what you saw](#if-a-step-does-not-match).

## Before you start

- Install the app and sign in with the [install steps](storyteller-install.md). The watch needs an `https://` address with a trusted certificate. Tailscale Funnel, a Cloudflare Tunnel, and a reverse proxy with Let's Encrypt all work.
- Make sure that the server has at least one book with an audiobook or read-aloud file.

## 1. Install

StoryShelf alpha is in the watch's list of music providers.

## 2. Sign in

With Storyteller+, choose `Sign in with code` and type your server's name, without `https://`. The watch shows a short code and the address of your server's `/device` page. Open that page on your phone, sign in to Storyteller, and enter the code. The watch shows your library a few seconds later.

With the helper, choose `Type on watch`. After you type the address, the username, and the password, the watch shows your library.

## 3. Download one short book

Choose the shortest book, then sync over Wi-Fi from the Garmin Connect app or the watch's sync menu. The watch shows the progress, and then the book is under `Downloaded`. Write down the time that the download took and the length of the book.

## 4. Play, then compare the position

1. Play for two minutes, pause, and sync again. The Storyteller app or web reader opens the book about two minutes in.
2. Listen a little further on the phone, then sync the watch. The watch continues from the phone's position.

## 5. Download one long book

Do this only after steps 1 to 4 work. Choose a book of more than 10 hours. The download can take several syncs, but it must not start over. Then delete the book from the watch and make sure that the space is free again.

## If a step does not match

Write down these three things for the first step that does not match:

- What you saw instead.
- The `Last sync` row on the watch.
- The server's log from that minute. `docker logs` on the Storyteller container shows it.

Do not include your server's address or a password.
