# Playhouse (Apex Die-Cast) — Master Redesign & Roadmap

> **Purpose:** Transform Playhouse from a sprawling racing-sim menu into a **Watch/Show-first toy-box** designed for rest-room TV playback (2–3-year-old toddler) and YouTube filming/creation, while keeping Manual Drive as a clean secondary option.

---

## 1. Agreed Product Vision & Design Decisions

1. **Watch/Show-First Identity:**
   - Primary focus is watching toy cars race, jump, loop, and splash into the ocean.
   - Manual Drive is preserved as a clean secondary toggle (with the single-car `Garage` tucked behind it).
2. **3-Tier UX Architecture:**
   - **Tier 1 — Live Show (Default Screen):** Launches directly into live playback (no blocking `TitleOverlay` or separate "Demo Lab" mode). Minimal auto-hiding top-right HUD (Show Preset badge, Shuffle, Camera, Siren toggle, Mute, Open Drawer).
   - **Tier 2 — Quick Drawer (Parent / TV-Friendly):** Everyday controls only—Show Presets (Built-in / Saved / Favorites / Community), Car Pack / Fleet, Track Style, Start Mode (`Pack Race` vs `One-by-One Show`), Unified Speed (`Slow / Normal / Fast`), Cars (1–16), Lanes (1–10), Lighting (`Day / Sunset / Night`), Emergency Lights & Sirens (`Off / Smart / Continuous`), TV Auto-Variety, Pair Remote, Manual Drive toggle, and **"Open Director Studio"**.
   - **Tier 3 — Director Studio (Desktop / Creator Workspace):** Seed Lock & Replay, Camera Director & Custom Rig, 16:9 / 9:16 Framing, Advanced Physics/Visuals/Custom Track/Pack Builder, and the In-App Video Recorder.
3. **Unified Show Presets:**
   - Replaces the confusing 3-tier `demoPhysics` / `defaultRacePhysics` / mutable `factoryPhysics` model and the 7 fragmented preset lists with a single **`ShowPreset`** (~1.5 KB JSON).
   - One `ShowPreset` captures: Track Style, Custom Track, Fleet/Pack + Custom Slots, Car Count, Lanes, Start Mode, Unified Speed, Siren Mode & Emergency Lights, Physics, Visuals + Lighting Mode, Camera Mode + Custom Rig, Locked Seed, and Auto-Variety.
   - Built-in Visual Themes & Physics Styles remain as quick pickers inside Studio, backed by a **true read-only Factory Reset**.
