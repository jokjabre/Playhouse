# T01: Shared Helpers, A11y & Dead Code Cleanup

- **Recommended Executing Agent:** `flash_lite`
- **Execution Environment:** **Google AI Studio** (pure TypeScript/React, no Docker/GPU needed)
- **Wave:** 1 (can run in parallel with T02 and T03)
- **Dependencies:** None

## Objective

Clean up low-risk technical debt, duplicated helpers, dead files, and an accessibility bug before building the new desktop UI surfaces.

## Scope & Exact Changes

1. **Extract shared `applyLightingTheme(prev: ShowPreset, mode: LightingMode): ShowPreset` helper:**
   - Currently duplicated as `applyLightingModePatch` in `src/ui/menus/QuickDrawer.tsx` (L101–118) and `applyLightingTheme` in `src/ui/studio/VisualsTab.tsx` (L26–43).
   - Move a single pure helper into `src/app/showHelpers.ts` (or `src/storage/showPresets.ts` if domain-pure — keep `storage/` free of React).
   - Update `QuickDrawer.tsx` and `VisualsTab.tsx` to import and use it.

2. **Delete dead/unused UI control files:**
   - Verify with grep that nothing outside themselves imports `src/ui/controls/RaceSettingsRow.tsx` or `src/ui/controls/DiagonalToggle.tsx`.
   - Delete both files.

3. **Fix nested interactive elements in `src/ui/controls/FleetPicker.tsx` (L68–117):**
   - Replace the `<span role="button">` nested inside `<button>` for the Custom Pack card with a `<div className="...">` wrapper containing two sibling `<button>` elements (one selecting the custom pack, one opening the Pack Builder). Preserve all visual styles, `aria-pressed`, and keyboard accessibility.

4. **Audit & trim dead Three.js fields in `src/rendering/graphicsProfile.ts`:**
   - Review `GraphicsProfile` and `createAdaptiveQualityController`. Any fields still referenced by `src/godot/GodotViewport.tsx`, `src/ui/hud/FpsCounter.tsx`, or existing tests MUST stay; add clear JSDoc or remove genuinely unused legacy Three.js helpers only if zero references exist in `src/`. (Do NOT break `npm run build` or `npm test`.)

## Constraints

- Follow `AGENTS.md` layered architecture rules (`storage/` must not import `react`).
- Do NOT remove any user-facing feature.
- Do NOT add unnecessary UI unit tests (per `AGENTS.md` §5).

## Acceptance Criteria

- Single `applyLightingTheme` helper shared across UI components.
- `RaceSettingsRow.tsx` and `DiagonalToggle.tsx` removed.
- `FleetPicker.tsx` has zero nested `<button>` / `role="button"` elements.
- `npm run lint`, `npm test`, and `npm run build` all pass cleanly.
