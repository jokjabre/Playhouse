# Visual Fidelity & Racing AI Overhaul — Full Idea Rapsheet

This document captures the full vision, every codebase root cause we found, every architectural principle, and every macro and micro creative idea from our session — for reference or future offloads, never as a creative cage.

---

## A. Core Philosophy: Pillar-Driven Identity on a High-Fidelity Neutral Canvas

1. **No Longer Bound by Low-End TV Graphics:**
   - Playhouse runs on capable PC & mobile hosts streaming to thin TV receivers (`apps/android-receiver/`) plus Web PWA.
   - All legacy Android TV / Mali-G31/G52 shortcuts (unshaded fake-lit shaders, disabled sky/IBL reflections, `128×64` textures, single orthogonal shadow map, disabled SSAO/bloom, translucent tracks as an occlusion crutch) are being reverted.
   - Keep WebGL2 / `gl_compatibility` safe guardrails (uniform control flow for `texture()`, `float` uniforms, tight varying packing, `ShaderWarmup` parity), while letting Vulkan desktop & capable mobile hosts shine at full fidelity.

2. **Pillar-Driven Feel (NOT One-Size-Fits-All "Toy Simulation"):**
   - The **core rendering engine** must be a **tone-agnostic, physically grounded PBR canvas**.
   - **The Pillars the user combines decide the identity and mood of the game:**
     - **Track (`TrackRendererProvider`)** defines the physical racing medium, material language, geometry profile, supports, barriers, and **allowed hazards**:
       - `toy-plastic` → *Hot Wheels Unleashed* tactile diecast toy simulation (molded glossy orange plastic, low rails, snap-joiners, boosters, force-field shimmer).
       - Future `stone-aqueduct` → weathered mossy stone arches, crumbling parapets, rushing water channels, fallen rubble — *rogue racers* feel.
       - Future `jungle-trail` → muddy packed earth, exposed roots, timber trestle bridges, mud pits & fallen logs — *jungle survivors* feel.
       - Future `asphalt-circuit` → dark textured tarmac, painted red/white kerbs, tire barriers, grandstands — *motorsport* feel.
     - **Stage (`EnvironmentProvider`)** defines the world, scale, sky/aperture lighting, atmosphere, and support-style hints (`marine-pier`, `indoor-blocks`, etc.).
     - **Toy Box (Cars / Fleet / Sound / Physics / Look)** defines the cast & surface finish (glossy Spectraflame diecast vs. dusty matte rogue racers vs. heavy rescue/off-roaders).
     - **Event & Finale** define the race format, stakes, and climax.

3. **Workflow & Creativity Principles:**
   - **Agnostic plumbing/contracts/parity** → cleanly offloaded to cloud waves.
   - **Art direction, shaders, 3D sculpting, lighting mood, VFX feel, camera feel, and AI racing personality** → crafted interactively with live visual/gameplay iteration.
   - **Fresh sessions per major slice** save tokens and keep focus sharp; within a slice, stay in one session to build and iterate.

---

## B. Current Codebase Cut Corners & Smoking Guns (What We Found)

