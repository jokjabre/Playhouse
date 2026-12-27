# Playhouse URL Query Parameters

Playhouse supports URL query parameters for deep-linking into the Phone/PC Remote, loading shared Community Shows, overriding show/track settings, tuning WebGL quality, and enabling developer previews.

---

## Routes & Cloud (`src/App.tsx`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `watch` | Empty, 6-char watch code, or `ip:port` | Opens the zero-Godot Web Receiver view. Uses Firestore WebRTC signaling over HTTPS for a 6-char watch code (direct LAN UDP media), or direct HTTP signaling for `ip:port`. | `?watch=AB12CD` |
| `remote` | Empty or 6-char room code | Opens the Phone/PC Remote Controller view instead of the 3D show and pre-fills the room code when provided. | `?remote=AB12CD` |
| `show` | Firestore document ID | Loads a shared Community Show preset on startup. | `?show=<id>` |

## Show, Track & Fleet Overrides (`src/App.tsx`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `style` | `mixed`, `hill-jumps`, `stunts`, `flow`, `twisty`, `highway`, `custom` | Overrides `track.style` from the active session. | `?style=stunts` |
| `cars` | `1`–`16` (clamped integer) | Overrides `toyBox.carCount` from the active session. | `?cars=8` |
| `lanes` | `1`–`10` (clamped integer) | Legacy shorthand mapped to meter-based track width (`widthMeters = lanes × 1.4m`). | `?lanes=4` |
| `event` | `race` \| `show` \| `circuit` \| `endless` \| `pursuit` | Overrides the active Event ID (and applies its `defaultRuleConfig`). | `?event=race` |
| `finale` | `water-splash` \| `photoshoot-stop` \| `shelf-slot` \| `none` | Overrides the active Finale ID (and applies its `defaultFinaleConfig`). | `?finale=water-splash` |
| `fleet` | `rainbow`, `police-chase`, `fire-rescue`, `emergency-mix`, `muscle-monster`, `all-police`, `christmas-campers`, `custom` | Overrides `fleetId` from the active session. | `?fleet=police-chase` |
| `lighting` | `day` \| `sunset` \| `night` | Overrides `lightingMode` from the active session. | `?lighting=night` |
| `speed` | `0.25`–`1.5` (clamped number) | Overrides `simSpeed` from the active session. | `?speed=0.75` |

## Graphics & Performance (`src/rendering/graphicsProfile.ts`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `quality` | `auto` \| `ultra` \| `high` \| `medium` \| `low` | Session-only override over the saved local quality preference (`auto` re-runs hardware detection), unless running on software WebGL. | `?quality=low` |
| `maxfps` | `0` (uncapped) or `15`–`240` | Overrides the `requestAnimationFrame` FPS cap (ignored on software WebGL). | `?maxfps=60` |
| `bloom` | `0` | Disables desktop selective bloom post-processing. | `?bloom=0` |

## Engine, Endpoints & Debug (`src/App.tsx`, `src/godot/GodotViewport.tsx`, `src/ui/hud/PinnedFpsBadge.tsx`, `src/ui/hud/useRenderDiagnostics.ts`)

| Parameter / Endpoint | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `debug` | `1` | Shows extended Godot/WebGL2 telemetry (FPS, tier, canvas size, draw calls, triangles) in the FPS counter overlay and enables the Dev Lab tab. | `?debug=1` |
| `dev` | `1` | Enables the Dev Lab tab inside the Workshop drawer. | `?dev=1` |
| `/godot/playhouse.html` | Standalone path | Loads the raw Godot 4 Web/WASM player directly without the React Studio shell. | `/godot/playhouse.html` |

---

## Common Examples

- **Low-power mode:** `?quality=low`
- **Night Police Chase:** `?fleet=police-chase&lighting=night&cars=6`
- **Phone / PC Remote (never downloads Godot WASM):** `?remote=AB12CD`
- **Shared Community Show:** `?show=<id>`

> **Note on Android TV vs. Web PWA:** The Android TV app (`tv-godot/`) is a native Godot 4.4 Mobile Vulkan APK (`playhouse-tv.apk`, see [android-tv-install.md](./android-tv-install.md)) rather than a WebView URL wrapper. To preview the TV's 10-foot D-pad HUD, Preset Cards (`M`), and QR overlay (`Q`) in a desktop browser, open `/godot/playhouse.html` (or run `window.PlayhouseGodot.setEmbeddedMode(false)` in DevTools Console on the main web app).
