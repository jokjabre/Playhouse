import {
  CHASSIS_CATALOG,
  EMERGENCY_GEAR_OPTIONS,
  LIVERY_OPTIONS,
  SLOT_MODE_OPTIONS,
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

function toChassisOption(meta: ChassisMeta): ChassisOption {
  return {
    id: meta.id,
    label: meta.name,
    shortLabel: meta.shortLabel,
    note: meta.note,
    category: meta.category,
    defaultSlot: meta.defaultSlot,
  };
}

export const ALL_CHASSIS_OPTIONS: readonly ChassisOption[] = CHASSIS_CATALOG.map(toChassisOption);

export const RACER_CHASSIS_OPTIONS: readonly ChassisOption[] = ALL_CHASSIS_OPTIONS.filter(
  (opt) => opt.category === 'racer',
);

export const SPECIALTY_CHASSIS_OPTIONS: readonly ChassisOption[] = ALL_CHASSIS_OPTIONS.filter(
  (opt) => opt.category !== 'racer',
);

export function getChassisShortLabel(chassis: ChassisId): string {
  return ALL_CHASSIS_OPTIONS.find((opt) => opt.id === chassis)?.shortLabel ?? chassis;
}

export function getDefaultEmergencyGearForChassis(chassis: ChassisId): EmergencyGearId {
  return (
    ALL_CHASSIS_OPTIONS.find((opt) => opt.id === chassis)?.defaultSlot.emergencyGear ?? 'none'
  );
}

export { EMERGENCY_GEAR_OPTIONS, LIVERY_OPTIONS, SLOT_MODE_OPTIONS, WHEEL_OPTIONS };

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

export const QUICK_ADD_VEHICLES: readonly QuickAddVehicleTemplate[] = CHASSIS_CATALOG.map(
  (meta) => ({
    id: meta.id,
    label: meta.shortLabel,
    swatchHex: meta.defaultSlot.paintHex,
    slot: {
      ...meta.defaultSlot,
      slotMode: 'fixed',
    },
  }),
);