| Area | Current Code Reality | Impact |
|---|---|---|
| **Lighting & IBL** | `tv-godot/src/rendering/environment/lighting_presets.gd` (lines 168–185) sets `env.sky = null`, `reflected_light_source = REFLECTION_SOURCE_DISABLED`, `SHADOW_ORTHOGONAL` (no cascades), no SSAO. | Everything looks flat/ungrounded; cars & glossy plastic have zero real world reflections. |
| **Track Rendering** | `tv-godot/assets/contracts/scene-catalog.json` (lines 164–168) defaults `clearTrack: true` (`0.42` alpha), `railHeightMeters: 0.87m` (taller than a 0.72m-wide car!). `tv-godot/src/rendering/track/track_materials.gd` builds a `128×64` flat stripe texture; `track_surface_opaque.gdshader` is `unshaded`; all props share one unshaded `_shared_vcol_prop_mat`. | Looks like a translucent glass chute with giant walls instead of iconic tactile track. |
| **Safety Fence** | `tv-godot/src/rendering/track/types/toy_plastic_track_provider.gd` (line 28) + `tv-godot/src/rendering/track/safety_barrier.gdshader` place a permanent `1.65m` tall cyan wired wall + 256 `SafetyFencePosts` lining the entire course. | Visual clutter everywhere; obscures cars and track silhouette. |
| **Camera** | `tv-godot/src/camera/camera_director.gd` (line 8) `compute_safe_camera_height` only probes `[-10..+5]m` along `s` (skipping loops) and has no opaque deck sightline check. | Low cameras (`front`, `chase`, `flyby`, `loop-crane`) assume you can see through translucent decks/loops. |
| **Cars** | `tv-godot/src/rendering/models/car_paint.gdshader` is `unshaded` matcap-only; `tv-godot/src/rendering/models/car_mesh_builder.gd` spins wheels without steering them; brake glow is faked via `g_force > 2.2`; `tv-godot/src/rendering/particles/particle_pool.gd` caps at 256 basic spheres. | Cars feel slightly disconnected from world lighting/shadows and visually stiff on turns. |
| **Worlds** | `tv-godot/src/rendering/environment/over_sea_environment.gd` is ONLY an ocean plane + gradient sky + 8-sided grey cylinder piers. `tv-godot/src/rendering/environment/kids_bedroom_mesh_builder.gd` is 100% untextured flat vertex-colored boxes with uniform roughness. | `Over Sea` feels empty; `Kid's Bedroom` has great layout but untextured blockout surfaces. |
| **Car AI ("Train on Rails")** | `tv-godot/src/core/rules/ai/ai_role_standard.gd` (lines 6–7): `evaluate_neutral` (used by Pack Race, Spotlight Show, Endless Run) is literally `pass`! Default `sideSlideScale` is `0.0`; default `rubberBanding` is `0.9` (`trigger_gap ~ 3.2m`, clamping leaders > `3.6m` ahead); identical straight cruise target for all cars. | Cars literally roll down their starting lateral rail at identical speeds with zero racing lines, zero drift, and zero overtaking. |

---

## C. Detailed Creative Vision Across All 4 Slices (Core + Minute Details)

### Slice 1 — Global PBR/IBL/Shadows Foundation + Opaque Hot Wheels Track + Force-Field Shield + Opaque-Safe Camera

#### 1A. Global Tone-Agnostic Rendering Foundation
- **Real PBR + Sky IBL:** Enable true `ProceduralSkyMaterial` / `Sky` environment lighting & `REFLECTION_SOURCE_SKY` on Vulkan/capable hosts (keeping spatial `SkyDome` + safe fallback where needed on legacy GL drivers) so metallic cars, glossy plastic, glass, and water reflect the actual sky and world colors.
- **Cascaded Shadows (PSSM):** Unlock 2–4 split directional shadows on Vulkan `High`/`Ultra` (keeping `SHADOW_ORTHOGONAL` on WebGL2 `gl_compatibility` per Knowledgebase ANGLE rules). Tight shadow distance around the pack so cars cast crisp shadows directly under their tires and onto banked walls, loops, and bedroom furniture.
- **Tactile Post-Processing:** Subtle ACES tonemapping, selective HDR bloom (glowing headlights, emergency strobes, exhaust flames, booster chevrons, sun glints, force-field impacts), and subtle SSAO on `Ultra` Vulkan for grounding crevices (wheels in arches, furniture-floor seams, track snap-joints).

