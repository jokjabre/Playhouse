import assert from 'node:assert/strict';
import test from 'node:test';
import { resolveCourse } from '../track';
import type { CustomFleetSlot } from '../types';
import { CHASSIS_IDS, DEFAULT_PLAYER_CAR } from './carPresets';
import { computeCarPhysicsSpec } from './carSpec';
import { FLEET_PRESETS, fleetHasEmergencyVehicles, resolveFleetRoster } from './fleetPresets';
import { createStartingGrid } from './startingGrid';

test('every built-in fleet preset resolves 1..16 cars cleanly', () => {
  for (const fleet of FLEET_PRESETS) {
    for (const count of [1, 6, 12, 16]) {
      const roster = resolveFleetRoster(fleet.id, count, [], DEFAULT_PLAYER_CAR, false);
      assert.equal(roster.length, count);
    }
    const clampedHigh = resolveFleetRoster(fleet.id, 25, [], DEFAULT_PLAYER_CAR, false);
    assert.equal(clampedHigh.length, 16);
  }
});

test('custom fleet cycles customFleetSlots and falls back to rainbow when empty', () => {
  const customSlots: CustomFleetSlot[] = [
    {
      chassis: 'police-cruiser',
      paintHex: '#111827',
      accentHex: '#FFFFFF',
      livery: 'police',
      lightbar: 'police-rb',
      sirenKind: 'police',
      name: 'Chief 1',
    },
    {
      chassis: 'fire-truck',
      paintHex: '#DC2626',
      accentHex: '#FACC15',
      livery: 'fire-rescue',
      lightbar: 'fire-red',
      sirenKind: 'fire',
      name: 'Engine 2',
    },
  ];

  const customRoster = resolveFleetRoster('custom', 4, customSlots, DEFAULT_PLAYER_CAR, false);
  assert.equal(customRoster.length, 4);
  assert.equal(customRoster[0].chassis, 'police-cruiser');
  assert.equal(customRoster[1].chassis, 'fire-truck');
  assert.equal(customRoster[2].chassis, 'police-cruiser');
  assert.equal(fleetHasEmergencyVehicles('custom', customSlots), true);

  const fallbackRoster = resolveFleetRoster('custom', 3, [], DEFAULT_PLAYER_CAR, false);
  assert.equal(fallbackRoster.length, 3);
  assert.equal(fallbackRoster[0].chassis, FLEET_PRESETS[0].cars[0].chassis);
  assert.equal(fleetHasEmergencyVehicles('custom', []), false);
});

test('computeCarPhysicsSpec returns positive finite values for all 7 chassis IDs', () => {
  assert.equal(CHASSIS_IDS.length, 7);
  for (const chassis of CHASSIS_IDS) {
    const spec = computeCarPhysicsSpec({ ...DEFAULT_PLAYER_CAR, chassis });
    for (const val of Object.values(spec)) {
      assert.equal(typeof val, 'number');
      assert.ok(Number.isFinite(val) && val > 0, `Invalid spec value for ${chassis}: ${val}`);
    }
  }
});

test('createStartingGrid with explicit roster preserves exact chassis, lightbar, and sirenKind', () => {
  const course = resolveCourse('anything', 1, 42, 0, 6);
  const roster = resolveFleetRoster('emergency-mix', 4, [], DEFAULT_PLAYER_CAR, false);
  const grid = createStartingGrid(course, DEFAULT_PLAYER_CAR, 4, {
    randomizeStats: true,
    roster,
  });

  assert.equal(grid.length, 4);
  for (let i = 0; i < 4; i++) {
    assert.equal(grid[i].customization.chassis, roster[i].chassis);
    assert.equal(grid[i].customization.lightbar, roster[i].lightbar);
    assert.equal(grid[i].customization.sirenKind, roster[i].sirenKind);
  }
});
