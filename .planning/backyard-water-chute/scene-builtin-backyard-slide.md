# Backyard Water Slide (`builtin-backyard-slide`)
<!-- Approved scene preset (Rev 2) matching docs/templates/scene.template.md -->

Sunny backyard water-chute showcase: 10 randomized die-cast cars line up beside a rushing chute and clear wet ramp, drop one-by-one with under-track sky shots, and pile up through rising bubbles inside a transparent patio water tank before draining for the next round.

- **Stage:** `backyard` (`day` lighting)
- **Track:** `water-chute` *(style `slide-run`, length `short`, width `single` [`1.4m`], elevation `downhill`, `trackConfig: { "surfaceMode": "hybrid-clear", "clearEndRatio": 0.30, "chuteColor": "#262B31" }`)*
- **Event:** `show` *(`ruleConfig: { "staggeredSolo": true, "packCatchUp": false, "staging": "side-lineup", "startState": "drop-in", "launchTrigger": "auto" }`)*
- **Finale:** `water-splash` *(adaptive transparent `water-canister` tank on `patio-pad`)*
- **Toy Box:** *(inline custom randomized fleet)*
  - **Fleet & Car Count:** `custom` (`10` cars — 10 slots each with `randomFields: ["chassis", "paint", "accent", "livery", "wheels"]` so every `replay_round()` rolls 10 brand-new varied die-cast cars with zero extra event flags)
  - **Car Size:** `classic` (`0.72m`)
  - **Camera:** `auto` *(4-beat showcase sequence)*
  - **Sound Pack:** `plastic-toy` *(reused until future sound redesign)*
  - **Physics Profile:** `classic`
  - **Look Theme:** `bright-toybox`
  - **Playback Speed (`simSpeed`):** `1.0`
  - **Sirens:** `off`
- **Mix Recipe Locks (`locks`):** `{}` *(standard preset; locking the scene loops `replay_round()` with tank drain + fresh randomized cars, while `auto_variety = true` naturally rotates away after the 10-car round completes)*
- **Card Metadata:** Tags `["day", "backyard", "water", "chill", "show"]`, Accent `#0EA5E9`, Badge `"WATER SLIDE"`

## Reused Fragment Upgrades Required (`show` + `water-splash`)
- **`show` (Spotlight Show):**
  - `NEW: side-lineup` placement rule brick (`ruleConfig.staging = "side-lineup"`, auto-selected on `single` width tracks).
  - `drop-in` start state (**`unverified`** — ~1.2s hero tilt/showcase hover above the launch mouth before dropping cleanly onto the track).
  - `NEW: launch-trigger(auto|manual)` takeoff seam (`ShowRuleSet.trigger_next_launch() -> bool`, `ShowRuleSet.cycle_next_car(delta: int) -> void`). Defaults to `"auto"`; future D-pad OK / Left-Right wiring arrives in a separate interactive-mode conversation.
  - 4-beat `auto` camera sequence adding `NEW: under-track` and `NEW: finale-side` director shots.
- **`water-splash` (Adaptive `water-canister` — `unverified`):**
  - Reuse existing transparent tank geometry (no tank redesign needed; verify glass clarity from `finale-side`).
  - Add rising underwater bubble plumes via `ParticlePool`.
  - Add zero-GC settled-car separation & vertical resting support inside `tank_bounds` so all 10 cars pile up playfully on the tank floor and drain cleanly on `replay_round()`.

## Verification Checklist
- [ ] All chosen Stage, Track, Event, Finale, and Toy Box IDs satisfy every envelope constraint (`backyard` allows `sprint` / `downhill` / `single`; `water-chute` allows `sprint` / `slide-run` / `single` / `downhill`; `show` requires `finale != none`).
- [ ] Live-verify `unverified` bricks: `water-canister` rig clarity & alignment, `single` (`1.4m`) trough containment, and `drop-in` hover-to-slide transition.
- [ ] Confirm `FinaleRuntimeContext.clear_step_outputs()` and `camera_exclude_finished_racers` prevent settled tank cars from hijacking the active camera.
- [ ] Add `builtin-backyard-slide` to `tv-godot/assets/contracts/builtin-scenes.json` (`[T-01]`) and pass `node scripts/check-parity.mjs`.
