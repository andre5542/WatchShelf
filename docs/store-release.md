# Releasing the watch app to the Connect IQ Store

The store app is a public listing published from its own Garmin developer
account. It has its own app id (`store/manifest.xml`, built with
`store.jungle`), so it never collides with the upstream WatchShelf store app
or a cable-installed copy. An app id belongs to the Garmin account that first
uploads it, so publishing from another account needs a new id: generate one
(`python3 -c "import uuid;print(uuid.uuid4().hex)"`), put it in
`store/manifest.xml` and bump `store/version.txt`. The id changed in 0.3.0
for this reason.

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
4. **Device profile**: nothing to add. The build writes the profile the
   compiler needs from `store/devices/<id>.json` (screen, memory limit,
   part number and Connect IQ version, from Garmin's public Device Reference)
   with `scripts/device-profile.sh`. To support another watch, add its own
   `store/devices/<id>.json`, run the script for it in the workflow and list
   the product in `store/manifest.xml`.

## Each release

1. For a new version, change `store/version.txt` (for example `0.2.0`) and
   `store/whats-new.txt`, and merge to main. The **Watch app build** workflow
   builds and signs `watch-app.iq` and one `watch-app-<id>.prg` per watch and publishes
   them on the pre-release `watch-v<version>`, which it creates the first
   time. Later merges with the same version replace the files on it. No tag
   to push. The files download from the release page with no GitHub sign-in.
2. Upload `watch-app.iq` in the developer dashboard (Garmin has no upload
   API): new app the first time, "Upload new version" after that, with the
   version number and the notes from `store/whats-new.txt`. The first upload
   also takes the listing text in `store/listing.md` and screenshots.
3. Garmin reviews each version, usually within 72 hours, then it updates
   through Garmin Connect on every watch that has it.
