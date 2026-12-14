# Phase 5 Orchestrator — Android TV App (Sony Bravia `.apk`) & Hosting Setup

## Orchestrator Kickoff Prompt (Copy & Paste to Start Phase 5)

> You are the **Phase 5 Orchestrator** for Playhouse (the repository root).
> Prerequisite: Phase 3 is complete (`npm run lint && npm test && npm run build` passes). **Phase 4 is NOT required** — Phase 5 can run right after Phase 3 so you can install and test on a Sony Bravia TV immediately, and future Phase 4 updates will transfer automatically to the TV app.
> Read `.planning/phase-5/ORCHESTRATOR.md` in full, then execute Phase 5 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists:
> 1. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (Low → `flash_lite` / low-thinking, Medium → `flash` / medium-thinking, High → `pro` / high-thinking; escalate only if a worker struggles). Use `Workspace: "inherit"` (file ownership is disjoint within every wave).
> 2. Pass each worker the exact path to its `.planning/phase-5/T5.*.md` file and enforce Owned Files / Forbidden Files.
> 3. Run `npm run lint && npm test && npm run build` at every Wave Gate before starting the next wave.

---

## Phase 5 Goal
Package Playhouse as a native **Android TV `.apk`** (Live-URL WebView wrapper with Leanback TV banner, `FLAG_KEEP_SCREEN_ON`, instant unmuted audio, D-pad Back handling, and automatic `tv-low` detection) built automatically via GitHub Actions, plus an in-app **"Download Android TV App (.apk)"** link and Bravia installation guide.

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T5.1`, `T5.2` | `T5.1` (`pro`), `T5.2` (`flash_lite`) | Phase 3 | Native `android-tv/` Kotlin WebView wrapper; Web TV UA detection & `TvAppDownloadCard.tsx` |
| **Wave 2** | `T5.3`, `T5.4` | `T5.3` (`flash`), `T5.4` (`flash_lite`) | Wave 1 | GitHub Actions APK builder + Pages env wiring; Wire download card into QuickDrawer & Remote + Bravia guide |
| **Wave 3** | `T5.5` | `T5.5` (`flash_lite`) | Wave 2 | Final lint/test/build, YAML validation, and Android TV manifest/activity smoke check |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:**
  - `T5.1`: `android-tv/settings.gradle.kts`, `android-tv/build.gradle.kts`, `android-tv/gradle.properties`, `android-tv/app/build.gradle.kts`, `android-tv/app/src/main/AndroidManifest.xml`, `android-tv/app/src/main/java/com/playhouse/tv/MainActivity.kt`, `android-tv/app/src/main/res/drawable/tv_banner.xml`, `android-tv/app/src/main/res/drawable/ic_launcher.xml`, `android-tv/app/src/main/res/values/strings.xml`, `android-tv/app/src/main/res/values/themes.xml`, `.gitignore`
  - `T5.2`: `src/rendering/graphicsProfile.ts`, `.env.example`, `src/ui/controls/TvAppDownloadCard.tsx`
- **Wave 2:**
  - `T5.3`: `.github/workflows/build-tv-apk.yml`, `.github/workflows/deploy.yml`
  - `T5.4`: `src/ui/menus/QuickDrawer.tsx`, `src/ui/remote/RemoteControllerView.tsx`, `docs/android-tv-install.md`
- **Wave 3:**
  - `T5.5`: Verification-only (fixes minor config issues in `tsconfig.json` or `.planning/` only if needed)

---

## Wave Gate Checklists
- **Wave 1 Gate:** `npm run lint && npm test && npm run build` passes; `android-tv/` compiles cleanly in structure.
- **Wave 2 Gate:** `npm run lint && npm test && npm run build` passes; workflow YAML parses cleanly.
- **Wave 3 Gate (Phase 5 Sign-off):** All checks in `T5.5` pass with 0 errors.
