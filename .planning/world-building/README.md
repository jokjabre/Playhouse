# Playhouse World Building — Universal Architecture & Planning

This folder holds the architectural blueprint and phased preparation plans for upgrading Playhouse into a modular, combinatorial **World Building** engine where **Scenes** (`Location × Race Type × Finish Type`) and **Rules** mix and match dynamically to create a fresh experience on every run — across both **Android TV (Mobile Vulkan)** and the **Web Studio PWA (Single-Threaded WebGL2 WASM)**.

---

## 1. Two-Level Combinatorial Vision

Every show/run is composed from two orthogonal levels:

```text
┌────────────────────────────────────────────────────────────────────────────┐
│                     SHOW PRESET (Combinatorial Recipe)                     │
│   locationId  ×  raceTypeId  ×  finishTypeId  ×  fleetId  ×  lightingMode  │
└───────────────┬──────────────────────────────────────────┬─────────────────┘
                │                                          │
                ▼                                          ▼
┌────────────────────────────────────────┐  ┌────────────────────────────────┐
│           LEVEL 1: SCENES              │  │         LEVEL 2: RULES         │
│  Spatial & Visual Composition          │  │  Headless 120 Hz Behavior      │
│                                        │  │                                │
│  • LocationBlueprint (toy-scale bounds,│  │  • EventRuleSet (per RaceType: │
│    prop clearance zones, landmark      │  │    grid/launch, laps/scoring,  │
│    anchors, reserved finish pads,      │  │    handling/physics modifiers, │
│    per-location camera hints)          │  │    elimination & standings)    │
│  • EnvironmentProvider (visual-only    │  │  • AiTactics (role-driven AI: │
│    world, procedural + baked .glb      │  │    racer, cop-pursuer, evader, │
│    props, lighting, surface FX)        │  │    drifter, show-solo)         │
│  • TrackTopology (open-ended, circuit, │  │  • FinishController (3 tiers:  │
│    or endless stream routed through    │  │    Natural, Assisted, Scripted │
│    anchors & around obstacles)         │  │    post-finish state machine)  │
│  • FinishRig (seamless location bind   │  │                                │
│    or adaptive endpoint prop rig)      │  │                                │
└────────────────────────────────────────┘  └────────────────────────────────┘
```

### Core Principle
- **Locations** are strictly visual + spatial framing (little to no active car physics interaction). Tracks route *under*, *over*, and *around* location artifacts (desks, chairs, sprinklers, columns, pool edges).
- **Race Types** govern topology, start pacing, car roles, AI tactics, handling overrides, and victory/elimination rules (Show, Race, Circuit, Pursuit, Drift, etc.).
- **Finish Types** govern how cars behave after crossing the finish line — **Natural** (pure physics), **Assisted** (physics + steering/braking/drift guidance), or **Scripted** (kinematic/slot-targeted control like podium or Hot Wheels shelf) — and adapt visually to any location.

---

## 2. Locked-In Architectural Decisions

These decisions were aligned before drafting Foundations and govern all workstreams:

| Axis | Locked Decision | Key Engineering Implication |
| :--- | :--- | :--- |
| **Godot Engine Policy** | **Full Godot 4.4 During World Building; Re-Strip Afterward** | Do **not** constrain features to the currently stripped `docker/godot-android/stripped-templates/custom.py`. Use full Godot 4.4.1 templates throughout World Building (enabling `gltf`, `godot_physics_3d` / `jolt`, `raycast`, `noise`, `webp`, etc. whenever beneficial), then audit and re-strip unused modules after World Building is complete. |
| **Track-to-Location Routing** | **Anchors & Clearance Zones for Procedural Routing** | Locations publish a pure `RefCounted` `LocationSpatialBlueprint` (envelope, obstacle AABBs/cylinders, landmark anchors, reserved finish pads). `TrackGenerator` routes procedurally around obstacles and through anchors so every seed is unique and collision-free. |
| **Scene Combinability** | **Universal Mix — Seamless When Natural, Adaptive Otherwise** | Any `Location × RaceType × FinishType` is valid. Finishes bind natively when the location supports them (e.g., `ocean-splash` on `over-sea`) or spawn a clean, non-overlapping adaptive prop rig inside the location's reserved Finish Pad (e.g., a toy-scale water canister/tank in a bedroom, a freestanding Hot Wheels shelf in a garden, or a finish spur branching off a circuit). |
| **3D Asset Strategy** | **Procedural Worlds + Native `.glb` / `.tscn` Hero Props** | Author low-poly `.glb` hero props directly via Godot's native glTF importer and procedural shells/terrain, using `MultiMesh` batching and shared `world_prop.gdshader` overrides to stay fast on Android TV (`< 50` draw calls) and WebGL2. Optimize or bake down heavy scenes only if profiling shows a bottleneck. |
| **Rule Engine & Physics** | **Hybrid: Custom 120 Hz Spline Core + Optional 3D Physics Handoff** | Keep Playhouse's fast, jitter-free 120 Hz custom spline simulation for on-track racing, loops, Pursuit chases, Drift handling, and Scripted finishes (fastest to build and tune, zero loop tunneling, spectator-first with manual drive as secondary). Enable Godot `PhysicsServer3D` on demand for chaotic **Natural Finishes** (crash pile-ups, bouncing off walls/furniture, tumbling toy props). |
| **Scale & Camera Visibility** | **Toy Scale (1:64) + Per-Location Camera Rules + Obstacle See-Through** | Cars stay at current size (`~1.35` units); rooms/props are large around them (`60–200+` units). Combine **single-sided inward room shells**, a **universal GPU sightline cutout shader** (`world_prop.gdshader`), and optional **Godot 3D raycast occluder fades** so the camera always looks cleanly through chairs, desks, and walls. |

---

## 3. Folder Layout

```text
.planning/world-building/
├── README.md                                  # This overview & locked decisions
└── foundations/                               # Universal prerequisite architecture (build BEFORE content packs)
    ├── ORCHESTRATOR.md                        # Master dependency DAG, waves, budgets & acceptance gates
    ├── F1-contracts-and-scene-composition.md  # v3 schema, typed fields, Scene Catalog & bridge parity
    ├── F2-location-blueprints-and-spatial-routing.md  # Spatial blueprints, clearance routing, circuits & spurs
    ├── F3-rule-engine-and-ai-tactics.md       # Headless EventRuleSet, physics modifiers, roles & AI tactics
    ├── F4-finish-system-natural-assisted-scripted.md  # 3-tier FinishController & adaptive FinishRig props
    ├── F5-camera-visibility-and-see-through-occlusion.md # GPU sightline cutout, room shells & camera hints
    ├── F6-location-asset-pipeline-and-perf-budgets.md # Procedural + native .glb pipeline, full-engine dev & re-strip audit
    └── F7-studio-ui-remote-and-testing-harness.md     # 3-axis Scene Composer UI, Remote & combinatorial tests
```

### Next Steps After Foundations
Once `foundations/` (F1–F7) is complete, future feature plans can be added cleanly as sibling folders under `.planning/world-building/` (for example, `locations/`, `race-types/`, `finishes/`) with each new Location, Race Type, or Finish Type plugging directly into the established registries without touching core physics or orchestration.
