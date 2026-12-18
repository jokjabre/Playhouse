# T10: Local Godot Web/APK Export & Real-Browser Visual QA

- **Recommended Executing Agent:** `flash`
- **Execution Environment:** **Local Only** (requires real desktop GPU/browser + Docker or local Godot 4.4 export toolchain)
- **Wave:** 4 (final verification wave after T03 and T09 are merged)
- **Dependencies:** T03, T09

## Objective

Re-export the Godot 4.4 Web/WASM bundle (`public/godot/`) so the `tv-godot/` fixes from `T03` are live in the PWA, perform real desktop & mobile visual/functional QA on the redesigned UI, and verify the Android TV APK build still passes cleanly.

## Scope & Exact Steps

1. **Rebuild Godot Web/WASM export (`public/godot/` — gitignored):**
   - Check Docker availability (`docker info >/dev/null 2>&1`):
     - If Docker is available: run `./docker/godot-android/run-tests.sh` and `./docker/godot-android/build-web.sh`.
     - Otherwise: run `bash scripts/gis-godot.sh test` and `bash scripts/gis-godot.sh build-web`.
   - Confirm `public/godot/playhouse.js`, `.wasm`, and `.pck` are freshly generated (never commit `public/godot/`).

2. **Start local Vite dev/preview server & run Desktop Visual QA (`1440×900` & `1920×1080`):**
   - Start `npm run dev` (or `npm run preview`).
   - Verify every surface in a real desktop browser:
     - **Top Floating Toolbar:** 3-zone layout, FPS + Remote Paired pill never overlap, Auto-Hide HUD works after 5s, Capture Popover switches `Fill / 16:9 / 9:16` cleanly, Record (`J`) captures a playable WebM video, Clean Mode (`H`) hides all UI & cursor.
     - **Shows & Community Panel:** Built-in & saved shows load cleanly, Favorites pin to top, Save As / Update / Export JSON / Import JSON / Factory Reset work, Community tab renders in a roomy multi-column grid.
     - **5-Tab Studio Inspector:**
       - `Fleet`: Start Mode, Car Count, Drive Mode, Garage button, FleetPicker, PackBuilder all work cleanly.
       - `Track`: Seed Lock/Copy/Paste/Replay, Course Presets, Custom Track Sliders (verify smooth debounced rebuild — no drag freeze!), Lanes, Rail Height (debounced!), Rail Vault Threshold, Clear Plastic toggles.
       - `Physics`: Hop/Bump/Boost nudge bar, Quick Physics Styles, all 3 slider groups.
       - `Look`: Day/Sunset/Night, Visual Themes, Scene Colors (drag Track Color picker continuously — verify smooth FPS and no memory spike!), Brightness, Sunlight (test 2.2 → 3.2 range on cars), Sky & Shadow Fill (verify cars brighten/darken!), Reflections, Metallic/Roughness/Clearcoat, Clear Track Opacity, Glow/Bloom, Sound Pack, Emergency Lights & Siren Mode (press `S` — verify single clean pulse without overwriting Siren Mode!), Graphics Quality.
       - `Camera`: 7 Camera Modes, Custom Rig (Anchor, Motion, X/Y/Z Axes, Quick Angles, FOV, Look-Ahead, Orbit Speed), Recorder/Framing card.
     - **TV & Devices Modal:** Send to TV, Pair Remote QR modal, TV Auto-Variety, Auto-Hide HUD, Android TV APK Download Card all render and function.
     - **Garage Drawer:** Opens 1-click from Toolbar even in Auto mode; all 7 chassis, all 7 liveries, and Window Tint swatches visibly update the car in 3D!

3. **Mobile Sanity Check (`390×844` responsive viewport):**
   - Confirm Top Toolbar collapses cleanly without wrapping into multiple cluttered rows.
   - Confirm `ShowsPanel`, `StudioInspector`, `TvDevicesModal`, and `GarageDrawer` are usable and scrollable on mobile.

4. **Phone Remote Exclusion Check:**
   - Open `/?remote=TEST` and confirm in DevTools Network tab that `playhouse.js` / `.wasm` / `.pck` are NEVER requested.

5. **Android TV APK Build Verification (since `T03` touched `tv-godot/`):**
   - If Docker is available locally, run `./docker/godot-android/build-apk.sh` to verify the native Mobile Vulkan APK still builds cleanly.

## Acceptance Criteria

- All desktop & mobile QA checks pass with zero console errors or WebGL errors.
- Debounced sliders, Track Color picker VRAM cap, car ambient/sunlight lighting, Garage window tint, and single-fire siren pulse are all visually confirmed.
- `/?remote=TEST` loads zero Godot WASM assets.
- `npm run lint`, `npm test`, `npm run build`, and Godot tests are all green.
