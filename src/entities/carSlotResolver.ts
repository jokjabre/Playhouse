import type {
  CarCustomization,
  CarFieldKey,
  CarFieldMode,
  CarFieldModes,
  ChassisId,
  CustomFleetSlot,
  LightbarKind,
  LiveryId,
  SirenKind,
  WheelId,
} from '../types';
import { CHASSIS_IDS, LIVERY_IDS, WHEEL_IDS } from './carPresets';

export const RACER_CHASSIS_IDS: readonly ChassisId[] = ['twin-mill', 'apex-proto', 'baja-gt'];
export const EMERGENCY_CHASSIS_IDS: readonly ChassisId[] = [
  'police-cruiser',
  'fire-truck',
  'ambulance',
];
export const STYLED_LIVERY_IDS: readonly LiveryId[] = [
  'rally-stripes',
  'flames',
  'checkered',
  'police',
  'fire-rescue',
  'ambulance',
];
export const ACTIVE_LIGHTBAR_IDS: readonly LightbarKind[] = [
  'police-rb',
  'fire-red',
  'ambulance-rbw',
  'amber-hazard',
];
export const ALL_LIGHTBAR_IDS: readonly LightbarKind[] = ['none', ...ACTIVE_LIGHTBAR_IDS];
export const ACTIVE_SIREN_IDS: readonly SirenKind[] = ['police', 'fire', 'ambulance'];
export const ALL_SIREN_IDS: readonly SirenKind[] = ['none', ...ACTIVE_SIREN_IDS];

export const LIGHTBAR_TO_SIREN: Readonly<Record<LightbarKind, SirenKind>> = {
  'police-rb': 'police',
  'fire-red': 'fire',
  'ambulance-rbw': 'ambulance',
  'amber-hazard': 'none',
  none: 'none',
};

export const DEFAULT_SLOT_WHEELS: WheelId = 'chrome-5spoke';
export const DEFAULT_SLOT_WINDOW_TINT_HEX = '#0F1B2E';
export const DEFAULT_SLOT_HAS_SUNROOF = false;
export const DEFAULT_SLOT_BIAS = 0.5;

export type NormalizedFleetSlot = Required<
  Omit<CustomFleetSlot, 'name' | 'isDriver' | 'fieldModes'>
> &
  Pick<CustomFleetSlot, 'name' | 'isDriver' | 'fieldModes'>;

function clamp01(value: number): number {
  if (!Number.isFinite(value)) return DEFAULT_SLOT_BIAS;
  return Math.max(0, Math.min(1, value));
}

function pickFrom<T>(items: readonly T[], rng: () => number): T {
  const r = Math.max(0, Math.min(0.9999999, Number.isFinite(rng()) ? rng() : 0));
  return items[Math.floor(r * items.length)] ?? items[0];
}

function randomStep05(rng: () => number): number {
  const r = clamp01(rng());
  return Math.round(r * 20) / 20;
}

export function randomFullRgbHex(rng: () => number = Math.random): string {
  const r = Math.max(0, Math.min(0.99999999, Number.isFinite(rng()) ? rng() : 0));
  const value = Math.floor(r * 0x1000000) & 0xffffff;
  return `#${value.toString(16).toUpperCase().padStart(6, '0')}`;
}

export function normalizeFleetSlot(slot: CustomFleetSlot): NormalizedFleetSlot {
  return {
    ...(slot.name ? { name: slot.name } : {}),
    chassis: slot.chassis,
    paintHex: slot.paintHex,
    accentHex: slot.accentHex,
    livery: slot.livery,
    wheels: slot.wheels ?? DEFAULT_SLOT_WHEELS,
    windowTintHex: slot.windowTintHex ?? DEFAULT_SLOT_WINDOW_TINT_HEX,
    hasSunroof: slot.hasSunroof ?? DEFAULT_SLOT_HAS_SUNROOF,
    weightBias: clamp01(slot.weightBias ?? DEFAULT_SLOT_BIAS),
    gripBias: clamp01(slot.gripBias ?? DEFAULT_SLOT_BIAS),
    downforceBias: clamp01(slot.downforceBias ?? DEFAULT_SLOT_BIAS),
    lightbar: slot.lightbar,
    sirenKind: slot.sirenKind,
    isDriver: Boolean(slot.isDriver),
    fieldModes: slot.fieldModes ? { ...slot.fieldModes } : {},
  };
}

export function carToFleetSlot(
  car: CarCustomization,
  extra?: Partial<Pick<CustomFleetSlot, 'isDriver' | 'fieldModes'>>,
): CustomFleetSlot {
  const cleanModes: CarFieldModes | undefined =
    extra?.fieldModes && Object.keys(extra.fieldModes).length > 0
      ? { ...extra.fieldModes }
      : undefined;
  return {
    ...(car.name?.trim() ? { name: car.name.trim().slice(0, 32) } : {}),
    chassis: car.chassis,
    paintHex: car.paintHex,
    accentHex: car.accentHex,
    livery: car.livery,
    wheels: car.wheels ?? DEFAULT_SLOT_WHEELS,
    windowTintHex: car.windowTintHex ?? DEFAULT_SLOT_WINDOW_TINT_HEX,
    hasSunroof: Boolean(car.hasSunroof),
    weightBias: clamp01(car.weightBias ?? DEFAULT_SLOT_BIAS),
    gripBias: clamp01(car.gripBias ?? DEFAULT_SLOT_BIAS),
    downforceBias: clamp01(car.downforceBias ?? DEFAULT_SLOT_BIAS),
    lightbar: car.lightbar ?? 'none',
    sirenKind: car.sirenKind ?? 'none',
    ...(extra?.isDriver ? { isDriver: true } : {}),
    ...(cleanModes ? { fieldModes: cleanModes } : {}),
  };
}

