# Installing Playhouse on Sony Bravia & Android TV

Playhouse TV ships as a **native Godot 4.4 Mobile Vulkan Android TV app** (`tv-godot/`) engineered for smooth 60 FPS big-screen presentation on Sony Bravia, Google TV, and Android TV devices:

- **Native 3D Vulkan Renderer:** Uses Godot 4 Mobile Vulkan with adaptive quality tiers (`RenderQualityProfile`), 4K-crisp vector UI, and automatic dynamic 3D resolution scaling (`1.0 → 0.85 → 0.75`) to hold a locked 60 FPS.
- **TV Home Screen Tile & Always-On Display:** Appears directly in the Android TV / Google TV Leanback Apps row with **keep-screen-on** enabled so your TV never dims or sleeps mid-show.
- **10-Foot D-Pad Presentation Controls:**
  - Press any **D-pad** direction or **OK** to wake the auto-hiding bottom bar (**Pause / Play**, **Next Show**, **Presets**, **QR Pair**).
  - Press **Media Play/Pause** (or **Pause**) anytime to pause/resume, or **Media Next** to switch shows.
  - **Preset Picker Cards:** Full-screen 3-column grid of visual show cards with sky/ocean/track swatches, fleet chips, and instant launch on **OK**.
  - **QR Phone Pairing:** Displays a crisp scannable QR code and 6-character room code (`XXX-XXX`) so you can control shows, sirens, cameras, and custom Studio tracks from your phone.
  - **Back Button:** Closes open overlays/menus; double-press **Back** within 2 seconds to exit the app.
- **Instant Native Audio:** Built-in procedural rolling-wheel physics audio, splash/booster FX, and dual-tone emergency sirens start immediately without browser autoplay gates.

---

## 1. Build `playhouse-tv.apk` on GitHub (Zero Local Tools Needed)

You do **not** need Godot, Android Studio, Java, or the Android SDK installed on your computer.

1. Push this repository to GitHub.
2. Open your repository on GitHub and click **Actions** → **Build Android TV APK** → **Run workflow**.
   - Keep the default **Hosted Playhouse web URL** (`https://jokjabre.github.io/Playhouse/`, or paste your custom GitHub Pages URL) — this is embedded in the QR code so scanning it opens the Phone Remote on your phone.
   - Leave **Publish `playhouse-tv.apk` to a GitHub Release** checked.
   - *(Alternative)* Push any tag starting with `tv-v` (for example `git tag tv-v1.0.0 && git push origin tv-v1.0.0`) to trigger a versioned release automatically.
3. Wait for the workflow to run the headless test suite, export the signed `playhouse-tv.apk`, and publish it under **Releases** and as a workflow artifact.

### Persistent Signing Key (Update In-Place Without Uninstalling)

Android TV only allows installing a newer `playhouse-tv.apk` over an existing install if **both** conditions hold:
1. Both APKs are signed with the **same persistent keystore**, and
2. The newer APK has a **higher `versionCode`** (automatically handled on every GitHub Action run via `github.run_number`, with `versionName` derived from `tv-v*` tags).

To enable in-place updates once and for all:
1. Run the helper script locally (uses `keytool` or Docker, saves the key outside the repo at `~/.playhouse-android/playhouse-release.jks`):
   ```bash
   ./scripts/generate-android-keystore.sh
   ```
2. Add the 4 printed secrets under **GitHub → Settings → Secrets and variables → Actions → Secrets**:
   `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASS`.
3. Back up `~/.playhouse-android/playhouse-release.jks` and its password in a password manager, then delete the temporary `.base64.txt` file.
4. Cut releases with incrementing tags (`tv-v1`, `tv-v2`, `tv-v3`, ...) or run **Build Android TV APK** manually (you can also check **require_persistent_keystore** to fail fast if secrets are ever missing).

*(If you have an older temporary-signed APK installed on your TV, uninstall it one final time before installing your first persistently signed `tv-v1`; every `tv-v2`, `tv-v3`, ... after that will update in-place.)*

### Local Docker Build (Optional)

If you have Docker installed locally, you can test and build the signed APK in one command from the repo root:

```bash
docker build -t playhouse-godot-android docker/godot-android
./docker/godot-android/run-tests.sh
./docker/godot-android/build-apk.sh
```

To bake Firebase Phone Remote pairing into a local APK build, export `PLAYHOUSE_FIREBASE_API_KEY`, `PLAYHOUSE_FIREBASE_PROJECT_ID`, and `PLAYHOUSE_REMOTE_BASE_URL` before running `./docker/godot-android/build-apk.sh`.

### Enable Cloud Phone Remote & Web Download Button

In your GitHub repository, open **Settings → Secrets and variables → Actions** and add the following under **Repository variables** (or **Repository secrets**):

