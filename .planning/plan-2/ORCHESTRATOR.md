# Plan 2 Orchestrator — PWA Web App Evolution & TV Remote Upgrade

## Orchestrator Kickoff Prompt (Copy & Paste to Start Plan 2)

> You are the **Plan 2 Orchestrator** for Playhouse (the root PC/Mobile PWA). This plan can be executed **inside Google AI Studio** (with live browser preview) **or locally**.
> Prerequisite: **Plan 0** is complete (`contracts/` exists at repo root). **Plan 1 is NOT required** — Plan 2 runs independently against `contracts/`.
> Read `.planning/README.md`, `AGENTS.md`, `contracts/README.md`, and `.planning/plan-2/ORCHESTRATOR.md` in full, then execute Plan 2 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists:
> 1. Do NOT touch `tv-godot/` or `docker/`. Only work on the root PWA (`src/`, `AGENTS.md`, `package.json`).
> 2. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (`flash_lite` / low-thinking, `flash` / medium-thinking, `pro` / high-thinking; escalate only if a worker struggles).
> 3. Run `npm run lint && npm test && npm run build` at every Wave Gate before starting the next wave.

---

## Plan 2 Goal

Evolve the existing root PWA into the first-class **PC/Mobile Remote Controller, Director Studio, Video Recorder, and Community Hub** paired seamlessly with the native Godot 4 Android TV presentation app via `contracts/`:
- Align `ShowPreset` and `RemoteCommand` with `contracts/` (including `next-show` and forward-compatible extension fields).
- Upgrade `RemoteControllerView` with large thumb-friendly preset preview cards and instant Play/Pause + Next controls.
- Add 1-click **"Send to TV"** directly from Director Studio, QuickDrawer, and Community Browser.
- Retire legacy Android TV WebView-only compromises and document the updated monorepo layout.

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T2.1` | `T2.1` (`flash`) | Plan 0 | Contract alignment (`schemaVersion`, `next-show`, extension preservation), `remoteSession.ts` & parity tests |
| **Wave 2** | `T2.2`, `T2.3` | `T2.2` (`flash`), `T2.3` (`flash`) | Wave 1 | Upgraded Phone/PC Remote Controller UX (`RemotePresetCard`); 1-click "Send to TV" in Studio/QuickDrawer/Community + native TV APK card |
| **Wave 3** | `T2.4` | `T2.4` (`flash_lite`) | Wave 2 | Retire legacy WebView TV special-casing & update root `AGENTS.md` |
| **Wave 4** | `T2.5` | `T2.5` (`flash_lite`) | Wave 3 | Full verification triad & `contracts/builtin-presets.json` cross-validation |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:**
  - `T2.1`: `src/types/index.ts`, `src/storage/showPresetIo.ts`, `src/storage/showPresets.ts`, `src/storage/showPresets.test.ts`, `src/cloud/remoteChannel.ts`, `src/cloud/remoteChannel.test.ts`, `src/cloud/remoteSession.ts`, `src/cloud/index.ts`
- **Wave 2:**
  - `T2.2`: `src/ui/remote/RemoteControllerView.tsx`, `src/ui/remote/RemotePresetCard.tsx`
  - `T2.3`: `src/ui/controls/TvAppDownloadCard.tsx`, `src/ui/studio/StudioDrawer.tsx`, `src/ui/menus/QuickDrawer.tsx`, `src/ui/community/CommunityBrowser.tsx`, `src/App.tsx`
- **Wave 3:**
  - `T2.4`: `src/rendering/graphicsProfile.ts`, `src/rendering/graphicsProfile.test.ts`, `AGENTS.md`
- **Wave 4:**
  - `T2.5`: Verification-only (minor test/package script updates only if needed)

---

## Wave Gate Checklists

- **Wave 1 Gate:** `npm run lint && npm test && npm run build` passes; `contracts/builtin-presets.json` round-trips cleanly.
- **Wave 2 Gate:** `npm run lint && npm test && npm run build` passes; `/?remote=TEST12` renders cleanly.
- **Wave 3 Gate:** `npm run lint && npm test && npm run build` passes.
- **Wave 4 Gate (Plan 2 Sign-off):** All checks in `T2.5` pass with 0 errors.
