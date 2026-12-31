# Legal, IP Sanitization & Wiring Checklist

Detailed reference for `.agents/skills/import-car-glb/SKILL.md`.

## 1. License & Provenance Decision Table

| License / Signal | `audit-glb.py` Status | Decision | Notes |
| :--- | :--- | :--- | :--- |
| `CC0` / `Public Domain` | `PASS_CC0` | **ALLOW** | Commercial use & modification allowed without attribution (still record in `docs/asset-credits.md` for provenance). |
| `CC-BY` / `CC-BY-3.0` / `CC-BY-4.0` / `CC Attribution` (no NC/ND/SA) | `PASS_CC_BY` | **ALLOW** | Commercial use & modification allowed. **Mandatory:** log author, title, license, URL, and changes in `docs/asset-credits.md`. |
| `CC-BY-SA` / `ShareAlike` | `REVIEW_CC_BY_SA` | **REVIEW (do not auto-import)** | Copyleft obligation may require releasing modified derivatives under SA. Ask user before proceeding. |
| `CC-BY-NC` / `NC-SA` / `NonCommercial` | `REJECT_NC` | **REJECT** | Strictly forbidden in Playhouse. |
| `CC-BY-ND` / `NoDerivatives` | `REJECT_ND` | **REJECT** | Strictly forbidden — preprocessing modifies geometry/UVs/textures. |
| `Editorial`, `Standard`, `Proprietary`, `All Rights Reserved` | `REJECT_RESTRICTED` | **REJECT** | Not free/open for redistribution. |
| Missing license metadata | `MISSING_LICENSE` | **REVIEW (pause)** | Do not import until user confirms a genuine CC0 or CC-BY source URL. |
| Commercial game rip fingerprints (`bone_wheel_*_steer`, `detach_*_pivot`, `lights_*_glows`, `LOD00`, `BONNETCAM`, `_DAMAGE`, `_shattered`, `mm_windows`, `mm_ext`, `vehshare`, `amogusstrikesback2`, game titles) | `SUSPECT_GAME_RIP` | **REJECT** | Uploaders often apply fake `CC-BY-4.0` tags to ripped assets (Asphalt, Forza, NFS, GTA, CSR). Always reject. |
| Un-decimated high-poly showcase (> 180k raw tris) | `REJECT_UNDECIMATED` | **REJECT** | Too heavy for batched multi-car packs unless decimated first. |
| High-poly warning (80k–180k raw tris) | `WARN_HIGH_POLY` | **REVIEW** | Inspect with `scripts/prep-car-glb.py --inspect`; strip unnecessary brake/lug/interior geometry before deciding. |

## 2. Trademark, Emblem & Agency Sanitization

- **Fictionalize catalog IDs and display names:** When a model carries a real-world automaker or model name, prefer generic/fictional Playhouse display names if requested, and avoid claiming official brand endorsement.
- **Strip 3D brand logos / badges:** Exclude 3D emblem/logo/badge meshes via `--skip-node <SUBSTR>` or `--mat-map <SUBSTR>=SKIP`.
- **Sanitize police/agency markings (`--mode specialty`):**
  - Keep generic *"POLICE"* text and general cruiser silhouettes so the specialty car reads clearly.
  - Heal or blank out real-world or commercial-game department seals, jurisdiction names (e.g., *NYPD*, *LAPD*, *SEACREST COUNTY*), and license plates (`DMV`, plate numbers) via `--patch-rect [src<N>:]x0,y0,x1,y1[,#RRGGBB]` or `--mat-map <SUBSTR>=SKIP`.
  - Keep raw downloads strictly inside gitignored `.temp/models/`.
- **Mandatory attribution (`docs/asset-credits.md`):** Append one row per onboarded source model with original title, author, license, source URL, and summary of changes.

## 3. `scripts/prep-car-glb.py` Flag Reference

```bash
# Inspect node hierarchy, materials, bounds, and auto-strip log
python3 scripts/prep-car-glb.py --inspect .temp/models/<file>.glb

# Racer workflow (civilian/customizable — strips textures, wheels, interiors, antennas, cop gear)
python3 scripts/prep-car-glb.py --mode racer .temp/models/<file>.glb tv-godot/assets/models/<id>.glb

# Specialty workflow (police/emergency — keeps livery & cop gear, bakes albedo + strobe mask, extracts wheel)
python3 scripts/prep-car-glb.py --mode specialty --extract-wheel \
  --dump-texture .temp/car-preview/<id>_dump.png \
  .temp/models/<file>.glb tv-godot/assets/models/<id>.glb
```

