# Unified Godot Host UI & React-Studio Retirement

## Vision & Confirmed Decisions

1. **Single Unified Host UI Inside Godot (`tv-godot/src/ui/`):**
   - One native Godot 4.4 UI powers **Linux PC Host**, **Web Host (`/?play`)**, **Android Standalone Host**, and future **Windows/Android Streaming Hosts** identically — eliminating the React Studio and JS/WS bridge duplication completely.
   - **Hybrid 10-Foot + Pointer Ergonomics:** Every screen is designed from day one for D-pad/gamepad (clear focus rings, scroll-into-view, wrap rules, Back-stack navigation), touch (large chunky hit targets + optional on-screen manual drive pads), and mouse/keyboard (hover, drag orbit, shortcuts).
2. **Bright Playful Toybox Aesthetic:**
   - High-brightness chunky colorful cards aimed primarily at young kids, with thick toy borders, tactile offset shadows, crisp high-contrast ink over bright or dark 3D worlds, bundled permissive OFL rounded font (`Nunito` / `Fredoka`), crisp SVG icons, and procedural visual card art (stage/sky gradients, car paint silhouettes, track curves, event emblems) driven by one shared `ToyboxTheme`.
3. **Two-Tier Depth (Simple Default + Deep Design Studio):**
   - **Default Simple Mode ("Live 3D + Toybox Deck"):** Boots directly into live fullscreen 3D with a clean playful floating Play HUD (auto-hides on idle when Clean TV View is on). Tapping **Pick & Play** opens a bright big-card category deck with 6 clearly separated visual groups: **Scenes**, **Events**, **Worlds**, **Car Packs**, **Tracks**, and **Look & Feel** — plus a giant **Surprise Mix** button. Every tap updates the live 3D simulation immediately.
   - **Deep "Design Studio" Mode:** Live-preview side drawer exposing all 4 Pillars (**Stage & Look**, **Event & Finale**, **Toy Box** with custom track piece sliders & car count, **Camera & Drive** with custom camera axes), per-pillar **Roll & Lock**, **Seed Lock / Replay**, **Save / Export / Publish Scene**, and direct **3D Garage** entry.
   - **Settings-Gated Advanced Tuning Lab:** Raw physics calibration sliders, visual/shader/material overrides, and **Nudge Pack** actions live as a 5th tab inside **Design Studio**, hidden by default and unlocked via an explicit Settings toggle (**Unlock Advanced Tuning Lab**) so kids cannot accidentally scramble physics while playing.
4. **Native 3D Garage Showroom & Unified Settings:**
   - **3D Garage:** Reachable from both **Car Packs ("Customize Pack")** and **Design Studio**. Full spinning turntable, up to 16 slots, Body/Paint/Livery, Wheels/Emergency Gear + Test Siren, catalog-driven AI Roles, Roll Look, and Pack Save / Save As / Community Publish.
   - **Unified Settings Panel:** Display & Performance (Quality Tier, FPS Cap, Pin FPS, Perf Profiler), Streaming & Pairing (Linux PC Host NVENC/VA-API stream toggle, `1080p60`/`720p60`/`Auto` preset, live encoder/viewer stats, QR Phone Remote pairing), Interface (Auto-Hide HUD, Auto-Variety, Touch Drive Controls, Unlock Advanced Tuning Lab), and Library & Reset (JSON Import/Export, Reset to Factory).
5. **Unified Godot Persistence & Full Cloud/Community Parity:**
   - **`UserLibraryStore` (`user://`):** Persists custom Scenes, custom Car Packs, Favorites, and expanded `DevicePrefs` identically across Linux PC, Android, and Web WASM (IndexedDB), plus JSON import/export.
   - **Community Scenes & Community Car Packs in Godot:** Full browse + publish + like parity ported to `tv-godot/src/cloud/` using the existing `FirebaseRestClient` (with `runtime_config.json` injected cleanly in Web, Linux PC, and Android builds).
