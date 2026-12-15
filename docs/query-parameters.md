# Playhouse URL Query Parameters

Playhouse supports URL query parameters for deep-linking into the Phone/PC Remote, loading shared Community Shows, overriding show/track settings, tuning WebGL quality, and enabling developer previews.

---

## Routes & Cloud (`src/App.tsx`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `remote` | Empty or 6-char room code | Opens the Phone/PC Remote Controller view instead of the 3D show and pre-fills the room code when provided. | `?remote=AB12CD` |
| `show` | Firestore document ID | Loads a shared Community Show preset on startup. | `?show=<id>` |

## Show, Track & Fleet Overrides (`src/App.tsx`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `style` | `anything`, `show-jumping`, `jumps-slopes`, `grand-flow`, `stunt-park`, `base-jump`, `custom`, `endless-no-finish` | Overrides `trackStyleId` from the active session. | `?style=stunt-park` |
| `cars` | `1`–`16` (clamped integer) | Overrides `carCount` from the active session. | `?cars=8` |
| `lanes` | `1`–`10` (clamped integer) | Overrides `physics.trackLanes` from the active session. | `?lanes=4` |
| `start` | `show` \| `race` | Overrides `startMode` (staggered show vs. full-pack race). | `?start=race` |
| `fleet` | `rainbow`, `police-chase`, `fire-rescue`, `emergency-mix`, `muscle-monster`, `all-police`, `custom` | Overrides `fleetId` from the active session. | `?fleet=police-chase` |
| `lighting` | `day` \| `sunset` \| `night` | Overrides `lightingMode` from the active session. | `?lighting=night` |
| `seed` | Positive integer | Sets the initial procedural track seed. | `?seed=4242` |

## Graphics & Performance (`src/rendering/graphicsProfile.ts`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `quality` | `high` \| `medium` \| `tv` \| `auto` | Session-only override over the saved local quality preference (`tv` selects `tv-low`, `auto` re-runs hardware detection), unless running on software WebGL. | `?quality=tv` |
| `maxfps` | `0` (uncapped) or `15`–`240` | Overrides the `requestAnimationFrame` FPS cap (ignored on software WebGL). | `?maxfps=60` |
| `bloom` | `0` | Disables desktop selective bloom post-processing. | `?bloom=0` |

## Engine, Endpoints & Debug (`src/App.tsx`, `src/godot/GodotViewport.tsx`, `src/ui/hud/FpsCounter.tsx`)

| Parameter / Endpoint | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `debug` | `1` | Shows extended Godot/WebGL2 telemetry (FPS, tier, canvas size, draw calls, triangles) in the FPS counter overlay. | `?debug=1` |
| `/godot/playhouse.html` | Standalone path | Loads the raw Godot 4 Web/WASM player directly without the React Studio shell. | `/godot/playhouse.html` |

---

## Common Examples

- **Smart TV browser low-power mode:** `?quality=tv`
- **Night Police Chase:** `?fleet=police-chase&lighting=night&cars=6&seed=101`
- **Phone / PC Remote (never downloads Godot WASM):** `?remote=AB12CD`
- **Shared Community Show:** `?show=<id>`

> **Note on Android TV vs. Web PWA:** The Android TV app (`tv-godot/`) is a native Godot 4.4 Mobile Vulkan APK (`playhouse-tv.apk`, see [android-tv-install.md](./android-tv-install.md)) rather than a WebView URL wrapper. To preview the TV's 10-foot D-pad HUD, Preset Cards (`M`), and QR overlay (`Q`) in a desktop browser, open `/godot/playhouse.html` (or run `window.PlayhouseGodot.setEmbeddedMode(false)` in DevTools Console on the main web app).
