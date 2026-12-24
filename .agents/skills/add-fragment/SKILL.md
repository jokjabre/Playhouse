---
name: add-fragment
description: >-
  Use when designing or adding any Playhouse content fragment — a Stage
  (location), Event (game/race mode), Finale (finale rig), Toy Box item
  (car chassis, fleet pack, or track style), or a complete Scene combining
  them — using the 4-pillar architecture and templates under docs/templates/.
---

# Add Fragment (Playhouse 4-Pillar Workflow)

Design and implement new Playhouse fragments cleanly using the shared
building-block vocabulary and templates in `docs/templates/`.

Hard constraints on every fragment: **performance** (zero-GC 120 Hz
Godot physics, batched rendering, low-end quality-tier car caps) and
**visual identity / quality**. Do not preserve legacy v1/v2 compatibility
cruft if a cleaner design exists.

## 1. Identify Scope

Determine which fragment(s) the user is creating:

- **Stage** (`docs/templates/stage.template.md`) — Location, bounds, obstacles, capabilities, lighting, camera hints
- **Event** (`docs/templates/event.template.md`) — Rules, fluid envelope, pacing, AI/physics overrides, scoring, camera focus
- **Finale** (`docs/templates/finale.template.md`) — Visual/physical finale, endcap geometry, native/adaptive binding, settle rule
- **Toy Box** (`docs/templates/toy-box.template.md`) — Car chassis, fleet pack, or track style
- **Scene** (`docs/templates/scene.template.md`) — Curated showcase snapping the 4 pillars together

A single request may span multiple fragments (e.g., a new Stage + Track
Style + Event + Scene). Keep each fragment cleanly decoupled from the
others; wire them together only in the Scene preset.

## 2. Load Catalog & Matching Template(s)

Always read before drafting:

- `docs/templates/CATALOG.md` — concrete brick IDs, traits, filter grammar, status tags (`verified` / `unverified` / `to-build`), and postponed backlog
- The matching `docs/templates/<kind>.template.md` file(s)

## 3. Draft & Sanity-Check the Spec First (No Code Yet)

Fill in the template(s) concisely:

- Use exact concrete tokens and universal filter grammar (`any`, `[a, b]`,
  `any(traits)`, `not [a, b]`, `a..b` / `a..` / `..b`) from `CATALOG.md`.
- Keep Events **fluid**: only constrain what the gameplay truly requires;
  leave everything else free to vary.
- Delete unused `↳ Options:` helper lines in finalized specs.
- If a mechanic is not in `CATALOG.md`, declare it explicitly as
  `NEW: <id> — <1-line behavior>` under **New Bricks Needed**.
- Flag every brick marked **`unverified`** in `CATALOG.md` — never assume
  dormant Godot code works out of the box; include explicit live testing
  and visual tuning in the implementation plan.
- Grill the user on any ambiguity, deadlock (e.g., `one-by-one` with
  `Finale: none`), or missing constraint before writing code.

Wait for user approval of the spec before implementing (unless the user
explicitly asked to go straight to implementation).

## 4. Mandatory Opt-In Review & Propagation Gate

Do **not** consider any fragment addition complete until every step below is checked:

1. **Resolve `NEW:` bricks with the user:**
   - Decide for each `NEW:` brick whether it is one-off (keep local to this fragment) or reusable (promote into `docs/templates/CATALOG.md`).
2. **Propagate across `CATALOG.md` and every affected `↳ Options:` row:**