6. **Aggressive Tech-Stack Simplification (Ultra-Thin Web Portal):**
   - Retire the entire React Studio (`src/ui/{workshop,garage,scenes,hud,menus,navigation}` and studio-only controls/settings), JS↔Godot Studio bridge (`godotBridge.ts`, `useGodotBridgeSync.ts`, `tv-godot/src/web/web_bridge*.gd`), local WS Studio bridge (`wsBridgeClient.ts`, `tv-godot/src/web/ws_bridge_server.gd`), Web-as-Host canvas streaming (`useLanStreamHost.ts`, Vite `/__stream` relay), `useViewportRecorder.ts`, and duplicated TS `src/rendering/` & `src/app/` layers.
   - Root Web app (`/`) becomes a crisp, Toybox-styled **Thin Static Portal** with 4 cards: **Play in Browser (`/?play`)**, **Watch Stream (`/?watch`)**, **Phone Remote (`/?remote`)**, and **Install Software** — with zero Godot WASM downloaded unless the user enters `/?play`.
   - **Deferred Follow-Up (Out of Scope Here):** Direct offline LAN pairing for Phone Remote (`/?remote`) to Linux PC Host without Firebase (remains Firestore-backed in Phase 2).

## Location & Model-Tier Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  3  |   9   |     2      | **14** |
|  LOCAL   |  0  |   1   |     0      | **1** |

---

## Phase 1: Toybox UI Foundation, Persistence & Cloud Parity (Godot)

### Wave 1.1: Toybox Visual System, `user://` Library & Cloud Community Parity

- [T-01] Bundle Bright Toybox font, SVG icons & shared `ToyboxTheme` primitives - **[CLOUD] [flash_lite]**
  Create the shared bright-playful visual foundation in `tv-godot/`:
  - Bundle permissive OFL rounded UI font weights (e.g. `Nunito-SemiBold.ttf`, `Nunito-Bold.ttf`, `Nunito-ExtraBold.ttf` under `tv-godot/assets/fonts/`, keeping total size compact `< 300 KB`) and crisp monochrome/duotone SVG UI icons under `tv-godot/assets/icons/` (`play`, `pause`, `next`, `shuffle`, `camera`, `siren`, `drive`, `garage`, `studio`, `settings`, `star`, `dice`, `lock`, `unlock`, `globe`, `tv`, `download`, `upload`, `trash`, `plus`, `close`, `back`, `sliders`, `wifi`, `check`).
  - Create `tv-godot/src/ui/theme/toybox_theme.gd` defining the Bright Playful Toybox palette (warm cream/sky cards `#FFFDF7` / `#F0F7FF`, thick `3px–4px` borders, solid tactile bottom bevel shadows, high-contrast ink `#18243A`, vibrant toy accents: Toy Red `#FF4D5E`, Sunshine `#FFC933`, Sky `#29A8FF`, Mint `#2ECC71`, Grape `#9B5DE5`, Tangerine `#FF8A2B`, plus high-visibility golden focus rings `#FFD43B` for 10-foot D-pad/gamepad legibility) and generating a shared `Theme` resource.
  - Create `tv-godot/src/ui/theme/toybox_widgets.gd` with reusable, hybrid pointer+D-pad primitives: `ToyButton`, `ToyCard`, `ToyChip`, `ToySliderRow`, `ToyToggleRow`, `ToyToast`, and `FocusHelper` (focus wrapping, scroll-container auto-scroll on focus, Back-stack helpers).

- [T-02] Implement unified Godot `UserLibraryStore` (`user://`) & expand `DevicePrefs` - **[CLOUD] [flash]**
  Create `tv-godot/src/app/user_library_store.gd` (`RefCounted`, injectable root directory for headless tests, backed by `user://` on Linux PC, Android, and Web WASM IndexedDB):
  - Persist and manage `user_scenes.json` (save, update, rename, duplicate, delete, list; sanitized via `SceneLoader` while preserving unknown JSON fields), `car_packs.json` (`SavedCarPack` CRUD with up to 16 normalized `CustomFleetSlot` entries), and `favorites.json` (favorite scene IDs).
  - Add pure JSON import/export helpers (`export_scene_json`, `import_scene_json`, `export_pack_json`, `import_pack_json`) with friendly validation errors.
  - Expand `tv-godot/src/app/device_prefs.gd` to persist `fpsCap` (`30`/`60`/`0`), `pinFps` (`bool`), `autoHideHud` (`bool`), `autoVariety` (`bool`), `touchDriveMode` (`"auto"`/`"on"`/`"off"`), `advancedTuningUnlocked` (`bool`, default `false`), `lastSceneId` (`String`), and `streamPreset` (`"1080p60"`/`"720p60"`/`"auto"`), and enable `user://` persistence on Web WASM builds (keeping headless tests in-memory/temp).
  - Add headless unit tests in `tv-godot/tests/test_user_library_store.gd` and update existing `device_prefs` tests.

