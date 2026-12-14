# Playhouse Serverless Firebase Setup (Spark Free Tier — $0/mo)

Playhouse runs 100% locally and offline with zero configuration. Adding a free **Firebase Spark** project unlocks two optional serverless features with **zero backend servers or VMs**:

1. **Community Show Presets:** Browse, search, favorite, publish, and share `/?show=<id>` links.
2. **Phone / PC Live TV Remote:** Scan a QR code or open `/?remote=<CODE>` to control the TV live without opening menus over the screen.

---

## 5-Minute Setup

### 1. Create a Free Firebase Project
1. Go to [console.firebase.google.com](https://console.firebase.google.com) and click **Create a project**.
2. Keep the **Spark (Free)** plan — no billing account is required.

### 2. Enable Anonymous Authentication
1. In the left sidebar, open **Build → Authentication → Get started**.
2. Under **Sign-in method**, enable **Anonymous** and click **Save**.

### 3. Create Cloud Firestore & Apply Security Rules
1. Open **Build → Firestore Database → Create database**.
2. Choose your closest region and start in **Production mode**.
3. Open the **Rules** tab, paste the contents of `firestore.rules` from this repository, and click **Publish**.
4. *(Optional)* Under **Firestore → Time-to-live (TTL)**, add a TTL policy on collection `remote_rooms` field `expiresAt` so expired 24-hour remote sessions clean up automatically.

### 4. Register a Web App & Copy 4 Environment Keys
1. Go to **Project Settings (gear icon) → General → Your apps → Add app (`</>`)**.
2. Register the web app and copy these four values from `firebaseConfig`:
   - `apiKey` → `VITE_FIREBASE_API_KEY`
   - `authDomain` → `VITE_FIREBASE_AUTH_DOMAIN`
   - `projectId` → `VITE_FIREBASE_PROJECT_ID`
   - `appId` → `VITE_FIREBASE_APP_ID`

### 5. Configure Locally or on Your Static Host
- **Local development:** Copy `.env.example` to `.env` and paste the four values. Restart the dev server.
- **Vercel / Netlify / Cloudflare Pages:** Add the same four `VITE_FIREBASE_*` environment variables in your site's dashboard and redeploy.

If these four keys are omitted, Playhouse automatically runs in offline/local mode with zero console errors.
