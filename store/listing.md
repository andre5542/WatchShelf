# Connect IQ Store listing (draft)

Working name: **StoryShelf**. The name is set in `resources/strings/strings.xml`
(AppName) and must change there before the first upload.

## Short description

Listen to the audiobooks from your own Storyteller server on your Garmin watch.

## Description

Download audiobooks from your own Storyteller server to your watch over Wi-Fi
and play them with Garmin's music player and Bluetooth headphones. Your place
syncs both ways: stop on the watch and pick up in the Storyteller app, on an
e-reader or in the web reader, and the other way round.

- Browse continue listening, all books, or by author, series or collection.
- Downloads start at your current position, in small parts.
- Playback speed from 1x to 2x.
- Sign in on the watch with your Storyteller username and password. Your
  password goes only to your own server and isn't stored on the watch.

What you need:
- Your own Storyteller server, reachable from the watch's Wi-Fi at an
  https:// address with a valid certificate.
- The watch API on that server: either the Storyteller+ server image
  (github.com/andre5542/storyteller), or the WatchShelf helper container next
  to standard Storyteller (github.com/andre5542/WatchShelf).
- A Garmin watch that plays music. Tested on the Forerunner 255 Music.

This app doesn't include any books, and it isn't made by or affiliated with
the Storyteller project or Garmin.

Based on WatchShelf by JediBrooker (MIT licence), which does the same for
Audiobookshelf.

Support and source: github.com/andre5542/WatchShelf

Privacy: github.com/andre5542/WatchShelf/blob/main/PRIVACY.md

## Category and price

Music / audio provider. Free, no in-app payments.

## Devices

Forerunner 255 Music only, for now (`store/manifest.xml`). Add others only
after they've been tested.

## Screenshots

Take them with the simulator's File > Save Screen Capture, with a real book
title: the browse menu, the book list, the speed choice and the player.
