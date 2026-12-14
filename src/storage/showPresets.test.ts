import assert from 'node:assert/strict';
import test from 'node:test';
import { DEFAULT_PHYSICS_CONFIG } from '../physics';
import { buildSectionedSaveFile } from './physicsConfigIo';
import {
  migrateLegacyCameraMode,
  parseShowPresetJson,
  sanitizeCustomCameraRig,
  sanitizeShowPreset,
  serializeShowPreset,
} from './showPresetIo';
import { BUILTIN_SHOW_PRESETS, DEFAULT_CUSTOM_CAMERA_RIG, getFactoryShowPreset } from './showPresets';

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
  assert.equal(dirty.cameraMode, 'auto');
  assert.equal(dirty.lockedSeed, null);
});

test('migrateLegacyCameraMode migrates action, broadcast, spin, and orbit cleanly', () => {
  assert.deepEqual(migrateLegacyCameraMode('action'), { mode: 'auto' });
  assert.deepEqual(migrateLegacyCameraMode('broadcast'), { mode: 'tv' });
  assert.deepEqual(migrateLegacyCameraMode('spin'), {
    mode: 'custom',
    rigPatch: { motion: 'orbit', orbitSpeed: 0.45 },
  });
  assert.deepEqual(migrateLegacyCameraMode('orbit'), {
    mode: 'custom',
    rigPatch: { motion: 'orbit', orbitSpeed: 0 },
  });
  assert.deepEqual(migrateLegacyCameraMode('front'), { mode: 'front' });
  assert.deepEqual(migrateLegacyCameraMode('unknown'), { mode: 'auto' });

  const spinPreset = sanitizeShowPreset({ cameraMode: 'spin' as never });
  assert.equal(spinPreset.cameraMode, 'custom');
  assert.equal(spinPreset.customCamera.motion, 'orbit');
  assert.equal(spinPreset.customCamera.orbitSpeed, 0.45);

  const orbitPreset = sanitizeShowPreset({ cameraMode: 'orbit' as never });
  assert.equal(orbitPreset.cameraMode, 'custom');
  assert.equal(orbitPreset.customCamera.motion, 'orbit');
  assert.equal(orbitPreset.customCamera.orbitSpeed, 0);
});

test('sanitizeCustomCameraRig clamps out-of-range numeric fields and invalid enums', () => {
  const clamped = sanitizeCustomCameraRig({
    anchor: 'bogus' as never,
    motion: 'hover' as never,
    side: 99,
    height: -4,
    back: -90,
    fov: 120,
    orbitSpeed: -9,
    lookAhead: 45,
  });

  assert.equal(clamped.anchor, DEFAULT_CUSTOM_CAMERA_RIG.anchor);
  assert.equal(clamped.motion, DEFAULT_CUSTOM_CAMERA_RIG.motion);
  assert.equal(clamped.side, 18);
  assert.equal(clamped.height, 1.5);
  assert.equal(clamped.back, -16);
  assert.equal(clamped.fov, 78);
  assert.equal(clamped.orbitSpeed, -2.0);
  assert.equal(clamped.lookAhead, 18);

  const lowClamped = sanitizeCustomCameraRig({
    anchor: 'lead-car',
    motion: 'pass-by',
    side: -50,
    height: 100,
    back: 100,
    fov: 10,
    orbitSpeed: 10,
    lookAhead: -5,
  });

  assert.equal(lowClamped.anchor, 'lead-car');
  assert.equal(lowClamped.motion, 'pass-by');
  assert.equal(lowClamped.side, -18);
  assert.equal(lowClamped.height, 24);
  assert.equal(lowClamped.back, 24);
  assert.equal(lowClamped.fov, 28);
  assert.equal(lowClamped.orbitSpeed, 2.0);
  assert.equal(lowClamped.lookAhead, 0);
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
  assert.equal(parsed.cameraMode, 'auto');
  assert.deepEqual(parsed.customCamera, DEFAULT_CUSTOM_CAMERA_RIG);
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
  first.customCamera.fov = 72;

  const second = getFactoryShowPreset();
  assert.equal(second.name, 'Rainbow Ocean Splash');
  assert.equal(second.carCount, 6);
  assert.equal(second.physics.gravity, DEFAULT_PHYSICS_CONFIG.gravity);
  assert.notEqual(second.customTrack.loops, 9);
  assert.equal(second.customCamera.fov, DEFAULT_CUSTOM_CAMERA_RIG.fov);
});
