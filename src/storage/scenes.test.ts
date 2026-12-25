import assert from 'node:assert/strict';
import test from 'node:test';
import builtinScenesContract from '@contracts/builtin-scenes.json';
import sceneCatalogContract from '@contracts/scene-catalog.json';
import sceneSchemaContract from '@contracts/scene.schema.json';
import {
  applyLightingModeTheme,
  BUILTIN_SCENES,
  clampSimSpeed,
  cloneScene,
  DEFAULT_FINALE_ID,
  DEFAULT_SIM_SPEED,
  DEFAULT_STAGE_ID,
  FACTORY_SCENE,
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
} from './index';
import type { Scene } from '../types';

test('single-source canonical v5 contracts have matching schemaVersion and Finale terminology', () => {
  assert.equal(sceneCatalogContract.schemaVersion, 5);
  assert.equal(builtinScenesContract.schemaVersion, 5);
  assert.equal(sceneSchemaContract.title, 'Scene');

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
    assert.ok(getEventMeta(scene.event.id), `Unknown event in ${scene.id}`);
    assert.ok(getFinaleMeta(scene.finale.id), `Unknown finale in ${scene.id}`);

    const resolved = resolveScene(scene);
    assert.equal(resolved.schemaVersion, 5);
    assert.equal(resolved.coercions.length, 0, `${scene.id} coerced: ${resolved.coercions.join(', ')}`);
    assert.ok(resolved.simSpeed >= MIN_SIM_SPEED && resolved.simSpeed <= MAX_SIM_SPEED);
    assert.ok(getSoundPackMeta(resolved.soundPackId));
    assert.ok(getFleetMeta(resolved.fleetId));
    assert.ok(getPhysicsProfileMeta(resolved.physicsProfileId));
    assert.ok(getLookThemeMeta(resolved.lookThemeId));
    assert.equal(typeof resolved.physics.clearTrack, 'boolean');
  }
});

test('interchangeable toyBox resolution supports string ID, ID + overrides, and pure inline specs', () => {
  const kit = SCENE_CATALOG.toyBoxes[0];
  assert.ok(kit);

  const byString: Scene = {
    ...cloneScene(FACTORY_SCENE),
    id: 'tb-string',
    toyBox: kit.id,
  };
  const resolvedString = resolveScene(byString);
  assert.equal(resolvedString.toyBoxId, kit.id);
  assert.equal(resolvedString.trackStyleId, kit.trackStyleId);
  assert.equal(resolvedString.fleetId, kit.fleetId);

  const byIdOverride: Scene = {
    ...cloneScene(FACTORY_SCENE),
    id: 'tb-override',
    toyBox: {
      id: kit.id,
      carCount: 6,
      physicsProfileId: 'big-air',
      simSpeed: 0.5,
    },
  };
  const resolvedOverride = resolveScene(byIdOverride);
  assert.equal(resolvedOverride.toyBoxId, kit.id);
  assert.equal(resolvedOverride.carCount, 6);
  assert.equal(resolvedOverride.physicsProfileId, 'big-air');
  assert.equal(resolvedOverride.simSpeed, 0.5);

  const byInline: Scene = {
    ...cloneScene(FACTORY_SCENE),
    id: 'tb-inline',
    toyBox: {
      trackStyleId: 'stunts',
      fleetId: 'police-chase',
      carCount: 5,
      soundPackId: 'diecast-metal',
      physicsProfileId: 'bouncy-chaos',
      lookThemeId: 'night-glow',
      cameraMode: 'chase',
      sirenMode: 'continuous',
      emergencyLightsEnabled: true,
      simSpeed: 1.25,
    },
  };
  const resolvedInline = resolveScene(byInline);
  assert.equal(resolvedInline.toyBoxId, null);
  assert.equal(resolvedInline.trackStyleId, 'stunts');
  assert.equal(resolvedInline.fleetId, 'police-chase');
  assert.equal(resolvedInline.carCount, 5);
  assert.equal(resolvedInline.soundPackId, 'diecast-metal');
  assert.equal(resolvedInline.physicsProfileId, 'bouncy-chaos');
  assert.equal(resolvedInline.lookThemeId, 'night-glow');
  assert.equal(resolvedInline.simSpeed, 1.25);

  const ref = resolveToyBoxRef(byString.toyBox);
  assert.equal(ref.toyBoxId, kit.id);

  const patched = updateSceneToyBox(byString, { carCount: 4 });
  assert.equal(typeof patched.toyBox, 'object');
  if (typeof patched.toyBox === 'object') {
    assert.equal(patched.toyBox.id, kit.id);
    assert.equal(patched.toyBox.carCount, 4);
  }
});

