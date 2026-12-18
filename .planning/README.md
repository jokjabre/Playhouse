# Desktop UI/UX Redesign & Performance Audit — Execution Plan

This folder contains the task-by-task implementation plan to replace the overcrowded `QuickDrawer` + redundant `StudioDrawer` with a clean, desktop-first 3-surface UI/UX (**Top Floating Toolbar**, **Shows & Community Panel**, **5-Tab Studio Inspector**, and **TV & Devices Modal**) while fixing all performance and implementation bugs uncovered in [`docs/settings-glossary.md`](../docs/settings-glossary.md).

## Execution Environment Split: Google AI Studio vs Local

- **Google AI Studio (`AI Studio`)**: Can be executed directly in a cloud/no-Docker Linux sandbox (Node/npm for PWA tasks; `bash scripts/gis-godot.sh setup && bash scripts/gis-godot.sh test` for `tv-godot/` headless GDScript tests).
- **Local Machine Only (`Local Only`)**: Requires a local desktop GPU/browser and/or local Docker/Godot Web & Android TV export (`./docker/godot-android/build-web.sh`, `./docker/godot-android/build-apk.sh`), real 60 FPS WebGL2 visual QA, MediaRecorder video capture testing, and live Firebase remote pairing checks.

---

## Dependency Graph

```mermaid
flowchart LR
    T01["T01: Shared Helpers & Cleanup\n(flash_lite | AI Studio)"]
    T02["T02: Bridge Debounce & Siren Fix\n(pro | AI Studio)"]
    T03["T03: Godot Material & Visual Fixes\n(pro | AI Studio -> Local Export)"]

    T04["T04: Desktop Top Toolbar & HUD\n(flash | AI Studio)"]
    T05["T05: Shows & Community Panel\n(flash | AI Studio)"]
    T06["T06: TV & Devices Modal\n(flash_lite | AI Studio)"]
    T07["T07: 5-Tab Studio Inspector\n(pro | AI Studio)"]
    T08["T08: Garage All-Chassis & Access\n(flash | AI Studio)"]

    T09["T09: App Integration & Legacy Removal\n(pro | AI Studio)"]
    T10["T10: Local Godot Export & Visual QA\n(flash | Local Only)"]

    T01 --> T04
    T01 --> T05
    T01 --> T06
    T01 --> T07
    T01 --> T08
    T02 --> T07
    T02 --> T09
    T04 --> T09
    T05 --> T09
    T06 --> T09
    T07 --> T09
    T08 --> T09
    T09 --> T10
    T03 --> T10
```

---

## Master Task Index

| ID | Task | Wave | Recommended Agent | Environment | Depends On | File |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **T01** | Shared Helpers, A11y & Dead Code Cleanup | Wave 1 | `flash_lite` | **AI Studio** | — | [T01](tasks/T01-shared-helpers-and-dead-code-cleanup.md) |
| **T02** | Bridge Sync Debounce & Siren Pulse Fix | Wave 1 | `pro` | **AI Studio** | — | [T02](tasks/T02-bridge-sync-and-siren-fixes.md) |
| **T03** | Godot Track Cache LRU & Car Material Fixes | Wave 1 | `pro` | **AI Studio** (code/tests) + **Local** (export) | — | [T03](tasks/T03-godot-material-and-visual-fixes.md) |
| **T04** | Desktop Floating Top Toolbar & Unified HUD | Wave 2 | `flash` | **AI Studio** | T01 | [T04](tasks/T04-desktop-top-toolbar-and-hud.md) |
| **T05** | Shows & Community Wide Panel | Wave 2 | `flash` | **AI Studio** | T01 | [T05](tasks/T05-shows-and-community-panel.md) |
| **T06** | Unified TV & Devices Modal | Wave 2 | `flash_lite` | **AI Studio** | T01 | [T06](tasks/T06-tv-and-devices-modal.md) |
| **T07** | Unified 5-Tab Desktop Studio Inspector | Wave 2 | `pro` | **AI Studio** | T01, T02 | [T07](tasks/T07-desktop-studio-inspector.md) |
| **T08** | Garage All-Chassis & 1-Click Access | Wave 2 | `flash` | **AI Studio** | T01 | [T08](tasks/T08-garage-all-chassis-and-access.md) |
| **T09** | `App.tsx` Integration & Legacy Drawer Removal | Wave 3 | `pro` | **AI Studio** | T02, T04–T08 | [T09](tasks/T09-app-integration-and-legacy-removal.md) |
| **T10** | Local Godot Web/APK Export & Real-Browser QA | Wave 4 | `flash` | **Local Only** | T03, T09 | [T10](tasks/T10-local-godot-export-and-visual-qa.md) |

---

## Starting Execution

Use [`orchestrator-prompt.md`](orchestrator-prompt.md) as the top-level prompt for the coordinating agent. It defines the exact wave schedule, parallel dispatch rules, verification gates, and the AI Studio → Local handoff.
