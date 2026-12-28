import assert from 'node:assert/strict';
import test from 'node:test';
import builtinScenesContract from '@contracts/builtin-scenes.json';
import sceneCatalogContract from '@contracts/scene-catalog.json';
import sceneSchemaContract from '@contracts/scene.schema.json';
import {
  applyLightingModeTheme,
  BASE_CAR_WIDTH_M,
  BUILTIN_SCENES,
  clampSimSpeed,
  cloneScene,
  DEFAULT_FINALE_ID,
  DEFAULT_SIM_SPEED,
  DEFAULT_STAGE_ID,
  DEFAULT_TRACK_TYPE_ID,
  FACTORY_SCENE,
  getAllowedEventIdsForStage,
  getChassisIdsForTag,
  getChassisMeta,
  getEmergencyGearMeta,
  getEventMeta,
  getFinaleMeta,
  getFleetMeta,
  getLookThemeMeta,
  getPhysicsProfileMeta,
  getSoundPackMeta,
  getStageMeta,
  getToyBoxMeta,
  getTrackTypeMeta,
  matchesFilter,
  MAX_CAR_PACK_SLOTS,
  MAX_SIM_SPEED,
  MIN_SIM_SPEED,
  parseAndSanitizeCarPackJson,
  parseSceneJson,
  resolveFinaleBinding,
  resolveScene,
  resolveSceneEnvelope,
  resolveToyBoxRef,
  sanitizeCarPack,
  sanitizeCustomFleetSlot,
  sanitizeScene,
  SCENE_CATALOG,
  serializeCarPackJson,
  serializeScene,
  updateSceneToyBox,
  updateSceneTrack,
} from './index';
import type { Scene } from '../types';

test('single-source canonical v6 contracts have matching schemaVersion, 5 pillars, and meter units', () => {
  assert.equal(sceneCatalogContract.schemaVersion, 6);
  assert.equal(builtinScenesContract.schemaVersion, 6);
  assert.equal(sceneSchemaContract.properties.schemaVersion.const, 6);
  assert.equal(sceneSchemaContract.title, 'Scene');

  assert.ok(Array.isArray(SCENE_CATALOG.trackTypes) && SCENE_CATALOG.trackTypes.length >= 1);
  assert.ok(getTrackTypeMeta('toy-plastic'));
  assert.equal(DEFAULT_TRACK_TYPE_ID, 'toy-plastic');
  assert.ok(SCENE_CATALOG.carSizeBuckets.length === 4);
  assert.equal(BASE_CAR_WIDTH_M, 0.72);
  assert.equal('trackLanes' in (SCENE_CATALOG.defaults.physics as unknown as Record<string, unknown>), false);
  assert.equal('visualOceanColor' in (SCENE_CATALOG.defaults.physics as unknown as Record<string, unknown>), false);
  assert.equal(typeof SCENE_CATALOG.defaults.visuals.surfaceColor, 'string');
  assert.equal(typeof SCENE_CATALOG.defaults.track.widthMeters, 'number');

  assert.ok(Array.isArray(SCENE_CATALOG.finales) && SCENE_CATALOG.finales.length >= 4);
  assert.ok(getFinaleMeta('water-splash'));
  assert.ok(getFinaleMeta('photoshoot-stop'));
  assert.ok(getFinaleMeta('shelf-slot'));
  assert.ok(getFinaleMeta('none'));
  assert.ok(getFinaleMeta('photoshoot-stop')?.traits.includes('runway-endcap'));

  const schemaChassis = sceneSchemaContract.$defs.CustomFleetSlot.properties.chassis.enum;
  assert.deepEqual(
    SCENE_CATALOG.chassis.map((c) => c.id),
    schemaChassis,
  );
  const slotProps = sceneSchemaContract.$defs.CustomFleetSlot.properties;
  assert.equal('slotMode' in slotProps, false);
  assert.deepEqual(
    SCENE_CATALOG.aiRoles.map((r) => r.id),
    slotProps.preferredRole.enum,
  );
  assert.equal(SCENE_CATALOG.physicsProfiles.length, 5);
  assert.deepEqual(
    SCENE_CATALOG.physicsProfiles.map((p) => p.id),
    ['classic', 'big-air', 'glued-rails', 'bouncy-chaos', 'free-physics'],
  );
});

