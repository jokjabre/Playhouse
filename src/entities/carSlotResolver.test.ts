import assert from 'node:assert/strict';
import test from 'node:test';
import {
  carToFleetSlot,
  findDriverSlotIndex,
  normalizeFleetSlot,
  randomFullRgbHex,
  resolveFleetSlot,
} from './carSlotResolver';
import { rollConcreteCarLook } from './carSpec';
import { fleetHasEmergencyVehicles } from './fleetPresets';
import type { CustomFleetSlot } from '../types';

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
  emergencyGear: 'police',
};

test('normalizeFleetSlot fills defaults and preserves preferredRole', () => {
  const norm = normalizeFleetSlot(BASE_SLOT);
  assert.equal(norm.chassis, 'police-cruiser');
  assert.equal(norm.wheels, 'chrome-5spoke');
  assert.equal(norm.emergencyGear, 'police');
  assert.equal(norm.preferredRole, 'auto');
  assert.equal(norm.isDriver, false);

  const withRole = normalizeFleetSlot({ ...BASE_SLOT, preferredRole: 'pursuer' });
  assert.equal(withRole.preferredRole, 'pursuer');

  const withAlias = normalizeFleetSlot({ ...BASE_SLOT, preferredRole: 'cop' as unknown as 'pursuer' });
  assert.equal(withAlias.preferredRole, 'pursuer');

  const withInvalid = normalizeFleetSlot({ ...BASE_SLOT, preferredRole: 'bogus' as unknown as 'auto' });
  assert.equal(withInvalid.preferredRole, 'auto');
});

test('resolveFleetSlot always returns exact concrete slot customization', () => {
  const car = resolveFleetSlot(BASE_SLOT, makeSeededRng(123));
  assert.equal(car.chassis, 'police-cruiser');
  assert.equal(car.paintHex, '#FFFFFF');
  assert.equal(car.livery, 'police');
  assert.equal(car.emergencyGear, 'police');
  assert.equal(car.lightbar, 'police-rb');
  assert.equal(car.sirenKind, 'police');
});

test('carToFleetSlot converts CarCustomization back to CustomFleetSlot and omits auto role', () => {
  const car = resolveFleetSlot(BASE_SLOT, makeSeededRng(1));
  const autoSlot = carToFleetSlot(car, { isDriver: true, preferredRole: 'auto' });
  assert.equal(autoSlot.chassis, 'police-cruiser');
  assert.equal(autoSlot.emergencyGear, 'police');
  assert.equal(autoSlot.isDriver, true);
  assert.equal(autoSlot.preferredRole, undefined);

  const drifterSlot = carToFleetSlot(car, { preferredRole: 'drifter' });
  assert.equal(drifterSlot.preferredRole, 'drifter');
});

test('viviva-auto, toy-6spoke, and wheelSize normalize and serialize cleanly', () => {
  const slot: CustomFleetSlot = {
    name: 'Viviva Auto',
    chassis: 'viviva-auto',
    paintHex: '#D91E36',
    accentHex: '#FACC15',
    livery: 'clean',
    wheels: 'toy-6spoke',
    wheelSize: 'staggered',
    emergencyGear: 'none',
  };
  const norm = normalizeFleetSlot(slot);
  assert.equal(norm.chassis, 'viviva-auto');
  assert.equal(norm.wheels, 'toy-6spoke');
  assert.equal(norm.wheelSize, 'staggered');

  const resolved = resolveFleetSlot(slot, makeSeededRng(7));
  assert.equal(resolved.wheelSize, 'staggered');
  assert.equal(carToFleetSlot(resolved).wheelSize, 'staggered');

  const stockNorm = normalizeFleetSlot({ ...BASE_SLOT, wheelSize: 'bogus' as unknown as 'stock' });
  assert.equal(stockNorm.wheelSize, 'stock');
  const stockCar = resolveFleetSlot(stockNorm, makeSeededRng(8));
  assert.equal(carToFleetSlot(stockCar).wheelSize, undefined);
});

test('rollConcreteCarLook produces concrete customization deterministically with rng', () => {
  const base = resolveFleetSlot(BASE_SLOT, makeSeededRng(1));
  const rolled = rollConcreteCarLook(base, makeSeededRng(42));
  assert.ok(rolled.paintHex.startsWith('#'));
  assert.ok(rolled.accentHex.startsWith('#'));
  assert.ok(rolled.chassis.length > 0);
  assert.ok(rolled.livery.length > 0);
  assert.ok(rolled.wheels.length > 0);
});

test('fleetHasEmergencyVehicles detects emergency slots', () => {
  assert.equal(fleetHasEmergencyVehicles('custom', [BASE_SLOT]), true);
  assert.equal(
    fleetHasEmergencyVehicles('custom', [{ ...BASE_SLOT, emergencyGear: 'none' }]),
    false,
  );
});

test('findDriverSlotIndex returns index of slot with isDriver true or -1', () => {
  const slots: CustomFleetSlot[] = [
    { ...BASE_SLOT, isDriver: false },
    { ...BASE_SLOT, isDriver: true },
  ];
  assert.equal(findDriverSlotIndex(slots), 1);
  assert.equal(findDriverSlotIndex([{ ...BASE_SLOT, isDriver: false }]), -1);
});

test('randomFullRgbHex generates valid 7-char uppercase hex color', () => {
  const hex = randomFullRgbHex(makeSeededRng(12345));
  assert.match(hex, /^#[0-9A-F]{6}$/);
});
