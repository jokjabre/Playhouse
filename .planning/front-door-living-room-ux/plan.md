# Front-Door Starter Scenes, Lighting Polish & 10-Foot Living-Room UX

- **Session:** `.planning/front-door-living-room-ux/`
- **Origin:** Persona Panel Baseline (`.personas/reports/2026-12-29-baseline-top5.md` · Priorities #1, #3, and #4)
- **Guardrails:**
  - Keep `Design Studio` gated off by default in Settings (`designStudioEnabled == false`); never expose physics sliders inside `Pick & Play`.
  - Keep `PlayHud` controls as high-frequency shortcuts only; preserve every canonical setting home (`.instructions/Settings.md`).
  - Keep `_track_tex_cache` bounded and shader paths compatible with both Vulkan Forward+ and WebGL2 (`gl_compatibility`).

## Task Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  1  |   6   |     1      | **8** |
|  LOCAL   |  0  |   0   |     0      | **0** |

## Phase 1: Curated Starter Scenes & Visual Picture Cards

### Wave 1.1: Built-In Scene Catalog & Picture Deck

- [T-01] Author 10 meaningful v6 built-in starter scenes in `builtin-scenes.json` - **[CLOUD] [flash]**
  Populate `tv-godot/assets/contracts/builtin-scenes.json` (`factoryScene` + `builtinScenes[]`, all `schemaVersion: 6` using only valid IDs from `scene-catalog.json`) with zero mechanical overlap — covering every shipped Stage, Lighting, Track Style, Event, and Finale:
  1. `builtin-ocean-splash` — **Ocean Splash** (`over-sea`/day, `mixed`, `race`, `water-splash`, `rainbow-classic`) — cheerful flagship default.
  2. `builtin-midnight-duel` — **Midnight Cop Duel** (`over-sea`/night, `flow`, `pursuit`, `water-splash`, 2–3 car evader-vs-police duel using `pursuer`/`evader` roles + glowing lightbars) — tense head-to-head night chase.
  3. `builtin-sunset-drift` — **Sunset Drift Circuit** (`over-sea`/sunset, `twisty`, `circuit`, `photoshoot-stop`, `drifter` AI role) — tight hairpins, laps, drifting, and spotlight finish.
  4. `builtin-stunt-park` — **Sky Stunt Park** (`over-sea`/day, `stunts`, `race`, `water-splash`, `police-stunt-squad`) — multi-loop aerial stunts.
  5. `builtin-monster-jumps` — **Monster Jumps** (`over-sea`/day, `hill-jumps`, `race`, `water-splash`, `monster-highway`, `physicsProfileId: "big-air"`) — oversized trucks & big air.
  6. `builtin-viviva-highway` — **Viviva Speed Demons** (`over-sea`/sunset, `highway`, `race`, `water-splash`, custom fleet starring `viviva-auto` with `glued-rails` on long boosted straights) — pure top-speed showcase.
  7. `builtin-bedroom-shelf` — **Bedroom Shelf** (`kids-bedroom`/day, `mixed`, `race`, `shelf-slot`, `rainbow-classic`) — indoor under-bed/desk run into Collector Shelf.
  8. `builtin-bedtime-calm` — **Bedtime Calm** (`over-sea`/sunset, `flow`, `endless`, `none`, `toddler-chill-cruise` with `sirenMode: "off"`, `emergencyLightsEnabled: false`, `simSpeed: 0.75`, tags `["chill", "calm", "sunset"]`) — quiet, siren-free wind-down.
  9. `builtin-chaos-lab` — **Chaos Physics Lab** (`over-sea`/day, `stunts`, narrow `4.2m` track with full hazards, `race`, `water-splash`, `physicsProfileId: "free-physics"`, `ruleConfig: { packCatchUp: false }`, tags `["stunts", "chaos"]`) — extreme tinkerer stress-test rig.
  10. `builtin-hill-show` — **Spotlight Show** (`over-sea`/day, `hill-jumps`, `show` with `staggeredSolo: true`, `photoshoot-stop`, `rescue-hill-jumpers`) — one-by-one jump showcase.
  Verify with `node scripts/check-parity.mjs`, `npm test`, and headless Godot tests.

- [T-02] Upgrade `DeckScenesTab` to large visual picture cards & hide empty filter chips - **[CLOUD] [flash]**
  Update `tv-godot/src/ui/host/deck_scenes_tab.gd` and `tv-godot/src/ui/host/card_art_badge.gd`:
  - Render bold, 10-foot-readable picture cards (prominent art thumbnail reflecting Stage + Lighting + Fleet palette, crisp 2–3 word title, compact mood/finale pill, one-click/OK instant launch).
  - Dynamically hide filter chips whose matching count is `0` (`My Scenes`, `Favorites`, `Community` when offline/empty, or unused vibe tags) so users never see dead filter walls.
  - Ensure `Chill` / `Calm` filter surfaces `builtin-bedtime-calm` cleanly with zero sirens.

- [T-03] De-clutter `ToyboxDeck` front door by keeping `Live Mix` controls off the `Scenes` tab - **[CLOUD] [flash]**
  Update `tv-godot/src/ui/host/toybox_deck.gd` so when `active_tab == "scenes"`, the `Live Mix` lock/roll bar (`Everything Random`, `Roll Unlocked`, `Pin Setup`, `Unlock All`, `+ Save Mix`) is hidden or collapsed into a single quiet `Mix Your Own →` tab cue—keeping `Live Mix` prominent on builder tabs (`Events`, `Worlds`, `Car Packs`, `Tracks`, `Look & Feel`) where users actively lock pillars.

## Phase 2: Lighting Warmth & Specular Glare Restraint

### Wave 2.1: Track Glare Clamp & Bedroom Warmth

- [T-04] Clamp harsh specular track-crest glare without losing glossy toy identity - **[CLOUD] [flash]**
  Inspect and tune `tv-godot/src/rendering/track/track_surface_common.gdshaderinc`, `track_surface_opaque_lit.gdshader`, `track_surface_clear.gdshader`, and `tv-godot/src/rendering/track/track_materials.gd` to eliminate whiteout specular glare on crests (lowering `spec_strength` / tightening specular cap and grazing fresnel ceiling under Day & Sunset lighting) while keeping the orange plastic crisp and saturated across both Vulkan Forward+ and WebGL2 (`gl_compatibility`).

- [T-05] Warm `Kid's Bedroom` walls/ceiling & balance indoor contrast - **[CLOUD] [flash]**
  Tune `tv-godot/src/rendering/environment/kids_bedroom_environment.gd` and `tv-godot/src/rendering/environment/lighting_presets.gd` so walls and ceiling stop clipping harsh sterile white: shift diffuse/ambient wall bounce slightly warmer (cozy daylight / golden-hour friendly), soften top-down washout, and verify toy car paint and emergency lightbars remain punchy and legible.

## Phase 3: 10-Foot TV-Remote HUD & Zero Error Jargon

### Wave 3.1: Lean Play HUD, Bold Focus & Clean Copy

- [T-06] Simplify `PlayHud` to a 4-button 10-foot TV bar with bold focus & `More ▾` popover - **[CLOUD] [pro]**
  Refactor `tv-godot/src/ui/host/play_hud.gd`, `tv-godot/src/ui/host/host_ui_shell.gd`, and `tv-godot/src/ui/theme/toybox_widgets.gd`:
  - Trim the bottom bar to **4 large, plain-English primary buttons** (`Shows`, `Pause`, `Next`, `Mute`) plus a compact `More` button that opens a lightweight quick popover for secondary live actions (`Camera`, `Prev` when history exists, `Replay`, `Speed`, `Drive`, `Siren Pulse`, and `Design Studio` only when `designStudioEnabled == true`).
  - Add a quiet desktop keyboard shortcut (e.g., `F9`) to toggle/open Design Studio for power users without exposing any Studio button on `Pick & Play`.
  - Keep the bottom dock slim and offset cleanly below the hero car silhouette in `Chase` view; increase top-left scene badge font size (`Stage`, `Cars`, `Lighting`) for 10-foot legibility.
  - Strengthen `ToyboxWidgets` focus styleboxes (thick high-contrast border + subtle elevation tint) so TV D-pad focus is unmistakable from 10 feet away, and verify `HostUiShell.handle_back()` always unwinds modals/popovers cleanly back to `SURFACE_PLAY`.

- [T-07] Hide unconfigured Remote pill & replace developer error jargon with calm copy - **[CLOUD] [flash]**
  Update `tv-godot/src/ui/host/play_hud.gd` and `tv-godot/src/ui/settings/settings_streaming_tab.gd`:
  - Do not display the top-right `Remote • CODE` pill on `PlayHud` when remote pairing is unconfigured/inactive (show it only when remote signaling is active or paired; pairing setup remains accessible via Settings).
  - Replace raw developer text (`Local Mode (Remote Unconfigured)`, `App Version: v1.0.0 · Check failed`) with plain-English states (`Phone Remote unavailable offline` / keep update status quiet as `App Version: v1.0.0` unless an explicit user-triggered check succeeds or reports a friendly retry prompt).

## Phase 4: Verification, Docs Sync & Visual Audit

### Wave 4.1: Parity, Smoke Tests & Screenshot Check

- [T-08] Sync docs/smoke tests, verify parity, and audit rendered screenshots - **[CLOUD] [flash_lite]**
  Update `.instructions/Settings.md` to reflect the 4-button Play HUD + `More` popover and `Scenes` picture-card layout, and update `tv-godot/tests/test_host_ui_smoke.gd` / `tv-godot/tests/test_remote_and_scenes.gd` if button lookups changed. Run `./scripts/verify.sh --quick` (confirm exit 0 and zero `SCRIPT ERROR` / `Parse Error` lines) and `node scripts/persona-snapshot.mjs --slug front-door-verify` (Docker or `--setup-cloud`), then inspect `01_play_hud_day.png`, `02_deck_scenes.png`, `06_settings_pairing.png`, `07_scene_sunset_stunts.png`, and `08_scene_bedroom_shelf.png` to confirm visual clarity. Do not rebuild Godot exports.
