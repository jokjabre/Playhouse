# Garage Redesign, AI Roles & Custom Car Packs

## Design Decisions Locked In

1. **Concrete cars + single "Roll Look" button**:
   - Remove persistent `slotMode` (`fixed` / `random-paint` / `random-racer` / `random-emergency` / `random-car`) and `Preview Roll` from custom packs and the Garage.
   - Replace with a single **Roll Look** button that writes concrete values immediately (chassis, paint, accent, livery, wheels, emergency gear). Every slot is WYSIWYG across the Garage, races, and Community sharing.
2. **Left / Right car navigation + Godot turntable transition**:
   - Add UI Previous/Next chevrons and keyboard Left/Right arrow support.
   - Animate vehicle swaps on the Godot turntable with a directional slide/drive-in transition (`next` slides out left / in right; `prev` reverses).
3. **Catalog-driven preferred AI role (`aiRoles[]`)**:
   - Define `aiRoles[]` in `tv-godot/assets/contracts/scene-catalog.json` as the single source of truth for both TypeScript and Godot:
     - `auto` (default — matches event & visual rules automatically)
     - `racer`, `pursuer`, `evader`, `drifter`, `overtaker`, `aggressive` (exposes existing `AiTactics` roles — no new AI physics math in this plan)
   - Store optional `preferredRole?: AiRoleId` on `CustomFleetSlot` (omitted when `'auto'`).
   - Update `envelope_resolver.gd` (`build_fluid_cast_roster`) so explicit `preferred_role` matches claim role groups before visual fallback, while still honoring event quotas.
4. **Multiple named custom packs + draft-on-edit**:
   - Store saved named custom packs in a dedicated `localStorage` library (separate from Scenes).
   - Editing a **built-in** pack in Garage auto-clones it into an unsaved draft pack; **Cancel** discards the draft and restores the prior scene state; **Save** / **Save As** writes to the local pack library and selects it.
   - Selectable in `FleetPicker.tsx` alongside built-in fleets.
5. **End-to-end Community Car Packs**:
   - Add standalone car-pack publish/browse/import/delete support in `src/cloud/` (reusing existing Firestore REST helpers).
   - Add a **Car Packs** tab alongside Shows in `CommunityBrowser.tsx`.
   - Add **Save As / Pack Name** and **Share Pack** entry points in the Garage top bar (and Workshop/FleetPicker where helpful).

## Task Summary (Location × Model Tier)

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  2  |  14   |     2      | **18** |
|  LOCAL   |  0  |   0   |     0      |  **0** |

## Phase 1: Schema, Catalog & Pure-Core Parity

### Wave 1.1: Single-Source Contract (`scene-catalog.json`, TS types, Godot types)

- [T-01] Add `aiRoles[]` and remove `slotModes` in `scene-catalog.json` - **[CLOUD] [flash]**
  Update `tv-godot/assets/contracts/scene-catalog.json`:
  - Add top-level `aiRoles` array describing `{ id, label, description, aliases? }` for `auto`, `racer`, `pursuer`, `evader`, `drifter`, `overtaker`, `aggressive`.
  - Remove `slotModes` (and any stale references in `authoring` metadata if present).
  - Verify JSON validity.

- [T-02] Update TypeScript types for `CustomFleetSlot`, `AiRoleId`, and `SavedCarPack` - **[CLOUD] [flash]**
  Update `src/types/index.ts`:
  - Add `AiRoleMeta`, `AiRoleId` (with `'auto'` default).
  - Replace `slotMode?: SlotMode` on `CustomFleetSlot` with `preferredRole?: AiRoleId` (optional; omit when `'auto'`).
  - Add `SavedCarPack` (`id`, `name`, `description?`, `tags?`, `slots: CustomFleetSlot[]`, `createdAt`, `updatedAt`, `authorName?`, `sourceCommunityId?`).
  - Add `GarageTransitionDir = 'prev' | 'next' | 'none'` (or field on `GarageViewOptions` / bridge command) for turntable transition direction.