test('FACTORY_SCENE and all BUILTIN_SCENES resolve cleanly with zero unexpected envelope coercions', () => {
  const allScenes: Scene[] = [cloneScene(FACTORY_SCENE), ...BUILTIN_SCENES.map(cloneScene)];
  assert.ok(allScenes.length >= 2);

  for (const scene of allScenes) {
    assert.ok(getStageMeta(scene.stage.id), `Unknown stage in ${scene.id}`);
    assert.ok(getTrackTypeMeta(scene.track.id), `Unknown trackType in ${scene.id}`);
    assert.ok(getEventMeta(scene.event.id), `Unknown event in ${scene.id}`);
    assert.ok(getFinaleMeta(scene.finale.id), `Unknown finale in ${scene.id}`);

    const resolved = resolveScene(scene);
    assert.equal(resolved.schemaVersion, 6);
    assert.equal(resolved.coercions.length, 0, `${scene.id} coerced: ${resolved.coercions.join(', ')}`);
    assert.ok(resolved.simSpeed >= MIN_SIM_SPEED && resolved.simSpeed <= MAX_SIM_SPEED);
    assert.ok(resolved.track.widthMeters >= 1.4 && resolved.track.widthMeters <= 16.0);
    assert.ok(resolved.carWidthMeters >= 0.45 && resolved.carWidthMeters <= 1.8);
    assert.ok(resolved.track.widthMeters >= resolved.carWidthMeters * 1.35);
    assert.ok(getSoundPackMeta(resolved.soundPackId));
    assert.ok(getFleetMeta(resolved.fleetId));
    assert.ok(getPhysicsProfileMeta(resolved.physicsProfileId));
    assert.ok(getLookThemeMeta(resolved.lookThemeId));
    assert.equal(typeof resolved.track.trackConfig.clearTrack, 'boolean');
    assert.equal(typeof resolved.visuals.surfaceColor, 'string');
  }
});

test('interchangeable toyBox and track pillar resolution support string ID, overrides, and inline specs', () => {
  const kit = SCENE_CATALOG.toyBoxes[0];
  assert.ok(kit);

  const byString: Scene = {
    ...cloneScene(FACTORY_SCENE),
    id: 'tb-string',
    toyBox: kit.id,
  };
  const resolvedString = resolveScene(byString);
  assert.equal(resolvedString.toyBoxId, kit.id);
  assert.equal(resolvedString.fleetId, kit.fleetId);
  assert.equal(resolvedString.carSize, kit.carSize);
  assert.equal(resolvedString.track.id, 'toy-plastic');

  const byIdOverride: Scene = {
    ...cloneScene(FACTORY_SCENE),
    id: 'tb-override',
    track: {
      ...FACTORY_SCENE.track,
      style: 'stunts',
      width: 'mega',
    },
    toyBox: {
      id: kit.id,
      carCount: 6,
      carSize: 'giant',
      physicsProfileId: 'big-air',
      simSpeed: 0.5,
    },
  };
  const resolvedOverride = resolveScene(byIdOverride);
  assert.equal(resolvedOverride.toyBoxId, kit.id);
  assert.equal(resolvedOverride.track.style, 'stunts');
  assert.equal(resolvedOverride.track.width, 'mega');
  assert.equal(resolvedOverride.carCount, 6);
  assert.equal(resolvedOverride.carSize, 'giant');
  assert.equal(resolvedOverride.carWidthMeters, 1.4);
  assert.equal(resolvedOverride.physicsProfileId, 'big-air');
  assert.equal(resolvedOverride.simSpeed, 0.5);

  const ref = resolveToyBoxRef(byString.toyBox);
  assert.equal(ref.toyBoxId, kit.id);

  const patched = updateSceneToyBox(byString, { carCount: 4, carSize: 'micro' });
  assert.equal(typeof patched.toyBox, 'object');
  if (typeof patched.toyBox === 'object') {
    assert.equal(patched.toyBox.id, kit.id);
    assert.equal(patched.toyBox.carCount, 4);
    assert.equal(patched.toyBox.carSize, 'micro');
  }

  const patchedTrack = updateSceneTrack(byString, {
    style: 'highway',
    trackConfig: { clearTrack: false },
  });
  assert.equal(patchedTrack.track.style, 'highway');
  assert.equal(patchedTrack.track.trackConfig?.clearTrack, false);
});