#### 1B. Opaque-First Track & Camera Redesign
- **Opaque by default:** `clearTrack = false` globally; Clear Plastic + Opacity slider tucked inside Design Studio's Track Type Config (opacity slider only visible when Clear Plastic is toggled on).
- **Camera forgets transparency exists:**
  - Raise base vertical clearance on crests/valleys and extend `compute_safe_camera_height` to consider steep crests and nearby overlapping track ribbons (e.g. helixes / figure-8 overpasses).
  - Add a pure-core **track-ribbon sightline occlusion check** (camera → focus segment vs. nearby track samples/loops): if a solid deck or loop wall blocks the line of sight, smoothly bias camera elevation upward or shift laterally to the open side — zero snapping, zero jitter.
  - Tune `loop-crane` to always position on the **open/visible inner-side** of an opaque loop with slight elevation tilt so cars stay completely visible through the full 360° inversion.
  - Re-verify `front`, `chase`, `flyby`, `tv`, and `auto` director shots so none clip beneath or behind solid banked decks.

#### 1C. Iconic `ToyPlasticTrackProvider` ("Hot Wheels" Identity)
- **Low-Profile Sculpted Cross-Section:**
  - Default `railHeightMeters` drops from `0.87m` → **`~0.32–0.36m`** (axle/fender height so car bodies stand proudly above the track edges!).
  - Replace the flat rectangular rail slab with a true molded Hot Wheels silhouette:
    - Gently flared/beveled inner wall lip (so wheels rub smoothly).
    - Rounded/beaded top rail rim that catches a bright continuous specular highlight ribbon along curves and loops.
    - Recessed outer stiffening channel / flange on the outside wall + chamfered underside rib rail.
- **Injection-Molded Plastic PBR Surface:**
  - Upgrade the `128×64` flat stripe texture to a crisp high-res procedural albedo + **normal map + roughness map**:
    - Fine longitudinal molded guide grooves / micro-ribbing along the deck.
    - Subtle **satin-gloss tire-wear sheen** (slightly rougher scuffed tracks down lane centers, glossier plastic near inner edges and rail beads).
    - Subtle transverse **piece-joint seams** aligned to the snap-connector spacing!
    - Warm plastic sheen / subtle edge subsurface feel so orange (or any custom tint) looks like real translucent-edged molded ABS/polypropylene plastic even when 100% opaque.
- **Authentic Snap-Together Toy Hardware:**
  - **Snap-Joiner Clips:** Replace generic blue bars every `5.25m` with recognizable chunky **contrasting royal-blue / dark-slate snap-fit track joiners** that wrap around the outer rail flanges with visible latch tabs and underside rib sockets.
  - **Motorized Booster Housings (New Signature Landmark!):** Place sculpted toy **twin-wheel power boosters** right at `stunt_floor_speed` zones (before loops, big jumps, and long uphill climbs) — side housing pods, glowing animated directional chevron strips on the deck, and spinning foam-wheel silhouettes tucked inside the side housings! Visually explains the speed surge into stunts!
  - **Molded Track Mergers / Narrowings:** Where `TrackNarrowing` tapers the track width, render molded **choke-piece / Y-merger guide rails** with directional chevron markings and bold snap-collars at the entry/exit seams so narrowing feels like a deliberate toy piece, not a stretched mesh.
  - **Start Gate Launcher:** Replace plain slate boxes with a chunky toy **spring-loaded drop-gate gantry** — angled side towers, overhead numbered/branded crossbar, recessed glowing countdown light pods, and a physical drop-bar silhouette across the starting grid that snaps down at GO.
  - **Finish Arch:** Sculpted **checkered mechanical flip-flag finish gantry** with lane-aligned finish banners and celebratory LED strips.
  - **Stunt Jump Lips & Catch Funnels:** Replace flat striped takeoff planes with a slightly curved/flared molded **launch lip collar** with emissive chevron arrows, and add flared wing-guides on the landing deck lip.
  - **Loop Bracing:** Upgrade the unit-box loop clamps into proper molded **loop base cradles**, curved side-support A-frames, and a bold top apex clamp collar.
  - **Stage-Adaptive Track Supports:** Read `blueprint.support_style` so `toy-plastic` renders marine truss pylons/pontoons over `Over Sea`, and toy-scale stacked wooden blocks / books / clamp stands inside `Kid's Bedroom`.