Common tuning flags:
- `--forward auto|+z|-z|+x|-x` — force nose orientation if auto-detection picks backwards/sideways.
- `--mat-map SUBSTR=MAT_NAME|SKIP` — override material ID (`PAINT`, `ACCENT`, `DARK_TRIM`, `CHROME`, `GLASS`, `HEADLIGHT`, `TAILLIGHT`, `STROBE_AUTO`, `STROBE_LEFT`, `STROBE_RIGHT`) or drop material (`SKIP`).
- `--skip-node SUBSTR` — drop specific node subtrees (e.g., 3D logos, brake discs, lug bolts, opaque headlight lens covers).
- `--patch-rect [src<N>:]x0,y0,x1,y1[,#RRGGBB]` — heal/blank texture regions (`src<N>:` patches at native source resolution before atlas packing).
- `--strobe-mode police|eu-blue|amber|off` — preset for auto-baked RGB strobe mask (`R`=left, `G`=right).
- `--keep-antennas` / `--max-tex-size` / `--wheel-tex-size` — optional overrides.

### Opaque-Shader & Specialty Atlas Troubleshooting

- **Dim or missing headlights:** Check `audit-glb.py` `BLEND:` warnings. Opaque car shaders turn `alphaMode=BLEND` headlight glass covers solid; strip them with `--skip-node`.
- **Bloated atlas or false strobe pixels on plates/badges:** Floating `alphaMode=BLEND` plate/badge quads render as opaque boxes, expand 2×2 atlases to 3×3, and can trigger false strobe hits on colored plate text. Skip them with `--mat-map <SUBSTR>=SKIP`.
- **Always inspect `--dump-texture` output** (`<id>_dump.png` and `<id>_dump_strobe.png`) before importing into Godot.

## 4. Exact 8-File Lockstep Wiring Checklist

When adding a new chassis `<id>` (and optional specialty twin `<id>-police`), update all 8 files in lockstep:

1. **`tv-godot/assets/contracts/scene-catalog.json`**
   - Add entry to `chassis[]` (`id`, `name`, `shortLabel`, `note`, `category`, `tags`, `physics`, `defaultSlot`).
   - For police/emergency vehicles, also add a matching slot entry to `presetPools.police[]` (or the appropriate pool).
2. **`tv-godot/assets/contracts/scene.schema.json`**
   - Add `<id>` to `$defs.CustomFleetSlot.properties.chassis.enum` **in the exact same order** as `scene-catalog.json`.
3. **`src/types/index.ts`**
   - Add `<id>` to the `ChassisId` union **in the exact same order** as `scene-catalog.json`.
4. **`src/storage/scenes.test.ts`**
   - Update expected arrays in `'chassis-only physics, cosmetic wheels, and unified emergencyGear catalog metadata'`.
5. **`tv-godot/src/core/entities/car_presets.gd`**
   - Add `CHASSIS_LIGHTBAR_ANCHORS["<id>"] = Vector3(...)` (use suggested snippet printed by `scripts/prep-car-glb.py`).
6. **`tv-godot/src/rendering/models/emergency_parts.gd`**
   - Add `LIGHTBAR_ANCHORS["<id>"]` and `HEADLIGHT_OFFSETS["<id>"]`.
7. **`tv-godot/src/rendering/models/car_chassis_catalog.gd`**
   - Add `"<id>": "res://assets/models/<id>.glb"` to `GLB_CHASSIS_PATHS`.
8. **`tv-godot/src/rendering/models/car_mesh_builder.gd`**
   - Add wheel-profile branch inside `resolve_wheel_profile()` (`f_scale`, `r_scale`, `f_x`, `r_x`, `f_y`, `r_y`, `body_y`, `body_pitch`) and tune after inspecting the Vulkan preview PNGs.
   - `CarMeshBuilder.resolve_chassis_visual_scale()` automatically applies `GLB_DEFAULT_VISUAL_SCALE` to all `GLB_CHASSIS_PATHS` entries; add an optional per-chassis entry in `GLB_VISUAL_SCALE_OVERRIDES` only for unusually low or narrow silhouettes.

After running `import-and-preview.sh --import-only`, stage **all** generated files under `tv-godot/assets/models/`:
- `<id>.glb` and `<id>.glb.import`
- Any extracted `<id>_*.png` and `<id>_*.png.import` files (for specialty models)