test('physicsProfile, lookTheme, visuals override split, and lighting switches layer cleanly', () => {
  const base = cloneScene(FACTORY_SCENE);
  const nightScene = applyLightingModeTheme(
    {
      ...base,
      overrides: {
        physics: {
          gravity: 12.3,
        },
        visuals: {
          bloom: 0.55,
          surfaceColor: '#123456',
        },
      },
    },
    'night',
  );
  assert.equal(nightScene.stage.lighting, 'night');
  // Pure physics override preserved; visuals override cleared so Look Theme takes clean effect
  assert.equal(nightScene.overrides?.physics?.gravity, 12.3);
  assert.equal(nightScene.overrides?.visuals, undefined);

  const resolvedNight = resolveScene(nightScene);
  assert.equal(resolvedNight.lightingMode, 'night');
  assert.equal(resolvedNight.physics.gravity, 12.3);
  assert.equal(resolvedNight.visuals.surfaceColor, '#0F3B5F');
  assert.equal(typeof resolvedNight.track.trackConfig.clearTrack, 'boolean');

  const bigAir = resolveScene(updateSceneToyBox(base, { physicsProfileId: 'big-air' }));
  const glued = resolveScene(updateSceneToyBox(base, { physicsProfileId: 'glued-rails' }));
  assert.notEqual(bigAir.physics.gravity, glued.physics.gravity);
});

test('chassis-only physics, cosmetic wheels, and unified emergencyGear catalog metadata', () => {
  const racerIds = getChassisIdsForTag('racer');
  assert.deepEqual(racerIds, ['twin-mill', 'apex-proto', 'baja-gt']);
  const emergencyIds = getChassisIdsForTag('emergency');
  assert.deepEqual(emergencyIds, ['police-cruiser', 'fire-truck', 'ambulance']);

  for (const c of SCENE_CATALOG.chassis) {
    const meta = getChassisMeta(c.id);
    assert.ok(meta);
    assert.equal(typeof meta.physics.mass, 'number');
    assert.equal(typeof meta.physics.drag, 'number');
    assert.equal(typeof meta.physics.downforce, 'number');
    assert.equal(typeof meta.physics.grip, 'number');
    assert.ok(getEmergencyGearMeta(meta.defaultSlot.emergencyGear));
  }

  for (const wheel of SCENE_CATALOG.carOptions.wheels) {
    assert.equal('gripBonus' in wheel, false);
    assert.equal('rollingResistance' in wheel, false);
  }
});

test('simSpeed clamps strictly to 0.25..1.5 with default 1.0', () => {
  assert.equal(MIN_SIM_SPEED, 0.25);
  assert.equal(MAX_SIM_SPEED, 1.5);
  assert.equal(DEFAULT_SIM_SPEED, 1.0);
  assert.equal(clampSimSpeed(0.1), 0.25);
  assert.equal(clampSimSpeed(0.25), 0.25);
  assert.equal(clampSimSpeed(0.75), 0.75);
  assert.equal(clampSimSpeed(1.5), 1.5);
  assert.equal(clampSimSpeed(3.0), 1.5);
  assert.equal(clampSimSpeed(Number.NaN), 1.0);
});

