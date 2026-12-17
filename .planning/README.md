# Playhouse v2 — Native Godot 4 Android TV + Evolved PWA Master Roadmap

> **Vision:** Decouple Playhouse into two purpose-built apps sharing a single JSON & remote-control contract:
> 1. **Playhouse TV (`tv-godot/`):** A pure, locked-60 FPS **Godot 4 (Mobile Vulkan)** native Android TV presentation appliance — zero WebView overhead, 4K crisp 10-foot UI, hardware 4x in-tile MSAA, sub-50 draw-call instanced rendering, native DSP audio, and minimal couch controls (Pause/Next, large preset preview cards, and a scannable QR code).
> 2. **Playhouse Studio & Remote (`src/` at repo root):** The existing React + Three.js PWA evolved in-place — Google AI Studio live-preview friendly, auto-deployed to GitHub Pages, and owning all creation tools (Director Studio, Pack Builder, Video Recorder, Community Library, and Phone/PC Remote Controller).

---

## 1. Monorepo Architecture & Target Layout

```text
Playhouse/
├── src/                  # Existing PC/Mobile PWA (root stays intact for AI Studio & deploy.yml)
├── package.json          # Root Vite/React PWA
├── contracts/            # Plan 0: Shared ShowPreset JSON schema, builtin-presets.json & remote protocol
├── docker/
│   └── godot-android/    # Plan 0: Zero-host-install Godot 4.4.1 + Android SDK + Mesa lavapipe Docker harness
├── tv-godot/             # Plan 1: Native Godot 4 Android TV presentation app (with its own AGENTS.md)
├── .planning/            # Plans 0–2 roadmaps & orchestrator prompts
└── android-tv/           # Legacy WebView wrapper (retired once tv-godot builds signed APKs in Plan 1)
```

---

## 2. Plan Index & Execution Dependency

| Plan | Status | Scope | Environment | Orchestrator | Tasks |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Plan 0** | **Completed** | Shared Contracts (`contracts/`), Zero-Host-Install Godot+Android Docker Harness (`docker/godot-android/`), `tv-godot/` Skeleton & `AGENTS.md`, CI Workflow | **Local (w/ Docker)** | [ORCHESTRATOR.md](./plan-0/ORCHESTRATOR.md) | `T0.1` – `T0.4` (3 Waves) |
| **Plan 1** | **Completed** | Native Godot 4 Android TV Presentation App (Headless Core Port, Vulkan PBR Diecast Visuals, <50 Draw Calls, Pluggable Env/Run/Finish Seams, DSP Audio, 4K 10-ft UI, QR & Signed APK) | **Local (w/ Docker)** | [ORCHESTRATOR.md](./plan-1/ORCHESTRATOR.md) | `T1.1` – `T1.11` (6 Waves) |
| **Plan 2** | **Completed** | PWA Web App Evolution (Contract Sync, `next-show` Command, Upgraded Remote Controller UX, 1-Click "Send to TV", Retire WebView Hacks) | **Google AI Studio *or* Local** | [ORCHESTRATOR.md](./plan-2/ORCHESTRATOR.md) | `T2.1` – `T2.5` (4 Waves) |
| **One Render Engine** | **Planned** | Unify TV & Web Studio onto the single `tv-godot/` engine (Web/WASM export + `GodotViewport.tsx` + retire duplicate Three.js & `android-tv/`) | **Split: Local (Part A) + GIS (Part B)** | [ONE-RENDER-ENGINE-PLAN.md](./ONE-RENDER-ENGINE-PLAN.md) | `L1`–`L4` + `G1`–`G4` |
| **APK Performance** | **In Progress** | Staged low-end Android TV APK profiling & optimization (Stage 0 toggleable profiler + Stages 1–6 GPU/CPU/Batching/Hitch/Thermal/APK tuning) | **AI Studio + TV Hardware Benchmarks** | [APK-PERFORMANCE-PLAN.md](./APK-PERFORMANCE-PLAN.md) | `Stage 0` – `Stage 6` |

> **Parallelism Note:** Once **Plan 0** completes, **Plan 1** and **Plan 2** are 100% independent and can be executed in parallel (for example, Plan 1 locally with Docker and Plan 2 inside Google AI Studio).

---

## 3. How to Execute a Plan (Orchestrator + Tiered Workers)

1. Start a fresh coordinator session and paste the kickoff prompt from the target plan's `ORCHESTRATOR.md` (`.planning/plan-0/ORCHESTRATOR.md`, `.planning/plan-1/ORCHESTRATOR.md`, or `.planning/plan-2/ORCHESTRATOR.md`).
2. The Orchestrator executes **one wave at a time**:
   - Every task inside a wave has **100% disjoint file ownership**, so all tasks in a wave run in parallel.
   - **Model Selection Policy (Orchestrator Decides):** Always prefer the lowest-cost model tier suited to the task's Complexity, escalating one tier up only if a worker fails verification or gets stuck:

| Complexity | Suggested Tier | Equivalent in AI Studio / Other Runtimes | Typical Tasks |
| :--- | :--- | :--- | :--- |
| **Low** | `flash_lite` | Low-thinking lightweight model (e.g. Flash-Lite / Hydrogen Low) | Mechanical type/preset ports, isolated helpers, doc/config cleanup, verification sweeps |
| **Medium** | `flash` | Medium-thinking balanced model (e.g. Flash / Hydrogen Medium–High) | Well-specified UI views, JSON/HTTP clients, audio DSP, particle pools, CI workflows |
| **High** | `pro` | High-thinking flagship model (e.g. Pro / Neon High) | Shared contracts, Docker/Vulkan harness, spline/physics parity ports, PBR shaders, visual PNG audit |

> **Why Plan 0 & Plan 1 run locally with Docker:** Godot's 2-second `./docker/godot-android/run-tests.sh` headless compiler/test loop and `render-preview.sh` PNG verification catch minor API/syntax slips immediately, allowing `flash` to handle mechanical porting safely while reserving `pro` for core math, physics, shaders, and visual lookdev. **Plan 2** operates purely on the root web PWA and works seamlessly inside **Google AI Studio** with live browser previews.

---

## 4. Mandatory Architectural Rules

- **Root PWA (`AGENTS.md`):**
  - `src/types/`, `src/math/`, `src/track/`, `src/entities/`, `src/physics/` MUST NEVER import `three`, `react`, or `firebase`.
  - `src/ui/` MUST NEVER import `three` or contain simulation math.
  - `src/cloud/` may import `types`, `storage`, and `firebase`, NEVER `three` or `react`.
  - Root verification triad: `npm run lint && npm test && npm run build`.
- **Native TV App (`tv-godot/AGENTS.md`, created in `T0.3`):**
  - `src/core/` (`types/`, `math/`, `track/`, `entities/`, `physics/`) MUST remain 100% pure `RefCounted` GDScript with ZERO dependencies on `Node`, `SceneTree`, `RenderingServer`, or `AudioServer`.
  - **TV Performance Budget:** Mobile Vulkan renderer, `< 50` draw calls per frame (`MultiMeshInstance3D` + merged static track chunks), 4x in-tile MSAA, decoupled 4K UI / dynamic 3D resolution scaling, zero per-frame allocations in physics/render hot loops.
  - **Pluggable Extension Seams:** `EnvironmentProvider`, `RunModeHandler`, and `FinishHandler` registries so new locations, run modes, and finish behaviors drop in cleanly without modifying core orchestration.
  - Godot verification: `./docker/godot-android/run-tests.sh` (plus `./docker/godot-android/render-preview.sh` from Wave 3 onward).