- **Impact-Reactive "Force Field" Safety Shield (Replacing Cyan Catch-Fence & 256 Posts):**
  - Remove the 256 `SafetyFencePosts` and the permanently visible `1.65m` blue wired fence wall (`uses_barrier_posts() -> false` for `toy-plastic`).
  - Replace with a sleek, low-intrusion translucent barrier mesh above the low rail that is **virtually invisible at rest** (either `alpha = 0` or a whisper-faint 2–4% grazing Fresnel shimmer strictly along the bottom collar near the rail rim so you barely notice it until needed).
  - Pass a fixed ring-buffer of up to **6–8 active barrier impact points** (`vec4 impact_pts[6]` = `xyz` world pos + `w` decaying intensity `0..1`) via uniforms into `safety_barrier.gdshader`:
    - When any car scrapes or nearly vaults the rail (`notify_barrier_impact`), a **localized shimmering energy ripple / crisp micro-hex pulse** blooms right at the impact point (radius ~2–3m, brief 0.45s fade-out) with a bright cyan/white/warm-energy leading ripple ring — instantly communicating "there is an invisible containment shield keeping cars in bounds" while keeping 99% of the view completely unobstructed!
- **Hazards Polish (`toy-plastic`):**
  - Keep the jagged stress-whitened fracture cutouts in `TrackHazardMesh`, and elevate them with:
    - Subtle exposed underside stiffening ribs / jagged snap-tabs inside the hole edges.
    - Small toy-authentic caution chevron strips or warning edge paint slightly upstream so fast-moving players and viewers read upcoming holes/broken sides cleanly at high speed.

---

### Slice 2 — Car AI Overhaul (Killing the "Train on Rails")

#### 2A. Physics Foundation Tuning (So Cornering & Pack Battles Actually Happen)
- Raise default `sideSlideScale` in `scene-catalog.json` from `0.0` → **`~0.30–0.42`** so cars naturally experience centrifugal push in corners, lean on their outside tires, and *need* real racing lines (instead of sliding on invisible slot-car rails).
- Soften default `rubberBanding` from `0.9` → **`~0.48–0.58`** and tune the catch-up / leader-trim curve so:
  - Packs stay exciting and competitive without collapsing into a rigid 3-meter glue-train.
  - Breakaways, comebacks, and genuine lead changes happen naturally across every race.
- Differentiate chassis feel meaningfully using their `scene-catalog.json` `physics` (`mass`, `drag`, `downforce`, `grip`) + subtle AI behavioral affinity:
  - *Apex Proto:* high cornering speed, smooth late-apex hunter, eager slipstreamer.
  - *Twin-Mill:* straight-line muscle power, wide momentum exits.
  - *Baja GT:* ultra-stable grip on rough/narrow/hazard stretches.
  - *Monster Truck / Fire Truck / Santa Camper:* heavy momentum bullies, hold firm lanes in side-by-side contact.
  - *Police Cruiser:* sharp interceptor lines and aggressive dive-ins.

#### 2B. The New `AiRoleRacer` Brain (Replacing `pass` in `evaluate_neutral` for Pack Race & Endless Run)
1. **Seeded Per-Car Driver Personality (Deterministic):**
   - `ai_preferred_line`: natural bias (`-0.65..+0.65`) so different cars organically favor inside/outside/center lanes on straights instead of clustering identically.
   - `ai_aggression`: controls slipstream pass impatience, dive-bomb willingness into corners, and willingness to hold firm in door-to-door battles vs. yielding cleanly.
   - `ai_skill`: influences lookahead apex precision and tiny organic line imperfections (e.g., running slightly wide on a fast sweeper, then recovering — makes races look *human*!).
   - **Momentum Pace Waves (`ai_pace_phase`, `ai_pace_freq`):** Gentle, slow-cycling +/-4–7% pace rhythm per driver so different cars naturally surge forward, challenge for the lead, and ebb organically over a 30–90s race (breaking permanent parade order!).
