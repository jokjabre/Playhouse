import assert from 'node:assert/strict';
import test from 'node:test';
import {
  carToFleetSlot,
  findDriverSlotIndex,
  normalizeFleetSlot,
  randomFullRgbHex,
  resolveFleetSlot,
  slotHasRandomizedEmergency,
} from './carSlotResolver';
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

test('normalizeFleetSlot fills defaults and preserves concrete values', () => {
  const norm = normalizeFleetSlot(BASE_SLOT);
  assert.equal(norm.chassis, 'police-cruiser');
  assert.equal(norm.wheels, 'chrome-5spoke');
  assert.equal(norm.emergencyGear, 'police');
  assert.equal(norm.slotMode, 'fixed');
  assert.equal(norm.isDriver, false);
});

test('resolveFleetSlot fixed mode returns exact slot customization', () => {
  const car = resolveFleetSlot(BASE_SLOT, makeSeededRng(123));
  assert.equal(car.chassis, 'police-cruiser');
  assert.equal(car.paintHex, '#FFFFFF');
  assert.equal(car.livery, 'police');
  assert.equal(car.emergencyGear, 'police');
  assert.equal(car.lightbar, 'police-rb');
  assert.equal(car.sirenKind, 'police');
});

test('resolveFleetSlot random-paint preserves chassis and randomizes colors', () => {
  const slot: CustomFleetSlot = {
    ...BASE_SLOT,
    slotMode: 'random-paint',
  };
  const car = resolveFleetSlot(slot, makeSeededRng(42));
  assert.equal(car.chassis, 'police-cruiser');
  assert.equal(car.emergencyGear, 'police');
  assert.ok(car.paintHex.startsWith('#'));
});

test('resolveFleetSlot random-racer picks from racer chassis and sets emergencyGear none', () => {
  const slot: CustomFleetSlot = {
    ...BASE_SLOT,
    slotMode: 'random-racer',
  };
  const car = resolveFleetSlot(slot, makeSeededRng(99));
  assert.ok(['twin-mill', 'apex-proto', 'baja-gt'].includes(car.chassis));
  assert.equal(car.emergencyGear, 'none');
  assert.equal(car.lightbar, 'none');
  assert.equal(car.sirenKind, 'none');
});

test('resolveFleetSlot random-emergency picks from emergency chassis and sets valid gear', () => {
  const slot: CustomFleetSlot = {
    ...BASE_SLOT,
    slotMode: 'random-emergency',
  };
  const car = resolveFleetSlot(slot, makeSeededRng(77));
  assert.ok(['police-cruiser', 'fire-truck', 'ambulance'].includes(car.chassis));
  assert.ok(car.emergencyGear !== 'none');
});

test('carToFleetSlot converts CarCustomization back to CustomFleetSlot', () => {
  const car = resolveFleetSlot(BASE_SLOT, makeSeededRng(1));
  const slot = carToFleetSlot(car, { isDriver: true, slotMode: 'fixed' });
  assert.equal(slot.chassis, 'police-cruiser');
  assert.equal(slot.emergencyGear, 'police');
  assert.equal(slot.isDriver, true);
});

test('slotHasRandomizedEmergency and fleetHasEmergencyVehicles detect emergency slots', () => {
  assert.equal(slotHasRandomizedEmergency({ ...BASE_SLOT, slotMode: 'random-emergency' }), true);
  assert.equal(slotHasRandomizedEmergency({ ...BASE_SLOT, slotMode: 'fixed' }), false);
  assert.equal(fleetHasEmergencyVehicles('custom', [BASE_SLOT]), true);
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