function resolveChassis(slot: NormalizedFleetSlot, rng: () => number): ChassisId {
  const mode = slot.fieldModes?.chassis ?? 'fixed';
  if (mode === 'random-all') return pickFrom(CHASSIS_IDS, rng);
  if (mode === 'random-racers') return pickFrom(RACER_CHASSIS_IDS, rng);
  if (mode === 'random-emergency') return pickFrom(EMERGENCY_CHASSIS_IDS, rng);
  return slot.chassis;
}

function resolveLivery(slot: NormalizedFleetSlot, rng: () => number): LiveryId {
  const mode = slot.fieldModes?.livery ?? 'fixed';
  if (mode === 'random-all') return pickFrom(LIVERY_IDS, rng);
  if (mode === 'random-styled') return pickFrom(STYLED_LIVERY_IDS, rng);
  return slot.livery;
}

function resolveLightbar(slot: NormalizedFleetSlot, rng: () => number): LightbarKind {
  const mode = slot.fieldModes?.lightbar ?? 'fixed';
  if (mode === 'random-all') return pickFrom(ALL_LIGHTBAR_IDS, rng);
  if (mode === 'random-active') return pickFrom(ACTIVE_LIGHTBAR_IDS, rng);
  return slot.lightbar;
}

function resolveSirenKind(
  slot: NormalizedFleetSlot,
  resolvedLightbar: LightbarKind,
  rng: () => number,
): SirenKind {
  const mode = slot.fieldModes?.sirenKind ?? 'fixed';
  if (mode === 'match-lightbar') return LIGHTBAR_TO_SIREN[resolvedLightbar];
  if (mode === 'random-all') return pickFrom(ALL_SIREN_IDS, rng);
  if (mode === 'random-active') return pickFrom(ACTIVE_SIREN_IDS, rng);
  return slot.sirenKind;
}

export function resolveFleetSlot(
  slot: CustomFleetSlot,
  rng: () => number = Math.random,
  fallbackName?: string,
): CarCustomization {
  const norm = normalizeFleetSlot(slot);
  const modes = norm.fieldModes ?? {};

  const chassis = resolveChassis(norm, rng);
  const paintHex = modes.paintHex === 'random-all' ? randomFullRgbHex(rng) : norm.paintHex;
  const accentHex = modes.accentHex === 'random-all' ? randomFullRgbHex(rng) : norm.accentHex;
  const windowTintHex =
    modes.windowTintHex === 'random-all' ? randomFullRgbHex(rng) : norm.windowTintHex;
  const livery = resolveLivery(norm, rng);
  const wheels = modes.wheels === 'random-all' ? pickFrom(WHEEL_IDS, rng) : norm.wheels;
  const hasSunroof = modes.hasSunroof === 'random-all' ? rng() >= 0.5 : norm.hasSunroof;
  const lightbar = resolveLightbar(norm, rng);
  const sirenKind = resolveSirenKind(norm, lightbar, rng);
  const weightBias = modes.weightBias === 'random-all' ? randomStep05(rng) : norm.weightBias;
  const gripBias = modes.gripBias === 'random-all' ? randomStep05(rng) : norm.gripBias;
  const downforceBias =
    modes.downforceBias === 'random-all' ? randomStep05(rng) : norm.downforceBias;

  return {
    name: norm.name?.trim() || fallbackName || 'Custom Car',
    chassis,
    paintHex,
    accentHex,
    livery,
    wheels,
    windowTintHex,
    hasSunroof,
    weightBias,
    gripBias,
    downforceBias,
    lightbar,
    sirenKind,
  };
}

export function getFieldMode(slot: CustomFleetSlot, field: CarFieldKey): CarFieldMode {
  return slot.fieldModes?.[field] ?? 'fixed';
}

export function countRandomizedFields(slot: CustomFleetSlot): number {
  const modes = slot.fieldModes;
  if (!modes) return 0;
  let count = 0;
  for (const value of Object.values(modes)) {
    if (value && value !== 'fixed') {
      count += 1;
    }
  }
  return count;
}

export function slotHasRandomizedEmergency(slot: CustomFleetSlot): boolean {
  const lbMode = slot.fieldModes?.lightbar;
  if (lbMode === 'random-all' || lbMode === 'random-active') return true;
  const sirenMode = slot.fieldModes?.sirenKind;
  return (
    sirenMode === 'random-all' ||
    sirenMode === 'random-active' ||
    sirenMode === 'match-lightbar'
  );
}

export function findDriverSlotIndex(slots: readonly CustomFleetSlot[]): number {
  for (let i = 0; i < slots.length; i += 1) {
    if (slots[i]?.isDriver) return i;
  }
  return -1;
}
