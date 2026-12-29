import type {
  AiRoleId,
  CarCustomization,
  CustomFleetSlot,
  WheelId,
} from '../types';
import {
  resolveAiRoleId,
  resolveEmergencyGear,
  resolveWheelSizeId,
  WHEEL_IDS,
} from './carPresets';

export const DEFAULT_SLOT_WHEELS: WheelId = WHEEL_IDS[0] ?? 'chrome-5spoke';

export type NormalizedFleetSlot = Required<
  Omit<CustomFleetSlot, 'name' | 'isDriver' | 'randomFields'>
> &
  Pick<CustomFleetSlot, 'name' | 'isDriver' | 'randomFields'>;

export function randomFullRgbHex(rng: () => number = Math.random): string {
  const r = Math.max(0, Math.min(0.99999999, Number.isFinite(rng()) ? rng() : 0));
  const value = Math.floor(r * 0x1000000) & 0xffffff;
  return `#${value.toString(16).toUpperCase().padStart(6, '0')}`;
}

export function normalizeFleetSlot(slot: CustomFleetSlot): NormalizedFleetSlot {
  const gear = resolveEmergencyGear(slot.emergencyGear);
  const preferredRole = resolveAiRoleId(slot.preferredRole);
  const wheelSize = resolveWheelSizeId(slot.wheelSize);
  return {
    ...(slot.name ? { name: slot.name } : {}),
    chassis: slot.chassis,
    paintHex: slot.paintHex,
    accentHex: slot.accentHex,
    livery: slot.livery,
    wheels: slot.wheels ?? DEFAULT_SLOT_WHEELS,
    wheelSize,
    emergencyGear: gear.id,
    preferredRole,
    isDriver: Boolean(slot.isDriver),
    ...(Array.isArray(slot.randomFields) && slot.randomFields.length > 0
      ? { randomFields: [...slot.randomFields] }
      : {}),
  };
}

export function carToFleetSlot(
  car: CarCustomization,
  extra?: Partial<Pick<CustomFleetSlot, 'isDriver' | 'preferredRole'>>,
): CustomFleetSlot {
  const gear = resolveEmergencyGear(car.emergencyGear);
  const preferredRole: AiRoleId = resolveAiRoleId(extra?.preferredRole);
  const wheelSize = resolveWheelSizeId(car.wheelSize);
  return {
    ...(car.name?.trim() ? { name: car.name.trim().slice(0, 32) } : {}),
    chassis: car.chassis,
    paintHex: car.paintHex,
    accentHex: car.accentHex,
    livery: car.livery,
    wheels: car.wheels ?? DEFAULT_SLOT_WHEELS,
    ...(wheelSize !== 'stock' ? { wheelSize } : {}),
    emergencyGear: gear.id,
    ...(preferredRole !== 'auto' ? { preferredRole } : {}),
    ...(extra?.isDriver ? { isDriver: true } : {}),
  };
}

export function resolveFleetSlot(
  slot: CustomFleetSlot,
  _rng: () => number = Math.random,
  fallbackName?: string,
): CarCustomization {
  const norm = normalizeFleetSlot(slot);
  const gear = resolveEmergencyGear(norm.emergencyGear);
  return {
    name: norm.name?.trim() || fallbackName || 'Custom Car',
    chassis: norm.chassis,
    paintHex: norm.paintHex,
    accentHex: norm.accentHex,
    livery: norm.livery,
    wheels: norm.wheels,
    ...(norm.wheelSize !== 'stock' ? { wheelSize: norm.wheelSize } : {}),
    emergencyGear: gear.id,
    lightbar: gear.lightbar,
    sirenKind: gear.sirenKind,
  };
}

export function findDriverSlotIndex(slots: readonly CustomFleetSlot[]): number {
  for (let i = 0; i < slots.length; i += 1) {
    if (slots[i]?.isDriver) return i;
  }
  return -1;
}
