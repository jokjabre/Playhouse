# Playhouse PWA Settings Glossary, Performance Audit & UX Redesign

This document is the canonical glossary of every user-facing setting, control, and tool offered in the Playhouse Desktop Web Studio PWA (`src/`). For each feature it records:

- **Current Location(s)** (including duplications across `RaceHud`, `QuickDrawer`, `StudioDrawer`, and `GarageDrawer`)
- **Redesigned Desktop-First Home** (unified 3-surface layout — zero features removed, zero duplication)
- **Type, Range & Default**
- **Performance Impact** (CPU, GPU/WebGL2, memory, and track/pack rebuild cost)
- **Practicality & Sanity Check** (verified end-to-end across `src/` → `src/godot/` → `tv-godot/`)

---

## 1. Executive Summary of the UX Problem

The current PWA splits settings across two competing right-hand drawers (`QuickDrawer.tsx` at 797 lines and `StudioDrawer.tsx` with 5 tabs) plus a minimal top-right `RaceHud`:

1. **Severe crowding in `QuickDrawer`:** 22+ control groups (playback, presets, community, fleets, track styles, custom track sliders, speed, start mode, cars, lanes, lighting, emergency lights, sirens, sound pack, TV toggles, graphics quality, drive mode, garage, send-to-TV, pair remote, studio button, APK download) are stacked in a single 440px scroll column.
2. **Heavy duplication (~50% overlap):** Track style, custom track sliders, track lanes, lighting mode, sound pack, graphics quality, sim speed, save/saved shows, restart/shuffle, and Send to TV appear in **2 to 3 places**.
3. **Underused desktop viewport:** Desktop screens (1280–2560px) have ample horizontal room, yet key desktop workflows (1-click recording, 16:9 / 9:16 framing, Community browsing, Garage access) are buried inside narrow side drawers or hidden behind mode toggles.

---

## 2. Redesigned Desktop-First UX Architecture & Surface Homes

Every existing feature is preserved and placed into a **single canonical home** across three calm, desktop-optimized surfaces (with graceful `< md` mobile collapse):

### 2.1 Where New Settings Go (Placement Rule)
- **Picked from catalog & saved in show** → **Lineup** (Left panel / modal).
- **Hand-tuned (sliders, builders, rigs, seeds) & saved in show** → **Workshop** (Right docked inspector).
- **Device preference, not in preset** → **Settings** (Gear modal / TV & Devices modal).
- **Ribbon** → Live shortcuts only (never the sole home).

```mermaid
flowchart TB
    subgraph Viewport["Full-Screen Godot 4.4 WebGL2 Canvas"]
        HUD["Top Floating Desktop Toolbar (RaceHud)"]
        LEFT["Left Slide-Over / Modal: Shows & Community (Lineup)"]
        RIGHT["Right Docked Inspector (420px): 5 Icon-Rail Tabs (Workshop)"]
        MODALS["Focused Modals: Settings / TV & Devices | Garage | Publish"]
    end

    HUD -->|"Show Badge"| LEFT
    HUD -->|"Inspector Toggle"| RIGHT
    HUD -->|"Settings / TV / Capture / Garage"| MODALS
```

### Surface Breakdown