- [T-03] Simplify `src/entities/carSlotResolver.ts` & export `AI_ROLE_OPTIONS` - **[CLOUD] [flash]**
  Update `src/entities/carPresets.ts`, `src/entities/carSlotResolver.ts`, `src/entities/carSpec.ts`, `src/entities/fleetPresets.ts`, and `src/entities/index.ts`:
  - Export `AI_ROLE_OPTIONS` / `AI_ROLE_IDS` directly from `scene-catalog.json`.
  - Remove `slotMode` branching (`random-paint`, `random-racer`, `random-emergency`, `random-car`, `slotHasRandomizedEmergency`). Every slot resolves deterministically to its concrete customization plus `preferredRole`.
  - Keep `randomizeFullCar()` (or rename/export cleanly as `rollConcreteCarLook()`) for the single **Roll Look** button.
  - Update `src/entities/carSlotResolver.test.ts` to cover `preferredRole` normalization, concrete resolution, and `rollConcreteCarLook`.

- [T-04] Mirror contract changes in Godot types, catalog loader & scene loader - **[CLOUD] [flash]**
  Update:
  - `tv-godot/src/core/types/scene_types.gd` (`CustomFleetSlotData`: drop `slot_mode`, add `preferred_role: String = "auto"`, update `from_dict`/`to_dict`).
  - `tv-godot/src/core/entities/car_slot_resolver.gd` (concrete resolution + preserve `preferred_role`; remove `slot_mode` random branches).
  - `tv-godot/src/app/scene_loader.gd` (sanitize `preferred_role` against `scene_catalog.ai_roles`).
  - Update `SceneCatalogLoader` to parse and expose `ai_roles` (with helper `is_valid_ai_role(id)`).

### Wave 1.2: Role-Aware Cast Allocation & AI Validation

- [T-05] Make `envelope_resolver.gd` honor `preferred_role` before visual matching - **[CLOUD] [pro]**
  Update `tv-godot/src/core/rules/envelope_resolver.gd`:
  - In `build_fluid_cast_roster`, add a Pass 0 before visual matching: slots with an explicit `preferred_role != "auto"` claim matching group `ai` (handling `cop`/`pursuer` alias via `RuleTypes.is_pursuer_role`) while respecting group quotas.
  - Slots left over fall through to existing Pass A (visual) → Pass B (any) → Pass C (catalog fallback).
  - In non-team / open-role races (e.g., standard `race`), preserve each car's explicit `preferred_role` if `AiTactics.has_role(role)` so players can mix `drifter`, `aggressive`, `overtaker`, and `racer` bots in a custom pack.
  - Ensure `show_director.gd` does not overwrite explicit non-`auto` `role_id` when hydrating non-show races.
  - Mirror the minimal TS metadata parity in `src/storage/envelopeResolver.ts` and `src/storage/sceneIo.ts`, and update `src/storage/scenes.test.ts`.

- [T-06] Add Godot turntable slide/drive-in transition animation - **[CLOUD] [pro]**
  Update `tv-godot/src/rendering/garage/garage_showroom.gd`, `tv-godot/src/app/show_director.gd`, `tv-godot/src/main.gd`, and `tv-godot/src/web/web_bridge.gd` / `web_bridge_controller.gd`:
  - Add an optional transition cue (`transitionDir: "prev" | "next" | "none"` on `setGarageView` or a lightweight `stepGarageCar` / `garageTransitionNonce` field in `src/godot/godotBridge.ts`).
  - In `GarageShowroom.update_showroom`, animate a short (~240ms ease-out cubic) lateral slide/drive-in offset + slight yaw settle on the car mount node whenever a slot change includes a direction cue.
  - Update `src/godot/godotBridge.test.ts` for the new/updated bridge field.

## Phase 2: Local Custom Car Pack Library

### Wave 2.1: Storage & FleetPicker Integration

