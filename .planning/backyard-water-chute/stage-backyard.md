# Backyard (`backyard`)
<!-- Approved fragment spec (Rev 2) matching docs/templates/stage.template.md -->

Sunny outdoor residential backyard featuring an elevated wooden garden deck, cinder-block & red-brick stacks, stone patio pavers below, perimeter garden hedges, terracotta planters, and open blue sky. Built as a full reusable outdoor Stage so both short water chutes and longer Toy Plastic / Monster Truck tracks run naturally across the yard.

## Category & Capabilities
- **Category:** `open` *(bounded outdoor yard with open sky — no ceiling)*
- **Capabilities:** `["sky-open", "outdoor"]`
  - *Note:* Zero new Stage capabilities required. Elevated launch height uses standard `PoseAnchor` (`elevation_tags: ["elevated"]`), support props use `bp.support_style = "cinder-blocks"`, and `side-lineup` uses generic start-frame clearance checks (`is_point_clear`).
  - Deliberately omits `open-water` (so `water-splash` binds cleanly to the adaptive transparent `water-canister` tank on the pavers) and omits `unbounded` (so `endless` topology stays cleanly excluded).

## Spatial Bounds & Obstacles
- **Play Volume:** `160m × 64m × 140m` (`floor_y = 0.0` at stone pavers; ceiling `none`; `min_track_y = 0.6`, `max_track_y = 48.0`, `out_of_bounds_y = -2.0`).
- **Key Landmarks & Obstacles:** *(volumes the track routes around/over and the camera avoids)*
  - `wooden-deck` — `aabb` (`y = 0..12m` raised deck terrace on one side of the yard): elevated start terrace for downhill runs and a drive-over/around landmark for winding tracks; ample flat space beside the lip for `side-lineup` staging.
  - `cinder-block-stack-a` — `aabb`: stacked grey cinder blocks beside the deck framing the launch area.
  - `cinder-block-stack-b` — `aabb`: neat stack of red bricks beside the deck framing the workshop vibe.
  - `garden-hedge-west` — `aabb`: lush green garden bushes flanking the west side of the deck-to-patio descent.
  - `garden-hedge-east` — `aabb`: lush green garden bushes flanking the east side of the deck-to-patio descent.
  - `patio-planter-a` — `cylinder`: terracotta/stone planter along the lower patio edge (routable around on multi-lane tracks).
  - `patio-planter-b` — `cylinder`: terracotta/stone planter along the opposite patio edge (routable around on multi-lane tracks).
  - `backyard-fence` — perimeter visual low wooden slat fence with greenery peeking over, keeping the sky wide open.
- **Start Anchors:**
  - `elevated-start` (`elevated`, `y ≈ 13.5m`) — positioned at the wooden deck lip facing down across the pavers toward the finale pad, with `>= 10m` flat adjacent deck space for `side-lineup`.
  - `ground-start` (`grounded`, `y ≈ 1.2m`) — level paver start for `flat` / `rolling` Toy Plastic or Circuit runs.
- **Track Support Props:** `cinder-blocks` (`bp.support_style = "cinder-blocks"` resting on `floor_y` / deck height; never ocean piers).

## Track Compatibility
- **Allowed Track Types:** `any`
- **Allowed Topologies:** `["sprint", "circuit"]`
- **Allowed Elevations:** `["downhill", "rolling", "flat"]`
- **Recommended Max Width:** `wide` (`9.8m` max; keeps backyard proportions toy-scale)
- **Support Floor Height (`floor_y`):** `0.0`

## Atmosphere & Lighting
- **Default Lighting:** `day`
- **Lighting Modes Feel:**
  - `day`: Crisp midday garden sunshine, bright blue sky with soft clouds (key backdrop for the `under-track` sky shot), weathered deck planks, cool grey pavers.
  - `sunset`: Warm golden late-afternoon patio glow with long fence/bush shadows.
  - `night`: Cozy backyard patio-lamp ambiance with subtle moonlight on the water tank.
- **Palette Anchors:** Sky `#8CC8F5` (day), Deck Wood `#5A4A3F`, Stone Pavers `#7B8086`, Garden Foliage `#3E7A38`, Cinder Block `#9AA0A6`, Brick `#A84D3B`, Fence `#8C6747`.

## Camera Hints
- **Distance / Height Scale:** `0.90` / `0.85`
- **Bounds & Sightline Cutout:** `allow-outside-bounds: true`, `sightline-cutout: false`, `min_cam_y: 0.55` *(low enough for `under-track` and eye-level `finale-side` shots)*
- **`auto` Camera Shot Bias:** `{ "tv": 1.1, "flyby": 1.2, "chase": 1.0, "orbit": 0.9, "loop-crane": 0.7 }`

## Finale Pad Slots
- **Native Finale Anchors:** None (all finales bind via adaptive patio pads).
- **Adaptive Finale Pad:** `patio-pad` seated flush on the lower stone pavers (`y = 0.0`), aligned downhill from `elevated-start` (`16m × 10m × 16m`, `preferred_finale_ids: ["water-splash", "photoshoot-stop", "none"]`), with unobstructed sightlines on both lateral sides of the tank for `finale-side` camera framing.

## New Bricks Needed
- None.

## Verification, Propagation & Opt-In Checklist
- [x] Checked existing **Finales** for native vs. adaptive binding: `water-splash` (adaptive `water-canister` — **`unverified`**, live test required) and `photoshoot-stop` bind adaptively on `patio-pad`; `shelf-slot` stays excluded from `backyard` (no `collector-shelf` native wall).
- [x] Checked existing **Events**: `race`, `show`, `circuit`, and `pursuit` opt in; `endless` auto-excludes `backyard` (requires `unbounded`).
- [x] Checked existing **Track Types**: `toy-plastic` and `water-chute` both opt in (`any`).
- [ ] Update `tv-godot/assets/contracts/scene-catalog.json` (`stages[]`) during implementation `[T-01]`.
- [ ] Register `BackyardBlueprint` in `LocationBlueprintRegistry` (`[T-02]`) and `BackyardEnvironment` in `EnvironmentRegistry` (`[T-03]`).
- [ ] Runtime hygiene checked (batched `MultiMeshInstance3D` for repeated deck/fence/hedge/paver clutter, zero per-frame hot-loop allocations).
