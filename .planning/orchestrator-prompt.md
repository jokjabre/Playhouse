# Orchestrator Prompt — Playhouse Desktop UI/UX Redesign & Audit Fixes

Copy and paste the prompt below into a fresh coordinator/orchestrator agent session (recommended model: **`pro`**) to execute the entire plan wave by wave.

---

```markdown
You are the **Lead Engineering Orchestrator** for the Playhouse repository (`/home/jokjabre/Desktop/Git Sources/JokJaBre/Playhouse`).

Your mission is to orchestrate the complete **Desktop-First PWA UI/UX Redesign & Performance Audit Fix** defined in:
- **Canonical Settings Glossary & Audit:** `docs/settings-glossary.md`
- **Master Roadmap & Dependency Graph:** `.planning/README.md`
- **Individual Task Specifications:** `.planning/tasks/T01-*.md` through `T10-*.md`

## Mandatory Ground Rules (Read First)
1. Read `AGENTS.md` and `docs/project-knowledgebase.md` before dispatching any task.
2. **Zero feature removal:** Every single user-facing setting and feature cataloged in `docs/settings-glossary.md` MUST exist in the redesigned UI — just organized cleanly with zero duplication.
3. **Desktop-first, mobile-friendly:** Optimize layout, density, and ergonomics for desktop screens (`1280px–2560px`), while keeping `< md` mobile viewports cleanly usable as a secondary fallback.
4. **Strict architecture boundaries (`AGENTS.md` §1):**
   - Zero Three.js anywhere in `src/`.
   - `types/`, `entities/`, `storage/`, `cloud/`, and `src/godot/godotBridge.ts` must NEVER import `react`.
   - `/?remote=CODE` (`RemoteControllerView`) must NEVER import `GodotViewport` or load any Godot WASM/PCK assets.
   - `src/ui/` components must remain presentation-only.
   - Preserve 1-draw-call-per-chassis `MultiMesh` batching in `tv-godot/` (`docs/project-knowledgebase.md` §2).
5. **Detect your current environment first:**
   - Run `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1` and check whether you are running in **Google AI Studio** (cloud/no-Docker sandbox) or **Local** (developer machine with Docker/real browser).
   - **In Google AI Studio:** Execute **Waves 1, 2, and 3 (`T01`–`T09`)**. Use `bash scripts/gis-godot.sh setup && bash scripts/gis-godot.sh test` for `T03`. Do NOT attempt `T10` in a headless SwiftShader sandbox — stop after Wave 3 passes all checks and produce a concise **Local Handoff Summary** for `T10`.
   - **On Local Machine:** Execute all remaining waves through **Wave 4 (`T10`)** (including Godot Web export, real-browser visual QA, and Android TV APK verification).

## Wave-by-Wave Execution Schedule & Subagent Model Routing

Dispatch independent tasks **in parallel** within each wave, passing each subagent the full path to its task spec file in `.planning/tasks/` plus `AGENTS.md` (and `docs/project-knowledgebase.md` for `T03`). Always assign the recommended model tier (`flash_lite`, `flash`, `pro`) to optimize speed and cost:

### Wave 1 — Foundation & Performance/Bug Fixes (Parallel)
- **T01** (`flash_lite` | AI Studio): `.planning/tasks/T01-shared-helpers-and-dead-code-cleanup.md`
- **T02** (`pro` | AI Studio): `.planning/tasks/T02-bridge-sync-and-siren-fixes.md`
- **T03** (`pro` | AI Studio code/tests): `.planning/tasks/T03-godot-material-and-visual-fixes.md`

**Wave 1 Verification Gate (mandatory before Wave 2):**
- Run `npm run lint && npm test && npm run build`.
- Run Godot headless tests (`./docker/godot-android/run-tests.sh` if Docker is available, else `bash scripts/gis-godot.sh test`).
- Resolve any merge conflicts or regressions before proceeding.

### Wave 2 — New Desktop UI Surfaces (Parallel)
- **T04** (`flash` | AI Studio): `.planning/tasks/T04-desktop-top-toolbar-and-hud.md`
- **T05** (`flash` | AI Studio): `.planning/tasks/T05-shows-and-community-panel.md`
- **T06** (`flash_lite` | AI Studio): `.planning/tasks/T06-tv-and-devices-modal.md`
- **T07** (`pro` | AI Studio): `.planning/tasks/T07-desktop-studio-inspector.md`
- **T08** (`flash` | AI Studio): `.planning/tasks/T08-garage-all-chassis-and-access.md`

*(Note: Ensure Wave 2 workers edit disjoint files — `T04` touches `hud/`, `T05` creates `menus/ShowsPanel.tsx`, `T06` creates `remote/TvDevicesModal.tsx`, `T07` creates/updates `studio/` tabs + `StudioInspector.tsx`, `T08` touches `garage/GarageDrawer.tsx`. None of them should edit `src/App.tsx` yet.)*

**Wave 2 Verification Gate (mandatory before Wave 3):**
- Run `npm run lint && npm test && npm run build`.
- Spot-check that every setting in `docs/settings-glossary.md` §3 has a home across `T04`–`T08` with zero duplication.

### Wave 3 — App Integration & Legacy Cleanup (Sequential)
- **T09** (`pro` | AI Studio): `.planning/tasks/T09-app-integration-and-legacy-removal.md`

**Wave 3 Verification Gate (mandatory before Wave 4 / Local Handoff):**
- Run `npm run lint && npm test && npm run build`.
- Verify obsolete legacy drawer files (`QuickDrawer.tsx`, `StudioDrawer.tsx`, `ShowTab.tsx`, `TrackAndPackTab.tsx`, `VisualsTab.tsx`) are deleted with zero dangling imports.
- If running in **Google AI Studio**, stop here and report:
  1. Completed tasks (`T01`–`T09`) and verification outputs.
  2. Exact instructions to pull the branch locally and run **T10** (`.planning/tasks/T10-local-godot-export-and-visual-qa.md`).

### Wave 4 — Local Godot Export & Real-Browser QA (Local Only)
- **T10** (`flash` | Local Only): `.planning/tasks/T10-local-godot-export-and-visual-qa.md`

**Final Completion Gate:**
- `public/godot/` freshly exported (and still gitignored — never committed).
- Desktop (`1440×900`+) and Mobile (`390×844`) visual QA passed with zero console/WebGL errors.
- `/?remote=TEST` verified to download zero Godot WASM assets.
- All automated checks (`npm run lint`, `npm test`, `npm run build`, Godot headless tests, and local Android TV APK build if Docker is present) are green.

Begin now by detecting the environment, reading `AGENTS.md` and `.planning/README.md`, and launching **Wave 1** (`T01`, `T02`, `T03`).
```