4. **Toy-Box Fleets & Emergency Cast:**
   - **Fleets:** `Rainbow HotWheels`, `Police Chase Squad`, `Fire & Rescue`, `Emergency Mix`, `Muscle & Monster`, `All Police`, plus `Custom` (editable in Studio's **Pack Builder**).
   - **Emergency Lights & Sirens:** Flashing red/blue/amber roof lightbars + glowing headlights (visually toggleable on/off) and procedural Web Audio sirens (`Off`, `Smart` event-driven, or `Continuous`).
   - **Sunset & Night Lighting:** Dedicated lighting themes where headlights and flashing lightbars glow and reflect off the translucent track and ocean (gracefully degraded on `tv-low` GPUs).
5. **Gameplay & Pacing:**
   - **Remove Auto Slow-Mo** (`src/camera/slowMo.ts`) completely to eliminate confusing speed swings for toddlers.
   - **Unify Speed:** One `simSpeed` control used everywhere (fixing the bug where `demoTimeScale` was ignored outside Demo mode).
   - **Full-Pack Splashdowns:** Wait for trailing cars to splash in (with an 11s safety cap) before advancing rounds.
   - **TV Auto-Variety:** Optional automatic rotation across Show Presets / tracks / fleets / themes between rounds.
6. **Camera Overhaul & Director Studio:**
   - 6 clean built-in camera modes (`auto`, `tv`, `chase`, `front`, `flyby`, `hood`) with zero hidden offset drift, plus a composable **Custom Rig** (`Anchor`: Pack / Lead Car / Player Car / Track-Side; `Motion`: Follow / Orbit / Pass-By; X / Y / Z / FOV / Orbit Speed / Look-Ahead) saved inside Show Presets.
   - Visible & lockable Track Seed, `16:9` / `9:16` (Shorts) framing preview, 1-keystroke Clean Recording Mode, direct hotkeys, and a decoupled `VideoRecorderEngine` starting with `MediaRecorder` and upgrading to offline deterministic 60fps `WebCodecs`.
7. **Serverless Firebase Community & TV Remote Control (Spark Free Tier, Zero VMs):**
   - Browse, search, favorite, and publish `ShowPreset`s with zero login required to browse/play, shareable `?show=<id>` links, and local PWA offline caching.
   - **Phone/PC-to-TV Live Remote Control:** 6-char room code + QR code (`onSnapshot` room doc) so parents can change presets, browse community shows, or trigger sirens from a phone/PC without popping any menu over the child's TV screen.
8. **Splashdown & World Polish:**
   - Multi-stage water plumes, floating splash rings/targets, mid-track shallow water-skim troughs, and deterministic locked-60fps offline recording.

---

## 2. Phase Index

| Phase | Scope | Orchestrator | Tasks |
| :--- | :--- | :--- | :--- |
| **Phase 1** | 3-Tier UI Simplification, Unified Show Presets, Remove Slow-Mo & Unify Speed, Full-Pack Splashdowns & TV Auto-Variety, Emergency/Toy-Box Fleets (Lights & Sirens), Sunset/Night Lighting, Studio Shell & Pack Builder | [ORCHESTRATOR.md](./phase-1/ORCHESTRATOR.md) | `T1.1` – `T1.10` (4 Waves) |
| **Phase 2** | Camera Overhaul (6 Built-In Modes + Custom Rig), Seed Lock & Replay, 16:9 / 9:16 Framing, Clean Mode & Hotkeys, Decoupled `MediaRecorder` Baseline | [ORCHESTRATOR.md](./phase-2/ORCHESTRATOR.md) | `T2.1` – `T2.6` (4 Waves) |
| **Phase 3** | Firebase Firestore Community Library (`?show=<id>`, Offline Cache), Phone/PC-to-TV Live Remote Control (Pairing Code + QR), Security Rules & Setup Guide | [ORCHESTRATOR.md](./phase-3/ORCHESTRATOR.md) | `T3.1` – `T3.6` (4 Waves) |
| **Phase 4** | Mega Splash Plumes, Floating Splash Targets, Mid-Track Water Troughs, Deterministic 60fps `WebCodecs` Recorder Upgrade, `tv-low` GPU Performance Audit | [ORCHESTRATOR.md](./phase-4/ORCHESTRATOR.md) | `T4.1` – `T4.6` (3 Waves) |
| **Phase 5** | Android TV App (`android-tv/` Sony Bravia `.apk` wrapper), GitHub Actions APK Builder & Pages Env Wiring, In-App Download Link & Bravia Guide | [ORCHESTRATOR.md](./phase-5/ORCHESTRATOR.md) | `T5.1` – `T5.5` (3 Waves) |

> **Note:** **Phase 5** only depends on Phase 3 and can be executed **before Phase 4**. Because the Android TV APK loads your live GitHub Pages URL, all Phase 4 updates will appear on the TV automatically without reinstalling the APK.

---

## 3. How to Execute a Phase (Orchestrator + Tiered Workers)

1. Start a fresh coordinator session and provide the contents of the target phase's `ORCHESTRATOR.md` (e.g. `.planning/phase-1/ORCHESTRATOR.md`).
2. The Orchestrator executes **one wave at a time**:
   - Every task inside a wave has **100% disjoint file ownership**, so the Orchestrator launches all tasks in that wave in parallel using `invoke_subagent` with `Workspace: "inherit"` (or your platform's parallel worker equivalent).
   - **Model Selection Policy (Orchestrator Decides):** Always prefer the least costly model tier that can reliably complete the task, escalating one tier up only if a worker fails lint/tests or gets stuck:

| Complexity | Suggested Tier | Equivalent in AI Studio / Other Runtimes | Typical Tasks |
| :--- | :--- | :--- | :--- |
| **Low** | `flash_lite` | Low-thinking lightweight model (e.g. Flash-Lite / Hydrogen Low) | Mechanical types, isolated presets/helpers, pure math/framing utilities & unit tests |
| **Medium** | `flash` | Medium-thinking balanced model (e.g. Flash / Hydrogen Medium–High) | Well-specified UI drawers/tabs, storage/cloud repos, audio synth, standard rendering |
| **High** | `pro` | High-thinking flagship model (e.g. Pro / Neon High) | Complex 3D procedural geometry/shaders, camera math overhaul, `WebCodecs` muxing, multi-system integration |

   - Each worker reads ONLY its task file (`.planning/phase-X/TX.Y-*.md`) and the listed context files, implements the exact specification, and runs the required checks.
   - Between waves, the Orchestrator runs the **Wave Gate**:
     ```bash
     npm run lint && npm test && npm run build
     ```
   - Only after the Wave Gate passes does the Orchestrator launch the next wave.

---

## 4. Mandatory Repository Rules (`AGENTS.md`)

Every worker and orchestrator MUST obey:
- **Layer Boundaries:**
  - `src/types/`, `src/math/`, `src/track/`, `src/entities/`, `src/physics/` MUST **NEVER** import `three`, `react`, or `firebase`.
  - `src/ui/` MUST **NEVER** import `three` or contain physics/simulation math.
  - `src/cloud/` (added in Phase 3) may import `types`, `storage`, and `firebase`, NEVER `three` or `react`.
- **Code Discipline:**
  - Concrete-intent functions with shallow nesting and early returns.
  - Dispatch mode-specific behavior through dedicated functions with guard clauses or typed maps—no giant `if / else if / else` chains.
  - **Zero per-frame allocations** in `src/camera/` and `src/rendering/` hot loops (reuse module-level scratch `THREE.Vector3`, `THREE.Matrix4`, `THREE.Quaternion`, `THREE.Color`).
- **Verification Triad:** Always pass `npm run lint`, `npm test`, and `npm run build` before marking any wave or phase complete.
