import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import { buildSectionedSaveFile } from './physicsConfigIo';
import { DEFAULT_PHYSICS_CONFIG } from './physicsPresets';
import {
  migrateLegacyCameraMode,
  parseShowPresetJson,
  sanitizeCustomCameraRig,
  sanitizeShowPreset,
  serializeShowPreset,
} from './showPresetIo';
import {
  BUILTIN_SHOW_PRESETS,
  DEFAULT_CUSTOM_CAMERA_RIG,
  FACTORY_SHOW_PRESET,
  getFactoryShowPreset,
} from './showPresets';

test('sanitizeShowPreset clamps bounds, fixes invalid enums, and syncs physics fields', () => {
  const dirty = sanitizeShowPreset({
    carCount: 99,
    simSpeed: 5.0,
    fleetId: 'not-a-fleet' as never,
    lightingMode: 'midnight' as never,
    sirenMode: 'loud' as never,
    soundPack: '8-bit-chiptune' as never,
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
  assert.equal(dirty.soundPack, undefined);
  assert.equal(dirty.cameraMode, 'auto');
  assert.equal(dirty.lockedSeed, null);

  const withPack = sanitizeShowPreset({ soundPack: 'real-cars' });
  assert.equal(withPack.soundPack, 'real-cars');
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

test('sanitizeShowPreset defaults schemaVersion to 2 and preserves forward-compatible v2 extensions', () => {
  const defaulted = sanitizeShowPreset({
    id: 'legacy-no-version',
    name: 'Legacy Preset',
  });
  assert.equal(defaulted.schemaVersion, 2);

  const extended = sanitizeShowPreset({
    schemaVersion: 2,
    id: 'ext-preset',
    name: 'Extended Preset',
    runMode: 'show',
    finishMode: 'ocean-splash',
    locationId: 'over-sea',
    thumbnailHint: {
      accentHex: '#ff6b2b',
      badgeLabel: 'NIGHT',
      icon: 'police-siren',
    },
  });

  assert.equal(extended.schemaVersion, 2);
  assert.equal(extended.runMode, 'show');
  assert.equal(extended.finishMode, 'ocean-splash');
  assert.equal(extended.locationId, 'over-sea');
  assert.deepEqual(extended.thumbnailHint, {
    accentHex: '#FF6B2B',
    badgeLabel: 'NIGHT',
    icon: 'police-siren',
  });

  const reparsed = parseShowPresetJson(serializeShowPreset(extended));
  assert.ok(reparsed);
  assert.equal(reparsed.schemaVersion, 2);
  assert.equal(reparsed.runMode, 'show');
  assert.equal(reparsed.finishMode, 'ocean-splash');
  assert.equal(reparsed.locationId, 'over-sea');
  assert.deepEqual(reparsed.thumbnailHint, extended.thumbnailHint);
});

test('contracts/builtin-presets.json matches FACTORY_SHOW_PRESET and BUILTIN_SHOW_PRESETS and round-trips cleanly', () => {
  const raw = JSON.parse(fs.readFileSync('contracts/builtin-presets.json', 'utf8')) as {
    schemaVersion: number;
    factoryPreset: Record<string, unknown>;
    builtinPresets: Array<Record<string, unknown>>;
  };

  assert.equal(raw.schemaVersion, 2);
  assert.deepEqual(raw.factoryPreset, FACTORY_SHOW_PRESET);
  assert.deepEqual(raw.builtinPresets, BUILTIN_SHOW_PRESETS);

  const roundTrippedFactory = sanitizeShowPreset(raw.factoryPreset);
  assert.deepEqual(roundTrippedFactory, FACTORY_SHOW_PRESET);

  for (let i = 0; i < raw.builtinPresets.length; i += 1) {
    const roundTripped = sanitizeShowPreset(raw.builtinPresets[i]);
    assert.deepEqual(roundTripped, BUILTIN_SHOW_PRESETS[i]);
  }
});