| What Was Added / Promoted | Must Update |
|---|---|
| **Stage** or Stage capability | `CATALOG.md` (Section 0) · `stage.template.md` · `event.template.md` (`Stage`) · `finish.template.md` (`Native Stage Capability`) · `scene.template.md` (`Stage`) |
| **Event** | `CATALOG.md` (Section 0) · `scene.template.md` (`Event`) |
| **Finale** or Finale trait | `CATALOG.md` (Section 4) · `event.template.md` (`Finale`) · `finale.template.md` (`Traits`) · `scene.template.md` (`Finale`) |
| **Track Style** or Style trait | `CATALOG.md` (Section 2) · `event.template.md` (`Track Style`) · `toy-box.template.md` (Option C) · `scene.template.md` (`Track Style`) |
| **Car Chassis** or Visual Tag | `CATALOG.md` (Section 5) · `toy-box.template.md` (Options A & B) · `event.template.md` (`Cast Groups`, if new tag) |
| **Fleet Pack** or **Sound Pack** | `CATALOG.md` (Section 0) · `scene.template.md` (`Fleet` / `Sound Pack`) |
| **Event brick** (Topology, Geometry, Placement, Start, Takeoff, AI, Physics, Interaction, Scoring, Camera, HUD) | `CATALOG.md` (matching section) · `event.template.md` · `stage.template.md` / `scene.template.md` (if Topology or Geometry) |
| **Postponed backlog item implemented** | Remove from `CATALOG.md` Postponed Backlog and add to its active section with accurate status tag |

3. **Run the Opt-In Review against existing fragments:**
   - Inspect existing fragments (`tv-godot/assets/contracts/scene-catalog.json`, `EventRuleSet`s, `FinaleController`s, `LocationBlueprint`s) for explicit allow/exclude lists or native/adaptive bindings.
   - Present every affected existing fragment to the user and explicitly ask whether it should opt in, stay excluded, or gain a native binding.

## 5. Fragment Document

Before planning or coding, materialize the approved spec as a standalone
planned-fragment document based on the matching template(s):

- Save each fragment as `.planning/{session-name}/{kind}-{id}.md`
  using the fragment's kebab-case ID (e.g. `stage-harbor-night.md`,
  `event-time-attack.md`, `finale-mega-jump.md`, `toy-box-racer.md`,
  `scene-harbor-showcase.md`). Create a separate file per fragment when
  the request spans multiple fragments, even of the same type.
- Copy the matching `docs/templates/<kind>.template.md` structure and
  fill it with the approved spec values.
- Delete all unused `↳ Options:` helper lines.
- Record all `NEW:` bricks and flag every `unverified` / `to-build` brick
  used by the fragment.
- Include the Step 4 Propagation & Opt-In decisions so each document
  is the single reference for implementing its fragment.

## 6. Implementation Handoff (When Approved)

Provide the user with one of the following implementation paths:

- **Plan first:** load the `/planning` skill
  (`.agents/skills/planning/SKILL.md`) and draft an implementation plan
  for the fragment(s) from the fragment document(s) (`.planning/{session-name}/plan.md`,
  plus `orchestrate.md` and a `PLAN-REGISTRY.md` row). Execute the work
  through the planning workflow.
- **Direct implementation:** proceed straight to implementation using
  the shared checklist below.

Before editing code (or before drafting the plan), read the relevant
`.instructions/` files per root `AGENTS.md`:

- 3D / Godot / physics / camera / track / shader work → `.instructions/Godot.md`
- Vehicle models / MultiMesh / `.glb` / shaders → `.instructions/Knowledgebase.md`
- Cross-runtime contracts (`contracts/`, `src/godot/`, `src/storage/`) → `.instructions/Extending.md`
- Finale rigs / endcaps / `Show` handoff → `.instructions/Finale.md`
- Studio / Remote UI controls → `.instructions/Settings.md`

During implementation:

- Keep 120 Hz simulation hooks zero-GC (no per-tick heap allocations).
- Verify all `unverified` or `to-build` bricks used by the fragment with
  headless Godot tests and visual verification before marking done.
- Only flip a brick's status in `docs/templates/CATALOG.md` to `verified`
  after it has been live-tested; keep untested branches (e.g., adaptive vs.
  native finish rigs) split honestly.
- Complete the **Propagation & Opt-In Checklist** from Step 4 in the same
  change so `CATALOG.md`, `docs/templates/*.template.md`, and code never drift.