| Name | Example Value | Purpose |
| :--- | :--- | :--- |
| `PLAYHOUSE_FIREBASE_API_KEY` *(or `VITE_FIREBASE_API_KEY`)* | *(from Firebase Console)* | Enables TV ↔ Phone Remote sync inside `playhouse-tv.apk` and the web app |
| `PLAYHOUSE_FIREBASE_PROJECT_ID` *(or `VITE_FIREBASE_PROJECT_ID`)* | `<project-id>` | Firebase project ID for Firestore `remote_rooms` |
| `PLAYHOUSE_REMOTE_BASE_URL` | `https://<owner>.github.io/Playhouse/` | Base URL encoded in the TV QR code (defaults to `https://jokjabre.github.io/Playhouse/`) |
| `VITE_TV_APK_URL` | `https://github.com/<owner>/<repo>/releases/latest/download/playhouse-tv.apk` | Overrides the **Android Standalone Host** APK download link in **Install Software** & Phone Remote |
| `VITE_LINUX_HOST_URL` | `https://github.com/<owner>/<repo>/releases/download/host-latest/playhouse-host-linux-x86_64.tar.gz` | Overrides the **Linux PC Host** archive download link in **Install Software** (built by `build-pc-host.yml` on `host-v*` tags and synced to `host-latest`) |
| `VITE_RECEIVER_APK_URL` | `https://github.com/<owner>/<repo>/releases/download/receiver-latest/playhouse-receiver.apk` | Overrides the thin 32/64-bit **Android Receiver** APK download link in **Install Software** & Phone Remote (built by `build-receiver-apk.yml` on `rx-v*` / `receiver-v*` tags and synced to `receiver-latest`) |
| `VITE_FIREBASE_AUTH_DOMAIN` | `<project>.firebaseapp.com` | Firebase Auth domain for the GitHub Pages web app |
| `VITE_FIREBASE_APP_ID` | `1:...:web:...` | Firebase Web App ID for the GitHub Pages web app |

Re-run **Build Android TV APK** (for the standalone Android Host APK), **Build Android Receiver APK** (`rx-v*` / `receiver-v*`), **Build Linux PC Host** (`host-v*`), and **Deploy to GitHub Pages** (for the web app / phone remote) after updating variables.

---

## 2. Install `playhouse-tv.apk` on a Sony Bravia / Android TV

Pick whichever method is easiest for you:

### Method A — Directly on the TV (No Phone or PC Needed)
1. On your Sony Bravia, open the **Google Play Store** and install **Downloader** (by AFTVnews) or **TV Bro**.
2. Open the browser app and enter either:
   - Your hosted **Playhouse URL** (then click **Download Android TV App (.apk)**), **or**
   - Your direct release link: `https://github.com/<owner>/<repo>/releases/latest/download/playhouse-tv.apk`.
3. When the download completes, select **Install**.
4. If Android TV prompts you about security permissions, choose **Settings** and allow **Install unknown apps** for Downloader / TV Bro, then press Back and confirm **Install**.
5. Launch **Playhouse** directly from your Sony Bravia Apps row!

### Method B — From Your Phone (1 Tap)
1. Install **Send Files to TV** from the Play Store on both your Sony Bravia TV and your Android phone.
2. Download `playhouse-tv.apk` from your GitHub Release or tap **Download Android TV App (.apk)** in the Playhouse Phone Remote.
3. Open **Send Files to TV** on your TV (choose **Receive**) and on your phone (choose **Send** → select `playhouse-tv.apk`).
4. Once received on the TV, select the file (or open it via a TV file manager) to install, allowing **Install unknown apps** if prompted.

### Method C — Over Wi-Fi from a PC (`adb`)
1. On your Sony Bravia, go to **Settings → System → About → Android TV OS build** and click OK **7 times** to unlock Developer Options.
2. Go to **Settings → System → Developer options** and enable **USB debugging** / **Network debugging** (ADB over Wi-Fi).
3. Find your TV's IP address under **Settings → Network & Internet**.
4. Run on your PC:
   ```bash
   adb connect <TV_IP>:5555
   adb install -r playhouse-tv.apk
   ```
5. Accept the authorization prompt on the TV screen if asked.

---

## 3. Offline Playback & Phone Remote Behavior

- **Works Offline Out of the Box:** All 6 built-in shows (`Rainbow Ocean Splash`, `Police Sunset Chase`, `One-by-One Stunt Show`, `Night Patrol Lights`, `Mega Ocean Plunge`, and `Fire & Rescue Run`), procedural tracks, car fleets, and native audio run locally inside the APK with zero internet connection required.
- **Phone Remote Sync:** When Firebase variables are configured at build time and the TV is online, the TV publishes its room state (`XXX-XXX`) to Firestore and polls for Phone Remote commands (`load-preset`, `next-show`, `toggle-play`, `set-camera`, `set-siren`, `set-lighting`, `set-speed`, `pulse-siren`) every 750 ms. If the TV loses Wi-Fi, playback continues smoothly offline and automatically reconnects.