| Surface | Desktop Layout | Mobile Fallback (`< md`) | Owns |
| :--- | :--- | :--- | :--- |
| **Top Floating Toolbar (`RaceHud`)** | 3-zone bar: **Top-Left** (FPS + Remote Paired inline), **Top-Center** (Show Badge, Play/Pause, Restart, New Track, Speed pill, Lighting pill, Drive Mode + Garage shortcut), **Top-Right** (Camera cycle, Siren cycle, Mute, Record + Capture Popover, Settings / TV & Devices button, Inspector toggle). Auto-hides when Auto-Hide HUD is on. | Collapses center quick-pills into the Inspector / Shows sheet; keeps Show Badge, Shuffle, Camera, Mute, and Menu button. | High-frequency live controls & 1-click launchers |
| **Shows & Community Panel / Lineup (`ShowsPanel`)** | Wide left slide-over (`560px` on desktop) or centered 2-column library with tabs: **Shows** (Built-in + My Saved Shows, Favorites, inline Save/Update, JSON Export/Import, Publish, Factory Reset) and **Community** (`CommunityBrowser` in a multi-column card grid). | Full-screen slide-over sheet. | Preset discovery, management, and community sharing (Lineup) |
| **Desktop Studio Inspector / Workshop (`StudioInspector`)** | Right docked panel (`420px` wide) with a crisp 5-tab icon rail: **Fleet**, **Track**, **Physics**, **Look**, **Camera**. Zero duplicated controls across tabs. | Full-width right drawer (`w-full`). | All deep show configuration & live tuning (Workshop) |
| **Settings & TV / Devices Modal (`TvDevicesModal`)** | Centered compact modal opened from Top-Right Settings / TV button. | Centered responsive sheet. | Device preferences, Pair Phone/PC Remote, Send to TV, TV Auto-Variety, Auto-Hide HUD, Factory Reset, Download Android TV APK |
| **3D Garage Showroom (`GarageDrawer`)** | Dedicated full-viewport 3D turntable workspace (desktop right-docked `400px` panel + floating top bar with camera presets, Day/Night, Test Siren, Done & Race + bottom 1–16 Car Roster strip). Always reachable 1-click from Toolbar & Workshop Fleet tab across all drive modes; exposes all 8 chassis, 7 liveries, emergency gear, and per-setting Fixed / Random / Random Active / Match Lightbar modes plus optional Driver star pin. | Bottom collapsible sheet (`48vh` / `72vh`) with unobstructed top 3D viewport + horizontal car roster pills + `Body / Gear / Tune` tabs. | Unified Custom Pack & car editing (replaces separate User Car) |

---

## 3. Complete Settings & Features Glossary

> **Performance Impact Legend:**
> - **Negligible** — Single uniform/scalar update or UI-only state; 0 frame drop.
> - **Low** — Minor CPU/audio/shader uniform update; < 0.5 ms.
> - **Medium** — Changes GPU fill-rate, post-processing, or physics substep cost continuously per frame.
> - **High (Rebuild)** — Triggers `loadPreset()` full track regeneration + pack respawn in Godot.
> - **High (Bug/Leak)** — Currently causes avoidable hitches or memory leaks due to implementation flaws (see §4).

### 3.1 Playback, Show Lifecycle & Presets

