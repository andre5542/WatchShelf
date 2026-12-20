# Garmin watch app: Connect IQ Store beta with hands-off updates

Date: 2026-12-20. Plan only: nothing created, uploaded or published.

Goal: Claude ships watch app updates, and Andre only tests on the watch.

## What Garmin allows (checked on Garmin's developer pages)

- **Beta apps** (Core Topics, Beta Apps): a beta lets you "stage your app in
  production" without releasing it. It needs "an alternate app id" in the
  manifest. It shows only in your own uploaded apps, you download it to your
  own watch, and "you can update the beta version as many times as you want".
  Phone settings in Garmin Connect work for it. URLs to the beta "will not be
  visible outside of your account". A later public release uses a different
  app id.
- **Review** (Publishing to the Connect IQ Store): public apps are reviewed,
  usually within 72 hours. Garmin's page doesn't say whether betas are
  reviewed; developers on Garmin's forum report betas available right after
  upload, with updates reaching the watch at the next sync, sometimes a few
  hours later.
- **Signing key** (Getting Started, Security): "You will need to use the same
  key to sign updates to an existing app on the store. If you lose your
  original signing key you will not be able to update your app." The key is an
  RSA 4096 key made with two openssl commands (Command Line Setup page).
- **Uploads are by hand only.** Garmin's only documented path is the Submit an
  App page in the developer dashboard. There is no upload API: a May 2026
  feature request for one (CIQQA-4193) is marked "Acknowledged" with no plan,
  and developers who scripted the web login report it failing behind
  Cloudflare. A scripted login would also need your Garmin password in CI,
  which I don't recommend.

## The setup

1. **Builds:** a GitHub Actions workflow in your WatchShelf fork. On each push
   to the release branch it downloads the public Connect IQ SDK, builds and
   signs the store package (`.iq`) and a cable copy (`.prg`) with your key,
   runs the sidecar tests, and attaches both files to a GitHub pre-release
   with short release notes.
2. **Key:** stays yours. You store it once as a GitHub secret; I never see the
   key itself, and CI only uses it to sign.
3. **Device files:** the compiler needs the Forerunner 255 Music profile, which
   Garmin's SDK Manager only downloads after a Garmin sign-in, and I keep
   those files out of public repos. CI reads them from one small private repo
   (only the fr255m folder, about 2 MB). The beta targets only the
   Forerunner 255 Music, so it needs no other device files.
4. **Upload:** the one step with no automation. Each release, the new `.iq`
   goes into the dashboard by hand. I can try doing it in my browser after
   you sign in to Garmin there once, but Garmin's sign-in was blocked from my
   workspace before, so I'd test that before counting on it. If it doesn't
   work, the fallback is you: about two minutes per release (download the
   `.iq` from the GitHub release, Upload new version, paste the notes I
   wrote).
5. **On the watch:** the beta updates through Garmin Connect at the next sync.
   As a store app it also gets phone settings, so the server address can be
   typed in Garmin Connect instead of on the watch. Your username and password
   still go in on the watch until there's a device-code sign-in.

## What needs you

One-time:
- Sign in at developer.garmin.com with your Garmin account and accept the
  Connect IQ developer agreement (free).
- Make your developer key on your PC (Git Bash has openssl), back it up
  somewhere safe, and add it to the fork as a GitHub Actions secret.
- Create the private repo for the device files, or say yes for me to create
  it, and copy your fr255m folder into it (from `%APPDATA%\Garmin\ConnectIQ\Devices`).
- Add a read token for that repo as a second secret.
- First upload: Submit an App, tick Beta App, upload the `.iq`. I'll have the
  name, description and simulator screenshots ready to paste.
- Install the beta on your watch from the dashboard, and delete the
  cable-installed copy (`GARMIN/APPS/WatchShelf.prg`), since the beta is a
  separate app and keeps nothing from it.

Every release:
- Test on the watch.
- The dashboard upload, unless my browser can do it (see step 4).

## What I prepare

- Manifest: a new beta app id, products trimmed to the Forerunner 255 Music,
  a new app name (WatchShelf's own name is the upstream store app's), and a
  version number bumped per release.
- Launcher icon sized for the watch (40x40, removing today's warning).
- The workflow, release notes per version, and a short "how to release" doc.
- Store listing: name, description that states it needs your server and a
  helper (or your Storyteller fork), and screenshots.

## How it fits the Storyteller fork question

The watch app is the same either way: it talks to one address. With the
separate helper, that's the helper's address; if the helper moves into your
Storyteller fork, it's Storyteller's address and there's no helper to run.
So the beta can start now and doesn't wait on that choice. Server changes
ship through your Storyteller fork's own deploy, separate from the watch app.
