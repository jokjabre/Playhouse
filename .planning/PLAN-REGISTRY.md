# Plan Registry

| Plan | Phase / Wave | Status | Details |
|---|---|---|---|
| fragment-foundation | | | 4-pillar catalog, unified Godot engine bricks, Mixed `auto` camera & matching Studio/TV/Remote UI |
| | Phase 1 / Wave 1.1: Shared Catalog, Schema & TypeScript Parity | finished | v4 `scene-catalog.json`, schema cleanup, TS filter/envelope resolver & tests |
| | Phase 2 / Wave 2.1: Unified Registries & Godot Envelope Resolver | finished | Fold `RunModeRegistry`/`FinishRegistry`, build `EnvelopeResolver` & group quotas |
| | Phase 3 / Wave 3.1: Canonical Track Styles, Marathon & Elevation | finished | 6 clean styles, `marathon` 650–1000m, `downhill`/`rolling`/`flat`, `endless` topology |
| | Phase 3 / Wave 3.2: Wire, Style & Verify `circuit` Topology | finished | Style/length/width/elevation support in `TrackCircuitBuilder` + headless tests |
| | Phase 4 / Wave 4.1: Start Formations, Start States & Takeoffs | finished | `single-file`, `split-rows`, `head-start`, `rolling`, `drop-in`, `staggered`, `waves` |
| | Phase 4 / Wave 4.2: AI Behaviors, Physics Modifiers & Interactions | finished | Rename `cop`→`pursuer`, add `overtaker`/`aggressive`/`high-grip`/`ghost`, tune dormant AI |
| | Phase 4 / Wave 4.3: Round End, Periodic Eliminations & Scoring | finished | `time-limit`, `last-each-lap`/`last-every`, `first-finishes`, `last-standing`, `group-resolved`, scoring |
| | Phase 5 / Wave 5.1: Mixed `auto` Camera Director & Focus Modes | finished | Track/event-biased Mixed `auto` director + `chase-pair`, `bubble-last`, `action-leader` |
| | Phase 6 / Wave 6.1: Envelope-Aware Web Studio & Remote UI | finished | Updated pickers, Track length/width/elevation controls, HUD cues, Surprise Mix |
| | Phase 6 / Wave 6.2: Godot Native TV HUD & Bridge Telemetry | finished | Live event HUD telemetry (`lap-counter`, `countdown`, `score-feed`, `group-status`) |
| | Phase 7 / Wave 7.1: Full Build, Visual Verification & Catalog Sync | done | T-26..T-28 verified & closed (29,889 Godot assertions, 38 TS tests, lint/build/parity/Web export green, `CATALOG.md` synced; adaptive water-tank & native shelf-wall kept `unverified`) |
| | | | |
| post-foundation-backlog | | | Postponed & planned features layered cleanly after `fragment-foundation` |
| | Phase 1 / Wave 1.1: Circuit Stunts & Jumps | not started | Vertical loops, ski-jumps & gap jumps inside `TrackCircuitBuilder` |
| | Phase 1 / Wave 1.2: `crossover` & `hybrid` Topologies | not started | Same-level self-intersecting loops & sprint/circuit hybrid tracks |
| | Phase 2 / Wave 2.1: Motorized `uphill` Elevation Profile | not started | Net-ascending hill-climb generation & powered drive assist |
| | Phase 3 / Wave 3.1: `podium` Finish Rig | not started | Scripted 1st/2nd/3rd stepped podium finale & celebration camera |
| | Phase 3 / Wave 3.2: `mega-jump` Finish Rig | not started | Steep launch kicker & glowing stunt hoop / distance target |
| | Phase 3 / Wave 3.3: `crash-pile` Finish Rig | not started | FreeBodyBridge destructible toy block/barrel/pin stack |
| | Phase 3 / Wave 3.4: Finish Registration, UI & Catalog Sync | not started | Register all 3 finishes, tests, opt-in review & template updates |
| | Phase 4 / Wave 4.1: Multi-Hit & Timed-Pin Takedowns | not started | Zero-GC hit points, timed-pin bust bar & feedback FX |
| | Phase 5 / Wave 5.1: Track Hazards System | not started | Zero-GC static/moving hazards, MultiMesh renderer & AI avoidance |
| | Phase 6 / Wave 6.1: Backlog Verification & Catalog Hygiene | not started | Full lint/test/export/visual pass & finalize `CATALOG.md` |
| | | | |
| scene-unification | | | Replace ShowPresets with v5 Scenes, full `Finish → Finale` rename, single canonical JSON contracts, interchangeable `toyBox`, rabbit-hole cuts & 3-surface UI (Full-Screen `Scenes`, Live `Workshop`, `3D Garage`) |
| | Phase 1 / Wave 1.1: Single Canonical JSON Contracts & `@contracts/*` Path Wiring | finished | v5 `scene-catalog.json`, `builtin-scenes.json`, `scene.schema.json` in `tv-godot/assets/contracts/` + `@contracts/*` alias & v5 docs |
| | Phase 2 / Wave 2.1: TS Types, Scene Resolver, Catalog Accessors & Envelope Parity | finished | v5 `Scene`/`Finale` types, interchangeable `toyBox`, chassis-only physics, cosmetic wheels, catalog-backed entities, variety/cloud/bridge alignment |
| | Phase 3 / Wave 3.1: Godot Catalog Loader, Scene Resolver & Zero-Duplication Entities | finished | v5 `SceneCatalogLoader`/`SceneLoader`, `BASE_TIME_SCALE = 0.78` (`0.25×–1.5×`), single `clear_track`, catalog-backed entities/track/sound packs |
| | Phase 3 / Wave 3.2: Complete `Finish → Finale` Rename Across Godot Core & Rendering | finished | Rename `core/finishes` & `rendering/finishes` → `finales/` and unify all `Finale*` classes/callers |
| | Phase 3 / Wave 3.3: Full Declarative Event Hydration & Full-Screen TV Visual Scene Picker | finished | Hydrate all `EventMeta` bricks in `ShowDirector`, unify topologies/quotas/stage filters, build TV visual `ScenePickerOverlay` |
| | Phase 4 / Wave 4.1: Full-Screen Visual `Scenes` Picker & Shared Visual Scene Card | finished | Auto-composed `SceneVisualCard`, full-screen `ScenesOverlay` (vibe filters, paused bg), Remote scene cards |
| | Phase 4 / Wave 4.2: Streamlined `3D Garage` & Single Live-Preview `Workshop` Builder | finished | Catalog-driven `3D Garage` (drop 2D `PackBuilder`/Tune), unified 4-pillar `WorkshopDrawer` (per-pillar Roll/Lock, Custom Track chips, `?dev=1` Dev Lab) |
| | Phase 5 / Wave 5.1: Unit Tests, Parity Scripts & CI Alignment | done | 38/38 TS tests, 28,859/28,859 Godot assertions (0 failures/errors), `check-parity.mjs` v5 OK, `.github/workflows/deploy.yml` updated |
| | Phase 5 / Wave 5.2: Templates, Docs Sync & Full Live Verification | done | `finale.template.md`/`.instructions/Finale.md` created, `CATALOG.md`/docs synced, Web/WASM export + `npm run build` green; Chrome DevTools unavailable for re-run live smoke |
| | | | |
| pursuit-event | | done | Add `pursuit` team chase event, `timed-pin-bust`, and `group-oob` bricks |
| | Phase 1 / Wave 1.1: Contract Schema, Catalog Entry & Docs Sync | finished | T-01..T-02 (`scene-catalog.json`, `CATALOG.md`, templates) |
| | Phase 2 / Wave 2.1: `group-oob` & `timed-pin-bust` Core Mechanics | finished | T-03..T-04 (zero-GC 120 Hz flat fields & pin detection) |
| | Phase 3 / Wave 3.1: `PursuitRuleSet` Registration & Hydration | finished | T-05..T-06 (`PursuitRuleSet`, `EventRuleRegistry`, `EnvelopeResolver`) |
| | Phase 4 / Wave 4.1: Headless Tests, Contract Parity & Build | done | T-07..T-08 (29,112 Godot assertions, 38 TS tests, Web export, lint/build green; tagged unverified until live smoke) |
