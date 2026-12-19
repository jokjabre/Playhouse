# F6: Location Asset Pipeline (Procedural + Native `.glb`), Full-Engine Dev Policy & Performance Budgets

**Wave:** 4 (Depends on F2, F4, F5)  
**Scope:** `tv-godot/src/rendering/environment/`, `tv-godot/assets/props/` *(new)*, `docker/godot-android/`, `docs/project-knowledgebase.md`

---

## 1. Full Godot Engine Policy During World Building

Stripped templates (`docker/godot-android/stripped-templates/custom.py`) were created solely to trim build size for the initial v1 feature set — **they are NOT a feature constraint**.

During the entire World Building development phase:
- **Use full standard Godot 4.4.1 templates** for local dev, Web Studio exports, and Android TV builds (giving unrestricted access to `gltf`, `godot_physics_3d` / `jolt_physics`, `raycast`, `noise` / `FastNoiseLite`, `webp`, etc.).
- **Post-World-Building Re-Strip Audit:** Once all World Building locations, race types, and finishes are implemented and verified, run a final pass over `docker/godot-android/stripped-templates/custom.py` and `playhouse.build` to re-strip only the modules that remain genuinely unused, reclaiming APK & WASM size without compromising a single feature.

---

## 2. Two-Tier Visual Construction Strategy

| Asset Tier | Best Built As | Examples | Batching Pattern |
| :--- | :--- | :--- | :--- |
| **Architectural Shells & Surfaces** | Procedural GDScript (`ArrayMesh`) + optional `NoiseTexture2D` / `webp` tile accents | Bedroom walls/floor/rug, swimming pool basin/tiles/water, garden lawn/fence/path, sky temple platform/columns, track supports | 1–3 merged static `ArrayMesh` nodes per location (inward-culled room shell + floor + accent trim) |
| **Repeated Clutter & Scenery** | Procedural or imported `.glb` mesh extracted into `MultiMeshInstance3D` | Books, toy blocks, grass tufts, garden flowers, pool lane buoys, temple pillars, sprinkler heads | **1 draw call per mesh type** via `MultiMeshInstance3D` (`use_colors = true` for per-instance color variety!) |
| **Hero Landmarks & Finish Rigs** | Native `.glb` / `.tscn` prop scenes (imported directly by Godot!) or parametric builders | Desk, swivel chair, bedside lamp, lawn sprinkler, Hot Wheels display shelf, trophy podium, transparent water canister | Direct `PackedScene` / `ArrayMesh` instances with automatic `world_prop.gdshader` material binding |

---

## 3. Native `.glb` / `.tscn` Prop Workflow (Fast Authoring + Automatic See-Through)

Instead of fighting manual pre-baking before iterating, authors drop low-poly `.glb` hero props directly into `tv-godot/assets/props/<category>/<name>.glb` (or wrap them in a lightweight `.tscn` scene with optional occluder/physics shapes):