2. **Lookahead Racing-Line Solver:**
   - Sample track curvature & bank angle across 3–4 lookahead probes (`8m`, `18m`, `32m`) using fast scalar sampling (`sample_track_scalars_at_s_into`).
   - Classic **Outside → Inside Apex → Track-Out** curve targeting:
     - Approach turns slightly wide on the outside.
     - Cut decisively toward the inside apex (`sign(curvature_lateral)`) as the corner arrives, factoring in `bank_angle` (high banks reward slightly higher momentum lines!).
     - Unwind smoothly on exit to carry maximum straightaway speed.
   - Straighten out quick S-chicanes instead of zig-zagging blindly.
3. **Active Slipstream → Committed Slingshot Overtaking:**
   - When closing on a slower car (`ds` in `2.0..11.0m`), instead of immediately dodging randomly or tailgating forever:
     - **Phase 1 (Draft Setup):** Briefly align into their wake (`tuck = true`) to trigger/build slipstream speed bonus.
     - **Phase 2 (Committed Pass):** Once closing within `~4.5m` (or when `draft_slingshot_timer > 0`), pick the **cleaner/wider side** (checking track bounds, upcoming corner inside advantage, safe cutout corridor, and neighboring cars), set `ai_overtake_side` + `ai_overtake_commit_timer` (`~1.2–2.0s` hysteresis), pull cleanly out of the wake, and power past!
4. **Side-by-Side Racing & Defensive Awareness:**
   - **Overlap Respect:** When alongside another car (`|ds| < 2.2m`), clamp desired racing-line target to leave racing room (`~1.15 * car_width`) instead of cutting across their bumper — creating thrilling 2-wide and 3-wide runs through sweepers!
   - **Subtle Defense:** High-aggression leaders approaching a corner with a challenger directly behind (`-5m < ds < -1.5m`) can shift slightly toward the inside apex to defend, forcing the attacker to take the brave outside line.
5. **Hazard & Survival Synergy:**
   - All racing-line & overtaking decisions still flow cleanly underneath `AiSurvival` (Layer 1 override + Layer 3 magnetic safe-interval clamp) so cars never dive into holes or off broken track edges while battling.
   - Keep `"show-solo"` clean/centered for Spotlight Show, and upgrade `"circuit"` (`overtaker`) to use the full `AiRoleRacer` brain with heightened lap-race overtake eagerness.

---

### Slice 3 — Cars & VFX Overhaul

#### 3A. Car Materials & Lighting (`car_paint.gdshader` + `CarMaterials`)
- Upgrade `car_paint.gdshader` from `unshaded` matcap-only to **true PBR** on `pbr_cars_enabled` tiers (keeping the ultra-fast unshaded path strictly for `ultra-low`/`performance` fallback):
  - Real directional light + **real shadow reception** + **real Sky/Probe IBL reflections** (maintaining the single-pass 1-draw-call-per-chassis MultiMesh UV2 material-ID architecture!).
  - **Spectraflame / Metallic Micro-Flake Clearcoat:** Procedural world/local-space micro-flake sparkle modulated by metallic & clearcoat sliders — diecast racers gleam like real metallic toys, while low-clearcoat/higher-roughness presets look like satin or dusty matte real vehicles.
  - **Upgraded Livery Atlas:** Bump `CarLiveryAtlas` resolution for razor-sharp flames, racing stripes, checkered patterns, police badges, rescue chevrons, and subtle panel seam/door-line shading!
  - **Richer Glass & Chrome:** Deep tinted polycarbonate glass with sharp Fresnel sky reflection; true high-metallic low-roughness chrome on bumpers, twin-mill blowers, exhausts, and riveted underbody plates.