- [T-03] Extend `FirebaseRestClient` & port Community Scenes + Car Packs to Godot - **[CLOUD] [flash]**
  Bring full Community browse/publish/like parity into `tv-godot/src/cloud/`:
  - Extend `tv-godot/src/cloud/firebase_rest_client.gd` with generic Firestore REST helpers (`list_collection`, `get_document`, `create_document`, `patch_document`, `delete_document`) and Firestore Value encode/decode utilities matching `src/cloud/firestoreRest.ts`.
  - Create `tv-godot/src/cloud/community_scenes_client.gd` (`community_scenes` collection: query with search/tag/sort by newest or likes, fetch by ID, publish scene, like toggle, local cache in `user://community_scenes_cache.json`).
  - Create `tv-godot/src/cloud/community_packs_client.gd` (`community_packs` collection: query with search/tag/sort, publish pack with sanitized `slots`, delete own pack, like toggle, local cache in `user://community_packs_cache.json`).
  - Update `docker/godot-android/build-web.sh`, `docker/godot-android/build-linux-host.sh`, `.github/workflows/deploy.yml`, and `.github/workflows/build-pc-host.yml` so `tv-godot/assets/config/runtime_config.json` is populated from `PLAYHOUSE_FIREBASE_*` / `VITE_FIREBASE_*` env vars (matching `build-apk.sh`), enabling Community & Phone Remote across all Host builds.
  - Add mock-transport headless unit tests in `tv-godot/tests/test_community_clients.gd`.

### Wave 1.2: Host UI Shell, Play HUD & Default Simple Mode ("Toybox Deck")

- [T-04] Build `HostUiShell` coordinator, Toybox Live `PlayHud`, Touch Drive & Results Banner - **[CLOUD] [flash]**
  Create the top-level UI shell under `tv-godot/src/ui/host/`:
  - `host_ui_shell.gd`: manages active UI surface (`PLAY`, `TOYBOX_DECK`, `DESIGN_STUDIO`, `GARAGE`, `SETTINGS`, `QR_PAIRING`), clean Escape/B/Android-Back stack, toast notifications, D-pad wake behavior, and clean signal dispatch to `ShowDirector` / `StreamHostController` / `TvPerfScaler` (never mutating simulation state directly from UI controls).
  - `play_hud.gd`: Bright Playful Toybox floating HUD over live 3D:
    - Top-left: cheerful **Show Pill** (Scene title, stage/cars/time chips, favorite star, Paused tag).
    - Top-right: **Status Strip** (optional pinned FPS badge, PC Host Stream status pill when native extension active, Phone Remote pill, chunky **Settings** button).
    - Bottom **Toybox Action Bar** (auto-hides on idle when Auto-Hide HUD is enabled; wakes on pointer move, tap, or D-pad press): big chunky **Pick & Play** button, **Design Studio** button, plus live shortcuts (**Play/Pause**, **Next**, **Shuffle**, **Camera**, **Speed**, **Drive**, and conditional **Siren**).
    - Event telemetry pill (laps/catches/survivors) and non-blocking `results_banner.gd` (Replay / Shuffle / Next).
  - `touch_drive_overlay.gd`: compact chunky on-screen Left/Right steer, Gas/Brake, and Air-Pitch buttons shown automatically when `DriveMode != "auto"` on touch devices (or forced via `touchDriveMode`).

- [T-05] Build procedural `CardArtBadge` & Toybox Deck — Scenes, Events & Worlds tabs - **[CLOUD] [flash]**
  Create the visual card art renderer and the first 3 Default Simple Mode tabs under `tv-godot/src/ui/host/`:
  - `card_art_badge.gd`: crisp `CanvasItem` procedural artwork for cards (sky/ocean/time gradients for Worlds & Look Themes, colored car-pack silhouettes using actual fleet paint hexes, stylized track curves/loops/jumps for Track Styles, bold event/finale emblems) so young kids can pick purely visually.
  - `toybox_deck.gd`: bright chunky big-card overlay shell with 6 clearly separated category tabs (**Scenes**, **Events**, **Worlds**, **Car Packs**, **Tracks**, **Look & Feel**), giant **Surprise Mix!** dice button, and close/back button.
  - `deck_scenes_tab.gd`: Vibe filter chips (`All`, `My Scenes`, `Favorites`, `Police`, `Stunts`, `Water`, `Night`, `Chill`, `Community`), big visual `ToyCard` grid, favorite star, delete user scene, Community search/sort/like/play, and "Customize in Studio" button.
  - `deck_events_tab.gd`: Big-card grid for **Event Types** + compatible **Finales** (highlighting compatibility from `SceneCatalogLoader`).
  - `deck_worlds_tab.gd`: Big-card grid for **Stages / Locations** + chunky 3-way **Time of Day** selector (`Day`, `Sunset`, `Night`).
  Every card tap applies live to `ShowDirector` immediately.

