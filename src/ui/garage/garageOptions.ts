import {
  CHASSIS_CATALOG,
  EMERGENCY_GEAR_OPTIONS,
  LIVERY_OPTIONS,
  WHEEL_OPTIONS,
} from '../../entities';
import type {
  ChassisId,
  ChassisMeta,
  CustomFleetSlot,
  EmergencyGearId,
  GarageCameraPreset,
} from '../../types';

export interface ChassisOption {
  id: ChassisId;
  label: string;
  shortLabel: string;
  note: string;
  category: string;
  defaultSlot: CustomFleetSlot;
}

function buildConcreteSlot(slot: CustomFleetSlot): CustomFleetSlot {
  return {
    ...(slot.name ? { name: slot.name } : {}),
    chassis: slot.chassis,
    paintHex: slot.paintHex,
    accentHex: slot.accentHex,
    livery: slot.livery,
    ...(slot.wheels ? { wheels: slot.wheels } : {}),
    emergencyGear: slot.emergencyGear,
    ...(slot.preferredRole && slot.preferredRole !== 'auto'
      ? { preferredRole: slot.preferredRole }
      : {}),
    ...(slot.isDriver ? { isDriver: true } : {}),
  };
}

function toChassisOption(meta: ChassisMeta): ChassisOption {
  return {
    id: meta.id,
    label: meta.name,
    shortLabel: meta.shortLabel,
    note: meta.note,
    category: meta.category,
    defaultSlot: buildConcreteSlot(meta.defaultSlot),
  };
}

export const ALL_CHASSIS_OPTIONS: readonly ChassisOption[] = CHASSIS_CATALOG.map(toChassisOption);

export const RACER_CHASSIS_OPTIONS: readonly ChassisOption[] = ALL_CHASSIS_OPTIONS.filter(
  (opt) => opt.category === 'racer',
);

export const SPECIALTY_CHASSIS_OPTIONS: readonly ChassisOption[] = ALL_CHASSIS_OPTIONS.filter(
  (opt) => opt.category !== 'racer',
);

export function getChassisLabel(chassis: ChassisId): string {
  return ALL_CHASSIS_OPTIONS.find((opt) => opt.id === chassis)?.label ?? chassis;
}

export function getChassisShortLabel(chassis: ChassisId): string {
  return ALL_CHASSIS_OPTIONS.find((opt) => opt.id === chassis)?.shortLabel ?? chassis;
}

export function getDefaultEmergencyGearForChassis(chassis: ChassisId): EmergencyGearId {
  return (
    ALL_CHASSIS_OPTIONS.find((opt) => opt.id === chassis)?.defaultSlot.emergencyGear ?? 'none'
  );
}

/** Creates a fresh concrete default slot for a given chassis without legacy slotMode fields. */
export function createDefaultSlotForChassis(chassis: ChassisId): CustomFleetSlot {
  const opt = ALL_CHASSIS_OPTIONS.find((item) => item.id === chassis) ?? ALL_CHASSIS_OPTIONS[0];
  return buildConcreteSlot(opt.defaultSlot);
}

export { EMERGENCY_GEAR_OPTIONS, LIVERY_OPTIONS, WHEEL_OPTIONS };

export const CAMERA_PRESET_OPTIONS: readonly { id: GarageCameraPreset; label: string }[] = [
  { id: 'three-quarter', label: '3/4' },
  { id: 'side', label: 'Side' },
  { id: 'top', label: 'Top' },
  { id: 'rear', label: 'Rear' },
];

export interface QuickAddVehicleTemplate {
  id: string;
  label: string;
  swatchHex: string;
  slot: CustomFleetSlot;
}

export const QUICK_ADD_VEHICLES: readonly QuickAddVehicleTemplate[] = ALL_CHASSIS_OPTIONS.map(
  (opt) => ({
    id: opt.id,
    label: opt.shortLabel,
    swatchHex: opt.defaultSlot.paintHex,
    slot: buildConcreteSlot(opt.defaultSlot),
  }),
);