#### 3B. Sculpted Chassis Geometry (`CarChassisCatalog`)
- Keep the shared wheelbase & single-surface MultiMesh contract while elevating every silhouette from simple extruded profiles + boxes into unmistakable hero models:
  - **Sculpted wheel-well arches / flared fenders**, recessed front grilles & headlight bezels, molded hoods with power bulges/vents, tapered A/B/C pillars, side mirrors, rear diffusers, dual/quad exhaust tips, and chassis-specific hero details (e.g. sculpted twin-mill supercharger intake butterflies, Apex Proto sculpted aero tunnels & swan-neck wing, Baja GT roll-cage & roof light pods, Monster Truck chunky axle/spring trusses & beefy treaded tires, Police push-bar bullbar & spotlights, Fire Truck hose reels & detailed ladder).
  - Higher-detail **4-style wheel meshes** (deep-dish lips, sculpted spokes, visible brake caliper/rotor hints, rounded tire sidewalls with subtle tread shoulder).

#### 3C. Living Car Motion & Lights (`CarMeshBuilder`)
- **Visible Front-Wheel Steering:** Rotate the 2 front wheels around local Y by `r.steer_visual_angle` inside `CarMeshBuilder.update_pack()` — instantly makes cornering, drifting, and overtaking feel alive!
- **Dynamic Suspension & Body Roll:** Drive visual body roll from lateral acceleration (`lateral_vel` / centrifugal load), nose-dive from `brake_intensity`, rear squat from launch/booster acceleration, and crisp compression+rebound on jump landings.
- **True Brake Lights:** Drive `car_paint.gdshader`'s taillight brake-boost from real `r.brake_intensity` (plus landing jolt) instead of the `g_force > 2.2` proxy.
- **Headlight Beams & Emergency Ground Glow:**
  - Soft additive volumetric/ground-projected headlight cones in Sunset & Night modes (batched in a single `MultiMeshInstance3D`!).
  - Subtle colored ground-bounce light pools under strobing emergency lightbars (red/blue police wash, red fire flash, amber hazard pulse) — huge drama at Sunset/Night without spawning expensive per-car shadow lights!

#### 3D. Upgraded VFX (`ParticlePool` & Trails)
- Expand `ParticlePool` beyond 256 basic spheres into **purpose-built batched VFX layers** (still GPU-offloaded, zero per-frame allocations):
  - **Velocity-Stretched Metal Sparks:** Bright golden-white spark streaks erupting on car-to-car door-bangs, rail scrubs, and hard jump bottom-outs.
  - **Tire Smoke & Drift Plumes:** Soft billowing puffs emitted from rear tires when `slip_intensity` spikes during fast corners, spin-outs, or heavy braking.
  - **Slipstream / Speed Ribbons:** Subtle translucent air-wake wisps trailing off high-speed drafting/slingshotting cars and booster launches.
  - **Rich Water Splashdowns:** Layered foam plumes + droplet spray arcs + wider multi-ring ocean disturbance on finale splashdowns.
  - **Hazard/Track Chips:** Subtle debris bursts when clipping broken edges or landing rough.

---

### Slice 4 — World Identity Overhaul (`Over Sea` & `Kid's Bedroom`)

#### 4A. `Over Sea` (`over-sea`) — From Empty Plane to Maritime Diorama
- **Horizon & Landmarks (Batched / Low-Draw-Call):**
  - Stylized **distant volcanic/coastal islands & sea-stacks** ringing the horizon at varied distances so every camera pan has depth and parallax.
  - A **coastal headland with a striped lighthouse** (rotating glowing beacon in Sunset & Night!) perched overlooking the bay.
  - **Floating toy/coastal sailboats & marker buoys** gently bobbing in the surrounding waters.
  - **Layered stylized clouds** drifting across the sky dome (catching golden rim light at Sunset, silver moonlit edges at Night) + distant wheeling **seagull** silhouettes.
- **Ocean Upgrade (`ocean.gdshader`):**
  - Deeper turquoise-to-navy depth gradient, richer dual-layer normal ripples with crisp sun-path glitter, animated shoreline/island/pier **foam collars**, and a livelier, glowing turquoise-froth splashdown basin around the finale zone.
