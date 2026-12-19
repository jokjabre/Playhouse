# UI Declutter — Lineup / Workshop / Settings (Web Studio PWA)

**Session folder:** `.planning/ui-declutter/` · **Registry:** `.planning/PLAN-REGISTRY.md` · **Orchestrator prompt:** [`ORCHESTRATOR-PROMPT.md`](ORCHESTRATOR-PROMPT.md)

## 0. Context for every agent (read first)

- Repo rules: root `AGENTS.md` (layering, no `react` in headless layers, presentation-only `src/ui/`, function/file discipline, verification). This plan touches **only `src/ui/`, `src/App.tsx`, `src/app/`, `src/types/index.ts` (UiTier union), and `docs/`**. **No changes** to `contracts/`, `src/godot/godotBridge.ts`, `src/storage/`, `src/cloud/`, or `tv-godot/`. If a task seems to need one, STOP and report to the orchestrator.
- Phone remote (`/?remote=`, `RemoteControllerView`) must not be touched and must never import new HUD/drawer modules.
- Testing policy: UI-only → **no new unit tests**. Every task ends with `npm run lint && npm test && npm run build` all green.
- Keep existing `data-testid`s where the control survives (e.g. `hud-play-pause`, `hud-restart`, `hud-new-track`, `hud-speed-cycle`, `hud-lighting-cycle`, `hud-drive-mode-cycle`, `hud-garage-button`, `hud-camera-cycle`, `hud-siren-cycle`, `hud-mute-toggle`, `hud-record-button`, `hud-capture-popover*`, `hud-framing-*`, `hud-toggle-clean-mode`, `hud-unlock-sound`, `touch-steer-*`, `studio-tab-*`, `shows-tab-*`). New elements get `data-testid`s with the prefixes listed per task.
- TV/D-pad: all new focusable controls are native `<button>`s; drawers' first control gets `data-tv-autofocus="true"`; keep `useTvSpatialNavigation` focus-scope keys updated in `App.tsx`.
- Styling: reuse existing Tailwind tokens (`bg-slate-900/85 backdrop-blur-md border-white/15`, accent `#FF5A0A`, `font-display`, `font-telemetry`). Drawers use `fixed inset-y-0 z-30 w-full md:w-[420px]` (Workshop, right) and `md:w-[480px]` (Lineup, left).

### Locked design decisions
| # | Decision |
| :--- | :--- |
| D1 | Modes named **Lineup** (selector, top-left, slides from left), **Workshop** (editor, top-right, slides from right), **Settings** (gear modal, top-right). |
| D2 | Placement rule: *picked from catalog & saved in show* → Lineup; *hand-tuned (sliders/builders/rigs/seed) & saved in show* → Workshop; *device preference, not in preset* → Settings; ribbon = live shortcuts only (never the sole home). |
| D3 | Only **one** drawer open at a time (`UiTier` is a single value). Opening the other swaps. |
| D4 | "Use my car" toggle lives in Lineup → Drive row; Garage (customization) is reached from Workshop → Cars and the contextual ribbon 🔧 chip. |
| D5 | Editing any field marks show **● Modified** (compare against last loaded/saved preset); header offers **Save as…** (built-in) or **Save** (user preset). |
| D6 | Start Mode is merged into **Race type** (`raceTypeId` drives both `runMode` and legacy `startMode`: `'show'` → `'show'`, otherwise `'race'`, matching existing `SceneComposerSection` behavior — no schema/contract change). Remove the duplicate Start Mode UI control from Car pack. |
| D7 | FPS counter removed from HUD; lives in Settings → Display & Performance; optional pinned badge bottom-left (off by default, forced on with `?debug=1`, persisted in `localStorage` key `playhouse.ui.pinFps` via a tiny UI-local helper in `src/ui/hud/`, not `src/storage/`); gear shows amber dot when FPS < 30 for ≥ 3 s. |
| D8 | Remote-paired / TV-saved status moves from the top-left badge to a green dot on the gear. |
| D9 | Auto-Variety moves to Lineup → Library; Factory Reset moves to Settings → Reset. |

### Target layout
```text
[☰ Lineup]   [● Show ▾│⏸ ↻ 🔀│0.80× 🎥Chase ☀│🚗Auto (🔧)(🚨)│🔊 ⏺▾]   [🛠 Workshop][⚙•]
                                                         [60 FPS] ← bottom-left, optional
```

