# Kid's Bedroom (`kids-bedroom`)
<!-- Approved Stage (Location) specification following docs/templates/stage.template.md -->

A warm, fully enclosed toy-scale kid's bedroom where die-cast tracks launch from atop furniture or straight off the floor, weave around floor toys, and duck underneath a lofted twin bed, study desk, and chair — lit dramatically by a tall background window opening onto the outside sky across day, golden-hour sunset, and starry night, with a permanent wall-mounted Hot Wheels Collector Shelf built natively into the room.

## Category & Capabilities
- **Category:** `enclosed`
- **Capabilities (all 5 promoted to `scene-catalog.json`):** `[indoor, ceiling, aperture-lit, under-obstacle, collector-shelf]`
  - Explicitly omits `open-water`, `sky-open`, `outdoor`, and `unbounded` so `endless` auto-excludes cleanly and `water-splash` automatically binds its `adaptive` tank rig.
  - Uses environment-agnostic `under-obstacle` (rather than room-locked `under-furniture`) so the same capability applies to beds/desks indoors as well as fallen logs, rock arches, and bridges on outdoor stages (e.g., narrow forest paths).
  - Declares `collector-shelf` so `shelf-slot` resolves **`native`** binding directly against the room's built-in wall shelf.
  - **Tags:** `["indoor", "bedroom", "enclosed", "aperture-lit", "cozy", "toy-scale"]`

## Spatial Bounds & Obstacles
- **Scale Reference:** Playhouse cars are `0.72m` wide (~24× real 1:64 die-cast scale), making a real `~4.0m × 2.5m × 3.3m` kid's bedroom feel authentically miniature at `96m × 42m × 80m`.
- **Play Volume:** `96m × 42m × 80m` centered on XZ (`x: -48..+48`, `y: 0..42`, `z: -40..+40`), `floor_y = 0.0`, ceiling `y = 42.0`, `min_track_y = 0.8`, `max_track_y = 26.0`, `out_of_bounds_y = -2.0`.
- **Fully Enclosed Architecture + Background Window Wall (`z = -40m`, North wall):**
  - Complete 4-wall + ceiling room; interior walls (`±X`, `±Z`) and ceiling (`y = 42m`) use single-sided inward-facing geometry (`cull_back`) so exterior/wall-grazing cameras never clip into opaque backsides.
  - Framed double-casement window opening (`x: -22..+22`, `y: 12..34`) cut directly into the `-Z` back wall (4 wall panels framing a true open aperture) revealing the live `SkyDome` + stylized outside silhouette backdrop (treetops, rooftops, clouds/stars).
- **Permanent Native Collector Shelf (`collector-shelf-wall`, East wall):**
  - Always present in `KidsBedroomEnvironment` along the East wall (`x: +42..+47`, `y: 4.5..17.5`, `z: +4..+24`), built to match `ScriptedSlotFinale.compute_slot_transform()` 1:1 (4×4 cubbies, front LED strip accents, mounting trim).
  - When `finale == "shelf-slot"` (`binding == "native"`): acts as the live landing shelf (zero duplicate cabinet emitted by `ShelfSlotFinaleRig`).
  - When `finale != "shelf-slot"`: remains mounted in the bedroom background as a permanent room landmark (with decorative static display cars/trophies in select cubbies so the room feels lived-in).
- **Key Landmarks & Obstacles:** *(volumes the track routes around/over/under and the camera fades via sightline cutout)*
  - `bed-mattress` — `aabb` (`x: -44..-16`, `y: 6.5..12.5`, `z: -16..+24`), elevated bed frame & patchwork quilt; blocks high track & camera sightlines while leaving a **`6.5m`-tall open under-bed tunnel** (`y: 0..6.5`) between the corner legs.
  - `bed-legs` (4×) + `bed-headboard` — `aabb` (`y: 0..6.5` legs, `x: -44..-41`, `y: 0..18` headboard), solid corner posts defining a `36m` (long-side) × `20m` (short-side) clear under-bed span.
  - `study-desk-top` — `aabb` (`x: +12..+44`, `y: 11.0..13.0`, `z: -36..-20`), elevated desktop directly beneath/beside the background window with lamp/books/monitor props (`y: 13..20`); leaves a **`21m`-wide × `11.0m`-tall under-desk passage** (`x: +14..+35`) bathed in direct window light.
  - `study-desk-pedestal` + `study-desk-leg` — `aabb` (`x: +35..+44` drawers, `x: +12..+14` side leg, `y: 0..11.0`), solid floor supports framing the under-desk tunnel.
  - `study-chair` — `aabb` seat/backrest (`x: +18..+28`, `y: 5.8..14.0`, `z: -14..-6`) + `cylinder` base/legs, angled slightly away from the desk as a floor-level obstacle/chicane near the window shaft.
  - `bookshelf-unit` — `aabb` (`x: +38..+47`, `y: 0..28.0`, `z: -18..-2`), tall toy & book cubby cabinet on the North-East wall beside the native Collector Shelf; solid obstacle and elevated launch shelf option.
  - `nightstand` — `aabb` (`x: -44..-32`, `y: 0..9.5`, `z: -36..-24`), bedside table with warm glowing lamp (secondary practical light accent in `sunset` and `night`).
  - `toy-chest` — `aabb` (`x: -36..-16`, `y: 0..8.5`, `z: +28..+38`), colorful open-lid storage chest on the South-West wall; track curves cleanly around it.
  - `floor-blocks` (2–3 clusters) — `aabb` / `cylinder` (`y: 0..7.0`), oversized wooden alphabet blocks and ring-stacker toys near the central patterned rug (`y = 0.02`, visual-only) for playful S-curves and sightline depth.