test('physicsProfile, lookTheme, clearTrack, and lighting switches layer cleanly', () => {
  const base = cloneScene(FACTORY_SCENE);
  const nightScene = applyLightingModeTheme(
    {
      ...base,
      overrides: {
        physics: {
          gravity: 12.3,
          clearTrack: false,
          visualBloom: 0.9,
        },
      },
    },
    'night',
  );
  assert.equal(nightScene.stage.lighting, 'night');
  // Non-visual override preserved, stale visual overrides stripped so Look Theme takes effect
  assert.equal(nightScene.overrides?.physics?.gravity, 12.3);
  assert.equal(nightScene.overrides?.physics?.visualBloom, undefined);
  assert.equal(nightScene.overrides?.physics?.clearTrack, undefined);

  const resolvedNight = resolveScene(nightScene);
  assert.equal(resolvedNight.lightingMode, 'night');
  assert.equal(resolvedNight.physics.lightingMode, 'night');
  assert.equal(typeof resolvedNight.physics.clearTrack, 'boolean');
  assert.equal(resolvedNight.physics.gravity, 12.3);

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

test('EnvelopeResolver enforces stage capabilities, topology, finale, and cast quota contracts', () => {
  const overSea = getStageMeta('over-sea');
  assert.ok(overSea);
  assert.ok(overSea.capabilities.includes('open-water'));
  assert.ok(overSea.capabilities.includes('unbounded'));

  assert.equal(resolveFinaleBinding(DEFAULT_STAGE_ID, DEFAULT_FINALE_ID), 'native');
  assert.equal(resolveFinaleBinding('over-sea', 'shelf-slot'), 'adaptive');
  assert.equal(resolveFinaleBinding('over-sea', 'none'), 'none');

  // Filter grammar
  assert.equal(matchesFilter('any(open-water, unbounded)', { id: 'over-sea', traits: overSea.capabilities }), true);
  assert.equal(matchesFilter('any(indoor)', { id: 'over-sea', traits: overSea.capabilities }), false);
  assert.equal(matchesFilter('not [none]', { id: 'water-splash' }), true);
  assert.equal(matchesFilter('not [none]', { id: 'none' }), false);

  // Circuit event coerces finale `none` -> non-none default finale
  const circuitCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      eventId: 'circuit',
      finaleId: 'none',
      trackStyleId: 'flow',
      carCount: 6,
      customTrack: { ...SCENE_CATALOG.defaults.customTrack, lengthMeters: 300, elevationProfile: 'rolling' },
      trackLanes: 6,
    },
    SCENE_CATALOG,
  );
  assert.notEqual(circuitCoerced.finaleId, 'none');
  assert.ok(circuitCoerced.coercions.some((c) => c.startsWith('finale:none->')));

  // Endless event forces `none` finale
  const endlessCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      eventId: 'endless',
      finaleId: 'water-splash',
      trackStyleId: 'highway',
      carCount: 6,
      customTrack: { ...SCENE_CATALOG.defaults.customTrack, lengthMeters: 300, elevationProfile: 'rolling' },
      trackLanes: 6,
    },
    SCENE_CATALOG,
  );
  assert.equal(endlessCoerced.finaleId, 'none');
  assert.equal(endlessCoerced.topology, 'endless');

  // Pursuit event enforces length long.., width medium.., carCount 3..16, finale not [none]
  const pursuitCoerced = resolveSceneEnvelope(
    {
      stageId: 'over-sea',
      eventId: 'pursuit',
      finaleId: 'none',
      trackStyleId: 'mixed',
      carCount: 1,
      customTrack: { ...SCENE_CATALOG.defaults.customTrack, lengthMeters: 180, elevationProfile: 'rolling' },
      trackLanes: 1,
    },
    SCENE_CATALOG,
  );
  assert.equal(pursuitCoerced.eventId, 'pursuit');
  assert.equal(pursuitCoerced.topology, 'sprint');
  assert.ok(pursuitCoerced.lengthMeters >= 440, 'Pursuit length coerced to >= 440m');
  assert.ok(pursuitCoerced.lengthBucketId === 'long' || pursuitCoerced.lengthBucketId === 'marathon');
  assert.ok(pursuitCoerced.trackLanes >= 4, 'Pursuit width coerced to >= 4 lanes');
  assert.ok(pursuitCoerced.carCount >= 3, 'Pursuit carCount coerced to >= 3');
  assert.notEqual(pursuitCoerced.finaleId, 'none', 'Pursuit finale coerced away from none');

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
  original.toyBox = {
    id: SCENE_CATALOG.toyBoxes[0].id,
    simSpeed: 0.75,
    carCount: 7,
  };

  const json = serializeScene(original);
  const parsed = parseSceneJson(json);
  assert.ok('scene' in parsed, `Expected parsed scene, got error: ${'error' in parsed ? parsed.error : ''}`);
  assert.ok(parsed.scene.id.startsWith('imported-scene-'));
  assert.equal(parsed.scene.name, 'Night Sirens');
  assert.equal(parsed.scene.finale.id, original.finale.id);

  const sanitized = sanitizeScene(parsed.scene);
  assert.equal(sanitized.schemaVersion, 5);
  const resolved = resolveScene(sanitized);
  assert.equal(resolved.simSpeed, 0.75);
  assert.equal(resolved.carCount, 7);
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
