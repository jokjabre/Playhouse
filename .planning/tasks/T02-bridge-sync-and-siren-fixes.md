# T02: Bridge Sync Debounce, Deduplication & Siren Pulse Fix

- **Recommended Executing Agent:** `pro`
- **Execution Environment:** **Google AI Studio** (pure TypeScript + Node unit tests)
- **Wave:** 1 (can run in parallel with T01 and T03)
- **Dependencies:** None

## Objective

Fix three concrete performance and state-sync bugs in the JS ↔ Godot bridge layer (`useGodotBridgeSync.ts`, `GodotViewport.tsx`, `App.tsx`, and `VisualsControl.tsx`) uncovered in `docs/settings-glossary.md` §4 (Findings #1, #2a, #3, #4).

## Scope & Exact Changes

1. **Debounce structural track/pack slider updates (`Finding #1`):**
   - In `src/godot/useGodotBridgeSync.ts`, `structuralKey` includes `railHeight`, `trackLanes`, and `customTrack`. Dragging a slider currently fires `bridge.loadPreset()` on every drag tick (up to 37 full track rebuilds + 16-car respawns per drag).
   - Separate **immediate structural changes** (`id`, `trackStyleId`, `carCount`, `startMode`, `fleetId`, `customFleetSlots`, `runMode`, `finishMode`, `locationId`, `seed`, `runId`) from **slider-driven structural geometry** (`railHeight`, `trackLanes`, `customTrack`).
   - Debounce slider-driven structural changes by ~160 ms before calling `bridge.loadPreset()`, cancelling any pending timer on unmount or immediate structural change, while keeping React UI state 100% responsive.

2. **Debounce `<input type="color">` changes (`Finding #2a`):**
   - In `src/ui/controls/VisualsControl.tsx` (L288–294), dragging the native color picker fires `onChange` at ~60 Hz, triggering `setPhysicsConfig` and synchronous 8,192-pixel texture generation in Godot on every frame.
   - Keep a local preview hex state for immediate swatch/hex label feedback and debounce calling `onChange({ [row.key]: hex })` by ~120 ms (flushing immediately on `onBlur` or swatch click).

3. **Eliminate redundant double bridge calls on `simSpeed` & `lightingMode` (`Finding #3`):**
   - In `src/godot/useGodotBridgeSync.ts` (L185–224), when `simSpeed` or `lightingMode` changes, React updates both `showPreset.physics` AND top-level `simSpeed`/`lightingMode`, causing `bridge.setPhysicsConfig(...)` AND `bridge.setSimSpeed(...)` / `bridge.setLightingMode(...)` to both fire in the same effect.
   - Normalize `physicsKey` to exclude `simSpeed` and `lightingMode` when comparing pure physics/visual deltas (since `setSimSpeed` and `setLightingMode` handle those directly), OR avoid dispatching the redundant top-level command when `setPhysicsConfig` already synced it. Verify against `tv-godot/src/app/show_director.gd` so `lighting_changed` and `sim_speed` signals still fire reliably in Godot!

4. **Fix double `pulseSiren()` and conflicting 4.5s timer (`Finding #4`):**
   - In `src/godot/GodotViewport.tsx` (L323–325), `onPulseSiren` calls BOTH `bridgeRef.current?.pulseSiren()` AND `propsRef.current.onPulseSiren?.()`, which increments `sirenPulseSignal` (firing a SECOND `bridge.pulseSiren()` in `useGodotBridgeSync.ts` L280) AND mutates `activeShow.sirenMode = 'continuous'` for 4.5s in `src/App.tsx` (L465–495), fighting Godot's own 2.5s `pulse_siren()` timer.
   - Single-source `pulseSiren`: `App.tsx`'s `handlePulseSiren` should ONLY increment `sirenPulseSignal` (removing the 4.5s `sirenMode` mutation/restore timer), and `GodotViewport.tsx` should only call `propsRef.current.onPulseSiren?.()` so `useGodotBridgeSync` dispatches `bridge.pulseSiren()` exactly once.

5. **Unit tests (Cross-Runtime Bridge Boundary — required by `AGENTS.md` §5):**
   - Update `src/godot/godotBridge.test.ts` (or add focused tests for bridge sync behavior) if any bridge contract helper changes.

## Acceptance Criteria

- Dragging `railHeight`, `trackLanes`, or `customTrack` sliders triggers at most 1 `loadPreset()` after settling (~160 ms), while preset switching / New Track / Restart remain instant.
- Dragging a color picker in `VisualsControl` debounces `onChange` (~120 ms) while clicking a preset swatch applies immediately.
- Changing `simSpeed` or `lightingMode` does not emit redundant duplicate bridge commands.
- Pressing `S` calls `bridge.pulseSiren()` exactly once and does not overwrite `activeShow.sirenMode`.
- `npm run lint`, `npm test`, and `npm run build` all pass.
