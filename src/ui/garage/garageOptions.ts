import type {
  CarFieldKey,
  CarFieldMode,
  ChassisId,
  CustomFleetSlot,
  GarageCameraPreset,
  LightbarKind,
  LiveryId,
  SirenKind,
  WheelId,
} from '../../types';

export interface ChassisOption {
  id: ChassisId;
  label: string;
  shortLabel: string;
  note: string;
}

export const RACER_CHASSIS_OPTIONS: readonly ChassisOption[] = [
  { id: 'apex-proto', label: 'Apex Proto', shortLabel: 'Apex', note: 'Low drag' },
  { id: 'twin-mill', label: 'Twin-Mill', shortLabel: 'Twin-Mill', note: 'Momentum' },
  { id: 'baja-gt', label: 'Baja GT', shortLabel: 'Baja GT', note: 'High grip' },
];

export const SPECIALTY_CHASSIS_OPTIONS: readonly ChassisOption[] = [
  { id: 'police-cruiser', label: 'Police Cruiser', shortLabel: 'Police', note: 'Fast pursuit' },
  { id: 'fire-truck', label: 'Fire Truck', shortLabel: 'Fire Truck', note: 'Heavy rescue' },
  { id: 'ambulance', label: 'Ambulance', shortLabel: 'Ambulance', note: 'Steady EMS' },
  { id: 'monster-truck', label: 'Monster Truck', shortLabel: 'Monster', note: 'Max grip' },
  { id: 'santa-camper', label: 'Santa Camper', shortLabel: 'Camper', note: 'Holiday van' },
];

export const ALL_CHASSIS_OPTIONS: readonly ChassisOption[] = [
  ...RACER_CHASSIS_OPTIONS,
  ...SPECIALTY_CHASSIS_OPTIONS,
];

export function getChassisShortLabel(chassis: ChassisId): string {
  return ALL_CHASSIS_OPTIONS.find((opt) => opt.id === chassis)?.shortLabel ?? chassis;
}

export const EMERGENCY_CHASSIS_DEFAULTS: Partial<
  Record<ChassisId, { lightbar: LightbarKind; sirenKind: SirenKind }>
> = {
  'police-cruiser': { lightbar: 'police-rb', sirenKind: 'police' },
  'fire-truck': { lightbar: 'fire-red', sirenKind: 'fire' },
  ambulance: { lightbar: 'ambulance-rbw', sirenKind: 'ambulance' },
};

export const LIVERY_OPTIONS: readonly { id: LiveryId; label: string }[] = [
  { id: 'clean', label: 'Clean' },
  { id: 'rally-stripes', label: 'Rally' },
  { id: 'flames', label: 'Flames' },
  { id: 'checkered', label: 'Checkered' },
  { id: 'police', label: 'Police' },
  { id: 'fire-rescue', label: 'Fire Rescue' },
  { id: 'ambulance', label: 'Ambulance' },
];

export const WHEEL_OPTIONS: readonly { id: WheelId; label: string }[] = [
  { id: 'chrome-5spoke', label: '5-Spoke' },
  { id: 'redline', label: 'Redline' },
  { id: 'aero-disc', label: 'Aero Disc' },
  { id: 'gold-mesh', label: 'Gold Mesh' },
];

export const LIGHTBAR_OPTIONS: readonly { id: LightbarKind; label: string }[] = [
  { id: 'none', label: 'Off' },
  { id: 'police-rb', label: 'Police R/B' },
  { id: 'fire-red', label: 'Fire Red' },
  { id: 'ambulance-rbw', label: 'EMS R/B/W' },
  { id: 'amber-hazard', label: 'Hazard' },
];

export const SIREN_OPTIONS: readonly { id: SirenKind; label: string }[] = [
  { id: 'none', label: 'Off' },
  { id: 'police', label: 'Police' },
  { id: 'fire', label: 'Fire' },
  { id: 'ambulance', label: 'EMS' },
];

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