| Setting / Feature | Current Location(s) | New Home | Type / Range / Default | Perf Impact | Practicality & Sanity Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Play / Pause** | `QuickDrawer` header, Key `P` | **Top Toolbar** (center) + Key `P` | `boolean` (default `false`) | Negligible | Practical & essential. Moving to Top Toolbar removes a click. |
| **Restart Show** | `QuickDrawer` header, `StudioDrawer` bar, Key `R` | **Top Toolbar** (center) + Key `R` | Action | High (Rebuild) | Re-runs current seed. Was duplicated in 2 drawers. |
| **New Track (Shuffle)** | `RaceHud`, `QuickDrawer` header, `StudioDrawer` bar, Key `N` | **Top Toolbar** (center) + Key `N` | Action | High (Rebuild) | Clears `lockedSeed` and generates new seed. Was duplicated in 3 places. |
| **Active Show Presets (Built-in & Saved)** | `QuickDrawer` (Sec 1), `StudioDrawer > Show` | **Shows & Community Panel** (Shows tab) | `ShowPreset[]` | High (Rebuild) | Built-ins + user shows + Favorites pinning. Consolidating removes duplicate lists. |
| **Save / Update Current Show** | `QuickDrawer` (Sec 1), `StudioDrawer > Show` | **Shows & Community Panel** (Shows tab) | String name -> `localStorage` | Negligible | Was duplicated in 2 places. Keep both "Save As" and "Update current". |
| **Favorite Preset (Star)** | `QuickDrawer` (Sec 1) | **Shows & Community Panel** (Shows tab) | `string[]` in `localStorage` | Negligible | Pins favorites to top of list. |
| **Delete User Preset** | `QuickDrawer` (Sec 1), `StudioDrawer > Show` | **Shows & Community Panel** (Shows tab) | Action | Negligible | Only shown for non-built-in presets. |
| **Export / Import JSON Preset** | `StudioDrawer > Show` | **Shows & Community Panel** (Shows tab) | `.playhouse.json` file IO | Negligible | Practical power-user feature; validated via `parseShowPresetJson`. |
| **Publish to Community** | `StudioDrawer > Show` | **Shows & Community Panel** (Shows tab) -> `PublishShowModal` | Firestore write | Negligible | Only active when Firebase is configured. |
| **Community Browser** | `QuickDrawer` (Community tab) | **Shows & Community Panel** (Community tab) | Firestore read | Negligible | Much more usable in a wide desktop panel than a 440px drawer. |
| **Reset All to Factory** | `StudioDrawer > Show` | **Shows & Community Panel** (Shows tab footer, 2-step confirm) | Action | High (Rebuild) | Safe 2-step confirmation; keep intact. |
| **Track Seed Display / Lock / Copy / Paste / Replay** | `StudioDrawer > Show` (`SeedLockControl`) | **Inspector > Track** (top card) | `number \| null` | Negligible (Lock/Copy), High (Apply/Replay) | Belongs with Track settings rather than Show presets. |

### 3.2 Fleet, Pack & Start Mode