- [T-06] Build Toybox Deck — Car Packs, Tracks & Look & Feel tabs - **[CLOUD] [flash]**
  Complete the remaining 3 Default Simple Mode category tabs under `tv-godot/src/ui/host/`:
  - `deck_packs_tab.gd`: Separated sections/chips for **Built-in Packs**, **My Saved Packs**, and **Community Packs** (browse/like/save/play), big visual cards showing car paint palettes + prominent **"Customize in 3D Garage"** CTA + quick **Car Count** stepper (clamped to `RenderQualityProfile.max_active_cars`).
  - `deck_tracks_tab.gd`: Big visual cards for **Track Styles** + chunky bucket chips for **Length**, **Width**, and **Elevation** + instant **Shuffle Track** button.
  - `deck_look_tab.gd`: Big visual cards for **Look Themes** (showing live sky/track/ocean swatches), **Physics Profiles**, and **Sound Packs** (read dynamically from `scene-catalog.json` so future audio changes propagate automatically).

---

## Phase 2: Deep "Design Studio", 3D Garage & Unified Settings (Godot)

### Wave 2.1: Deep Design Studio Drawer & Settings-Gated Advanced Tuning Lab

- [T-07] Build Deep `DesignStudioDrawer` (4 Pillars, Roll/Lock, Seed Bar & Save/Publish) - **[CLOUD] [pro]**
  Create the deep creator surface under `tv-godot/src/ui/studio/` + pure testable mix helper `tv-godot/src/app/surprise_mix.gd`:
  - `surprise_mix.gd`: pure `RefCounted` port of `src/ui/scenes/surpriseMix.ts` (`apply_surprise_mix`, `roll_pillar`, pillar lock handling) with unit tests in `tv-godot/tests/test_surprise_mix.gd`.
  - `design_studio_drawer.gd`: docked side live-preview drawer leaving the live 3D race visible beside it, with Toybox styling, 4 Pillar tabs (**Stage**, **Event**, **Toy Box**, **Camera**) + conditional 5th **Tuning Lab** tab when `DevicePrefs.advancedTuningUnlocked` is true, per-pillar **Roll** & **Lock** controls, **Seed Bar** (Lock/Unlock, custom seed input, Replay Seed), and **Scene Save Bar** (Save, Save As, Export JSON, Publish to Community via `publish_modal.gd`).
  - `studio_stage_panel.gd`: Stage, Time of Day, Look Theme, and debounced custom track/ocean/sky color pickers (preserving `track_materials.gd` LRU cache discipline).
  - `studio_event_panel.gd`: Event type, event rule config (laps, score target, pursuit/derby params), Finale & finale config.
  - `studio_toybox_panel.gd`: Track style, full **Custom Track Piece Sliders** (slopes, straights, hills, jumps, loops, turns, helixes, narrowings, holes, broken track, length meters, elevation), Car Pack picker + "Open 3D Garage", Car Count, Physics Profile, Playback Speed (`0.25×`–`2.0×`), Sound Pack, Sirens & Emergency Lights.
  - `studio_camera_panel.gd`: Camera Mode, full **Custom Camera Axes** sliders (anchor, motion, side, height, back, FOV, orbit speed, look ahead), Drive Mode & Drive Camera.
  Debounce structural scene rebuilds (150–200 ms) so rapid slider drags stay smooth without rebuild storms.

