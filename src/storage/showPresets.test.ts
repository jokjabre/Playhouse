import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import { DEFAULT_PLAYER_CAR } from '../entities/carPresets';
import { resolveFleetRoster } from '../entities/fleetPresets';
import { DEFAULT_PHYSICS_CONFIG } from './physicsPresets';
import {
  migrateLegacyCameraMode,
  parseShowPresetJson,
  sanitizeCustomCameraRig,
  sanitizeShowPreset,
  serializeShowPreset,
} from './showPresetIo';
import {
  SCENE_CATALOG,
  getFinishTypeMeta,
  getLocationMeta,
  getRaceTypeMeta,
  getLengthOrderIds,
  getWidthOrderIds,
  matchesFilter,
  resolveFinishBinding,
  resolvePresetEnvelope,
} from './index';
import {
  BUILTIN_SHOW_PRESETS,
  DEFAULT_CUSTOM_CAMERA_RIG,
  FACTORY_SHOW_PRESET,
  cloneShowPreset,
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
  assert.equal(withPack.physics.preventFallOffTrack, true);

  const withoutBarrier = sanitizeShowPreset({
    physics: { ...DEFAULT_PHYSICS_CONFIG, preventFallOffTrack: false },
  });
  assert.equal(withoutBarrier.physics.preventFallOffTrack, false);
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

test('sanitizeShowPreset defaults schemaVersion to 4 and migrates legacy scene/style fields deterministically', () => {
  const defaulted = sanitizeShowPreset({
    id: 'legacy-no-version',
    name: 'Legacy Preset',
  });
  assert.equal(defaulted.schemaVersion, 4);
  assert.equal(defaulted.locationId, 'over-sea');
  assert.equal(defaulted.raceTypeId, 'race');
  assert.equal(defaulted.finishTypeId, 'water-splash');
  assert.equal(defaulted.trackStyleId, 'mixed');
  assert.deepEqual(defaulted.ruleConfig, {});
  assert.deepEqual(defaulted.finishConfig, {});

  // v1/v2 startMode='show' -> raceTypeId='show'
  const fromStartMode = sanitizeShowPreset({
    schemaVersion: 2,
    id: 'v2-show',
    name: 'Legacy Show',
    startMode: 'show',
  });
  assert.equal(fromStartMode.raceTypeId, 'show');
  assert.equal(fromStartMode.runMode, 'show');
  assert.equal(fromStartMode.startMode, 'show');

  // v2 runMode takes priority over startMode, syncing startMode & migrating ocean-splash -> water-splash
  const fromRunMode = sanitizeShowPreset({
    schemaVersion: 2,
    id: 'ext-preset',
    name: 'Extended Preset',
    startMode: 'race',
    runMode: 'show',
    finishMode: 'ocean-splash',
    trackStyleId: 'stunt-park',
    locationId: 'over-sea',
    thumbnailHint: {
      accentHex: '#ff6b2b',
      badgeLabel: 'NIGHT',
      icon: 'police-siren',
    },
  });
  assert.equal(fromRunMode.schemaVersion, 2);
  assert.equal(fromRunMode.raceTypeId, 'show');
  assert.equal(fromRunMode.startMode, 'show');
  assert.equal(fromRunMode.runMode, 'show');
  assert.equal(fromRunMode.finishTypeId, 'water-splash');
  assert.equal(fromRunMode.finishMode, 'water-splash');
  assert.equal(fromRunMode.trackStyleId, 'stunts');
  assert.equal(fromRunMode.locationId, 'over-sea');
  assert.deepEqual(fromRunMode.thumbnailHint, {
    accentHex: '#FF6B2B',
    badgeLabel: 'NIGHT',
    icon: 'police-siren',
  });

  // v2 trackStyleId='endless-no-finish' migrates raceTypeId='endless', finishTypeId='none', style='mixed'
  const fromEndless = sanitizeShowPreset({
    schemaVersion: 2,
    id: 'legacy-endless',
    name: 'Legacy Endless',
    trackStyleId: 'endless-no-finish',
  });
  assert.equal(fromEndless.raceTypeId, 'endless');
  assert.equal(fromEndless.finishTypeId, 'none');
  assert.equal(fromEndless.finishMode, 'none');
  assert.equal(fromEndless.trackStyleId, 'mixed');

  // Legacy style renames
  assert.equal(sanitizeShowPreset({ trackStyleId: 'anything' }).trackStyleId, 'mixed');
  assert.equal(sanitizeShowPreset({ trackStyleId: 'show-jumping' }).trackStyleId, 'hill-jumps');
  assert.equal(sanitizeShowPreset({ trackStyleId: 'jumps-slopes' }).trackStyleId, 'hill-jumps');
  assert.equal(sanitizeShowPreset({ trackStyleId: 'grand-flow' }).trackStyleId, 'flow');
  assert.equal(sanitizeShowPreset({ trackStyleId: 'base-jump' }).trackStyleId, 'hill-jumps');

  // Extended marathon length clamps cleanly up to 1000m
  const marathon = sanitizeShowPreset({
    customTrack: { ...getFactoryShowPreset().customTrack, lengthMeters: 950, elevationProfile: 'flat' },
  });
  assert.equal(marathon.customTrack.lengthMeters, 950);
  assert.equal(marathon.customTrack.elevationProfile, 'flat');

  const overMax = sanitizeShowPreset({
    customTrack: { ...getFactoryShowPreset().customTrack, lengthMeters: 1500 },
  });
  assert.equal(overMax.customTrack.lengthMeters, 1000);

  // Unknown nested ruleConfig/finishConfig round-trip
  const v4Custom = sanitizeShowPreset({
    schemaVersion: 4,
    id: 'v4-pursuit',
    name: 'Bedroom Pursuit',
    startMode: 'show',
    locationId: 'bedroom',
    raceTypeId: 'pursuit',
    finishTypeId: 'shelf-dock',
    ruleConfig: { copCount: 3, takedownBias: 0.75, nested: { enabled: true } },
    finishConfig: { shelfSlotCount: 8, preferAdaptiveRig: true },
  });
  assert.equal(v4Custom.locationId, 'bedroom');
  assert.equal(v4Custom.raceTypeId, 'pursuit');
  assert.equal(v4Custom.startMode, 'race');
  assert.equal(v4Custom.runMode, 'pursuit');
  assert.equal(v4Custom.finishTypeId, 'shelf-dock');
  assert.equal(v4Custom.finishMode, 'shelf-dock');
  assert.deepEqual(v4Custom.ruleConfig, {
    copCount: 3,
    takedownBias: 0.75,
    nested: { enabled: true },
  });
  assert.deepEqual(v4Custom.finishConfig, { shelfSlotCount: 8, preferAdaptiveRig: true });

  const cloned = cloneShowPreset(v4Custom);
  (cloned.ruleConfig as Record<string, unknown>).copCount = 99;
  ((cloned.ruleConfig as Record<string, unknown>).nested as Record<string, unknown>).enabled = false;
  assert.equal((v4Custom.ruleConfig as Record<string, unknown>).copCount, 3);
  assert.equal(
    ((v4Custom.ruleConfig as Record<string, unknown>).nested as Record<string, unknown>).enabled,
    true,
  );

  const reparsed = parseShowPresetJson(serializeShowPreset(v4Custom));
  assert.ok(reparsed);
  assert.equal(reparsed.schemaVersion, 4);
  assert.equal(reparsed.locationId, 'bedroom');
  assert.equal(reparsed.raceTypeId, 'pursuit');
  assert.equal(reparsed.finishTypeId, 'shelf-dock');
  assert.deepEqual(reparsed.ruleConfig, v4Custom.ruleConfig);
  assert.deepEqual(reparsed.finishConfig, v4Custom.finishConfig);
});

test('contracts/builtin-presets.json and scene-catalog.json match mirrors and runtime exports', () => {
  const builtinText = fs.readFileSync('contracts/builtin-presets.json', 'utf8');
  const godotBuiltinText = fs.readFileSync('tv-godot/assets/contracts/builtin-presets.json', 'utf8');
  assert.equal(godotBuiltinText, builtinText, 'Godot builtin-presets.json mirror must match contracts/');

  const raw = JSON.parse(builtinText) as {
    schemaVersion: number;
    factoryPreset: Record<string, unknown>;
    builtinPresets: Array<Record<string, unknown>>;
  };

  assert.equal(raw.schemaVersion, 4);
  assert.deepEqual(raw.factoryPreset, FACTORY_SHOW_PRESET);
  assert.deepEqual(raw.builtinPresets, BUILTIN_SHOW_PRESETS);

  const roundTrippedFactory = sanitizeShowPreset(raw.factoryPreset);
  assert.deepEqual(roundTrippedFactory, FACTORY_SHOW_PRESET);

  for (let i = 0; i < raw.builtinPresets.length; i += 1) {
    const roundTripped = sanitizeShowPreset(raw.builtinPresets[i]);
    assert.deepEqual(roundTripped, BUILTIN_SHOW_PRESETS[i]);
  }

  const catalogText = fs.readFileSync('contracts/scene-catalog.json', 'utf8');
  const godotCatalogText = fs.readFileSync('tv-godot/assets/contracts/scene-catalog.json', 'utf8');
  assert.equal(godotCatalogText, catalogText, 'Godot scene-catalog.json mirror must match contracts/');

  const parsedCatalog = JSON.parse(catalogText) as unknown;
  assert.deepEqual(SCENE_CATALOG, parsedCatalog);
  assert.equal(SCENE_CATALOG.schemaVersion, 4);
  assert.equal(getLocationMeta('over-sea')?.category, 'open');
  assert.equal(getRaceTypeMeta('show')?.topology, 'sprint');
  assert.equal(getRaceTypeMeta('circuit')?.topology, 'circuit');
  assert.equal(getRaceTypeMeta('endless')?.topology, 'endless');
  assert.equal(getFinishTypeMeta('water-splash')?.adaptiveRigId, 'water-canister');
});

test('universal filter grammar evaluates any, exact lists, traits, negation, and ordered ranges', () => {
  assert.equal(matchesFilter('any', { id: 'mixed' }), true);
  assert.equal(matchesFilter('sprint', { id: 'sprint' }), true);
  assert.equal(matchesFilter('sprint', { id: 'circuit' }), false);
  assert.equal(matchesFilter(['rolling', 'flat'], { id: 'rolling' }), true);
  assert.equal(matchesFilter(['rolling', 'flat'], { id: 'downhill' }), false);
  assert.equal(matchesFilter('not [none]', { id: 'water-splash' }), true);
  assert.equal(matchesFilter('not [none]', { id: 'none' }), false);
  assert.equal(
    matchesFilter('any(has-turns, continuous-road)', {
      id: 'flow',
      traits: ['has-turns', 'continuous-road', 'high-speed'],
    }),
    true,
  );
  assert.equal(
    matchesFilter('any(has-turns, continuous-road)', {
      id: 'mixed',
      traits: ['has-jumps', 'has-loops', 'has-turns', 'has-gaps'],
    }),
    false,
  );

  const lengthOrder = getLengthOrderIds(SCENE_CATALOG);
  assert.equal(matchesFilter('medium..', { id: 'short' }, lengthOrder), false);
  assert.equal(matchesFilter('medium..', { id: 'medium' }, lengthOrder), true);
  assert.equal(matchesFilter('medium..', { id: 'marathon' }, lengthOrder), true);

  const widthOrder = getWidthOrderIds(SCENE_CATALOG);
  assert.equal(matchesFilter('narrow..medium', { id: 'single' }, widthOrder), false);
  assert.equal(matchesFilter('narrow..medium', { id: 'narrow' }, widthOrder), true);
  assert.equal(matchesFilter('narrow..medium', { id: 'wide' }, widthOrder), false);
});

test('resolvePresetEnvelope coerces incompatible finish, style, elevation, width, and carCount non-destructively', () => {
  const showWithNone = getFactoryShowPreset();
  showWithNone.raceTypeId = 'show';
  showWithNone.finishTypeId = 'none';
  const showResolved = resolvePresetEnvelope(showWithNone, SCENE_CATALOG);
  assert.equal(showResolved.finishId, 'water-splash');
  assert.ok(showResolved.coercions.some((c) => c.startsWith('finish:none->water-splash')));

  const circuitBad = getFactoryShowPreset();
  circuitBad.raceTypeId = 'circuit';
  circuitBad.trackStyleId = 'stunts';
  circuitBad.customTrack.elevationProfile = 'downhill';
  circuitBad.physics.trackLanes = 1;
  circuitBad.carCount = 1;
  const circuitResolved = resolvePresetEnvelope(circuitBad, SCENE_CATALOG);
  assert.equal(circuitResolved.topology, 'circuit');
  assert.equal(circuitResolved.trackStyleId, 'flow');
  assert.equal(circuitResolved.elevation, 'rolling');
  assert.equal(circuitResolved.trackLanes, 2);
  assert.equal(circuitResolved.carCount, 2);

  const endlessBad = getFactoryShowPreset();
  endlessBad.raceTypeId = 'endless';
  endlessBad.finishTypeId = 'water-splash';
  const endlessResolved = resolvePresetEnvelope(endlessBad, SCENE_CATALOG);
  assert.equal(endlessResolved.finishId, 'none');
  assert.equal(endlessResolved.topology, 'endless');
});

test('resolveFinishBinding resolves native, adaptive, and none finish bindings cleanly', () => {
  assert.equal(resolveFinishBinding('over-sea', 'water-splash'), 'native');
  assert.equal(resolveFinishBinding('over-sea', 'none'), 'none');
  assert.equal(resolveFinishBinding('unknown-location', 'unknown-finish'), 'native');

  const customCatalog = {
    ...SCENE_CATALOG,
    stages: [
      ...SCENE_CATALOG.stages,
      {
        id: 'bedroom',
        name: 'Bedroom',
        category: 'enclosed' as const,
        capabilities: ['indoor-floor', 'wall-shelf'],
        defaultLighting: 'day' as const,
        recommendedFinishes: ['water-splash'],
      },
    ],
  };
  assert.equal(resolveFinishBinding('bedroom', 'water-splash', customCatalog), 'adaptive');
  assert.equal(resolveFinishBinding('bedroom', 'none', customCatalog), 'none');
});

test('santa-camper chassis is valid across schema, sanitizer, and custom fleet slots', () => {
  const schema = JSON.parse(fs.readFileSync('contracts/show-preset.schema.json', 'utf8')) as {
    $defs: { CustomFleetSlot: { properties: { chassis: { enum: string[] } } } };
  };
  assert.ok(
    schema.$defs.CustomFleetSlot.properties.chassis.enum.includes('santa-camper'),
    'show-preset.schema.json must include santa-camper chassis enum',
  );

  const sanitized = sanitizeShowPreset({
    id: 'holiday-pack',
    name: 'Holiday Pack',
    fleetId: 'custom',
    customFleetSlots: [
      {
        name: 'Santa Camper',
        chassis: 'santa-camper',
        paintHex: '#15803d',
        accentHex: '#d91e36',
        livery: 'clean',
        lightbar: 'none',
        sirenKind: 'none',
      },
    ],
  });
  assert.equal(sanitized.customFleetSlots.length, 1);
  assert.equal(sanitized.customFleetSlots[0].chassis, 'santa-camper');
  assert.equal(sanitized.customFleetSlots[0].paintHex, '#15803D');
  assert.equal(sanitized.customFleetSlots[0].accentHex, '#D91E36');
});

test('builtin-christmas-parade preset and christmas-campers fleet resolve 8 distinct colorful Santa Campers', () => {
  const schema = JSON.parse(fs.readFileSync('contracts/show-preset.schema.json', 'utf8')) as {
    properties: { fleetId: { enum: string[] } };
  };
  assert.ok(
    schema.properties.fleetId.enum.includes('christmas-campers'),
    'show-preset.schema.json must include christmas-campers in fleetId enum',
  );

  const christmasPreset = BUILTIN_SHOW_PRESETS.find((p) => p.id === 'builtin-christmas-parade');
  assert.ok(christmasPreset, 'BUILTIN_SHOW_PRESETS must contain builtin-christmas-parade');
  assert.equal(christmasPreset.fleetId, 'christmas-campers');
  assert.equal(christmasPreset.carCount, 8);

  const roster = resolveFleetRoster(
    'christmas-campers',
    8,
    [],
    DEFAULT_PLAYER_CAR,
    false,
  );
  assert.equal(roster.length, 8);
  assert.ok(
    roster.every((car) => car.chassis === 'santa-camper'),
    'Every car in christmas-campers fleet must use santa-camper chassis',
  );
  const distinctPaints = new Set(roster.map((car) => car.paintHex.toUpperCase()));
  assert.equal(distinctPaints.size, 8, 'Every car in christmas-campers fleet must have a unique paint color');
});

test('sanitizeShowPreset migrates legacy CustomFleetSlot fields, sanitizes fieldModes, and deduplicates isDriver', () => {
  const migrated = sanitizeShowPreset({
    id: 'legacy-slots',
    name: 'Legacy Slots',
    fleetId: 'custom',
    customFleetSlots: [
      {
        chassis: 'police-cruiser',
        paintHex: '#111827',
        accentHex: '#ffffff',
        livery: 'police',
        lightbar: 'police-rb',
        sirenKind: 'police',
      },
    ],
  });

  assert.equal(migrated.customFleetSlots.length, 1);
  const first = migrated.customFleetSlots[0];
  assert.equal(first.wheels, 'chrome-5spoke');
  assert.equal(first.windowTintHex, '#0F1B2E');
  assert.equal(first.hasSunroof, false);
  assert.equal(first.weightBias, 0.5);
  assert.equal(first.gripBias, 0.5);
  assert.equal(first.downforceBias, 0.5);
  assert.equal(first.isDriver, undefined);
  assert.equal(first.fieldModes, undefined);

  const full = sanitizeShowPreset({
    id: 'full-slots',
    name: 'Full Slots',
    fleetId: 'custom',
    customFleetSlots: [
      {
        name: 'Random Cop',
        chassis: 'police-cruiser',
        paintHex: '#ffffff',
        accentHex: '#000000',
        livery: 'police',
        wheels: 'gold-mesh',
        windowTintHex: '#12ab34',
        hasSunroof: true,
        weightBias: 1.5,
        gripBias: -0.2,
        downforceBias: 0.75,
        lightbar: 'police-rb',
        sirenKind: 'police',
        isDriver: true,
        fieldModes: {
          chassis: 'random-emergency',
          paintHex: 'random-all',
          livery: 'fixed',
          lightbar: 'random-active',
          sirenKind: 'match-lightbar',
          weightBias: 'invalid-mode' as never,
        },
      },
      {
        name: 'Second Driver Ignored',
        chassis: 'twin-mill',
        paintHex: '#FF0000',
        accentHex: '#00FF00',
        livery: 'flames',
        lightbar: 'none',
        sirenKind: 'none',
        isDriver: true,
      },
    ],
  });

  assert.equal(full.customFleetSlots[0].wheels, 'gold-mesh');
  assert.equal(full.customFleetSlots[0].windowTintHex, '#12AB34');
  assert.equal(full.customFleetSlots[0].hasSunroof, true);
  assert.equal(full.customFleetSlots[0].weightBias, 1);
  assert.equal(full.customFleetSlots[0].gripBias, 0);
  assert.equal(full.customFleetSlots[0].downforceBias, 0.75);
  assert.equal(full.customFleetSlots[0].isDriver, true);
  assert.deepEqual(full.customFleetSlots[0].fieldModes, {
    chassis: 'random-emergency',
    paintHex: 'random-all',
    lightbar: 'random-active',
    sirenKind: 'match-lightbar',
  });
  assert.equal(full.customFleetSlots[1].isDriver, undefined);

  const cloned = cloneShowPreset(full);
  if (cloned.customFleetSlots[0].fieldModes) {
    cloned.customFleetSlots[0].fieldModes.paintHex = 'fixed';
  }
  assert.equal(full.customFleetSlots[0].fieldModes?.paintHex, 'random-all');

  const reparsed = parseShowPresetJson(serializeShowPreset(full));
  assert.ok(reparsed);
  assert.deepEqual(reparsed.customFleetSlots, full.customFleetSlots);
});



