# Connect IQ Store listing

App name: **StoryShelf alpha** (set for the store build in
`store/resources/strings/strings.xml`, AppName).

## Short description

UNTESTED ALPHA for a fork of Storyteller: play its audiobooks on your Garmin watch.

## Description

UNTESTED ALPHA. This app has only been tried in Garmin's simulator, not on a
real watch yet. Expect bugs, and keep your books elsewhere too.

FOR A STORYTELLER FORK ONLY. It works with servers running Storyteller+, a fork
of Storyteller (github.com/andre5542/storyteller). It does not work with the
standard Storyteller server, and it isn't made by or affiliated with the
Storyteller project or Garmin.

What it does: download audiobooks from your own Storyteller+ server to your
watch over Wi-Fi and play them with Garmin's music player and Bluetooth
headphones. Your place syncs both ways with the Storyteller app, e-readers and
the web reader.

- Browse continue listening, all books, or by author, series or collection.
- Downloads start at your current position, in small parts.
- Playback speed from 1x to 2x.
- Sign in with a code: the watch shows a short code that you approve on your
  Storyteller server from your phone, so you never type a username or password
  on the watch. If the server address isn't set in Garmin Connect, the watch
  asks for it once. You can also sign in with your Storyteller username and password, which go only
  to your own server and aren't stored on the watch.

What you need:
- A server running Storyteller+ (github.com/andre5542/storyteller), reachable
  from the watch's Wi-Fi at an https:// address with a valid certificate.
- On the watch, enter the name of that server. The app adds https:// and /api/watch.
- A Forerunner 255 Music or Forerunner 255S Music.

This app doesn't include any books.

Based on WatchShelf by JediBrooker (MIT licence), which does the same for
Audiobookshelf.

Support and source: github.com/andre5542/WatchShelf

Privacy: github.com/andre5542/WatchShelf/blob/main/PRIVACY.md

## Category and price

Music / audio provider. Free, no in-app payments.

## Devices

Forerunner 255 Music and Forerunner 255S Music, for now (`store/manifest.xml`). Add others only
after they've been tested.

## What's new (first version)

See `store/whats-new.txt`.