test('EnvelopeResolver enforces stage capabilities, trackType rules, meter width & carWidthMeters clearance', () => {
  const overSea = getStageMeta('over-sea');
  assert.ok(overSea);
  assert.ok(overSea.capabilities.includes('open-water'));
  assert.ok(overSea.capabilities.includes('unbounded'));

  assert.equal(resolveFinaleBinding(DEFAULT_STAGE_ID, DEFAULT_FINALE_ID), 'native');
  assert.equal(resolveFinaleBinding('over-sea', 'shelf-slot'), 'adaptive');
  assert.equal(resolveFinaleBinding('over-sea', 'none'), 'none');

  const kidsBedroom = getStageMeta('kids-bedroom');
  assert.ok(kidsBedroom);
  assert.equal(kidsBedroom.category, 'enclosed');
  assert.deepEqual(kidsBedroom.capabilities, [
    'indoor',
    'ceiling',
    'aperture-lit',
    'under-obstacle',
    'collector-shelf',
  ]);
  assert.equal(resolveFinaleBinding('kids-bedroom', 'shelf-slot'), 'native');
  assert.equal(resolveFinaleBinding('kids-bedroom', 'water-splash'), 'adaptive');
  assert.equal(resolveFinaleBinding('kids-bedroom', 'photoshoot-stop'), 'adaptive');
  assert.equal(resolveFinaleBinding('kids-bedroom', 'none'), 'none');

  // Filter grammar
  assert.equal(matchesFilter('any(open-water, unbounded)', { id: 'over-sea', traits: overSea.capabilities }), true);
  assert.equal(matchesFilter('any(indoor)', { id: 'over-sea', traits: overSea.capabilities }), false);
  assert.equal(matchesFilter('any(unbounded)', { id: 'kids-bedroom', traits: kidsBedroom.capabilities }), false);
  assert.equal(matchesFilter('not [none]', { id: 'water-splash' }), true);
  assert.equal(matchesFilter('not [none]', { id: 'none' }), false);

  // kids-bedroom allowed events exclude endless (no unbounded), include race/show/circuit/pursuit
  const bedroomAllowedEvents = getAllowedEventIdsForStage(kidsBedroom, SCENE_CATALOG);
  assert.equal(bedroomAllowedEvents.includes('endless'), false);
  for (const evId of ['race', 'show', 'circuit', 'pursuit']) {
    assert.equal(bedroomAllowedEvents.includes(evId), true, `Expected ${evId} allowed on kids-bedroom`);
  }

  // Attempting endless on kids-bedroom coerces stage to over-sea (event-first contract)
  const endlessOnBedroom = resolveSceneEnvelope(
    {
      stageId: 'kids-bedroom',
      trackTypeId: 'toy-plastic',
      eventId: 'endless',
      finaleId: 'water-splash',
      trackStyleId: 'mixed',
      carCount: 6,
      carWidthMeters: 0.72,
      trackOverrides: { ...SCENE_CATALOG.defaults.track, lengthMeters: 340, elevationProfile: 'downhill' },
      widthMeters: 9.8,
    },
    SCENE_CATALOG,
  );
  assert.equal(endlessOnBedroom.stageId, 'over-sea');
  assert.ok(endlessOnBedroom.coercions.some((c) => c.startsWith('stage:kids-bedroom->over-sea')));

  // kids-bedroom caps mega width (14.0m) down to wide (<= 12.6m)
  const bedroomWidthCoerced = resolveSceneEnvelope(
    {
      stageId: 'kids-bedroom',
      trackTypeId: 'toy-plastic',
      eventId: 'race',
      finaleId: 'shelf-slot',
      trackStyleId: 'mixed',
      carCount: 6,
      carWidthMeters: 0.72,
      trackOverrides: { ...SCENE_CATALOG.defaults.track, lengthMeters: 340, elevationProfile: 'downhill' },
      widthMeters: 14.0,
    },
    SCENE_CATALOG,
  );
  assert.equal(bedroomWidthCoerced.stageId, 'kids-bedroom');
  assert.ok(bedroomWidthCoerced.widthMeters <= 12.6, `Expected bedroom width <= 12.6m, got ${bedroomWidthCoerced.widthMeters}`);
  assert.ok(bedroomWidthCoerced.coercions.some((c) => c.startsWith('width:')));

  // kids-bedroom allows pursuit, circuit, race, and show
  for (const allowedEventId of ['race', 'show', 'circuit', 'pursuit']) {
    const allowedRes = resolveSceneEnvelope(
      {
        stageId: 'kids-bedroom',
        trackTypeId: 'toy-plastic',
        eventId: allowedEventId,
        finaleId: 'shelf-slot',
        trackStyleId: allowedEventId === 'circuit' ? 'flow' : 'mixed',
        carCount: 6,
        carWidthMeters: 0.72,
        trackOverrides: {
          ...SCENE_CATALOG.defaults.track,
          lengthMeters: allowedEventId === 'pursuit' ? 540 : 340,
          elevationProfile: allowedEventId === 'circuit' ? 'rolling' : 'downhill',
        },
        widthMeters: 9.8,
      },
      SCENE_CATALOG,
    );
    assert.equal(allowedRes.eventId, allowedEventId);
    assert.equal(allowedRes.coercions.length, 0, `${allowedEventId} coerced: ${allowedRes.coercions.join(', ')}`);
  }

  // builtin-bedroom-shelf resolves with zero coercions
  const bedroomBuiltin = BUILTIN_SCENES.find((s) => s.id === 'builtin-bedroom-shelf');
  assert.ok(bedroomBuiltin);
  const resolvedBedroomBuiltin = resolveScene(bedroomBuiltin);
  assert.equal(resolvedBedroomBuiltin.coercions.length, 0);
  assert.equal(resolvedBedroomBuiltin.stage.id, 'kids-bedroom');
  assert.equal(resolvedBedroomBuiltin.finale.id, 'shelf-slot');

  // Circuit event coerces finale `none` -> non-none default finale
  const circuitCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      trackTypeId: 'toy-plastic',
      eventId: 'circuit',
      finaleId: 'none',
      trackStyleId: 'flow',
      carCount: 6,
      carWidthMeters: 0.72,
      trackOverrides: { ...SCENE_CATALOG.defaults.track, lengthMeters: 300, elevationProfile: 'rolling' },
      widthMeters: 8.4,
    },
    SCENE_CATALOG,
  );
  assert.notEqual(circuitCoerced.finaleId, 'none');
  assert.ok(circuitCoerced.coercions.some((c) => c.startsWith('finale:none->')));

  // Car width clearance invariant: giant car (1.4m) on single track (1.4m) bumps width up to >= 1.89m
  const clearanceCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      trackTypeId: 'toy-plastic',
      eventId: 'race',
      finaleId: 'water-splash',
      trackStyleId: 'mixed',
      carCount: 2,
      carWidthMeters: 1.4,
      trackOverrides: { ...SCENE_CATALOG.defaults.track, lengthMeters: 300, elevationProfile: 'rolling' },
      widthMeters: 1.4,
    },
    SCENE_CATALOG,
  );
  assert.ok(clearanceCoerced.widthMeters >= clearanceCoerced.carWidthMeters * 1.35);
  assert.ok(clearanceCoerced.coercions.some((c) => c.startsWith('width:')));

  // Endless event forces `none` finale
  const endlessCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      trackTypeId: 'toy-plastic',
      eventId: 'endless',
      finaleId: 'water-splash',
      trackStyleId: 'highway',
      carCount: 6,
      carWidthMeters: 0.72,
      trackOverrides: { ...SCENE_CATALOG.defaults.track, lengthMeters: 300, elevationProfile: 'rolling' },
      widthMeters: 8.4,
    },
    SCENE_CATALOG,
  );
  assert.equal(endlessCoerced.finaleId, 'none');
  assert.equal(endlessCoerced.topology, 'endless');

  // Pursuit event enforces length long.., width medium.. (>= 5.0m), carCount 3..16, finale not [none]
  const pursuitCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      trackTypeId: 'toy-plastic',
      eventId: 'pursuit',
      finaleId: 'none',
      trackStyleId: 'mixed',
      carCount: 1,
      carWidthMeters: 0.72,
      trackOverrides: { ...SCENE_CATALOG.defaults.track, lengthMeters: 180, elevationProfile: 'rolling' },
      widthMeters: 1.4,
    },
    SCENE_CATALOG,
  );
  assert.equal(pursuitCoerced.eventId, 'pursuit');
  assert.equal(pursuitCoerced.topology, 'sprint');
  assert.ok(pursuitCoerced.lengthMeters >= 440, 'Pursuit length coerced to >= 440m');
  assert.ok(pursuitCoerced.lengthBucketId === 'long' || pursuitCoerced.lengthBucketId === 'marathon');
  assert.ok(pursuitCoerced.widthMeters >= 5.0, 'Pursuit width coerced to >= 5.0m');
  assert.ok(pursuitCoerced.carCount >= 3, 'Pursuit carCount coerced to >= 3');
  assert.notEqual(pursuitCoerced.finaleId, 'none', 'Pursuit finale coerced away from none');

  // TrackType allowedTrackStyles / allowedWidths coercion
  const constrainedCatalog = {
    ...SCENE_CATALOG,
    trackTypes: [
      {
        ...SCENE_CATALOG.trackTypes[0],
        id: 'restricted-test',
        allowedTrackStyles: ['flow', 'highway'],
        allowedWidths: 'medium..wide',
      },
    ],
  };
  const trackCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      trackTypeId: 'restricted-test',
      eventId: 'race',
      finaleId: 'water-splash',
      trackStyleId: 'stunts',
      carCount: 4,
      carWidthMeters: 0.72,
      trackOverrides: { ...SCENE_CATALOG.defaults.track, lengthMeters: 300, elevationProfile: 'rolling' },
      widthMeters: 2.0,
    },
    constrainedCatalog,
  );
  assert.equal(trackCoerced.trackStyleId, 'flow');
  assert.ok(trackCoerced.widthMeters >= 5.0);
  assert.ok(trackCoerced.coercions.some((c) => c.startsWith('trackStyle:stunts->flow')));

  // Check catalog cast quotas use unified mode grammar
  const validModes = new Set(['count', 'range', 'share', 'ratio', 'rest']);
  for (const event of SCENE_CATALOG.events) {
    if (!Array.isArray(event.castGroups)) continue;
    for (const group of event.castGroups) {
      assert.ok(validModes.has(group.quota.mode), `Invalid quota mode in event ${event.id}`);
    }
  }
});

