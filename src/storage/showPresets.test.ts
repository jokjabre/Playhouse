import assert from 'node:assert/strict';
import test from 'node:test';
import { DEFAULT_PHYSICS_CONFIG } from '../physics';
import { buildSectionedSaveFile } from './physicsConfigIo';
import { parseShowPresetJson, sanitizeShowPreset, serializeShowPreset } from './showPresetIo';
import { BUILTIN_SHOW_PRESETS, getFactoryShowPreset } from './showPresets';

test('sanitizeShowPreset clamps bounds, fixes invalid enums, and syncs physics fields', () => {
  const dirty = sanitizeShowPreset({
    carCount: 99,
    simSpeed: 5.0,
    fleetId: 'not-a-fleet' as never,
    lightingMode: 'midnight' as never,
    sirenMode: 'loud' as never,
    cameraMode: 'drone' as never,
    lockedSeed: -5,
    physics: {
      ...DEFAULT_PHYSICS_CONFIG,
      simSpeed: 0.4,
      lightingMode: 'night',
    },
  });

  assert.equal(dirty.carCount, 16);
  assert.equal(dirty.simSpeed, 1.4);
  assert.equal(dirty.physics.simSpeed, 1.4);
  assert.equal(dirty.fleetId, 'rainbow');
  assert.equal(dirty.lightingMode, 'night');
  assert.equal(dirty.physics.lightingMode, 'night');
  assert.equal(dirty.sirenMode, 'smart');
  assert.equal(dirty.cameraMode, 'tv');
  assert.equal(dirty.lockedSeed, null);
});

test('serializeShowPreset and parseShowPresetJson round-trip cleanly', () => {
  const source = BUILTIN_SHOW_PRESETS[1];
  const json = serializeShowPreset(source);
  const parsed = parseShowPresetJson(json);

  assert.ok(parsed);
  assert.equal(parsed.id, source.id);
  assert.equal(parsed.name, source.name);
  assert.equal(parsed.fleetId, 'police-chase');
  assert.equal(parsed.lightingMode, 'sunset');
  assert.equal(parsed.physics.lightingMode, 'sunset');
  assert.equal(parsed.carCount, source.carCount);
});

test('parseShowPresetJson migrates legacy version 2 SectionedSaveFile', () => {
  const legacyFile = buildSectionedSaveFile({
    ...DEFAULT_PHYSICS_CONFIG,
    simSpeed: 0.65,
    lightingMode: 'night',
    trackLanes: 8,
  });

  const migrated = parseShowPresetJson(JSON.stringify(legacyFile));
  assert.ok(migrated);
  assert.equal(migrated.simSpeed, 0.65);
  assert.equal(migrated.physics.simSpeed, 0.65);
  assert.equal(migrated.lightingMode, 'night');
  assert.equal(migrated.physics.trackLanes, 8);
});

test('getFactoryShowPreset returns an isolated clone that cannot be mutated across calls', () => {
  const first = getFactoryShowPreset();
  first.name = 'Mutated';
  first.carCount = 14;
  first.physics.gravity = 99;
  first.customTrack.loops = 9;

  const second = getFactoryShowPreset();
  assert.equal(second.name, 'Rainbow Ocean Splash');
  assert.equal(second.carCount, 6);
  assert.equal(second.physics.gravity, DEFAULT_PHYSICS_CONFIG.gravity);
  assert.notEqual(second.customTrack.loops, 9);
});
