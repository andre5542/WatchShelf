# Release the watch app

The store app is a public listing from its own Garmin developer account. Its app id in `store/manifest.xml` is separate, so it does not collide with upstream's store app or a WatchShelf installed by cable.

## Set up once

1. Create a Garmin account for publishing. Sign in at developer.garmin.com and accept the Connect IQ developer agreement.
2. On your own computer, make the signing key. On Windows, Git Bash has `openssl`.

   ```
   openssl genrsa -out developer_key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt
   ```

3. Back up both files in a safe place. Garmin says: "If you lose your original signing key you will not be able to update your app."
4. In this repo, open `Settings > Secrets and variables > Actions > New repository secret`. The name is `CIQ_DEVELOPER_KEY_B64`, and the value is the output of `base64 -w0 developer_key.der`.

## Each release

1. Change `store/version.txt` (for example, `0.4.0`) and `store/whats-new.txt`, then merge to `main`. The `Watch app build` workflow publishes `watch-app.iq` and one `watch-app-<id>.prg` for each watch on the pre-release `watch-v<version>`. If the version stays the same, a later merge replaces the files.
2. In the Garmin developer dashboard, upload `watch-app.iq` with the version number and the text of `store/whats-new.txt`. The first time, create a new app and add the text of `store/listing.md` and screenshots. After that, use `Upload new version`. Garmin has no upload API.
3. Wait for Garmin's review, which usually takes less than 72 hours. Then Garmin Connect updates each watch that has the app.

GitHub marks 0.1.0 as Latest because every newer version is a pre-release.

## Add another watch

1. Add `store/devices/<id>.json` with the screen, the memory limit, the part number, and the Connect IQ version from Garmin's public Device Reference.
2. Add the product to `store/manifest.xml`.

The build makes the device profile from the JSON file with `scripts/device-profile.sh`, so it needs no files from Garmin.

## Publish from another Garmin account

An app id belongs to the account that uploads it first. If you change accounts, make a new id with `python3 -c "import uuid;print(uuid.uuid4().hex)"`. Put it in `store/manifest.xml` and increase the version in `store/version.txt`. The id changed in 0.3.0 for this reason.