- **Marine Track Supports:**
  - Replace 8-sided grey cylinders with structured **cross-braced marine truss pylons** seated on **floating pontoon collars / concrete footings** with animated foam rings lapping around them.

#### 4B. `Kid's Bedroom` (`kids-bedroom`) — Tactile Miniature Realism
- **Surface Materiality (`world_prop.gdshader` + Procedural Material Atlases/Textures):**
  - Replace flat untextured vertex-colored surfaces with rich procedural albedo + normal + roughness textures:
    - **Honey-oak planked hardwood floor:** Visible wood grain, subtle plank bevel joints, satin varnish reflections catching the window sunlight and orange track glow!
    - **Woven Play Rug:** Soft matte fabric weave micro-texture + stitched fringed border.
    - **Bed Quilt, Pillows & Curtains:** Quilted stitching normal relief + soft matte cotton roughness.
    - **Drywall Walls & Satin Painted Trim:** Subtle matte plaster micro-texture on walls vs. semi-gloss white baseboards, window casing, and mullions.
    - **Wall Personality:** Framed racing/space/dinosaur posters, corkboard notes, and glow-in-the-dark star stickers on the ceiling/upper walls that softly illuminate in Night mode!
- **Toy-Scale Track Supports (`support_style == "indoor-blocks"`):**
  - Replace generic blue piers inside the bedroom with **stacked wooden alphabet/building blocks, hardcover books, and chunky plastic track clamp stands** bridging from the oak floor/rug/desk up to the elevated track!
- **Warm Indoor Lighting & Atmosphere:**
  - Add an indoor `ReflectionProbe` (so diecast cars cruising through the bedroom reflect the warm room walls, rug, and bright window!).
  - Real warm **desk lamp & bedside nightlight** `OmniLight3D` / `SpotLight3D` pools in Sunset & Night modes (turning Night Bedroom into a cozy, dramatic glowing diorama!).
  - Gentle **floating sunlit dust motes** drifting lazily inside the `-Z` window light shafts.
  - Polish the permanent East-wall **Collector Shelf** with brushed anodized framing, glass-lip specular highlights, and warmer recessed display alcove glow.

---

## D. Execution Roadmap Summary

| Step | Owner | Focus |
|---|---|---|
| **Prep Wave** | Cloud Agent (`cloud-prep-prompt.md`) | Track-tied hazards contract + registry + Studio gating, `clearTrack: false` default, `RenderQualityProfile` PBR/IBL/cascade/SSAO flags, barrier impact telemetry pipe, `GridRacerState` AI/visual telemetry fields, `support_style` blueprint hint. |
| **Slice 1** | Interactive (Creative) | Global PBR/IBL/Cascaded Shadows/SSAO/Bloom + Opaque Sculpted Hot Wheels Track (low rails, molded plastic PBR, snap-joiners, motorized boosters, mergers, start/finish gantries) + Impact-Reactive Force-Field Shield + Opaque-Safe Camera. |
| **Slice 2** | Interactive (Creative) | Full `AiRoleRacer` brain (personalities, pace waves, lookahead racing lines, slipstream slingshot overtakes, side-by-side battles) + retuned `sideSlideScale` & softer `rubberBanding`. |
| **Slice 3** | Interactive (Creative) | PBR reflective diecast/adaptable car shader + sculpted chassis/wheel upgrades + steering front wheels + active suspension/body roll + headlight cones & siren ground bounce + sparks/smoke/slipstream/splash VFX. |
| **Slice 4** | Interactive (Creative) | `Over Sea` coastal diorama (islands, lighthouse, boats, clouds, upgraded ocean & marine truss piers) + `Kid's Bedroom` tactile materials (wood grain, fabrics, posters, block/book supports, ReflectionProbe, warm lamp pools, dust motes). |