### Runtime Helper (`PropBatchHelper` in `tv-godot/src/rendering/environment/prop_batch_helper.gd`)
1. **Native Load & Cache:** Loads `.glb` / `.tscn` / `.res` props via `ResourceLoader.load` into a static cache.
2. **Automatic See-Through Material Injection:** Walks imported `MeshInstance3D` nodes and applies our shared `world_prop.gdshader` `ShaderMaterial` (preserving each surface's albedo color / optional `webp` texture!) so **every `.glb` prop automatically gets F5 camera obstacle see-through and time-of-day lighting** with zero manual shader wiring in Blender!
3. **Optional `MultiMesh` Extraction:** For repeated `.glb` props (e.g., 40 garden flowers or 20 toy blocks), `PropBatchHelper.extract_single_mesh(scene)` extracts the `Mesh` once and renders all instances in a single `MultiMeshInstance3D` draw call.
4. **Coordinate & Scale Convention:** Author props `+Y` up, pivot centered on floor (`Y = 0`), scaled cleanly in toy-scale units (`1:64` convention from F2).

---

## 4. Target Performance & Size Budgets (With Built-In Escape Hatches)

We prioritize **fast iteration first**, while instrumenting clear budgets via `PerfProfilerOverlay` and Web Bridge `diagnostics` so we can optimize any heavy scene immediately if FPS dips on Android TV or WebGL2:

### 4.1 Per-Frame Draw Call Target (`< 50` on Android TV)
| Subsystem | Target Draw Calls | Notes |
| :--- | :--- | :--- |
| Vehicles (16 cars + wheels + lightbars + shadows) | **≤ 12** | Already batched via `CarMeshBuilder` `MultiMesh`. |
| Track Chunks + Boosters + Safety Barriers | **≤ 12** | Existing `TrackChunkRenderer`. |
| **Location Environment (Shell + Terrain + Props)** | **≤ 16** | Achieved via merged shells + `MultiMeshInstance3D` for repeated props. |
| **Adaptive Finish Rig** | **≤ 4** | Compact endpoint prop rig + optional water/glow surface. |
| Particles / Confetti / Splash Rings | **≤ 6** | Existing `ParticlePool` + `SplashRings`. |
| **TOTAL** | **≤ 50** | Target ceiling for 60 FPS Android TV Mobile Vulkan. |

### 4.2 Triangle, Memory & `.pck` Guidelines
- **Location Triangles:** `≤ 45k` (`high`), `≤ 25k` (`medium`), `≤ 12k` (`tv-low`).
- **Hero `.glb` Props:** Aim for `300–3,000` triangles per hero prop, preferring flat/stylized vertex colors or tiny shared `webp` textures (`256×256`–`512×512`) over giant 4K PBR sets.
- **Zero Per-Frame GC:** `EnvironmentProvider.update_environment()` and `FinishRigProvider.update_rig()` pre-allocate scratch `Transform3D` / `Packed*Array` buffers on init.

### 4.3 Built-In Performance Fallback Levers (`RenderQualityProfile`)
Every `EnvironmentProvider` organizes props into three standardized detail tiers inside `apply_quality_profile(profile: RenderQualityProfile)`:
- **`detail_level == 2` (`high`):** Room shell + hero landmarks + animated accents (sprinkler mist, floating petals/dust) + full secondary clutter `MultiMesh` + contact shadows.
- **`detail_level == 1` (`medium`):** Room shell + hero landmarks + 50% clutter instances + simplified animated accents.
- **`detail_level == 0` (`tv-low`):** Room shell + core track-anchoring landmarks only (secondary clutter & expensive animated effects hidden; fast matcap shader path).

---

## 5. Concrete Implementation Checklist

1. **Template Dev Mode (`docker/godot-android/` & CI):** Ensure local & CI builds can target full standard Godot 4.4.1 templates during the World Building phase (keeping `stripped-templates/custom.py` intact for the post-World-Building re-strip audit).
2. **Create `tv-godot/src/rendering/environment/prop_batch_helper.gd`:**
   - Static prop cache, automatic `world_prop.gdshader` injection (preserving albedo/texture), `MultiMeshInstance3D` extractor, merged static `ArrayMesh` helper, and `detail_tier` visibility toggling.
3. **Extend `EnvironmentProvider` Base Class:**
   - `get_blueprint() -> LocationSpatialBlueprint`
   - `apply_lighting(lighting_mode, physics_config)` (indoor warm lamp/window lighting vs. outdoor sun)
   - `set_detail_tier(level: int)` wired into `apply_quality_profile()`
   - `requires_3d_physics() -> bool` (default `false`; lets a Location opt into `PhysicsServer3D` when it has interactive props or raycast occluders)
4. **Update `docs/project-knowledgebase.md`:** Document the native `.glb` prop workflow, `world_prop.gdshader` material injection, and post-World-Building `custom.py` re-strip checklist.