test('Scene JSON serialize/parse/sanitize round-trips cleanly', () => {
  const original = cloneScene(FACTORY_SCENE);
  original.id = 'custom-roundtrip';
  original.name = 'Night Sirens';
  original.builtIn = false;
  original.track = {
    ...original.track,
    style: 'twisty',
    width: 'mega',
    trackConfig: { clearTrack: false, trackColor: '#22C7E8' },
  };
  original.toyBox = {
    id: SCENE_CATALOG.toyBoxes[0].id,
    simSpeed: 0.75,
    carCount: 7,
    carSize: 'big',
  };

  const json = serializeScene(original);
  const parsed = parseSceneJson(json);
  assert.ok('scene' in parsed, `Expected parsed scene, got error: ${'error' in parsed ? parsed.error : ''}`);
  assert.ok(parsed.scene.id.startsWith('imported-scene-'));
  assert.equal(parsed.scene.name, 'Night Sirens');
  assert.equal(parsed.scene.track.style, 'twisty');
  assert.equal(parsed.scene.track.width, 'mega');
  assert.equal(parsed.scene.finale.id, original.finale.id);

  const sanitized = sanitizeScene(parsed.scene);
  assert.equal(sanitized.schemaVersion, 6);
  const resolved = resolveScene(sanitized);
  assert.equal(resolved.simSpeed, 0.75);
  assert.equal(resolved.carCount, 7);
  assert.equal(resolved.carSize, 'big');
  assert.equal(resolved.carWidthMeters, 1.05);
  assert.equal(resolved.track.trackConfig.clearTrack, false);
});

