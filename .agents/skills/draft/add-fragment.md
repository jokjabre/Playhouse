# Add Fragment Reference (Playhouse 5-Pillar Workflow)

Companion reference for `.agents/skills/draft/SKILL.md`.
Use when designing or adding any Playhouse content fragment — a **Stage**
(location), **Track** (track type or track style), **Event** (game/race mode),
**Finale** (finale rig), **Toy Box** item (car chassis, fleet pack, sound pack,
physics profile, look theme, or toy box kit), or a complete **Scene** combining them.

Follow `.agents/skills/draft/SKILL.md` for questioning mode (`deep` /
`conversational`) and the Draft → Agree → Save lifecycle.

Hard constraints on every fragment: **clean runtime hygiene** (zero-GC
120 Hz Godot physics, sensible batching for repeated props) and
**visual identity / quality**. Do not preserve legacy v1/v2 compatibility
cruft if a cleaner design exists.

## 1. Identify Scope

Determine which fragment(s) the user is creating:

- **Stage** (`docs/templates/stage.template.md`) — Location, bounds, obstacles, capabilities, lighting, camera hints
- **Track** (`docs/templates/track.template.md`) — Track Type (Pillar #5, `TrackRendererProvider`, meter constraints, `tunables`) or Track Style (piece weights)
- **Event** (`docs/templates/event.template.md`) — Rules, fluid envelope (including Track Type + meter width bounds), pacing, AI/physics overrides, scoring, camera focus
- **Finale** (`docs/templates/finale.template.md`) — Visual/physical finale, endcap geometry, native/adaptive binding, settle rule
- **Toy Box** (`docs/templates/toy-box.template.md`) — Car chassis, fleet pack, sound pack, physics profile, look theme, or toy box kit
- **Scene** (`docs/templates/scene.template.md`) — Curated showcase snapping the 5 pillars together

A single request may span multiple fragments (e.g., a new Stage + Track
Type + Event + Scene). Keep each fragment cleanly decoupled from the
others; wire them together only in the Scene preset.

## 2. Load Single Source of Truth & Matching Template(s)

Always read before drafting:

- `tv-godot/assets/contracts/scene-catalog.json` — canonical v6 JSON contract
  containing all runtime brick IDs **and** the `authoring` block (status tags,
  filter grammar, rule bricks, internal director shots, postponed backlog)
- The matching `docs/templates/<kind>.template.md` file(s)

## 3. Draft & Sanity-Check the Spec First (No Code Yet)

Fill in the template(s) concisely using the questioning mode and review loop
from `.agents/skills/draft/SKILL.md`:

- Use exact concrete tokens and universal filter grammar (`any`, `[a, b]`,
  `any(traits)`, `not [a, b]`, `a..b` / `a..` / `..b`) from
  `scene-catalog.json` (`authoring.filterGrammar`).
- Keep Events **fluid**: only constrain what the gameplay truly requires;
  leave everything else free to vary.
- If a mechanic is not in `scene-catalog.json`, declare it explicitly as
  `NEW: <id> — <1-line behavior>` under **New Bricks Needed**.
- Flag every brick marked **`unverified`** in `scene-catalog.json` — never
  assume dormant Godot code works out of the box; include explicit live
  testing and visual tuning in the implementation plan.
- Check for deadlocks (e.g., `one-by-one` with `Finale: none`), ambiguities,
  or missing constraints before finalizing the draft artifact.
- Use faceless, generic IDs and names for reusable fragments, track
  types/styles, rule bricks, and director shots (e.g. `side-lineup`,
  `under-track`, `finale-side` rather than theme-tied names), and avoid
  adding new Stage capabilities when `LocationBlueprint.support_style`,
  `PoseAnchor` tags, or spatial clearance checks suffice.

## 4. Mandatory Opt-In Review & Propagation Gate

Do **not** consider any fragment addition complete until every step below is
checked:

1. **Resolve `NEW:` bricks with the user:**
   - Decide for each `NEW:` brick whether it is one-off (keep local to this
     fragment) or reusable (promote into
     `tv-godot/assets/contracts/scene-catalog.json`).
2. **Update the single canonical contract (`tv-godot/assets/contracts/scene-catalog.json`):**

| What Was Added / Promoted | Must Update in `scene-catalog.json` |
|---|---|
| **Stage** or Stage capability | `stages[]` (and `authoring.statusTags` / capability notes if new) |
| **Track Type** or Track trait | `trackTypes[]` (and register provider in `TrackProviderRegistry`) |
| **Track Style** or Style trait | `trackStyles[]` |
| **Event** | `events[]` |
| **Finale** or Finale trait | `finales[]` |
| **Car Chassis** or Visual Tag | `chassis[]` (and `scene.schema.json` + `src/types/index.ts` per `check-parity.mjs`) |
| **Fleet Pack** / **Sound Pack** / **Physics Profile** / **Look Theme** / **Toy Box Kit** | matching top-level array (`fleets[]`, `soundPacks[]`, `physicsProfiles[]`, `lookThemes[]`, `toyBoxes[]`) |
| **Event rule brick** (Placement, Start, Takeoff, AI, Physics, Interaction, Scoring, Camera, HUD) | `authoring.ruleBricks` |
| **Postponed backlog item implemented** | Remove from `authoring.postponedBacklog` and add to its active section with accurate status |

3. **Run the Opt-In Review against existing fragments:**
   - Inspect existing fragments (`tv-godot/assets/contracts/scene-catalog.json`,
     `EventRuleSet`s, `FinaleController`s, `LocationBlueprint`s) for explicit
     allow/exclude lists or native/adaptive bindings.
   - Present every affected existing fragment to the user and explicitly ask
     whether it should opt in, stay excluded, or gain a native binding.

## 5. Fragment Document (Saved After Approval)

After the user approves the spec, materialize each approved fragment as a
standalone planned-fragment document based on the matching template(s):

- Save each fragment as `.planning/{session-name}/{kind}-{id}.md`
  using the fragment's kebab-case ID (e.g. `stage-harbor-night.md`,
  `track-wooden-coaster.md`, `event-time-attack.md`, `finale-mega-jump.md`,
  `toy-box-racer.md`, `scene-harbor-showcase.md`). Create a separate file per
  fragment when the request spans multiple fragments, even of the same type.
- Copy the matching `docs/templates/<kind>.template.md` structure and
  fill it with the approved spec values.
- Record all `NEW:` bricks and flag every `unverified` / `to-build` brick
  used by the fragment.
- Include the Step 4 Propagation & Opt-In decisions so each document
  is the single reference for implementing its fragment.

## 6. Implementation Handoff (When Approved)

Provide the user with one of the following paths (if the user already asked
for a **plan** via `/draft`, proceed directly to **Plan first** after the
fragment document is saved):

- **Plan first:** read `.agents/skills/draft/planning.md` and draft an
  implementation plan for the fragment(s) from the fragment document(s)
  (`.planning/{session-name}/plan.md`, plus `orchestrate.md` and a
  `PLAN-REGISTRY.md` row).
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
- Only flip a brick's status in `scene-catalog.json` to `verified` after it
  has been live-tested; keep untested branches (e.g., adaptive vs. native
  finale rigs) split honestly.
- Complete the **Propagation & Opt-In Checklist** from Step 4 in the same
  change so `scene-catalog.json` and code never drift.
