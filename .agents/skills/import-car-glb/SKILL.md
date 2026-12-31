---
name: import-car-glb
description: >-
  Audit, sanitize, transform, wire, and visually verify external `.glb` car
  models for Playhouse. Use when the user adds, converts, or asks to onboard
  one or more `.glb` vehicle models from `.temp/models/` (or another path)
  into `tv-godot/assets/models/`, enforcing commercial-safe license gates,
  anti-rip provenance checks, IP/trademark sanitization, and CC-BY attribution.
---

# Import Car GLB (Legal-Gated Onboarding Pipeline)

Onboards external `.glb` vehicles into Playhouse through a strict legal/IP gate,
`scripts/prep-car-glb.py`, 8-file contract lockstep wiring, and live Vulkan
Forward Mobile visual verification.

Reference details: [legal-and-wiring-checklist.md](./references/legal-and-wiring-checklist.md).

## Hard Rules

1. **License gate:** Only ship `CC0` / `Public Domain` or genuine `CC-BY`
   (without `NC`, `ND`, or `SA`). Immediately **reject** `CC-BY-NC`, `NC-SA`,
   `CC-BY-ND`, `Editorial`, or `Standard`. Pause and ask the user for
   `CC-BY-SA` or missing license metadata.
2. **Anti-rip provenance gate:** Reject any model flagged `SUSPECT_GAME_RIP`
   (commercial game rip hierarchies, known rip uploaders, or explicit game
   source mentions), even if tagged `CC-BY-4.0`.
3. **IP & trademark hygiene:** Fictionalize/genericize catalog IDs and names
   where appropriate, strip 3D brand logos/badges, and sanitize real-world or
   game agency seals and license plates (`--patch-rect` / `SKIP`). Keep raw
   downloads strictly in gitignored `.temp/models/`.
4. **Mandatory attribution:** Record every onboarded source model (title,
   author, license, URL, modifications) in `docs/asset-credits.md`.
5. **Dual workflow for emergency models:** Police/emergency models go through
   **both** `--mode racer` and `--mode specialty --extract-wheel`. Civilian
   models go through `--mode racer` only.
6. **Do not rebuild exports** (Web / Linux PC / Android) or commit/push unless
   explicitly requested.

## Stage 1 — Pre-Flight Legal, Provenance, IP & Geometry Audit

Run [audit-glb.py](./scripts/audit-glb.py) (defaults to `.temp/models`):

```bash
python3 .agents/skills/import-car-glb/scripts/audit-glb.py
# Or target specific files / JSON output:
python3 .agents/skills/import-car-glb/scripts/audit-glb.py .temp/models/<file>.glb --json
```

- `REJECT` → **skip and record reason** for the Stage 5 triage report.
- `REVIEW` → pause and ask the user (missing license, `CC-BY-SA`, or high-poly).
- `ALLOW` → proceed to Stage 2, noting any `BLEND:`, `IP/BRAND:`, `AGENCY:`,
  and `BADGES:` hits as sanitization targets.

## Stage 2 — Inspect, Transform & Sanitize

1. Inspect the model hierarchy and materials:
   ```bash
   python3 scripts/prep-car-glb.py --inspect .temp/models/<file>.glb
   ```
2. Convert using the recommended workflow (see flags in
   [legal-and-wiring-checklist.md](./references/legal-and-wiring-checklist.md)):
   - **Racer (`<id>`):**
     ```bash
     python3 scripts/prep-car-glb.py --mode racer \
       .temp/models/<file>.glb tv-godot/assets/models/<id>.glb
     ```
   - **Specialty (`<id>-police`, emergency models only):**
     ```bash
     python3 scripts/prep-car-glb.py --mode specialty --extract-wheel \
       --dump-texture .temp/car-preview/<id>-police_dump.png \
       .temp/models/<file>.glb tv-godot/assets/models/<id>-police.glb
     ```
3. Visually inspect dumped albedo and `_strobe.png` textures via `read_file`.
   Confirm no real-world/game seals, readable plate text, or false strobe
   pixels remain; skip `alphaMode=BLEND` headlight covers and floating
   plate/badge quads if needed, and re-run.

## Stage 3 — Godot Import, 8-File Lockstep Wiring & Attribution

1. Wire all 8 lockstep files listed in
   [legal-and-wiring-checklist.md](./references/legal-and-wiring-checklist.md)
   (use the anchor and wheel-profile snippet printed by `scripts/prep-car-glb.py`).
2. Add the attribution row(s) to `docs/asset-credits.md`.
3. Import the new `.glb` and extracted texture files into Godot:
   ```bash
   .agents/skills/import-car-glb/scripts/import-and-preview.sh --import-only
   ```

## Stage 4 — Live Vulkan Forward Mobile Verification

Render the new chassis through the real `CarChassisCatalog` + `CarMeshBuilder`
pipeline using [import-and-preview.sh](./scripts/import-and-preview.sh)
(wraps [preview_car_glb.gd](./scripts/preview_car_glb.gd) in Docker with
`gdext-guard.sh`):

```bash
.agents/skills/import-car-glb/scripts/import-and-preview.sh apex-proto <id> [<id>-police ...]
```

Include at least one procedural reference car (e.g., `apex-proto` or `viviva-auto`)
in the lineup to verify visual size parity alongside the new chassis.

- Confirm stdout prints `ALL_CHECKS_PASSED` (mesh tris, PBR + unshaded
  fallback, `CarWheels_<id>` batching, `LightbarRig` suppression).
- Visually inspect the generated PNGs in `.temp/car-preview/` via `read_file`
  (lineup front/rear, close-ups, and opposite-phase red/blue night strobes).
- Tune `resolve_wheel_profile()` in
  `tv-godot/src/rendering/models/car_mesh_builder.gd` or `prep-car-glb.py`
  flags and re-render if wheels, headlights, or strobes are misaligned.

## Stage 5 — Parity, Tests & Triage Report

```bash
node scripts/check-parity.mjs
./scripts/verify.sh --quick
```

Optionally run `npm run build` if TypeScript/contract files changed. Check
`git status --short` to confirm no stray temp files sit in `tv-godot/` and
every `.glb`, extracted `*_*.png`, and `.import` file under
`tv-godot/assets/models/` is accounted for.

End with a concise triage report listing:
- **Added chassis IDs** (workflow, tris, license, attribution logged)
- **Skipped/rejected models** (exact reason: license, game-rip, high-poly, etc.)
- **Any models awaiting user review**