- **Explicit Under-Obstacle `LandmarkAnchor`s:**
  - `under-bed-tunnel` — threads low (`y: 1.4m`, clearance `5.0m`) straight underneath `bed-mattress` between the legs.
  - `under-desk-pass` — threads low (`y: 1.6m`, clearance `9.0m`) underneath `study-desk-top` right through the window sunbeam.
  - `rug-chicane` — sweeps across the sunlit central play rug around `floor-blocks` and `study-chair`, framing hero camera views toward the background window.
- **Mixed Start Anchors (Elevation-Aware):**
  - **Elevated starts (`downhill` / slope runs):** Launch from atop bedroom furniture — e.g. `desk-top-start` (`y: 14.2m`, atop/beside `study-desk-top` under the window) or `bookshelf-ledge-start` (`y: 17.5m`, off the `bookshelf-unit` / window ledge) — diving down to weave under the bed and desk.
  - **Grounded starts (`flat` / `rolling` sprints & circuits):** Floor-level launch pads (`y: 1.4..3.2m`) on the open South-West / West floor beside the rug for level or gently rolling runs and closed circuits.
- **Track Support Props:** Plastic risers/piers anchored cleanly to `floor_y = 0.0` (existing `ToyPlasticTrackProvider` already disables ocean foam rings when `open-water` is absent and seats piers at `floor_y - 0.25`).

## Track Compatibility
- **Allowed Track Types:** `any` *(ceiling `42m` and under-obstacle clearance `6.5m+` accommodate `toy-plastic` and future flat/tubular track types; loops restricted to open-floor zones away from `bed-mattress` and `study-desk-top`)*
- **Allowed Topologies:** `["sprint", "circuit"]` *(excludes `endless` via omitting `unbounded`)*
- **Allowed Elevations:** `["downhill", "rolling", "flat"]`
- **Recommended Max Width:** `wide` (`9.8m` default fits comfortably inside the `20m+` under-bed/under-desk spans; caps `mega` `14.0m` out)
- **Support Floor Height (`floor_y`):** `0.0`

## Atmosphere & Lighting
- **Default Lighting:** `day`
- **Hero Light Source Architecture (Background Window):**
  - Single `DirectionalLight3D` positioned outside the `-Z` window wall, angled diagonally down into the room (`+Z`, slight `+X/-X` per time-of-day) so real directional shadows cast the window frame & mullions across the rug, bed, and track on shadow-enabled tiers.
  - Live `SkyDome` + simple layered exterior silhouette backdrop (trees/rooftops) visible through the open window aperture.
  - Translucent unshaded **window sunbeam light shafts** (2–3 soft angled quad prisms) + a subtle **projected window light-patch** on the floor/rug so the window reads unmistakably as the light source even on low/WebGL2 quality tiers where shadows are off.
- **Lighting Modes Feel:**
  - `day`: Crisp sunny morning blue sky outside the window; bright warm-white sunbeam pouring across the honey-oak floor & rug; soft sky-blue ambient bounce in shaded under-bed/under-desk zones (`#9CD0F5` exterior sky, `#FFF6E5` sunbeam, `#D9E8F7` cool shadow fill).
  - `sunset`: Low-angle golden-amber sun streaming almost horizontally through the window (`#F49D6E` sky, `#FFB06B` long warm floor rectangles, warm peach bounce); bedside nightstand lamp switches on with a soft warm glow.
  - `night`: Deep starry indigo sky outside (`#0F1B3D`) with cool silver-blue moonlight shafts (`#A8C7FF`) across the rug, contrasted by warm emissive accents inside the room — glowing bedside nightlight lamp (`#FFBE6B`), star/fairy string lights along the headboard/window frame, collector-shelf cyan LED glow, and bright car lightbars/headlights popping in the cozy dimness.
- **Palette Anchors:**
  - Walls: warm cream / soft butter-pastel (`#F4EBDC` day, shifted warmer/cooler per lighting mode) with painted baseboard & window trim (`#FAF7F0`) and subtle framed wall posters.
  - Hardwood floor: warm honey oak (`#C48B54`) with central woven color-block play rug (`#3B82C4` / `#E8A838` / `#D95B43`).
  - Furniture: painted white/natural birch frames, denim-blue & terracotta quilt on bed, sunny primary-color toy accents (slightly lower saturation than cars so racers always pop first).

