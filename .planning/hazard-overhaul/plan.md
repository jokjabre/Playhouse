# Hazard Overhaul Plan

> **Status:** Phases 1–2 done. Phase 3 (`oil_slick`) implemented & verified — paused for user playtest before Phase 4. Proceed one phase at a time with explicit pauses between phases for user verification and bug fixing.

## Core Philosophy

**Disruptive & risk-reward > lethal.**

Playhouse is a pack-racing broadcast. Instant-death floor holes create a no-win loop:
- If AI dodges them reliably, everyone funnels single-file into a conga line.
- If AI misses them, cars vanish off-screen and thin the pack.

Instead, every Track Type owns its hazard palette via `supportedHazards` in `tv-godot/assets/contracts/scene-catalog.json`, built on **4 universal reusable archetypes**:

| Archetype | Role in Pack Racing | Toy Plastic Track Implementation |
|---|---|---|
| `open_edge` | Positional risk without forcing a single-file train | **Open Edge** (missing guardrail + shallow lip, curve-outside) |
| `surface_zone` | Disruptive drift/boost/drag without instant-death | **Oil / Wax Slick** (Phase 3) & **Booster Gate** (Phase 2) |
| `kicker` | Vertical hop / lane-skip / crooked-landing drama | *(Future — snap-on kicker ramp)* |
| `mover` | Deterministic kinetic pack-splitter | **Playset Sweeper Gate** (Phase 4) |

---

## Phase 1 — Foundation Cleanup & True Open-Edge (`open_edge`)

1. **Retire `BigHoleHazard` (`hole`)** — removed from `HazardRegistry`, `HazardMeshRegistry`, `toy-plastic`, and tests. Full-width jump gaps already cover "missing floor" far better because cars fly *over* them.
2. **Generalize hazard config & placer contract:**
   - Replace `holes` / `brokenTrack` in `CustomTrackConfig` / `TrackOverrides` / `defaults.track` / `CustomTrackData` / `TrackConfig` with:
     - `hazards: int` (`0..10`, overall density/intensity)
     - `disabledHazards: string[]` (per-hazard-ID opt-out list)
   - Simplify `HazardDef.place_on_course(...)` to accept a single `_hazard_intensity: int` plus `get_display_label()` / `get_chip_color()` metadata hooks.
   - Add `TrackHazards.filter_allowed_hazards(supported, disabled)` shared by `TrackGenerator`, `TrackCircuitBuilder`, `TrackRouter`, and `EndlessStream`.
3. **Replace `BrokenSideHazard` (`broken_left` / `broken_right`) with `OpenEdgeHazard` (`open_edge`):**
   - Stores `side: int` (`-1` = left, `+1` = right) on `SimTypes.TrackHazardData` (plus `phase: float` ready for Phase 4 movers).
   - **Shallow edge-lip bite (`0.08–0.22 m`):** preserves 92–97% of the deck width so cars race 2–3 wide while the outer lane stays dangerous.
   - **Curve-preferring placement:** probes up to 4 candidates and favors outer curves (`side = -1 if curv > 0 else 1`) where cornering load and overtaking duels naturally push cars outward.
   - **Outer bound safety:** `get_cutout_span_at()` extends to `±1e4` outside the open edge so fast cars shoved off in one physics substep never skip past the cutout.
4. **Visual Polish (`TrackHazardMesh`):**
   - Yellow/dark alternating hazard shoulder strip running along the open edge (`~0.24 m` wide).
   - Crisp upstream lead-in chevron warning marker (`~0.85 m` before `h.s_start`).
   - Clean snapped plastic rail end-caps at `h.s_start` and `h.s_end`.
5. **Dynamic UI (`DeckTracksTab` & `StudioTrackEventSection`):**
   - `DeckTracksTab` dynamically builds hazard toggle chips from the active Track Type's `supportedHazards` + `HazardRegistry` metadata (always keeping `Narrowings`).
   - `StudioTrackEventSection` replaces the `Holes` / `Broken Track` sliders with a single `Hazards` slider gated on `supports-hazards`.

*Pause after Phase 1 for verification/playtest & bug fixing.*

---

## Phase 2 — Motorized Booster Gate (`booster_gate`)

- **Toy Plastic Track icon:** 1-lane twin-wheel booster arch pulling cars together into risk/reward slingshot duels (often placed hugging an open edge or before a curve).
- **Visuals:** Reuses/extends `booster_chevron.gdshader` + compact twin-roller side housings in `ArrayMesh` / `MultiMesh`.
- **Physics:** Non-cutout `HazardPhysics` effect handler granting a forward speed boost impulse + exhaust flame/spark burst + short cooldown.
- **AI:** Personality-weighted contesting — aggressive/fast drivers actively steer *toward* the boost lane, creating side-by-side fights.

*Pause after Phase 2 for verification/playtest & bug fixing.*

---

## Phase 3 — Oil / Wax Slick (`oil_slick`)

- **Disruptive surface zone:** Glossy iridescent puddle across 1–2 lanes.
- **Visuals:** New `oil_slick.gdshader` (registered in `ShaderWarmup`).
- **Physics:** Temporary `slick_timer` grip drop + gentle yaw kick + billowing tire smoke — cars fishtail, bump neighbors, and recover on-screen (zero instant-death).
- **AI:** Personality-varied routing (cautious cars shift around; aggressive/mid-pack battles occasionally clip the edge).

*Pause after Phase 3 for verification/playtest & bug fixing.*

---

## Phase 4 — Playset Sweeper Gate (`sweeper_gate`)

- **Deterministic kinetic pack-splitter:** Bright red/yellow oscillating bumper arm straddling the track on `sin(sim_time * freq + phase)` (100% deterministic for fixed-step simulation).
- **Physics:** Lateral punt/spinout deflection (never a dead-stop wall).
- **AI:** Arrival-time gap prediction so some cars slip left and trailing cars dive right, naturally splitting the pack.

*Pause after Phase 4 for verification/playtest & bug fixing.*

---

## Future Track Type Palettes (Zero Core Plumbing)

Every future Track Type plugs into the exact same 4 archetypes via `supportedHazards`:
- **Abandoned Aqueduct:** Broken stone parapet (`open_edge`), rushing water channel / mossy slick (`surface_zone`), cracked slab kicker (`kicker`), swinging rusted sluice gate (`mover`).
- **Prehistoric Jungle Trail:** Collapsed cliff edge (`open_edge`), deep mud bog (`surface_zone`), exposed tree-root kicker (`kicker`), rolling boulder / snapping vine-log (`mover`).