export const QUICK_ADD_VEHICLES: readonly QuickAddVehicleTemplate[] = [
  {
    id: 'police',
    label: 'Police',
    swatchHex: '#0F172A',
    slot: {
      name: 'Interceptor',
      chassis: 'police-cruiser',
      paintHex: '#0F172A',
      accentHex: '#F8FAFC',
      livery: 'police',
      wheels: 'chrome-5spoke',
      windowTintHex: '#0F1B2E',
      hasSunroof: false,
      weightBias: 0.56,
      gripBias: 0.58,
      downforceBias: 0.52,
      lightbar: 'police-rb',
      sirenKind: 'police',
    },
  },
  {
    id: 'fire',
    label: 'Fire Truck',
    swatchHex: '#DC2626',
    slot: {
      name: 'Engine 7',
      chassis: 'fire-truck',
      paintHex: '#DC2626',
      accentHex: '#FACC15',
      livery: 'fire-rescue',
      wheels: 'gold-mesh',
      windowTintHex: '#0F1B2E',
      hasSunroof: false,
      weightBias: 0.72,
      gripBias: 0.52,
      downforceBias: 0.48,
      lightbar: 'fire-red',
      sirenKind: 'fire',
    },
  },
  {
    id: 'ambulance',
    label: 'Ambulance',
    swatchHex: '#F8FAFC',
    slot: {
      name: 'Medic 4',
      chassis: 'ambulance',
      paintHex: '#F8FAFC',
      accentHex: '#EF4444',
      livery: 'ambulance',
      wheels: 'chrome-5spoke',
      windowTintHex: '#0C3B78',
      hasSunroof: false,
      weightBias: 0.62,
      gripBias: 0.56,
      downforceBias: 0.5,
      lightbar: 'ambulance-rbw',
      sirenKind: 'ambulance',
    },
  },
  {
    id: 'monster',
    label: 'Monster Truck',
    swatchHex: '#16A34A',
    slot: {
      name: 'Crusher',
      chassis: 'monster-truck',
      paintHex: '#16A34A',
      accentHex: '#FACC15',
      livery: 'flames',
      wheels: 'redline',
      windowTintHex: '#0D4F43',
      hasSunroof: false,
      weightBias: 0.76,
      gripBias: 0.74,
      downforceBias: 0.5,
      lightbar: 'amber-hazard',
      sirenKind: 'none',
    },
  },
  {
    id: 'racer',
    label: 'Racer',
    swatchHex: '#F95316',
    slot: {
      name: 'Spectra GT',
      chassis: 'apex-proto',
      paintHex: '#F95316',
      accentHex: '#FFF1D0',
      livery: 'rally-stripes',
      wheels: 'aero-disc',
      windowTintHex: '#0C3B78',
      hasSunroof: true,
      weightBias: 0.48,
      gripBias: 0.54,
      downforceBias: 0.58,
      lightbar: 'none',
      sirenKind: 'none',
    },
  },
  {
    id: 'santa-camper',
    label: 'Santa Camper',
    swatchHex: '#D91E36',
    slot: {
      name: 'Sleigh Camper',
      chassis: 'santa-camper',
      paintHex: '#D91E36',
      accentHex: '#F8FAFC',
      livery: 'clean',
      wheels: 'gold-mesh',
      windowTintHex: '#0F4C5C',
      hasSunroof: false,
      weightBias: 0.64,
      gripBias: 0.56,
      downforceBias: 0.48,
      lightbar: 'none',
      sirenKind: 'none',
    },
  },
];

export interface FieldModeOptionDescriptor {
  mode: CarFieldMode;
  label: string;
}

const BASIC_MODE_OPTIONS: readonly FieldModeOptionDescriptor[] = [
  { mode: 'fixed', label: 'Fixed' },
  { mode: 'random-all', label: 'Random' },
];

export const FIELD_MODE_OPTIONS: Record<CarFieldKey, readonly FieldModeOptionDescriptor[]> = {
  chassis: [
    { mode: 'fixed', label: 'Fixed' },
    { mode: 'random-all', label: 'Random' },
    { mode: 'random-racers', label: 'Racers' },
    { mode: 'random-emergency', label: 'Emergency' },
  ],
  paintHex: BASIC_MODE_OPTIONS,
  accentHex: BASIC_MODE_OPTIONS,
  livery: [
    { mode: 'fixed', label: 'Fixed' },
    { mode: 'random-all', label: 'Random' },
    { mode: 'random-styled', label: 'Styled' },
  ],
  wheels: BASIC_MODE_OPTIONS,
  windowTintHex: BASIC_MODE_OPTIONS,
  hasSunroof: BASIC_MODE_OPTIONS,
  lightbar: [
    { mode: 'fixed', label: 'Fixed' },
    { mode: 'random-all', label: 'Random' },
    { mode: 'random-active', label: 'Active' },
  ],
  sirenKind: [
    { mode: 'fixed', label: 'Fixed' },
    { mode: 'random-all', label: 'Random' },
    { mode: 'random-active', label: 'Active' },
    { mode: 'match-lightbar', label: 'Match Lights' },
  ],
  weightBias: BASIC_MODE_OPTIONS,
  gripBias: BASIC_MODE_OPTIONS,
  downforceBias: BASIC_MODE_OPTIONS,
};