- [T-08] Build Settings-Gated `StudioTuningLabPanel` (Physics, Visual Shader & Nudge Pack) - **[CLOUD] [flash]**
  Create `tv-godot/src/ui/studio/studio_tuning_lab_panel.gd`:
  - Mounted as the 5th tab of `DesignStudioDrawer` **only when `DevicePrefs.advancedTuningUnlocked == true`** (hidden by default so kids cannot accidentally scramble physics).
  - Organizes raw calibration controls cleanly into collapsible groups:
    - **Physics Calibration** (`gravity`, `carWeight`, `rollingResistance`, `airDrag`, `downforce`, `crestGrip`, `lateralDamping`, `sideSlideScale`, `edgeAvoidance`, `bounceRestitution`, `angularDamping`, `flipPrevention`, `railHeight`, `railVaultThreshold`, `preventFallOffTrack`, `rubberBanding`, `minCarSpeed`, `trackLanes`, `clearTrack`).
    - **Visual & Lighting Calibration** (`visualExposure`, `visualSunIntensity`, `visualAmbientIntensity`, `visualReflection`, `visualCarMetalness`, `visualCarRoughness`, `visualCarClearcoat`, `visualTrackOpacity`, `visualBloom`).
    - **Live Pack Nudge** buttons (`Drop`, `Rail Kick`, `Speed Pulse`) + **Reset Tuning to Profile** button.
  - Dispatches via one canonical debounced `ShowDirector.set_physics_config()` path (no duplicate/overlapping setters).

### Wave 2.2: Native 3D Garage Showroom, Unified Settings & Main Scene Integration

- [T-09] Build Native 3D Garage Showroom UI (`GarageUiOverlay`) - **[CLOUD] [pro]**
  Create `tv-godot/src/ui/garage/` replacing `src/ui/garage/*` directly against `ShowDirector`:
  - `garage_ui_overlay.gd`: drives `ShowDirector.enter_garage()`, `update_garage_car()`, `set_garage_view()`, `pulse_garage_siren()`, and `exit_garage()`, supports mouse/touch drag turntable orbit + scroll/pinch zoom + Prev/Next slot slide transition (`garage_transition_dir`), and renders the **Top Bar** (editable Pack Name, dirty badge, **Save**, **Save As**, **Publish Pack** via `CommunityPacksClient`, **Cancel**, and chunky **Done & Race!**).
  - `garage_roster_strip.gd`: bottom visual strip of up to 16 pack slots showing chassis/paint badge, Driver star indicator, Add (`+`), Duplicate, Delete, and D-pad/pointer slot selection.
  - `garage_editor_panel.gd`: 3 clean Toybox tabs (**Body & Paint**, **Wheels & Gear**, **AI Role**) with car name input, **Roll Look** dice button (catalog-driven concrete look roll), Racers & Specialty chassis grids, paint & accent palettes + custom color pickers, livery picker, wheel picker, emergency gear picker + **Test Siren!** button, and catalog-driven `aiRoles[]` selector.

- [T-10] Build Unified `SettingsModalOverlay` (Display, Streaming & Pairing, Interface, Library) - **[CLOUD] [flash]**
  Create `tv-godot/src/ui/settings/` replacing legacy settings & QR overlays:
  - `settings_modal_overlay.gd`: Toybox 4-tab Settings modal:
    1. `settings_display_tab.gd`: Quality Tier (`Auto`, `Ultra GPU`, `High`, `Medium`, `TV Low`), FPS Cap (`30`, `60`, `Uncapped`), **Pin FPS** toggle, **Perf Profiler Overlay** toggle (wired to existing `PerfProfilerOverlay` / `TvPerfScaler`), and live GPU/renderer readout.
    2. `settings_streaming_tab.gd`:
       - **Native Host GPU Streaming** (shown when `StreamHostController.is_extension_available()`): Start/Stop Stream toggle, Quality Preset (`1080p60` / `720p60` / `Auto`), live encoder/viewer stats card (LAN IP:Port, encoder e.g. `h264_nvenc`, viewer IP, FPS, bitrate, RTT, dropped frames), and Receiver URL / QR shortcut.
       - **Phone Remote Pairing**: room code + procedural QR matrix (reusing `tv-godot/src/ui/qr_matrix.gd`), connected indicator, regenerate code button, and `UpdateChecker` status badge.
    3. `settings_interface_tab.gd`: **Auto-Hide Play HUD (Clean TV View)**, **Auto-Variety**, **Touch Drive Controls** (`Auto` / `Always On` / `Off`), and **Unlock Advanced Tuning Lab** toggle (clearly labeled for power users/parents).
    4. `settings_library_tab.gd`: JSON Import/Export for custom Scenes & Car Packs (clipboard paste/copy + native file dialog where supported), Clear Community Cache, and **Reset to Factory Defaults** (with confirmation).

