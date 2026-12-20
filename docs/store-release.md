# Releasing the watch app to the Connect IQ Store

The store app is a public listing published from its own Garmin developer
account. It has its own app id (`store/manifest.xml`, built with
`store.jungle`), so it never collides with the upstream WatchShelf store app
or a cable-installed copy.

## One-time setup (owner)

1. **Developer account**: create a new Garmin account for publishing, sign in
   at developer.garmin.com and accept the Connect IQ developer agreement.
2. **Signing key**: on your own computer (Git Bash on Windows has openssl):
   ```
   openssl genrsa -out developer_key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt
   ```
   Keep both files backed up somewhere safe. Garmin: "If you lose your
   original signing key you will not be able to update your app."
3. **Key as a GitHub secret**: in this repo, Settings > Secrets and variables
   > Actions > New repository secret, name `CIQ_DEVELOPER_KEY_B64`, value the
   output of `base64 -w0 developer_key.der`.
4. **Device profiles**: a private repo (default `andre5542/garmin-devices`)
   holding `Devices/fr255m/` copied from
   `%APPDATA%\Garmin\ConnectIQ\Devices\fr255m` (SDK Manager downloads it after
   a Garmin sign-in). Garmin's device files stay out of this public repo.
5. **Device profiles token**: a fine-grained GitHub token with read access to
   only that repo's contents, saved here as the secret `CIQ_DEVICES_TOKEN`.

## Each release

1. Bump `store/whats-new.txt`, then push a tag such as `watch-v0.1.0`. The
   **Watch app build** workflow builds and signs `watch-app.iq` and
   `watch-app-fr255m.prg` and attaches them to a pre-release.
2. Upload `watch-app.iq` in the developer dashboard (Garmin has no upload
   API): new app the first time, "Upload new version" after that, with the
   version number and the notes from `store/whats-new.txt`. The first upload
   also takes the listing text in `store/listing.md` and screenshots.
3. Garmin reviews each version, usually within 72 hours, then it updates
   through Garmin Connect on every watch that has it.
