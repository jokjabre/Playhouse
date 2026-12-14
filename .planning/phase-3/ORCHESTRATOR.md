# Phase 3 Orchestrator — Serverless Firebase Community & Live TV Remote Control

## Orchestrator Kickoff Prompt (Copy & Paste to Start Phase 3)

> You are the **Phase 3 Orchestrator** for Playhouse (the repository root).
> Prerequisite: Phase 2 is complete and `npm run lint && npm test && npm run build` passes.
> Read `.planning/phase-3/ORCHESTRATOR.md` in full, then execute Phase 3 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists:
> 1. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (Low → `flash_lite` / low-thinking, Medium → `flash` / medium-thinking, High → `pro` / high-thinking; escalate only if a worker struggles). Use `Workspace: "inherit"` (file ownership is disjoint within every wave).
> 2. Pass each worker the exact path to its `.planning/phase-3/T3.*.md` file and enforce Owned Files / Forbidden Files.
> 3. Run `npm run lint && npm test && npm run build` at every Wave Gate before starting the next wave.

---

## Phase 3 Goal
Add a 100% serverless Firebase Firestore (Spark free tier, zero machines/VMs) layer for:
1. **Community Show Presets:** Zero-login browse/search/favorite/1-click play, anonymous/nickname publish, shareable `?show=<id>` links, and offline PWA cache fallback.
2. **Phone/PC-to-TV Live Remote Control:** 6-char room code + scannable QR code (`onSnapshot` room doc) so a parent can change presets, browse community shows, or trigger sirens from a phone/PC without popping any UI over the toddler's TV screen.

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T3.1` | `T3.1` (`flash_lite`) | Phase 2 | Cloud types, `firebase` dependency, lazy/offline-safe `firebaseClient.ts`, `AGENTS.md` layer update |
| **Wave 2** | `T3.2`, `T3.3` | `T3.2`/`T3.3` (`flash`) | Wave 1 | Community presets repository + offline cache + tests; Remote TV pairing channel + tests |
| **Wave 3** | `T3.4`, `T3.5` | `T3.4`/`T3.5` (`flash`) | Wave 2 | Community Browser & Publish UI; TV Pair Modal + Mobile Remote Controller View + QR SVG |
| **Wave 4** | `T3.6` | `T3.6` (`pro`) | Wave 3 | Wire `?remote=`, `?show=`, and remote listener in `App.tsx`, QuickDrawer/Studio, `firestore.rules`, setup doc |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:** `T3.1`: `src/types/index.ts`, `package.json`, `src/cloud/firebaseClient.ts`, `src/cloud/index.ts`, `.env.example`, `AGENTS.md`
- **Wave 2:**
  - `T3.2`: `src/cloud/communityPresets.ts`, `src/cloud/communityPresets.test.ts`
  - `T3.3`: `src/cloud/remoteChannel.ts`, `src/cloud/remoteChannel.test.ts`
- **Wave 3:**
  - `T3.4`: `src/ui/community/CommunityBrowser.tsx`, `src/ui/community/PublishShowModal.tsx`
  - `T3.5`: `src/ui/remote/TvPairModal.tsx`, `src/ui/remote/RemoteControllerView.tsx`, `src/ui/remote/qrSvg.ts`
- **Wave 4:** `T3.6`: `src/App.tsx`, `src/ui/menus/QuickDrawer.tsx`, `src/ui/studio/StudioDrawer.tsx`, `src/ui/hud/RaceHud.tsx`, `src/cloud/index.ts`, `firestore.rules`, `docs/firebase-setup.md`

> **Orchestrator Note:** At Wave 2 Gate, update `src/cloud/index.ts` (if needed) and add `src/cloud/communityPresets.test.ts` + `src/cloud/remoteChannel.test.ts` to `package.json` `"test"` script.

---

## Wave Gate Checklists
- **Wave 1 Gate:** `npm install` (for `firebase`), `npm run lint && npm test && npm run build` passes even with ZERO `.env` Firebase keys configured!
- **Wave 2 Gate:** Add `src/cloud/communityPresets.test.ts` and `src/cloud/remoteChannel.test.ts` to `package.json` `"test"` script. Run `npm run lint && npm test && npm run build`.
- **Wave 3 Gate:** `npm run lint && npm test && npm run build` passes.
- **Wave 4 Gate (Phase 3 Sign-off):** `npm run lint && npm test && npm run build` passes. Verify `/?remote=TEST` builds cleanly without Three.js errors.