test('getToyBoxMeta resolves curated kits and returns undefined for unknown IDs', () => {
  const first = SCENE_CATALOG.toyBoxes[0];
  assert.ok(first);
  assert.equal(getToyBoxMeta(first.id)?.id, first.id);
  assert.equal(getToyBoxMeta('does-not-exist'), undefined);
});

test('sanitizeCustomFleetSlot normalizes preferredRole, omits auto, and strips legacy slotMode', () => {
  const base = {
    chassis: 'twin-mill',
    paintHex: '#FF0000',
    accentHex: '#FFFFFF',
    livery: 'clean',
    wheels: 'chrome-5spoke',
    emergencyGear: 'none',
  };

  const autoSlot = sanitizeCustomFleetSlot({ ...base, preferredRole: 'auto', slotMode: 'random-car' });
  assert.ok(autoSlot);
  assert.equal('preferredRole' in autoSlot, false);
  assert.equal('slotMode' in autoSlot, false);

  const invalidSlot = sanitizeCustomFleetSlot({ ...base, preferredRole: 'bogus-role' });
  assert.ok(invalidSlot);
  assert.equal('preferredRole' in invalidSlot, false);

  const copSlot = sanitizeCustomFleetSlot({ ...base, preferredRole: 'cop' });
  assert.ok(copSlot);
  assert.equal(copSlot.preferredRole, 'pursuer');

  const neutralSlot = sanitizeCustomFleetSlot({ ...base, preferredRole: 'NEUTRAL' });
  assert.ok(neutralSlot);
  assert.equal(neutralSlot.preferredRole, 'racer');

  const drifterSlot = sanitizeCustomFleetSlot({ ...base, preferredRole: 'drifter' });
  assert.ok(drifterSlot);
  assert.equal(drifterSlot.preferredRole, 'drifter');
});