- [T-11] Wire `HostUiShell` into `tv-godot/src/main.gd` & remove legacy Godot TV overlays - **[CLOUD] [flash]**
  Complete Godot runtime wiring:
  - Mount `HostUiShell` in `tv-godot/src/main.gd` as the single Host UI across Linux PC Host, Android Standalone Host, and Web Host (always active — remove `_embedded_mode` UI suppression).
  - Connect `UserLibraryStore`, `DevicePrefs`, `CommunityScenesClient`, `CommunityPacksClient`, `ShowDirector`, `TvPerfScaler`, `PerfProfilerOverlay`, `RemoteReceiver`, `UpdateChecker`, and `StreamHostController` to `HostUiShell`.
  - Remove the duplicate standalone CanvasLayer status pill from `tv-godot/src/stream/stream_host_controller.gd` (expose stats/status cleanly via signals/methods consumed by `PlayHud` & `SettingsStreamingTab`).
  - Delete superseded legacy Godot UI overlays: `tv-godot/src/ui/presentation_hud.gd`, `tv-godot/src/ui/scene_picker_overlay.gd`, `tv-godot/src/ui/qr_overlay.gd`, `tv-godot/src/ui/scene_card.gd` (and `.uid` files), keeping `qr_matrix.gd`, `perf_profiler_overlay.gd`, `perf_profiler_stats.gd`, and `tv_perf_scaler.gd`.
  - Add headless UI smoke test `tv-godot/tests/test_host_ui_smoke.gd` verifying full mode transitions (`PLAY` → `TOYBOX_DECK` → `DESIGN_STUDIO` → `GARAGE` → `SETTINGS`), Advanced Tuning Lab gating, and library save/load with zero `SCRIPT ERROR` / `Parse Error`.

---

## Phase 3: Ultra-Thin Web Portal, Bridge Retirement & Relic Sweep

### Wave 3.1: Ultra-Thin Static Web Portal (`src/`) & Legacy Retirement

- [T-12] Build Ultra-Thin Static Web Portal (`/`) & Bridge-Free Web Host Launcher (`/?play`) - **[CLOUD] [flash]**
  Slim `src/` down to a fast, Toybox-styled static entry portal:
  - Create `src/ui/portal/PortalHomeView.tsx` (matching the Bright Playful Toybox aesthetic): 4 clear cards — **Play in Browser (Web Host)** (`/?play`), **Watch Stream (Web Receiver)** (`/?watch`), **Phone Remote** (`/?remote`), and **Install Software** (`/?install` or modal view using `InstallSoftwareSection.tsx`, keeping PWA install).
  - Create `src/godot/WebHostCanvas.tsx`: lazy-loaded fullscreen wrapper around `godotWasmLoader.ts` booting `public/godot/playhouse.js` with zero React Studio UI and zero `window.PlayhouseGodot` command bridge (clean loading progress splash, WebGL/error fallback, and back-to-portal escape on error).
  - Refactor `src/App.tsx` into a minimal route dispatcher (`/`, `/?play`, `/?watch`, `/?remote`, `/?install`) guaranteeing that `/`, `/?watch`, `/?remote`, and `/?install` NEVER import `WebHostCanvas` or download Godot WASM/PCK assets.