### UiTier change
`src/types/index.ts`: `UiTier = 'live' | 'lineup' | 'workshop' | 'garage'` (replaces `'shows'` / `'inspector'`). Godot side only checks `=== 'live'` (`useGodotBridgeSync.ts`, `inputController.ts`), so this is safe; grep for `'shows'`/`'inspector'` and update all usages.

---

## W0 — Baseline & guardrails

### T0.1 Baseline snapshot · model: **flash_lite** · env: cloud
1. Run `npm ci` (if needed), `npm run lint`, `npm test`, `npm run build`; record pass/fail + test count in `.planning/ui-declutter/NOTES.md` (create).
2. Record line counts of `src/ui/hud/RaceHud.tsx`, `src/App.tsx`, `src/ui/menus/ShowsPanel.tsx`, `src/ui/studio/*.tsx`, `src/ui/remote/TvDevicesModal.tsx` into NOTES.md.
3. If baseline fails, STOP and report (do not fix unrelated failures).
**Done when:** NOTES.md exists with baseline results.

---

## W1 — Settings modal & FPS relocation

### T1.1 Create `SettingsModal` from `TvDevicesModal` · model: **pro** · env: cloud
- New folder `src/ui/settings/`. Create `SettingsModal.tsx` (shell: header "Settings", close ✕, section nav — vertical list on md+, top chips on mobile) and one file per section:
  - `DisplayPerformanceSection.tsx`: embeds existing `GraphicsQualityControl` (move props from `LookAndSoundTab`: `graphicsTier`, `graphicsSource`, `onSelectGraphicsQuality`, `onAutoDetectGraphicsQuality`) + `DiagnosticsCard` (T1.2) + "Pin FPS badge" toggle.
  - `InterfaceSection.tsx`: Auto-Hide HUD toggle (move from `TvDevicesModal` §2 `cleanTvView`), keyboard shortcut cheat-sheet (static table: P pause, R restart, N new track, M mute, S siren pulse, C camera cycle, 1–7 camera modes, H clean mode, J record, Esc close). Verify each key against `GodotViewport.tsx` keydown handler; list only keys that exist.
  - `DevicesSection.tsx`: move TvDevicesModal §1 (Send to TV, Pair remote) verbatim.
  - `GetAppSection.tsx`: move §3 (`TvAppDownloadCard`, `PWAInstallButton`).
  - `ResetSection.tsx`: move factory reset 2-step confirm from `ShowsPanel` footer (prop `onResetFactory`).
- Auto-Variety toggle is NOT moved here (D9; W3 moves it to Lineup). Until W3 lands, keep it in `DevicesSection` with a `// TODO(W3): move to Lineup Library` comment.
- `App.tsx`: rename `tvModalOpen` → `settingsOpen` (+ optional `settingsSection` initial section state); render `SettingsModal` instead of `TvDevicesModal`; keep `TvPairModal`/`SendToTvModal` flows unchanged. Delete `TvDevicesModal.tsx` once nothing imports it.
- testids: `settings-modal`, `settings-close`, `settings-nav-<section>`, `settings-section-<section>`.
**Done when:** all former TvDevicesModal features reachable in Settings; lint/test/build green.

### T1.2 FPS relocation · model: **flash** · env: cloud
- Refactor `src/ui/hud/FpsCounter.tsx`: extract the diag listener subscription into a hook `useRenderDiagnostics(registerListener)` returning `{fps, diag}` (keep 500 ms throttle, no App re-renders).
- Create `src/ui/settings/DiagnosticsCard.tsx` (FPS, tier, WebGL version, canvas size, draw calls, triangles — same fields as the current debug block) using the hook.
- Create `src/ui/hud/PinnedFpsBadge.tsx`: `fixed bottom-3 left-3 z-20 pointer-events-none`, shown when `pinFps || debugMode`; in debug mode also shows the diagnostics block above it.
- Create `src/ui/hud/fpsPinPreference.ts` (load/save `playhouse.ui.pinFps`, try/catch around localStorage).
- `App.tsx`: remove `fpsSlot` from `RaceHud`; render `PinnedFpsBadge`; pass `registerDiagListener` down to Settings. NOTE: `registerDiagListener` supports one listener; change it to a `Set` of listeners (`diagListenersRef`) so badge, card and the low-FPS monitor (T1.3) can coexist.
- `RaceHud.tsx`: delete `fpsSlot` prop.
- testids: `fps-pinned-badge`, `settings-diagnostics-card`, `settings-pin-fps-toggle`. Keep `debug-diagnostics` testid on the debug block.