- [T-07] Create `src/storage/carPacks.ts` local pack library - **[CLOUD] [flash]**
  Create `src/storage/carPacks.ts` (headless, zero React) and export from `src/storage/index.ts`:
  - `loadSavedCarPacks()`, `saveCarPack(pack)`, `duplicateCarPack(id)`, `deleteCarPack(id)`, `renameCarPack(id, name)`.
  - `serializeCarPackJson(pack)` and `parseAndSanitizeCarPackJson(raw)` (validates chassis/paint/livery/wheels/gear/`preferredRole` against `scene-catalog.json`, strips unknown fields, caps at 16 cars).
  - Storage key: `playhouse-car-packs-v1`.

- [T-08] Add pure-logic unit tests for `carPacks.ts` - **[CLOUD] [flash]**
  Add tests in `src/storage/scenes.test.ts` (or a small dedicated `carPacks` test block inside the existing `npm test` script) verifying `sanitizeCarPack` round-trip, invalid `preferredRole` fallback to `'auto'`, and slot capping.

- [T-09] Update `FleetPicker.tsx` to list saved named custom packs - **[CLOUD] [flash]**
  Update `src/ui/controls/FleetPicker.tsx` (and its callers in `WorkshopDrawer.tsx` / `App.tsx`):
  - Render saved custom packs alongside built-in packs with paint swatches, car count, and siren badge when any slot has emergency gear.
  - Keep a `+ New / Edit in 3D Garage` action to create or edit a pack cleanly.
  - Track `activeCustomPackId` in UI/scene state so editing a saved pack updates that pack on **Save** (or saves as a new pack via **Save As**).

## Phase 3: From-Scratch 3D Garage UI Redesign

### Wave 3.1: Layout Shell, Top Bar & Navigation

- [T-10] Redesign `GarageTopBar.tsx` - **[CLOUD] [flash]**
  Rebuild `src/ui/garage/GarageTopBar.tsx` with clean, uncluttered controls:
  - Left group: **Done & Race**, **Cancel** (discards draft), **Save** / **Save As** (writes to local packs library), and **Share** (opens publish pack modal when cloud is available or copy-JSON fallback).
  - Center/inline: Editable **Pack Name** input (shows `Unsaved` / draft indicator when editing a cloned built-in pack or dirty saved pack).
  - Right group: Camera presets (`3/4`, `Side`, `Top`, `Rear`), Day/Night, Spin, Lights, Test Siren. Remove `Preview Roll` completely.

- [T-11] Add `GarageNavOverlay.tsx` (Left/Right chevrons + keyboard arrows) - **[CLOUD] [flash]**
  Create `src/ui/garage/GarageNavOverlay.tsx`:
  - Crisp translucent left/right arrow buttons flanking the 3D car viewport area (`data-testid="garage-prev-car"`, `data-testid="garage-next-car"`), wrapping seamlessly around the roster.
  - Shows a subtle `#idx / total` car pill.
  - Listen for `ArrowLeft` / `ArrowRight` when focus is not inside a text input so users can cycle cars effortlessly.
  - Trigger the directional turntable transition (`'prev'` / `'next'`) on click/keypress.

- [T-12] Redesign `GarageRosterStrip.tsx` - **[CLOUD] [flash]**
  Rebuild `src/ui/garage/GarageRosterStrip.tsx`:
  - Remove rainbow random-mode dots and dice icons.
  - Each pill shows `#`, concrete paint swatch, short name/chassis label, optional Driver star, and compact role badge when `preferredRole !== 'auto'`.
  - Keep **Add** (quick-add menu), **Duplicate**, and **Delete** controls.

### Wave 3.2: Streamlined Editor Panel & App Wiring

