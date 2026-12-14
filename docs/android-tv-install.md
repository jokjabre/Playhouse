# Installing Playhouse on Sony Bravia & Android TV

Playhouse ships with a lightweight native Android TV wrapper (`android-tv/`, ~2–3 MB) that runs your live Playhouse site full-screen with:
- A dedicated **Playhouse** tile on the Android TV / Google TV home screen (Leanback banner)
- **Keep-screen-on** enabled so your TV never sleeps mid-show
- **Instant unmuted Web Audio** (engines & sirens work immediately on boot)
- **D-pad Back handling** (single press closes open menus; double press within 2 seconds exits the app)
- **First-launch auto-detection & saved quality** (auto-detects the best graphics tier on first boot, then saves any manual Graphics Quality change locally on the TV)

---

## 1. Build the `.apk` on GitHub (Zero Local Tools Needed)

You do **not** need Android Studio, Java, or the Android SDK on your computer.

1. Push this repository to GitHub (if you haven't already).
2. Open your repo on GitHub and click **Actions** → **Build Android TV APK** → **Run workflow**.
   - Keep the default **Hosted Playhouse URL** (or paste your custom GitHub Pages URL). On first launch, Playhouse auto-detects the TV's graphics tier; you can switch **Graphics Quality** anytime in **Show Controls** or **Studio → Visuals** and it stays saved on the TV.
   - Leave **Publish `playhouse-tv.apk` to a GitHub Release** checked.
   - *(Alternative)* Push any tag starting with `tv-v` (for example `git tag tv-v1.0.0 && git push origin tv-v1.0.0`) to trigger a versioned release automatically.
3. Wait ~2–3 minutes for the workflow to finish. Your signed `playhouse-tv.apk` will appear in **Releases** and as a workflow artifact.

> **Optional — Persistent Signing Key:** On your first run, the workflow automatically creates a temporary signing keystore so it works out of the box. If you ever publish an updated `.apk` and want to install over the existing app without uninstalling first, add these four repository Secrets under **Settings → Secrets and variables → Actions → Secrets**:
> `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASS`.

### Enable the In-App Download Button & Cloud Remote on GitHub Pages

In your GitHub repository, open **Settings → Secrets and variables → Actions** and add the following under **Repository variables** (or **Repository secrets**):

| Name | Example Value | Purpose |
| :--- | :--- | :--- |
| `VITE_TV_APK_URL` | `https://github.com/<owner>/<repo>/releases/latest/download/playhouse-tv.apk` | Shows the **"Download Android TV App (.apk)"** button in the web app & phone remote (automatically hidden inside the TV app) |
| `VITE_FIREBASE_API_KEY` | *(from Firebase Console)* | Enables Community Shows & Phone/PC Remote sync on GitHub Pages |
| `VITE_FIREBASE_AUTH_DOMAIN` | `<project>.firebaseapp.com` | Firebase Auth domain |
| `VITE_FIREBASE_PROJECT_ID` | `<project-id>` | Firebase project ID |
| `VITE_FIREBASE_APP_ID` | `1:...:web:...` | Firebase Web App ID |

Re-run the **Deploy to GitHub Pages** workflow (or push a commit to `main`) so the live site picks up the new variables.

---

## 2. Install `playhouse-tv.apk` on a Sony Bravia Android TV

Pick whichever method is easiest for you:

### Method A — Directly on the TV (No Phone or PC Needed)
1. On your Sony Bravia, open the **Google Play Store** and install **Downloader** (by AFTVnews) or **TV Bro**.
2. Open the browser app and enter either:
   - Your hosted **Playhouse URL** (then open **Show Controls** and click **Download Android TV App (.apk)**), **or**
   - Your direct release link: `https://github.com/<owner>/<repo>/releases/latest/download/playhouse-tv.apk`.
3. When the download completes, select **Install**.
4. If Android TV prompts you about security permissions, choose **Settings** and allow **Install unknown apps** for Downloader / TV Bro, then press Back and confirm **Install**.
5. Launch **Playhouse** directly from your Sony Bravia Apps row!

### Method B — From Your Phone (1 Tap)
1. Install **Send Files to TV** from the Play Store on both your Sony Bravia TV and your Android phone.
2. Open Playhouse (or the Phone Remote view) on your phone and tap **Download Android TV App (.apk)**.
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

## 3. One-Time Sony Bravia Performance Tip

Android TV apps use the system's built-in Chromium WebView to render 3D WebGL scenes. For the smoothest frame rate on Sony Bravia:

1. Open the **Google Play Store** on your TV.
2. Search for **Android System WebView**.
3. If an **Update** button appears, install the latest update and restart the TV once.

---

## 4. Automatic Updates (No Reinstall Required)

Because `playhouse-tv.apk` is a live-URL WebView wrapper pointing directly at your hosted GitHub Pages URL:

- **Every future web update** — including Phase 4 features, new cars, new track pieces, visual improvements, and bug fixes — **appears automatically on your Sony Bravia** the next time you open Playhouse.
- You **never** need to rebuild or reinstall the `.apk` unless you change native Android settings (like the home-screen banner or target URL).