test('sanitizeCarPack round-trips JSON, sanitizes preferredRole, deduplicates isDriver, and caps slots', () => {
  const manySlots = Array.from({ length: 22 }, (_, i) => ({
    name: `Car ${i + 1}`,
    chassis: i % 2 === 0 ? 'twin-mill' : 'police-cruiser',
    paintHex: i % 2 === 0 ? '#FF5A0A' : '#0F172A',
    accentHex: '#FFFFFF',
    livery: i % 2 === 0 ? 'flames' : 'police',
    wheels: 'redline',
    emergencyGear: i % 2 === 0 ? 'none' : 'police',
    preferredRole: i === 0 ? 'invalid-role' : i === 1 ? 'cop' : i === 2 ? 'drifter' : 'auto',
    isDriver: i === 0 || i === 3,
    extraField: 'should-be-stripped',
  }));

  const pack = sanitizeCarPack({
    id: 'pack-test-1',
    name: '  Midnight   Crew  ',
    description: 'Custom pack test',
    tags: ['POLICE', 'police', 'night', ''],
    slots: manySlots,
    createdAt: 1700000000000,
    updatedAt: 1700000005000,
    authorName: 'Tester',
  });

  assert.ok(pack);
  assert.equal(pack.name, 'Midnight Crew');
  assert.deepEqual(pack.tags, ['police', 'night']);
  assert.equal(pack.slots.length, MAX_CAR_PACK_SLOTS);
  assert.equal('preferredRole' in pack.slots[0], false);
  assert.equal(pack.slots[1].preferredRole, 'pursuer');
  assert.equal(pack.slots[2].preferredRole, 'drifter');
  assert.equal('preferredRole' in pack.slots[3], false);
  assert.equal(pack.slots[0].isDriver, true);
  assert.equal(pack.slots[3].isDriver, undefined);
  assert.equal('extraField' in pack.slots[0], false);

  const json = serializeCarPackJson(pack);
  const parsed = parseAndSanitizeCarPackJson(json);
  assert.ok(parsed);
  assert.equal(parsed.id, 'pack-test-1');
  assert.equal(parsed.name, 'Midnight Crew');
  assert.equal(parsed.slots.length, MAX_CAR_PACK_SLOTS);
  assert.equal(parsed.slots[1].preferredRole, 'pursuer');
  assert.equal(parseAndSanitizeCarPackJson('not json'), null);
  assert.equal(sanitizeCarPack({ name: 'Empty', slots: [] }), null);
});