- [T-13] Rebuild `GarageDrawer.tsx` & `garageOptions.ts` from scratch - **[CLOUD] [flash]**
  Split cleanly if helpful (`GarageEditorPanel.tsx` or updated `GarageDrawer.tsx`):
  - Remove all `slotMode` UI, hints, and conditional random-preview styling.
  - Header: Car number, editable **Car Name**, **Driver** pin toggle, and single **Roll Look** button (applies concrete random chassis/paint/accent/livery/wheels/gear).
  - Clean 3-tab structure:
    1. **Body & Paint** — Chassis (Racers / Specialty), Body Paint (swatches + custom picker), Accent & Trim, Body Livery.
    2. **Wheels & Gear** — Cosmetic Wheels, Emergency Gear (Lights & Siren).
    3. **Role** — Catalog-driven radio/grid selector rendered dynamically from `AI_ROLE_OPTIONS` (`auto` default + every role in `scene-catalog.json`), showing each role's label & short description.
  - Keep mobile bottom-sheet / desktop right-docked responsiveness and TV focus attributes.

- [T-14] Wire draft/snapshot/save/transition state in `App.tsx` - **[CLOUD] [flash]**
  Update `src/App.tsx`:
  - On `handleOpenGarage`: snapshot previous `{ fleetId, customFleetSlots, carCount, activeCustomPackId }`. If editing a built-in fleet, auto-clone into a new unsaved draft pack (`draftName = "${fleetName} Custom"`).
  - On **Cancel**: restore full snapshot cleanly.
  - On **Save / Save As**: persist to `carPacks.ts`, update `savedPacks` state, set `activeCustomPackId`, keep scene synced.
  - On **Done & Race**: apply active draft to the current scene and enter live view (do not silently overwrite a saved pack unless saved).
  - Pass `transitionDir` + nonce to `GodotViewport` on Left/Right / slot change.

## Phase 4: End-to-End Community Car Packs

### Wave 4.1: Cloud API & Publish/Browse UI

- [T-15] Add `src/cloud/communityPacks.ts` using existing Firestore REST helpers - **[CLOUD] [flash]**
  Create `src/cloud/communityPacks.ts` and export from `src/cloud/index.ts` (headless, zero React):
  - Mirror patterns from `src/cloud/communityScenes.ts` using a `communityPacks` Firestore collection (configurable via existing Firebase env vars).
  - Functions: `listCommunityPacks()`, `publishCommunityPack()`, `deleteCommunityPack()` (if authored), with full `sanitizeCarPack` validation on read/write.
  - Respect `getCloudAvailability()` gracefully when Firebase env vars are absent.

- [T-16] Create `src/ui/community/PublishPackModal.tsx` - **[CLOUD] [flash]**
  Mirror `PublishShowModal.tsx` for standalone car packs:
  - Title, Author (reusing saved author name key), Description, Tags (e.g., `police`, `racers`, `camper`, `themed`, `night`, `fun`), and live car-swatch preview strip.
  - When cloud is unavailable, offer one-click **Copy Pack JSON** / **Download JSON** fallback.

- [T-17] Add "Car Packs" tab & import flow in `CommunityBrowser.tsx` - **[CLOUD] [flash]**
  Update `src/ui/community/CommunityBrowser.tsx`:
  - Add top segmented switch: **Shows** | **Car Packs**.
  - Render community car pack cards with paint swatch row, car count, role badges summary, author, tags, and **Import & Use** (saves to local `carPacks.ts` library and activates on the current scene) plus **Open in Garage**.
  - Add a small **Import JSON** action inside the packs view/modal for offline sharing.

## Phase 5: Docs, Verification & Polish

### Wave 5.1: References & Full Verification

- [T-18] Update docs/contract references & run full verification - **[CLOUD] [flash_lite]**
  - Update any references to `slotMode` / `slotModes` in `AGENTS.md`, `.instructions/`, or `docs/` if cited.
  - Run `npm run lint`, `npm test`, and `npm run build` and fix any issues.
  - Note Godot turntable transitions & role-aware cast allocation as `unverified` in live 3D until exercised in a Godot Web/TV export.