### T1.3 Gear button + status dots · model: **flash** · env: cloud
- In `RaceHud.tsx` replace the TV button (`hud-tv-button`) with a gear button (`lucide-react` `Settings`), testid `hud-settings-button`, opening Settings.
- Green dot (`hud-settings-remote-dot`) when `remoteRoomCode || isRemotePaired || hasSavedTvCode` (reuse `hasTvOrRemoteActive`).
- Amber dot (`hud-settings-perf-dot`) when low-FPS: implement `useLowFpsWarning(registerListener)` in `src/ui/hud/` → true when fps < 30 continuously ≥ 3 s, clears after fps ≥ 35 for ≥ 2 s. Pass boolean prop `perfWarning` into RaceHud from App.
- Remove the top-left Remote Paired badge (`hud-remote-paired-indicator`) — D8.
**Done when W1:** top-left corner is empty; FPS only in Settings / optional badge.

---

## W2 — HUD split: corners + ribbon

### T2.1 Decompose `RaceHud.tsx` · model: **pro** · env: cloud
Pure refactor, zero visual change except items listed in T2.2. Create in `src/ui/hud/`:
- `useTouchSteering.ts` — move the touch steering `useEffect` + `activeTouchSteer` state verbatim.
- `useIsDesktop.ts` — move hook.
- `hudStyles.ts` — `toolBtnBase`, `pillBtnBase`, shared meta maps (`CAMERA_MODES`, `SIREN_LABELS`, `LIGHTING_META`, `DRIVE_META`, `FRAMING_OPTIONS`), `formatDuration`.
- `HudLeftCorner.tsx`, `HudRibbon.tsx`, `HudRightCorner.tsx`, `CapturePopover.tsx` (record split-button + popover with its outside-click/Escape effect).
- `RaceHud.tsx` becomes a thin composer (< 200 lines) keeping the same exported props type (minus removed ones) so `App.tsx` changes minimally. Group props into objects where it simplifies (`transport`, `capture`) only if App stays readable.
**Done when:** lint/test/build green, behaviour unchanged.

### T2.2 New corner/ribbon arrangement · model: **pro** · env: cloud
- **HudLeftCorner:** single button "Lineup" (icon `Menu` or `LayoutList`, label hidden < lg), testid `hud-lineup-button`, `aria-expanded` when `uiTier==='lineup'`, calls `onOpenLineup`. Until W3, `onOpenLineup` opens existing `ShowsPanel` (set `uiTier='lineup'` and render ShowsPanel for it).
- **HudRibbon (md+):** groups separated by dividers: Show badge (opens Lineup; keep testid `hud-show-badge`) │ Play/Pause, Restart, New Track │ Speed, Camera split (tap = cycle `hud-camera-cycle`; ▾ `hud-camera-picker-trigger` opens popover listing 7 modes, testids `hud-camera-option-<id>`), Lighting │ Drive mode, Garage chip **only when `driveMode !== 'auto'`**, Siren chip **only when `hasEmergencyVehicles`** │ Mute, Record split-button (CapturePopover).
- **HudRightCorner:** Workshop button (orange accent, `SlidersHorizontal`/`Wrench` icon + "Workshop" label on lg; testid `hud-workshop-button`, keep `data-tv-autofocus="true"`; also keep legacy testid? No — replace `hud-menu-button` and grep-update any references) + gear (T1.3).
- Rename App handlers: `handleToggleInspector`→`handleToggleWorkshop`, `handleOpenShows`→`handleOpenLineup`; update `UiTier` union per §0 and all usages (`App.tsx` phase/focusScope/ErrorBoundary resetKey; `onToggleDrawer` from GodotViewport → toggles Workshop).
- Auto-hide: corners + ribbon share `hideBar` opacity logic.
- Mobile (< md) handled in W5; for now ensure nothing overflows at 375 px width (corners icon-only, ribbon hidden as today, mobile fallback buttons kept).

