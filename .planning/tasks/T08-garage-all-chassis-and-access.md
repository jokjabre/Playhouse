# T08: Garage All-Chassis Exposure & 1-Click Access

- **Recommended Executing Agent:** `flash`
- **Execution Environment:** **Google AI Studio** (pure TypeScript/React)
- **Wave:** 2 (can run in parallel with T04, T05, T06, T07)
- **Dependencies:** T01

## Objective

Upgrade `src/ui/garage/GarageDrawer.tsx` so desktop players can customize **all 7 vehicle chassis** and **all 7 liveries** (instead of only 3 chassis and 4 liveries), and ensure the Garage works cleanly when opened directly from the Top Toolbar or Fleet tab even in Auto drive mode.

## Scope & Exact Changes

1. **Expose all 7 chassis in `src/ui/garage/GarageDrawer.tsx`:**
   - Currently `CHASSIS_OPTIONS` (L13–17) only lists `apex-proto`, `twin-mill`, and `baja-gt`, hiding `police-cruiser`, `fire-truck`, `ambulance`, and `monster-truck` even though all 7 are defined in `ChassisId` (`src/types/index.ts`) and `tv-godot/src/core/entities/car_spec.gd`!
   - Add all 7 chassis with concise stat notes (e.g., grouped or in a clean 2-row / responsive grid: Racers `Apex Proto`, `Twin-Mill`, `Baja GT` + Specialty `Police Cruiser`, `Fire Truck`, `Ambulance`, `Monster Truck`).
   - When selecting an emergency chassis (`police-cruiser`, `fire-truck`, `ambulance`), optionally default appropriate `lightbar` / `sirenKind` if currently `'none'` (or let the user toggle them cleanly).

2. **Expose all 7 liveries in `src/ui/garage/GarageDrawer.tsx`:**
   - Currently `LIVERY_OPTIONS` (L19–24) only lists `clean`, `rally-stripes`, `flames`, `checkered`.
   - Add `police`, `fire-rescue`, and `ambulance` so all 7 `LiveryId` values are selectable.

3. **Polish desktop spacing:**
   - Ensure the bottom 3-column dock (`max-w-[1040px]` or `max-w-[1120px]`) accommodates 7 chassis buttons and 7 livery buttons cleanly without cramped truncation or awkward wrapping on desktop (`>= 1024px`) while preserving the 3-tab mobile layout (`< lg`).

## Constraints

- Do NOT modify `ChassisId` or `LiveryId` unions (all 7 already exist in `src/types/index.ts`, `contracts/`, and `tv-godot/`).
- Keep `GarageDrawer.tsx` presentation-only (`AGENTS.md` §1).

## Acceptance Criteria

- All 7 chassis and all 7 liveries are selectable in `GarageDrawer`.
- `computeCarPhysicsSpec(car)` renders accurate stat bars for every chassis.
- Desktop 3-column dock and mobile 3-tab dock both look clean and uncluttered.
- `npm run lint`, `npm test`, and `npm run build` pass.
