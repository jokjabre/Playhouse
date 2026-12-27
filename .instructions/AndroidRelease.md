# Android TV Release & Signing

Applies when building, signing, or releasing `playhouse-tv.apk`,
or configuring GitHub Actions secrets/variables.

User-facing install steps remain in `docs/android-tv-install.md`.
Keep `docs/android-tv-install.md` §1 in sync if workflows, signing
secrets, or variables change.

## GitHub Actions Build

No local Godot, Android Studio, Java, or Android SDK is required.

1. Push the repo to GitHub.
2. Open **Actions → Build Android TV APK → Run workflow**.
   - Keep the default hosted Playhouse web URL
     (`https://jokjabre.github.io/Playhouse/`) or paste a custom
     GitHub Pages URL.
     - It is embedded in the QR code and opens the Phone Remote.
   - Optionally publish `playhouse-tv.apk` to a GitHub Release.
   - Alternatively, push a `tv-v*` tag
     (e.g. `git tag tv-v1.0.0 && git push origin tv-v1.0.0`)
     to trigger a versioned release automatically.
3. The workflow runs headless tests, exports the signed
   `playhouse-tv.apk`, and publishes it as a release and artifact.

## Persistent Signing Key

For in-place APK updates without uninstalling, both must hold:

- Both APKs are signed with the same persistent keystore
- The newer APK has a higher `versionCode`
  - Handled automatically via `github.run_number`
  - `versionName` is derived from `tv-v*` tags

Setup:

1. Run the helper locally:
   ```bash
   ./scripts/generate-android-keystore.sh
   ```
   - Uses `keytool` or Docker
   - Saves key outside the repo at
     `~/.playhouse-android/playhouse-release.jks`
2. Add these 4 secrets under
   **GitHub → Settings → Secrets and variables → Actions → Secrets**:
   - `ANDROID_KEYSTORE_BASE64`
   - `ANDROID_KEYSTORE_PASS`
   - `ANDROID_KEY_ALIAS`
   - `ANDROID_KEY_PASS`
3. Back up the keystore and password in a password manager.
4. Delete the temporary `.base64.txt` file.
5. Cut releases with incrementing tags (`tv-v1`, `tv-v2`, ...)
   or run **Build Android TV APK** manually.
   - Optionally check `require_persistent_keystore`
     to fail fast if secrets are missing.

If a temporary-signed APK is installed on a TV, uninstall it once
before installing the first persistently signed `tv-v1`.
Later tags update in place.

## Local Docker Build

```bash
docker build -t playhouse-godot-android docker/godot-android
./docker/godot-android/run-tests.sh
./docker/godot-android/build-apk.sh
./docker/godot-android/build-receiver-apk.sh

docker build -t playhouse-pc-host docker/pc-host
./docker/godot-android/build-linux-host.sh
```

To bake Firebase Phone Remote pairing into a local build, export
these before running `build-apk.sh`:

- `PLAYHOUSE_FIREBASE_API_KEY`
- `PLAYHOUSE_FIREBASE_PROJECT_ID`
- `PLAYHOUSE_REMOTE_BASE_URL`

## Cloud Phone Remote & Web Download Variables

Add under **GitHub → Settings → Secrets and variables → Actions**
(Repository variables or secrets):

| Name | Purpose |
|---|---|
| `PLAYHOUSE_FIREBASE_API_KEY`<br>(or `VITE_FIREBASE_API_KEY`) | Enables TV ↔ Phone Remote sync<br>inside the APK and web app |
| `PLAYHOUSE_FIREBASE_PROJECT_ID`<br>(or `VITE_FIREBASE_PROJECT_ID`) | Firebase project ID for<br>Firestore `remote_rooms` |
| `PLAYHOUSE_REMOTE_BASE_URL` | Repository **variable only** (`vars.`); base URL encoded in the TV QR code<br>(defaults to `https://jokjabre.github.io/Playhouse/`) |
| `VITE_TV_APK_URL` | Overrides the **Android Standalone Host** APK (`playhouse-tv.apk`)<br>link in **Install Software** & Phone Remote (defaults to `releases/latest/download/playhouse-tv.apk`) |
| `VITE_LINUX_HOST_URL` | Overrides the **Linux PC Host** (`playhouse-host-linux-x86_64.tar.gz`)<br>link in **Install Software** (`build-pc-host.yml`, `host-v*` tags synced to `host-latest`) |
| `VITE_RECEIVER_APK_URL` | Overrides the thin 32/64-bit **Android Receiver** (`playhouse-receiver.apk`)<br>link in **Install Software** & Phone Remote (`build-receiver-apk.yml`, `rx-v*`/`receiver-v*` tags synced to `receiver-latest`) |
| `VITE_FIREBASE_AUTH_DOMAIN` | Firebase Auth domain for the<br>GitHub Pages web app |
| `VITE_FIREBASE_APP_ID` | Firebase Web App ID for the<br>GitHub Pages web app |

After updating variables:

- Re-run **Build Android TV APK** for the standalone Android Host APK
- Re-run **Build Android Receiver APK** for the thin 32/64-bit Receiver APK
- Re-run **Build Linux PC Host** for the Linux PC Host tarball
- Re-run **Deploy to GitHub Pages** for the web app / phone remote