- [T-13] Retire React Studio, JS↔Godot & WS Bridges, Web-as-Host Streaming & Duplicated TS Layers - **[CLOUD] [pro]**
  Execute the full architectural retirement cleanly in one verified pass:
  - **Godot bridge removal:** Delete `tv-godot/src/web/web_bridge.gd`, `tv-godot/src/web/web_bridge_controller.gd`, `tv-godot/src/web/ws_bridge_server.gd` (and `.uid`s), `tv-godot/tests/test_web_bridge.gd`; remove `_web_bridge_ctrl` and `_ws_bridge_server` from `tv-godot/src/main.gd` and `wsPort` server setup from `tv-godot/src/stream/stream_host_controller.gd`.
  - **React Studio & bridge removal:** Delete `src/godot/{godotBridge.ts,godotBridge.test.ts,GodotViewport.tsx,useGodotBridgeSync.ts,wsBridgeClient.ts,wsBridgeClient.test.ts,devAudioHotSwap.ts}`, `src/ui/{workshop,garage,scenes,hud,menus,navigation}/`, `src/ui/stream/LanStreamHostCard.tsx`, `src/ui/remote/{SendToTvModal.tsx,TvPairModal.tsx,qrSvg.ts}` (if unused by Remote/Portal), `src/ui/community/{PublishShowModal.tsx,PublishPackModal.tsx}`, unused `src/ui/controls/*` and `src/ui/settings/*` (retaining `InstallSoftwareSection.tsx`, `softwareDownloads.ts`, `PWAInstallButton.tsx`, `ErrorBoundary.tsx`, `chunkRecovery.ts`), `src/app/`, and `src/rendering/`.
  - **Trim Web-as-Host streaming & Vite `/__stream`:** Strip host-side WebRTC/canvas streaming from `src/cloud/lanStream.ts` (keeping the lean Web Receiver `createLanStreamViewer` path for direct native Host HTTP + optional Firestore signaling), remove Vite `/__stream` middleware from `vite.config.ts` (retaining `godotGzipStaticPlugin` for local Web Host preview).
  - **Trim `src/entities/` & `src/storage/`:** Keep only the minimal types, catalog/scene helpers, and tests still required by `RemoteControllerView` (`/?remote`) and `StreamReceiverView` (`/?watch`), removing dead Studio-only storage/entity code.
  - **Contracts:** Retire `contracts/web-bridge.md` (update `contracts/README.md`) and update `contracts/stream-protocol.md` to mark the Phase 1 temporary WS Studio bridge retired.
  - Verify `npm run lint`, `npm test`, `npm run build`, `./docker/godot-android/run-tests.sh`, and `./docker/godot-android/build-web.sh` all pass with zero warnings/errors.

### Wave 3.2: Real-Hardware Live Verification & Phase 2 Relic Sweep

- [T-14] Live Cross-Platform Verification: Linux PC Host, Web Portal/Host & Receiver - **[LOCAL] [flash]**
  Build Linux PC Host (`build-linux-host.sh`), Web export (`build-web.sh` + `npm run build`), and Android Standalone APK (`build-apk.sh`) via Docker and verify live on real hardware:
  1. **Linux PC Host** (mouse/keyboard + gamepad): Verify Bright Playful Toybox UI sharpness, Default Toybox Deck (all 6 groups updating 3D live), Design Studio 4 pillars + Roll/Lock + Save Scene, Settings-gated Advanced Tuning Lab (hidden by default, unlocks via toggle), 3D Garage turntable edit/save/publish, Community Scenes/Packs, and NVENC GPU streaming started from Settings → `K07PRO` Android Receiver (`playhouse-receiver.apk`).
  2. **Web Portal & Web Host** (`npm run preview`): Verify `/` Portal loads fast with zero Godot download, `/?play` boots fullscreen Godot WASM with the identical Toybox UI and IndexedDB `user://` persistence across reload, `/?watch` connects directly to the Linux PC Host, and `/?remote` pairs & controls the Host via QR/code.
  3. **Android Standalone APK**: Exercise on device if available; otherwise explicitly mark Android standalone touch/D-pad UI as `unverified` in the final report.

- [T-15] Phase 2 Relic Sweep, Reference Sync & Final Verification - **[CLOUD] [flash_lite]**
  Run a thorough final sweep across `src/`, `tv-godot/`, `contracts/`, `.instructions/`, `AGENTS.md`, `tv-godot/AGENTS.md`, and `docs/`:
  - Remove any remaining dead exports, unused dependencies in `package.json`, stray `.uid` files, or stale references to React Studio, `godotBridge`, `wsBridgeClient`, `web-bridge.md`, `useViewportRecorder`, Vite `/__stream`, or legacy Godot TV overlays.
  - **Pause and ask the user** before deleting any borderline item discovered during the sweep.
  - Sync `AGENTS.md`, `tv-godot/AGENTS.md`, `.instructions/Settings.md`, `.instructions/Extending.md`, `.instructions/Layout.md`, `.instructions/Godot.md`, and `.planning/PLAN-REGISTRY.md`.
  - Pass `npm run lint`, `npm test`, `npm run build`, `./docker/godot-android/run-tests.sh`, and `./docker/godot-android/build-web.sh`.
