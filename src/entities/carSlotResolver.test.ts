import assert from 'node:assert/strict';
import test from 'node:test';
import {
  ACTIVE_LIGHTBAR_IDS,
  ACTIVE_SIREN_IDS,
  EMERGENCY_CHASSIS_IDS,
  LIGHTBAR_TO_SIREN,
  RACER_CHASSIS_IDS,
  STYLED_LIVERY_IDS,
  carToFleetSlot,
  countRandomizedFields,
  findDriverSlotIndex,
  normalizeFleetSlot,
  randomFullRgbHex,
  resolveFleetSlot,
  slotHasRandomizedEmergency,
} from './carSlotResolver';
import { fleetHasEmergencyVehicles } from './fleetPresets';
import type { CustomFleetSlot, LightbarKind } from '../types';

function makeSeededRng(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return state / 0x100000000;
  };
}

const BASE_SLOT: CustomFleetSlot = {
  name: 'Unit Alpha',
  chassis: 'police-cruiser',
  paintHex: '#FFFFFF',
  accentHex: '#111827',
  livery: 'police',
  wheels: 'chrome-5spoke',
  windowTintHex: '#0F1B2E',
  hasSunroof: false,
  weightBias: 0.4,
  gripBias: 0.65,
  downforceBias: 0.3,
  lightbar: 'police-rb',
  sirenKind: 'police',
};

test('normalizeFleetSlot fills defaults and preserves concrete values', () => {
  const legacy: CustomFleetSlot = {
    chassis: 'twin-mill',
    paintHex: '#EF4444',
    accentHex: '#FFFFFF',
    livery: 'flames',
    lightbar: 'none',
    sirenKind: 'none',
  };
  const norm = normalizeFleetSlot(legacy);
  assert.equal(norm.wheels, 'chrome-5spoke');
  assert.equal(norm.windowTintHex, '#0F1B2E');
  assert.equal(norm.hasSunroof, false);
  assert.equal(norm.weightBias, 0.5);
  assert.equal(norm.gripBias, 0.5);
  assert.equal(norm.downforceBias, 0.5);
  assert.equal(norm.isDriver, false);
  assert.deepEqual(norm.fieldModes, {});
});

test('resolveFleetSlot with fixed modes preserves every field verbatim', () => {
  const resolved = resolveFleetSlot(BASE_SLOT, makeSeededRng(42));
  assert.equal(resolved.name, 'Unit Alpha');
  assert.equal(resolved.chassis, 'police-cruiser');
  assert.equal(resolved.paintHex, '#FFFFFF');
  assert.equal(resolved.accentHex, '#111827');
  assert.equal(resolved.livery, 'police');
  assert.equal(resolved.wheels, 'chrome-5spoke');
  assert.equal(resolved.windowTintHex, '#0F1B2E');
  assert.equal(resolved.hasSunroof, false);
  assert.equal(resolved.weightBias, 0.4);
  assert.equal(resolved.gripBias, 0.65);
  assert.equal(resolved.downforceBias, 0.3);
  assert.equal(resolved.lightbar, 'police-rb');
  assert.equal(resolved.sirenKind, 'police');

  const roundTrip = carToFleetSlot(resolved, { isDriver: true });
  assert.equal(roundTrip.isDriver, true);
  assert.equal(roundTrip.wheels, 'chrome-5spoke');
  assert.equal(roundTrip.weightBias, 0.4);
});

test('resolveFleetSlot honors random-racers, random-emergency, random-styled, and random-active', () => {
  const rng = makeSeededRng(1337);

  for (let i = 0; i < 40; i += 1) {
    const racerCar = resolveFleetSlot(
      {
        ...BASE_SLOT,
        fieldModes: {
          chassis: 'random-racers',
          livery: 'random-styled',
          lightbar: 'random-active',
          sirenKind: 'random-active',
        },
      },
      rng,
    );
    assert.ok(RACER_CHASSIS_IDS.includes(racerCar.chassis));
    assert.ok(STYLED_LIVERY_IDS.includes(racerCar.livery));
    assert.notEqual(racerCar.livery, 'clean');
    assert.ok(ACTIVE_LIGHTBAR_IDS.includes(racerCar.lightbar as LightbarKind));
    assert.notEqual(racerCar.lightbar, 'none');
    assert.ok(ACTIVE_SIREN_IDS.includes(racerCar.sirenKind!));
    assert.notEqual(racerCar.sirenKind, 'none');

    const emergencyCar = resolveFleetSlot(
      {
        ...BASE_SLOT,
        fieldModes: { chassis: 'random-emergency' },
      },
      rng,
    );
    assert.ok(EMERGENCY_CHASSIS_IDS.includes(emergencyCar.chassis));
  }
});