## Camera Hints
- **Distance / Height Scale:** `0.78` / `0.75` *(already wired in `camera_broadcast_shots.gd` `_get_distance_scale` / `_get_height_scale`, `unverified` live on enclosed stages)*
- **Bounds & Sightline Cutout:** `allow-outside-bounds: false`, `camera_bounds_aabb: (-45.5, 1.8, -37.5) .. (+45.5, 38.8, +37.5)`, `sightline-cutout: true` (`radius: 3.0m`)
  - Drives `CameraOcclusionProber` per frame against furniture `ObstacleVolume`s (`bed-mattress`, `study-desk-top`, `study-chair`, `floor-blocks`) using 4×4 Bayer screen-door dither fade in `world_prop.gdshader` (`u_prop_fade`), keeping opaque sorting clean on Mobile Vulkan and WebGL2.
- **`auto` Camera Shot Bias:** `{"tv": 1.15, "chase": 1.25, "front": 0.9, "flyby": 1.1, "hood": 1.15, "orbit": 0.75, "loop-crane": 0.65}`

## Finale Pad Slots
- **Native Finale Anchors:**
  - `bedroom-native-shelf-pad` (`preferred_finale_ids: ["shelf-slot"]`) — Aligned 1:1 with the permanent East-wall Collector Shelf (`entry_yaw = 0.0` facing `+X` straight into the shelf's open front, `entry_gap = 9.5m` for the kicker jump, `floor_y = 4.45m` matching shelf lip elevation). Binds **`native`** to `shelf-slot` via `collector-shelf` capability.
- **Adaptive Finale Pads:**
  - `bedroom-floor-pad` (`preferred_finale_ids: ["photoshoot-stop", "water-splash", "none"]`) — Open floor-level pad (`floor_y = 0.0`, `local_width: 18m`, `local_depth: 18m`) on the South-East bedroom floor clear of the wall shelf, bed, and desk so `photoshoot-stop` (`photoshoot-pad`) and `water-splash` (`water-canister`) sit cleanly with the permanent Collector Shelf and sunlit window visible in the background.
- **Recommended Finales:** `["shelf-slot", "photoshoot-stop", "water-splash", "none"]`

## New Bricks Needed (Approved)
- `NEW: indoor`, `NEW: ceiling`, `NEW: aperture-lit`, `NEW: under-obstacle`, `NEW: collector-shelf` — All 5 promoted to `tv-godot/assets/contracts/scene-catalog.json`; `collector-shelf` wired as `shelf-slot`'s `nativeCapability`.
- `NEW: finale-pad-routing-filter` — `preferred_finale_ids: PackedStringArray` on `LocationBlueprint.FinalePadSlot`.
- `NEW: start-anchor-elevation-filter` — `elevation_tags: PackedStringArray` on `LocationBlueprint.PoseAnchor`.
- `NEW: world-prop-dither-cutout` — 4×4 Bayer screen-door dither `discard` in `tv-godot/src/rendering/shaders/world_prop.gdshader` driven by `u_prop_fade`.
- `NEW: window-light-shaft` — Translucent sunbeam/moonbeam shaft + floor light-patch synced to `day`/`sunset`/`night`.
- `NEW: kids-bedroom-card-art` — Procedural `CardArtBadge` branch for `kids-bedroom`.

## Unverified Existing Bricks Exercised Live (Must Test & Tune!)
1. `TrackRouter` (`tv-godot/src/core/track/track_router.gd`) — `unverified` (dormant); needs length/elevation/style/endcap/under-obstacle/multi-pass routing support.
2. `TrackCircuitBuilder` enclosed obstacle path (`bp.uses_spatial_routing() == true`) — `unverified` (dormant); needs intermediate B-spline obstacle validation, under-obstacle routing, and finale-pad spur filtering.
3. `WaterCanisterFinaleRig` + `WaterSplashFinale` (`binding == "adaptive"`) — `unverified` (dormant); first live test.
4. `ShelfSlotFinaleRig` (`binding == "native"`) + `ScriptedSlotFinale` (`get_native_capability() -> "collector-shelf"`) — `to-build` / `unverified` on fixed indoor pad.
5. `PhotoshootPadFinaleRig` on fixed indoor `FinalePadSlot` — `unverified` in enclosed bounds.
6. `CameraModes` enclosed bounds clamping (`allow_outside_bounds = false`, `camera_bounds_aabb`) + `CameraBroadcastShots` `distance_scale` / `height_scale` — `unverified` (dormant).
7. `CameraOcclusionProber` + `world_prop.gdshader` `u_prop_fade` — `unverified` / not yet wired into `EnvironmentProvider` / `main.gd`.

## Step 4 Propagation & Opt-In Decisions (Approved)
- **Finales:** `shelf-slot` → **Native** (`collector-shelf`, recommended default, always present in room; `over-sea` stays `adaptive`); `photoshoot-stop` → **Adaptive** on `bedroom-floor-pad`; `water-splash` → **Adaptive** (`water-canister`) on `bedroom-floor-pad`; `none` → allowed where event permits.
- **Events:** `race`, `show`, `circuit`, `pursuit` → **Opt in**; `endless` → **Stay excluded** (no `unbounded` capability).