---

## W3 — Lineup drawer (Selector)

### T3.1 Drawer shell + Library tab · model: **pro** · env: cloud
- Create `src/ui/lineup/LineupDrawer.tsx`: left slide-over (`fixed inset-y-0 left-0 z-30 w-full md:w-[480px]`, backdrop on mobile only), header "Lineup" + show name + ✕ (`lineup-close`), tabs **Now Playing** (`lineup-tab-now`) / **Library** (`lineup-tab-library`).
- `LibraryTab.tsx`: move all `ShowsPanel` body content (save bar, `ShowPresetList`, share/import/export, publish, `CommunityBrowser` as a sub-toggle "My Shows | Community") except Factory Reset (now in Settings). Add **Auto-Variety** toggle card here (moved from Settings Devices, remove the TODO).
- Escape/back closes; `App.tsx` renders `LineupDrawer` for `uiTier==='lineup'`; delete `ShowsPanel.tsx` when unused. `ResultsModal.onTitle` → open Lineup.

### T3.2 Now Playing rows · model: **pro** · env: cloud
- `NowPlayingTab.tsx` + `LineupRow.tsx` (accordion row: label, current value summary, chevron, optional ✎ button; one open at a time; testids `lineup-row-<id>`, `lineup-row-<id>-edit`).
- Top action: **🎲 Surprise Mix** (`lineup-surprise-mix`): picks random location/raceType/finishType from the scene catalog exports already used by `SceneComposerSection` + random fleet preset, applied in one `onChangeShow` update and then `onShuffleTrack`-style restart (reuse `handleSelectPreset` semantics: new seed, raceRunId++). Implement the randomizer as a pure helper in `src/ui/lineup/surpriseMix.ts` (no react import).
- Rows and their content (move UI, don't duplicate; the old tab sections get deleted in W4):
  | id | Content source |
  | :--- | :--- |
  | `location`, `race`, `finish` | split `SceneComposerSection.tsx` into `LocationPicker`, `RaceTypePicker` (sole home for Pack Race / One-by-One — keeps `startMode`, `runMode`, and `raceTypeId` in sync, plus choice-type `ruleConfig` UI), `FinishTypePicker` components; use them here |
  | `track` | Track Style chips from `TrackTab` (✎ → Workshop Track) |
  | `fleet` | `FleetPicker` and Car Count stepper from `FleetTab` (✎ → Workshop Cars). Do **not** include Start Mode (merged into Race type per D6). |
  | `drive` | Auto/Simple/Expert + "Use my car" toggle (needs new App prop `useCustomPlayerCar` + setter) + small "Customize" link → Garage |
  | `time` | Day/Sunset/Night from `LookAndSoundTab` (must call same `applyLightingModeTheme` path as now) |
  | `look` | Visual Themes block extracted from `VisualsControl` into `VisualThemePicker` (✎ → Workshop Look) |
  | `sound` | Sound pack, emergency lights toggle, siren mode from `LookAndSoundTab` |
  | `feel` | Quick Physics Styles from `PhysicsTab` (✎ → Workshop Physics) |
- ✎ calls `onEditInWorkshop(tab: WorkshopTabId)` → App sets `inspectorTab`/`workshopTab` and `uiTier='workshop'`.

### T3.3 Modified indicator & Save · model: **flash** · env: cloud
- App: keep `baselineShow` state set on `handleSelectPreset`, `handleSaveShowAs`, `handleResetFactory`, initial load. `isModified = JSON.stringify(stripVolatile(activeShow)) !== JSON.stringify(stripVolatile(baselineShow))` where `stripVolatile` drops `createdAt` (memoize with `useMemo`).
- Lineup footer + Workshop header (W4) show `● Modified` (`show-modified-indicator`) and **Save as…** (opens inline name input; built-in) or **Save** (user preset → `handleSaveShowAs(activeShow.name)`).

---

## W4 — Workshop drawer (Editor) + deep-links

### T4.1 Rename & restructure inspector · model: **pro** · env: cloud
- Move/rename `src/ui/studio/StudioInspector.tsx` → `src/ui/workshop/WorkshopDrawer.tsx` (move tab files to `src/ui/workshop/` too; update imports). Export `WorkshopTabId = 'track' | 'cars' | 'physics' | 'look' | 'camera'` (rename `fleet`→`cars`; default tab `track`).
- Header: "Workshop", show name, `● Modified` + Save (T3.3), ✕ (`workshop-close`, keep `data-tv-autofocus`). aria-label "Workshop". testids `workshop-drawer`, `workshop-tab-<id>` (replace `studio-*`; grep for references).
- Each tab starts with a **context header** `TabContextHeader.tsx`: e.g. "Track style: Rollercoaster · Change ›" → `onOpenLineupRow(rowId)` (App sets `lineupRow` and `uiTier='lineup'`, `LineupDrawer` opens that row). Mapping: track→`track`, cars→`fleet`, physics→`feel`, look→`look`, camera→none.

### T4.2 Trim tabs to edit-only · model: **flash** · env: cloud (after T3.2 merged)
- **Track:** keep `SeedLockControl`, `CustomTrackSliders` (when style = custom; when not custom show hint "Pick 'Custom' style in Lineup to edit elements" + button), geometry `SliderGroup`, prevent fall-off, clear plastic. Remove Track Style + Scene Composer.
- **Cars:** keep `PackBuilder` (shown when fleet = custom; otherwise "Switch to Custom pack" button which sets `fleetId:'custom'` seeded from current fleet if helper exists, else just switches), "Customize my car" → Garage. Remove FleetPicker, count, start/drive mode.
- **Physics:** keep slider groups, Pack Nudge test. Remove Quick Physics Styles.
- **Look:** keep Scene Colors + Lighting/Reflections/Finish from `VisualsControl` (minus themes). Remove Time of Day, Audio & Sirens, Graphics Quality.
- **Camera:** keep mode grid + custom rig. Remove Capture & Framing block (`RecorderBar` usage) — ribbon owns it; delete `RecorderBar.tsx` if unused and drop now-unused props from the drawer/App.
- Delete dead files (`SceneComposerSection.tsx` if fully split, `LookAndSoundTab.tsx` if empty, etc.); `npm run lint` must show no unused imports.

---

## W5 — Mobile pass, docs, final verification

### T5.1 Mobile layout (< 768 px) · model: **flash** · env: cloud
- Corners: icon-only Lineup / Workshop / gear (min 40 px targets). Ribbon on mobile: Play/Pause, New Track, Camera, Mute, **•••** (`hud-overflow-button`) opening a bottom sheet (`hud-overflow-sheet`) with: Show badge, Restart, Speed, Lighting, Drive, contextual Garage/Siren, Record + framing + clean mode.
- Remove old mobile fallback buttons now covered. Drawers full-width; Settings modal full-screen sheet.
- Verify at 375×667 and 768×1024 via headless browser screenshots (Playwright/Chrome if available; else `npm run build && npx vite preview` + browser agent). Save screenshots to `.planning/ui-declutter/screenshots/`.

### T5.2 Docs · model: **flash_lite** · env: cloud
- Rewrite `docs/settings-glossary.md` §2 (surfaces) and the "New Home" column of §3 to the new homes (Lineup row / Workshop tab / Settings section / Ribbon). Keep §4 audit table untouched. Add the D2 placement rule as §2.1 "Where new settings go".
- Update any references to Studio Inspector / Shows panel / TV & Devices in `README.md`, `docs/project-knowledgebase.md`, `contracts/web-bridge.md` prose only if they describe UI (no contract changes).

### T5.3 Final verification · model: **flash** · env: cloud
- `npm run lint && npm test && npm run build` green. `grep -rn "'shows'\|'inspector'\|StudioInspector\|ShowsPanel\|TvDevicesModal\|fpsSlot" src` returns nothing.
- Confirm `src/ui/remote/RemoteControllerView.tsx` imports unchanged (`git diff --stat src/ui/remote/RemoteControllerView.tsx` empty).
- Headless smoke: load app, open/close Lineup, Workshop, Settings; Escape closes topmost; no console errors.
- Append results to NOTES.md.

### T5.4 Human visual sign-off · model: — (human) · env: **LOCAL**
- User runs `npm run dev` locally, checks desktop + phone + TV/D-pad navigation (arrow keys focus order, Esc/back), confirms layout. Orchestrator marks plan `finished` before this and `done` only after user confirms.