test('resolveFleetSlot resolves sirenKind match-lightbar strictly after lightbar', () => {
  const rng = makeSeededRng(9001);
  const seenLightbars = new Set<LightbarKind>();

  for (let i = 0; i < 60; i += 1) {
    const car = resolveFleetSlot(
      {
        ...BASE_SLOT,
        lightbar: 'none',
        sirenKind: 'none',
        fieldModes: {
          lightbar: 'random-all',
          sirenKind: 'match-lightbar',
        },
      },
      rng,
    );
    const lb = car.lightbar as LightbarKind;
    seenLightbars.add(lb);
    assert.equal(car.sirenKind, LIGHTBAR_TO_SIREN[lb]);
  }

  assert.ok(seenLightbars.has('police-rb'));
  assert.ok(seenLightbars.has('fire-red'));
  assert.ok(seenLightbars.has('ambulance-rbw'));
  assert.ok(seenLightbars.has('amber-hazard'));
  assert.ok(seenLightbars.has('none'));
});

test('resolveFleetSlot produces unconstrained 24-bit RGB hex and 0.05-stepped physics biases', () => {
  const rng = makeSeededRng(777);
  const hexRe = /^#[0-9A-F]{6}$/;
  const paints = new Set<string>();
  const sunroofSeen = new Set<boolean>();

  assert.equal(randomFullRgbHex(() => 0), '#000000');
  assert.equal(randomFullRgbHex(() => 0.99999999), '#FFFFFF');

  for (let i = 0; i < 40; i += 1) {
    const car = resolveFleetSlot(
      {
        ...BASE_SLOT,
        fieldModes: {
          paintHex: 'random-all',
          accentHex: 'random-all',
          windowTintHex: 'random-all',
          wheels: 'random-all',
          hasSunroof: 'random-all',
          weightBias: 'random-all',
          gripBias: 'random-all',
          downforceBias: 'random-all',
        },
      },
      rng,
    );
    assert.match(car.paintHex, hexRe);
    assert.match(car.accentHex, hexRe);
    assert.match(car.windowTintHex, hexRe);
    paints.add(car.paintHex);
    sunroofSeen.add(car.hasSunroof);

    for (const bias of [car.weightBias, car.gripBias, car.downforceBias]) {
      assert.ok(bias >= 0 && bias <= 1);
      assert.ok(Math.abs(bias * 20 - Math.round(bias * 20)) < 1e-9);
    }
  }

  assert.ok(paints.size > 30, 'Unconstrained 24-bit RGB paint should generate diverse hex colors');
  assert.equal(sunroofSeen.size, 2, 'Random sunroof should produce both true and false');
});

test('fleetHasEmergencyVehicles, countRandomizedFields, and findDriverSlotIndex honor D12 & D2', () => {
  const cleanSlot: CustomFleetSlot = {
    ...BASE_SLOT,
    lightbar: 'none',
    sirenKind: 'none',
  };
  assert.equal(fleetHasEmergencyVehicles('custom', [cleanSlot]), false);
  assert.equal(slotHasRandomizedEmergency(cleanSlot), false);
  assert.equal(countRandomizedFields(cleanSlot), 0);

  const randomLightbarSlot: CustomFleetSlot = {
    ...cleanSlot,
    fieldModes: { lightbar: 'random-active' },
  };
  assert.equal(slotHasRandomizedEmergency(randomLightbarSlot), true);
  assert.equal(fleetHasEmergencyVehicles('custom', [randomLightbarSlot]), true);
  assert.equal(countRandomizedFields(randomLightbarSlot), 1);

  const matchSirenSlot: CustomFleetSlot = {
    ...cleanSlot,
    fieldModes: { sirenKind: 'match-lightbar', paintHex: 'random-all' },
  };
  assert.equal(slotHasRandomizedEmergency(matchSirenSlot), true);
  assert.equal(fleetHasEmergencyVehicles('custom', [matchSirenSlot]), true);
  assert.equal(countRandomizedFields(matchSirenSlot), 2);

  assert.equal(findDriverSlotIndex([cleanSlot, { ...cleanSlot, isDriver: true }]), 1);
  assert.equal(findDriverSlotIndex([cleanSlot]), -1);
});