| Setting / Feature | Current Location(s) | New Home | Type / Range / Default | Perf Impact | Practicality & Sanity Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Car Pack / Fleet Preset** | `QuickDrawer` (Sec 2) | **Inspector > Fleet** | 6 built-ins + `custom` | High (Rebuild) | **Sanity Issue (#8):** `FleetPicker` nests `<span role="button">` inside `<button>` (invalid HTML/a11y). |
| **Custom Pack Builder (1–16 slots)** | `StudioDrawer > Track` (`PackBuilder`) | **Inspector > Fleet** | `CustomFleetSlot[]` (chassis, paint, livery, lightbar, siren) | High (Rebuild) | Was separated from `FleetPicker`! Putting both in **Inspector > Fleet** makes total sense. Uses 1 draw call per unique chassis (`MultiMesh`). |
| **Car Count** | `QuickDrawer` (Sec 3) | **Inspector > Fleet** | `1..16` (default `8`) | **Medium** (linear physics + shadow/fill cost; capped at 8–10 on Godot Performance/Ultra-Low tiers) | Practical. Note: Godot's `RenderQualityProfile` caps `max_active_cars` to 10 (Performance) or 8 (Ultra-Low). |
| **Start Mode (Event)** | `QuickDrawer` (Sec 3) | **Lineup > Event** | `'race'` \| `'show'` \| `'circuit'` \| `'endless'` | High (Rebuild) | Selects the active Event rules, fluid envelope, and optional `ruleConfig` (e.g. `laps`). |

### 3.3 Track & Geometry

| Setting / Feature | Current Location(s) | New Home | Type / Range / Default | Perf Impact | Practicality & Sanity Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Track Style (Course Preset)** | `QuickDrawer` (Sec 3), `StudioDrawer > Track` | **Inspector > Track** | `mixed` \| `hill-jumps` \| `stunts` \| `flow` \| `twisty` \| `highway` \| `custom` | High (Rebuild) | Was duplicated in 2 drawers. Envelope-filtered per active Event. |
| **Custom Track Elements & Geometry** | `QuickDrawer` (Sec 3), `StudioDrawer > Track` | **Inspector > Track** | `slopes, straights, hills, jumps, loops, turns, helixes, boosters` (`0..10`), `lengthMeters` (`120..1000`, `short..marathon`), `elevationProfile` (`any` \| `downhill` \| `rolling` \| `flat`), `oceanJump` (`0..10`) | **High (Rebuild)** | Structural slider commits are debounced (~160ms). |
| **Track Width (Lanes)** | `QuickDrawer` (+/- counter), `StudioDrawer > Track` (slider) | **Inspector > Track** (stepper + slider) | `1..10` (default `2`) | **High (Rebuild)** | Was duplicated in 2 drawers. Also regenerates track texture per lane count. Needs debounce when dragged via slider. |
| **Side Rail Height** | `StudioDrawer > Track` | **Inspector > Track** | `0.25..1.0` (step `0.02`, default `0.62`) | **High (Bug #1)** | **Sanity Issue (#1):** Inside `structuralKey` with **no debounce** — dragging fires up to 37 full track rebuilds! |
| **Rail Vault Threshold** | `StudioDrawer > Track` | **Inspector > Track** | `5..25` (step `0.5`, default `13.2`) | Negligible | Pure physics scalar via `setPhysicsConfig`. |
| **Clear Translucent Plastic (Track Deck / Loops / Side Rails)** | `StudioDrawer > Track` | **Inspector > Track** | 3 booleans (default `true`) | **Medium** (alpha-blended overdraw on WebGL2; Godot forces opaque on Performance/Ultra-Low tiers) | Practical visual toggle. Wired cleanly via `TrackMaterials.set_transparency()`. |

### 3.4 Physics & Tuning

| Setting / Feature | Current Location(s) | New Home | Type / Range / Default | Perf Impact | Practicality & Sanity Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Quick Physics Styles** | `StudioDrawer > Physics` | **Inspector > Physics** | `BUILTIN_PHYSICS_PRESETS` | Low | Batch updates `PhysicsConfig` via `setPhysicsConfig`. |
| **Pack Nudge Actions (Hop / Bump / Boost)** | `StudioDrawer` top action bar | **Inspector > Physics** (top test bar) | `'drop' \| 'rail-kick' \| 'speed-pulse'` | Negligible | Physics testing tools; wasted prime header space across all 5 tabs in `StudioDrawer`. |
| **Show / Simulation Speed (`simSpeed`)** | `QuickDrawer` (3 pills: `0.55× / 0.80× / 1.05×`), `StudioDrawer > Physics` (slider `0.35..1.4×`) | **Top Toolbar** (quick-cycle pill) + **Inspector > Physics** (fine slider) | `0.35..1.4` (default `0.78`) | Negligible | **Sanity Issue (#3):** Changing `simSpeed` currently sends BOTH `setPhysicsConfig` AND `setSimSpeed` back-to-back. |
| **Speed & Playback Sliders** | `StudioDrawer > Physics` | **Inspector > Physics** | `gravity` (`6..32`), `boosterStrength` (`0.5..1.6`), `minCarSpeed` (`0..18`), `rubberBanding` (`0..1`) | Negligible | Pure physics scalars, all wired in `tv-godot/src/core/physics/`. |
| **Mass & Bounce Sliders** | `StudioDrawer > Physics` | **Inspector > Physics** | `carWeight` (`0.5..2.0`), `rollingResistance` (`0.1..2.5`), `airDrag` (`0.1..2.5`), `bounceRestitution` (`0.05..0.85`), `angularDamping` (`0.1..2.5`) | Negligible | Pure physics scalars, all wired. |
| **Grip & Stability Sliders** | `StudioDrawer > Physics` | **Inspector > Physics** | `flipPrevention` (`0..1`), `sideSlideScale` (`0..1`), `edgeAvoidance` (`0..1.5`), `lateralDamping` (`0.2..3.0`), `downforce` (`0..2.5`), `crestGrip` (`0..25`) | Negligible | Pure physics scalars, all wired. |

### 3.5 Lighting, Visuals, Audio & Quality

| Setting / Feature | Current Location(s) | New Home | Type / Range / Default | Perf Impact | Practicality & Sanity Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Time of Day (Lighting Mode)** | `QuickDrawer` (Sec 4), `StudioDrawer > Visuals` | **Top Toolbar** (quick-cycle pill) + **Inspector > Look** | `'day' \| 'sunset' \| 'night'` | Low (Night/Sunset activate bloom glow on High tier) | **Sanity Issue (#3 & #8):** Duplicated `applyLightingModePatch` / `applyLightingTheme` helpers + double bridge send (`setPhysicsConfig` + `setLightingMode`). |
| **Visual Themes + Reset** | `StudioDrawer > Visuals` (`VisualsControl`) | **Inspector > Look** | `BUILTIN_SECTION_PRESETS.visuals` | Low | Quick visual look presets. |
| **Scene Colors (Track / Ocean / Sky)** | `StudioDrawer > Visuals` (`VisualsControl`) | **Inspector > Look** | 3 hex swatch rows + native `<input type="color">` | **High (Bug #2)** | **Sanity Issue (#2):** Dragging Track Color picker invokes `_repaint_track_texture()` at 60 Hz AND leaks every hex permanently into unbounded static `_track_tex_cache` in `track_materials.gd`! |
| **Brightness (`visualExposure`)** | `StudioDrawer > Visuals` | **Inspector > Look** | `0.7..1.8` (default `1.0`) | Negligible | Wired to `env.tonemap_exposure`. |
| **Sunlight (`visualSunIntensity`)** | `StudioDrawer > Visuals` | **Inspector > Look** | `0.6..3.2` (default `1.55`) | Negligible | **Sanity Issue (#6):** `car_materials.gd` clamps `sun_int` at `2.2` even though UI allows `3.2`. |
| **Sky & Shadow Fill (`visualAmbientIntensity`)** | `StudioDrawer > Visuals` | **Inspector > Look** | `0.5..2.2` (default `1.5`) | Negligible | **Sanity Issue (#6):** `car_materials.gd` line 78 **completely ignores** `cfg.visual_ambient_intensity`! Only track/world ambient changes, not cars, despite the UI hint saying "brightens shaded sides of cars". |
| **Reflections (`visualReflection`)** | `StudioDrawer > Visuals` | **Inspector > Look** | `0.0..1.5` (default `0.4`) | Negligible | Wired to ocean shader `reflect_strength` & track `metallic_specular`. |
| **Car Paint Metallic / Roughness / Clearcoat** | `StudioDrawer > Visuals` | **Inspector > Look** | Metallic `0..0.85`, Roughness `0.12..0.85`, Clearcoat `0..1.0` | Negligible (unshaded MatCap shader uniforms) | Wired to `car_paint.gdshader` uniforms via `CarMaterials.sync_stylized_shader_materials`. |
| **Clear Track Opacity (`visualTrackOpacity`)** | `StudioDrawer > Visuals` | **Inspector > Look** | `0.15..0.85` (default `0.42`) | Negligible | Only visually visible when Clear Plastic is on. |
| **Glow / Bloom (`visualBloom`)** | `StudioDrawer > Visuals` | **Inspector > Look** | `0.0..0.6` (default `0.0`) | **Medium** (multi-pass blur when `> 0.01` on High tier; bypassed on Medium/Low) | Wired to `env.glow_intensity` / `env.glow_bloom`. |
| **Graphics Quality (`tv-low / medium / high / auto`)** | `QuickDrawer` (Sec 4), `StudioDrawer > Visuals` | **Inspector > Look** | `'tv-low' \| 'medium' \| 'high'` + Auto button | **High (Positive — controls perf)** | Controls canvas DPR + Godot `RenderQualityProfile` (render scale, MSAA, shadows, glow, opaque track, physics Hz, max cars). **Sanity Issue (#8):** `src/rendering/graphicsProfile.ts` still carries ~12 dead Three.js fields. |
| **Sound Pack** | `QuickDrawer` (Sec 4), `StudioDrawer > Visuals` | **Inspector > Look** (Audio & Sirens section) | `'plastic-toy' \| 'diecast-metal' \| 'real-cars'` | Low | Was duplicated in 2 drawers. |
| **Mute Audio** | `RaceHud`, Key `M` | **Top Toolbar** (right) + Key `M` | `boolean` | Negligible | Works cleanly. |
| **Emergency Lights Toggle** | `QuickDrawer` (Sec 4) | **Inspector > Look** (Audio & Sirens section) | `boolean` (default `true`) | Negligible (1-draw-call `MultiMesh` lightbars) | Practical; show subtle note if active fleet has no emergency vehicles. |
| **Siren Mode (`off / smart / continuous`) + Pulse (`S`)** | `RaceHud` (cycle), `QuickDrawer` (Sec 4), Key `S` | **Top Toolbar** (cycle when emergency fleet active) + **Inspector > Look** + Key `S` | `'off' \| 'smart' \| 'continuous'` | Negligible | **Sanity Issue (#4):** Pressing `S` fires `pulseSiren()` **twice** and mutates `activeShow.sirenMode` for 4.5s, conflicting with Godot's 2.5s pulse timer! |

### 3.6 Camera & Recording / Capture

| Setting / Feature | Current Location(s) | New Home | Type / Range / Default | Perf Impact | Practicality & Sanity Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Camera Mode (7 modes)** | `RaceHud` (cycle), `StudioDrawer > Camera` (7 buttons), Keys `1–7` & `C` | **Top Toolbar** (cycle/quick-pick) + **Inspector > Camera** + Keys `1–7`, `C` | `'auto'` (Mixed Director) \| `'tv'` \| `'chase'` \| `'front'` \| `'flyby'` \| `'hood'` \| `'custom'` | Negligible | All 7 modes wired; `auto` uses feature-aware track lookahead and event shot-weight biases. Note: legacy `PhysicsConfig.cameraSide/Height/Back` are dead fields superseded by `customCamera`. |
| **Custom Camera Rig (Anchor, Motion, X/Y/Z Axes + Quick Angles, FOV, Look-Ahead, Orbit Speed, Reset)** | `StudioDrawer > Camera` | **Inspector > Camera** | `CustomCameraRig` | Negligible | All fields wired via `setCustomCamera`. Drag-orbit & wheel-zoom on canvas work smoothly. |
| **Viewport Framing (`Fill / 16:9 / 9:16`)** | `StudioDrawer` `RecorderBar` | **Top Toolbar > Capture Popover** + **Inspector > Camera** | `'fill' \| '16:9' \| '9:16'` | Low (resizes canvas backing buffer) | Essential for desktop YouTube/Shorts recording; previously buried in `StudioDrawer`. |
| **Clean Recording Mode (`H`)** | `StudioDrawer` `RecorderBar`, Key `H` | **Top Toolbar > Capture Popover** + **Inspector > Camera** + Key `H` | `boolean` | Negligible | Hides all chrome + cursor for OBS/in-app capture. |
| **Record Viewport Video (`J`)** | `StudioDrawer` `RecorderBar`, Key `J` | **Top Toolbar** (1-click Record button + Capture Popover) + **Inspector > Camera** + Key `J` | `MediaRecorder` 60 FPS WebM | **Medium–High** (real-time video encoding on CPU/GPU) | Moving to Top Toolbar makes desktop video capture 1-click accessible. |

### 3.7 Driving, Garage & TV / Remote / App

| Setting / Feature | Current Location(s) | New Home | Type / Range / Default | Perf Impact | Practicality & Sanity Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Driving Mode (`Auto / Simple / Expert`)** | `HudRibbon`, `LineupDrawer` (`NowPlayingTab`) | **Top Toolbar** (center quick-toggle) + **Lineup > Now Playing** | `'auto' \| 'simple' \| 'expert'` | Negligible | Manual driving (`Simple` / `Expert`) drives a random car from the active pack by default, or the car pinned with the **Driver** star in Garage. |
| **3D Garage Showroom (Edit Pack & Cars)** | `HudRibbon` (always visible), `Workshop > Cars` (`FleetTab` / `PackBuilder`), `Lineup > Fleet` | **Full-Viewport 3D Garage Showroom** (`GarageDrawer`) | `CustomFleetSlot[]` (1–16 cars; Chassis, Paint, Accent, Window Tint, Sunroof, Livery, Wheels, Lightbar, Siren, Mass/Grip/Aero biases, per-setting `fieldModes`, `isDriver` pin) | Low (hard scene-swap to 3-draw-call `GarageShowroom`; fresh race rebuild on exit) | Unified with Custom Pack (separate User Car removed). Supports interactive drag-orbit, wheel/pinch zoom, 4 camera presets, Day/Night lighting, Test Siren, Preview Roll, and per-car window tint parity (`tint_bucket` LUT in races + `exact_window_tint` in Showroom). |
| **Send to TV** | `QuickDrawer` (Sec 5), `StudioDrawer` header, `StudioDrawer > Show` (3 places!) | **TV & Devices Modal** (+ optional subtle badge when TV code saved) | Firestore command push | Negligible | Was in 3 places! Single logical home in `TvDevicesModal`. |
| **Pair Phone / PC Remote** | `QuickDrawer` (Sec 5) -> `TvPairModal` | **TV & Devices Modal** | Firestore room session + QR code | Negligible | Consolidates with Send to TV. |
| **TV Auto-Variety** | `QuickDrawer` (Sec 4) | **TV & Devices Modal** | `boolean` | Negligible | Rotates shows between endless rounds. |
| **Auto-Hide HUD (`cleanTvView`)** | `QuickDrawer` (Sec 4) | **TV & Devices Modal** | `boolean` (default `true`) | Negligible | Fades toolbar after 5s of mouse inactivity. |
| **Android TV APK Download (`TvAppDownloadCard`)** | `QuickDrawer` (Sec 5 footer) | **TV & Devices Modal** | External APK link | Negligible | Cluttered the bottom of `QuickDrawer`; belongs with TV tools. |
| **FPS Counter & Debug Diagnostics (`?debug=1`)** | `FpsCounter` (`top-3 left-3`) | **Top-Left Status Cluster** (inline with Remote Paired badge) | Read-only overlay (500ms interval) | Negligible | **Sanity Issue (#7):** Currently overlaps `hud-remote-paired-indicator` at `top-3 left-3`. |

---

## 4. Implementation Audit & Suspicious Findings Summary

| # | Severity | Finding | Exact Location(s) | Planned Fix & Task |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **HIGH (Perf)** | Un-debounced `loadPreset()` storms when dragging `railHeight`, `trackLanes`, or `customTrack` sliders (up to 37 full track rebuilds + 16-car respawns per drag). | `src/godot/useGodotBridgeSync.ts` L97–150 | Debounce structural slider commits (160ms) before triggering `bridge.loadPreset()`, keeping React slider UI instant. (**T02**) |
| **2** | **HIGH (Leak/Perf)** | Unbounded static `_track_tex_cache` Dictionary + 60 Hz synchronous 8,192-pixel CPU loop when dragging Track Color `<input type="color">`. | `tv-godot/src/rendering/track/track_materials.gd` L14, L372–443; `src/ui/controls/VisualsControl.tsx` L288–294 | Debounce color picker `onChange` (120ms) in React (**T02**) AND cap `_track_tex_cache` (max 24 entries FIFO eviction) in Godot (**T03**). |
| **3** | **MEDIUM (Perf)** | Redundant double bridge calls: changing `simSpeed` or `lightingMode` sends both `setPhysicsConfig()` AND `setSimSpeed()` / `setLightingMode()` in the same effect. | `src/godot/useGodotBridgeSync.ts` L185–224 | Sync `simSpeed`/`lightingMode` cleanly without double-dispatching when already covered, or guard redundant emission. (**T02**) |
| **4** | **MEDIUM (Bug)** | Double `pulseSiren()` + conflicting timers: pressing `S` calls `bridge.pulseSiren()` directly in `GodotViewport.tsx`, then increments `sirenPulseSignal` (second `pulseSiren()`), AND mutates `activeShow.sirenMode = 'continuous'` for 4.5s fighting Godot's 2.5s timer. | `src/godot/GodotViewport.tsx` L323–325; `src/App.tsx` L465–495; `src/godot/useGodotBridgeSync.ts` L279–281 | Single-source `pulseSiren` through `sirenPulseSignal` -> `bridge.pulseSiren()` and remove the conflicting 4.5s `sirenMode` mutation in `App.tsx`. (**T02**) |
| **5** | **MEDIUM (Resolved)** | Previously `windowTintHex` was ignored by `car_paint.gdshader`. | `tv-godot/src/rendering/models/car_paint.gdshader`, `car_mesh_builder.gd`, `garage_showroom.gd` | **Resolved in Garage Redesign (W2 T2.1):** Packed per-car `tint_bucket` (0..7) into `INSTANCE_CUSTOM.a` (`/256.0`) with an 8-color linear tint LUT for racing packs, plus `use_exact_window_tint` / `exact_window_tint` uniforms for exact arbitrary RGB tint preview in `GarageShowroom`. |
| **6** | **MEDIUM (Bug)** | `visualAmbientIntensity` ("Sky & Shadow Fill: brightens shaded sides of cars") is ignored in `car_materials.gd` L78; `visualSunIntensity` is clamped at `2.2` in `car_materials.gd` L76 while the UI goes to `3.2`. | `tv-godot/src/rendering/models/car_materials.gd` L76–78 | Incorporate `cfg.visual_ambient_intensity` into `amb_energy` and align `sun_int` clamp to `3.2`. (**T03**) |
| **7** | **LOW-MED (UI Bug)** | `FpsCounter` (`z-40`) and `hud-remote-paired-indicator` (`z-20`) both position at `fixed top-3 left-3`, overlapping whenever a phone remote is paired. | `src/ui/hud/FpsCounter.tsx` L51; `src/ui/hud/RaceHud.tsx` L290 | Combine into a single Top-Left flex row container. (**T04**) |
| **8** | **LOW-MED (Hygiene/A11y)** | (a) Nested `<span role="button">` inside `<button>` in `FleetPicker.tsx` L68–117; (b) `GarageDrawer` only exposes 3/7 chassis & 4/7 liveries; (c) Unused files `RaceSettingsRow.tsx` & `DiagonalToggle.tsx`; (d) ~12 dead Three.js fields in `graphicsProfile.ts`; (e) Duplicated `applyLightingTheme` helper. | `FleetPicker.tsx`, `GarageDrawer.tsx`, `RaceSettingsRow.tsx`, `DiagonalToggle.tsx`, `graphicsProfile.ts`, `QuickDrawer.tsx`, `VisualsTab.tsx` | Clean up in **T01** and expand Garage in **T08**. |
| **9** | **LOW (Note)** | Legacy `PhysicsConfig.cameraSide/Height/Back` and `App.tsx` `lastSnapshot` (`ResultsModal`) are dormant paths (retained for backwards preset schema compatibility / future non-endless modes). | `src/types/index.ts`, `src/App.tsx` L165 | Keep schema fields for backward JSON compatibility (do not break `contracts/`); document as legacy/reserved. |
