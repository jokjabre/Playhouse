import type {
  CarCustomization,
  ChassisId,
  CustomFleetSlot,
  EmergencyGearId,
  LiveryId,
  SlotMode,
  WheelId,
} from '../types';
import {
  ACCENT_PALETTE,
  CHASSIS_CATALOG,
  EMERGENCY_CHASSIS_IDS,
  PAINT_PALETTE,
  RACER_CHASSIS_IDS,
  resolveEmergencyGear,
  STYLED_LIVERY_IDS,
  WHEEL_IDS,
} from './carPresets';

export const DEFAULT_SLOT_WHEELS: WheelId = WHEEL_IDS[0] ?? 'chrome-5spoke';

export type NormalizedFleetSlot = Required<Omit<CustomFleetSlot, 'name' | 'isDriver'>> &
  Pick<CustomFleetSlot, 'name' | 'isDriver'>;

function pickFrom<T>(items: readonly T[], rng: () => number): T {
  const r = Math.max(0, Math.min(0.9999999, Number.isFinite(rng()) ? rng() : 0));
  return items[Math.floor(r * items.length)] ?? items[0];
}

export function randomFullRgbHex(rng: () => number = Math.random): string {
  const r = Math.max(0, Math.min(0.99999999, Number.isFinite(rng()) ? rng() : 0));
  const value = Math.floor(r * 0x1000000) & 0xffffff;
  return `#${value.toString(16).toUpperCase().padStart(6, '0')}`;
}

export function normalizeFleetSlot(slot: CustomFleetSlot): NormalizedFleetSlot {
  const gear = resolveEmergencyGear(slot.emergencyGear);
  return {
    ...(slot.name ? { name: slot.name } : {}),
    chassis: slot.chassis,
    paintHex: slot.paintHex,
    accentHex: slot.accentHex,
    livery: slot.livery,
    wheels: slot.wheels ?? DEFAULT_SLOT_WHEELS,
    emergencyGear: gear.id,
    slotMode: slot.slotMode ?? 'fixed',
    isDriver: Boolean(slot.isDriver),
  };
}

export function carToFleetSlot(
  car: CarCustomization,
  extra?: Partial<Pick<CustomFleetSlot, 'isDriver' | 'slotMode'>>,
): CustomFleetSlot {
  const gear = resolveEmergencyGear(car.emergencyGear);
  const slotMode: SlotMode = extra?.slotMode ?? 'fixed';
  return {
    ...(car.name?.trim() ? { name: car.name.trim().slice(0, 32) } : {}),
    chassis: car.chassis,
    paintHex: car.paintHex,
    accentHex: car.accentHex,
    livery: car.livery,
    wheels: car.wheels ?? DEFAULT_SLOT_WHEELS,
    emergencyGear: gear.id,
    ...(slotMode !== 'fixed' ? { slotMode } : {}),
    ...(extra?.isDriver ? { isDriver: true } : {}),
  };
}

function getChassisDefault(chassisId: ChassisId) {
  return CHASSIS_CATALOG.find((c) => c.id === chassisId) ?? CHASSIS_CATALOG[0];
}

function buildResolvedCar(
  name: string,
  chassis: ChassisId,
  paintHex: string,
  accentHex: string,
  livery: LiveryId,
  wheels: WheelId,
  emergencyGear: EmergencyGearId,
): CarCustomization {
  const gear = resolveEmergencyGear(emergencyGear);
  return {
    name,
    chassis,
    paintHex,
    accentHex,
    livery,
    wheels,
    emergencyGear: gear.id,
    lightbar: gear.lightbar,
    sirenKind: gear.sirenKind,
  };
}

export function resolveFleetSlot(
  slot: CustomFleetSlot,
  rng: () => number = Math.random,
  fallbackName?: string,
): CarCustomization {
  const norm = normalizeFleetSlot(slot);
  const name = norm.name?.trim() || fallbackName || 'Custom Car';

  switch (norm.slotMode) {
    case 'fixed':
      return buildResolvedCar(
        name,
        norm.chassis,
        norm.paintHex,
        norm.accentHex,
        norm.livery,
        norm.wheels,
        norm.emergencyGear,
      );

    case 'random-paint': {
      const paint = pickFrom(PAINT_PALETTE, rng);
      const accent = pickFrom(ACCENT_PALETTE, rng);
      return buildResolvedCar(
        name,
        norm.chassis,
        paint.hex,
        accent.hex,
        norm.livery,
        norm.wheels,
        norm.emergencyGear,
      );
    }

    case 'random-racer': {
      const chassisId = pickFrom(RACER_CHASSIS_IDS, rng);
      const paint = pickFrom(PAINT_PALETTE, rng);
      const accent = pickFrom(ACCENT_PALETTE, rng);
      const racerLiveries: readonly LiveryId[] = ['clean', ...STYLED_LIVERY_IDS];
      return buildResolvedCar(
        name,
        chassisId,
        paint.hex,
        accent.hex,
        pickFrom(racerLiveries, rng),
        pickFrom(WHEEL_IDS, rng),
        'none',
      );
    }

    case 'random-emergency': {
      const chassisId = pickFrom(EMERGENCY_CHASSIS_IDS, rng);
      const meta = getChassisDefault(chassisId);
      return buildResolvedCar(
        name,
        chassisId,
        meta.defaultSlot.paintHex,
        meta.defaultSlot.accentHex,
        meta.defaultSlot.livery,
        pickFrom(WHEEL_IDS, rng),
        meta.defaultSlot.emergencyGear,
      );
    }

    case 'random-car': {
      const meta = pickFrom(CHASSIS_CATALOG, rng);
      const isEmergency = meta.tags.includes('emergency');
      const paint = isEmergency ? { hex: meta.defaultSlot.paintHex } : pickFrom(PAINT_PALETTE, rng);
      const accent = isEmergency
        ? { hex: meta.defaultSlot.accentHex }
        : pickFrom(ACCENT_PALETTE, rng);
      const livery = isEmergency
        ? meta.defaultSlot.livery
        : pickFrom<LiveryId>(['clean', ...STYLED_LIVERY_IDS], rng);
      return buildResolvedCar(
        name,
        meta.id,
        paint.hex,
        accent.hex,
        livery,
        pickFrom(WHEEL_IDS, rng),
        meta.defaultSlot.emergencyGear,
      );
    }
  }
}

export function slotHasRandomizedEmergency(slot: CustomFleetSlot): boolean {
  return slot.slotMode === 'random-emergency' || slot.slotMode === 'random-car';
}

export function findDriverSlotIndex(slots: readonly CustomFleetSlot[]): number {
  for (let i = 0; i < slots.length; i += 1) {
    if (slots[i]?.isDriver) return i;
  }
  return -1;
}
