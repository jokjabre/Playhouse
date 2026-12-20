import type { CarCustomization, CustomFleetSlot, FleetPresetId } from '../types';
import { RIVAL_PRESETS } from './carPresets';

export interface FleetPresetMeta {
  id: Exclude<FleetPresetId, 'custom'>;
  name: string;
  subtitle: string;
  hasSirens: boolean;
  cars: readonly CarCustomization[];
}

export const POLICE_CRUISER_PRESETS: readonly CarCustomization[] = [
  {
    name: 'Interceptor 01',
    chassis: 'police-cruiser',
    paintHex: '#111827',
    accentHex: '#FFFFFF',
    livery: 'police',
    wheels: 'chrome-5spoke',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.55,
    gripBias: 0.62,
    downforceBias: 0.54,
    lightbar: 'police-rb',
    sirenKind: 'police',
  },
  {
    name: 'Metro Blue Patrol',
    chassis: 'police-cruiser',
    paintHex: '#1D4ED8',
    accentHex: '#F8FAFC',
    livery: 'police',
    wheels: 'aero-disc',
    windowTintHex: '#0C3B78',
    hasSunroof: false,
    weightBias: 0.52,
    gripBias: 0.6,
    downforceBias: 0.52,
    lightbar: 'police-rb',
    sirenKind: 'police',
  },
  {
    name: 'Highway Trooper',
    chassis: 'police-cruiser',
    paintHex: '#1E293B',
    accentHex: '#FACC15',
    livery: 'police',
    wheels: 'gold-mesh',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.58,
    gripBias: 0.58,
    downforceBias: 0.55,
    lightbar: 'police-rb',
    sirenKind: 'police',
  },
  {
    name: 'Night Stealth Unit',
    chassis: 'police-cruiser',
    paintHex: '#0F172A',
    accentHex: '#38BDF8',
    livery: 'police',
    wheels: 'redline',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.5,
    gripBias: 0.65,
    downforceBias: 0.58,
    lightbar: 'police-rb',
    sirenKind: 'police',
  },
];

export const FIRE_TRUCK_PRESETS: readonly CarCustomization[] = [
  {
    name: 'Ladder 07 Rescue',
    chassis: 'fire-truck',
    paintHex: '#DC2626',
    accentHex: '#FACC15',
    livery: 'fire-rescue',
    wheels: 'chrome-5spoke',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.64,
    gripBias: 0.55,
    downforceBias: 0.52,
    lightbar: 'fire-red',
    sirenKind: 'fire',
  },
  {
    name: 'Chief Lime Engine',
    chassis: 'fire-truck',
    paintHex: '#B91C1C',
    accentHex: '#A3E635',
    livery: 'fire-rescue',
    wheels: 'gold-mesh',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.62,
    gripBias: 0.58,
    downforceBias: 0.5,
    lightbar: 'fire-red',
    sirenKind: 'fire',
  },
];

export const AMBULANCE_PRESETS: readonly CarCustomization[] = [
  {
    name: 'Medic 12 EMS',
    chassis: 'ambulance',
    paintHex: '#F8FAFC',
    accentHex: '#EF4444',
    livery: 'ambulance',
    wheels: 'chrome-5spoke',
    windowTintHex: '#0C3B78',
    hasSunroof: false,
    weightBias: 0.56,
    gripBias: 0.58,
    downforceBias: 0.5,
    lightbar: 'ambulance-rbw',
    sirenKind: 'ambulance',
  },
  {
    name: 'Hi-Vis Rescue',
    chassis: 'ambulance',
    paintHex: '#FDE047',
    accentHex: '#DC2626',
    livery: 'ambulance',
    wheels: 'aero-disc',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.54,
    gripBias: 0.6,
    downforceBias: 0.52,
    lightbar: 'ambulance-rbw',
    sirenKind: 'ambulance',
  },
];

export const MONSTER_MUSCLE_PRESETS: readonly CarCustomization[] = [
  {
    name: 'Bigfoot Crush',
    chassis: 'monster-truck',
    paintHex: '#2563EB',
    accentHex: '#FACC15',
    livery: 'flames',
    wheels: 'chrome-5spoke',
    windowTintHex: '#0C3B78',
    hasSunroof: false,
    weightBias: 0.65,
    gripBias: 0.62,
    downforceBias: 0.48,
    lightbar: 'amber-hazard',
    sirenKind: 'none',
  },
  {
    name: 'Neon Crusher',
    chassis: 'monster-truck',
    paintHex: '#22C55E',
    accentHex: '#111827',
    livery: 'checkered',
    wheels: 'redline',
    windowTintHex: '#0D4F43',
    hasSunroof: false,
    weightBias: 0.62,
    gripBias: 0.64,
    downforceBias: 0.5,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Flame Twin-Mill',
    chassis: 'twin-mill',
    paintHex: '#EA580C',
    accentHex: '#FDE047',
    livery: 'flames',
    wheels: 'gold-mesh',
    windowTintHex: '#7C4A0B',
    hasSunroof: false,
    weightBias: 0.58,
    gripBias: 0.54,
    downforceBias: 0.46,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Cobalt Monster',
    chassis: 'monster-truck',
    paintHex: '#9333EA',
    accentHex: '#38BDF8',
    livery: 'rally-stripes',
    wheels: 'gold-mesh',
    windowTintHex: '#3B1C6E',
    hasSunroof: false,
    weightBias: 0.64,
    gripBias: 0.6,
    downforceBias: 0.5,
    lightbar: 'amber-hazard',
    sirenKind: 'none',
  },
];

export const SANTA_CAMPER_PRESETS: readonly CarCustomization[] = [
  {
    name: "Santa's Workshop",
    chassis: 'santa-camper',
    paintHex: '#15803D',
    accentHex: '#D91E36',
    livery: 'clean',
    wheels: 'gold-mesh',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.56,
    gripBias: 0.58,
    downforceBias: 0.52,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Rudolph Express',
    chassis: 'santa-camper',
    paintHex: '#E11D48',
    accentHex: '#F8FAFC',
    livery: 'rally-stripes',
    wheels: 'chrome-5spoke',
    windowTintHex: '#0C3B78',
    hasSunroof: false,
    weightBias: 0.54,
    gripBias: 0.6,
    downforceBias: 0.54,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Frosty Glacier',
    chassis: 'santa-camper',
    paintHex: '#2563EB',
    accentHex: '#FACC15',
    livery: 'clean',
    wheels: 'aero-disc',
    windowTintHex: '#0C3B78',
    hasSunroof: true,
    weightBias: 0.52,
    gripBias: 0.62,
    downforceBias: 0.55,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Gingerbread Cruise',
    chassis: 'santa-camper',
    paintHex: '#EA580C',
    accentHex: '#F8FAFC',
    livery: 'checkered',
    wheels: 'redline',
    windowTintHex: '#7C4A0B',
    hasSunroof: false,
    weightBias: 0.58,
    gripBias: 0.56,
    downforceBias: 0.5,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Sugarplum Sleigh',
    chassis: 'santa-camper',
    paintHex: '#7C3AED',
    accentHex: '#38BDF8',
    livery: 'rally-stripes',
    wheels: 'chrome-5spoke',
    windowTintHex: '#3B1C6E',
    hasSunroof: true,
    weightBias: 0.53,
    gripBias: 0.6,
    downforceBias: 0.54,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Starlight Gold',
    chassis: 'santa-camper',
    paintHex: '#F59E0B',
    accentHex: '#DC2626',
    livery: 'clean',
    wheels: 'gold-mesh',
    windowTintHex: '#7C4A0B',
    hasSunroof: false,
    weightBias: 0.55,
    gripBias: 0.58,
    downforceBias: 0.52,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'North Pole Mint',
    chassis: 'santa-camper',
    paintHex: '#0D9488',
    accentHex: '#F43F5E',
    livery: 'clean',
    wheels: 'aero-disc',
    windowTintHex: '#0D4F43',
    hasSunroof: false,
    weightBias: 0.54,
    gripBias: 0.61,
    downforceBias: 0.53,
    lightbar: 'none',
    sirenKind: 'none',
  },
  {
    name: 'Snowflake Special',
    chassis: 'santa-camper',
    paintHex: '#F1F5F9',
    accentHex: '#16A34A',
    livery: 'rally-stripes',
    wheels: 'redline',
    windowTintHex: '#0F1B2E',
    hasSunroof: true,
    weightBias: 0.52,
    gripBias: 0.59,
    downforceBias: 0.54,
    lightbar: 'none',
    sirenKind: 'none',
  },
];

function interleaveCars(
  groups: ReadonlyArray<readonly CarCustomization[]>,
  targetLen: number,
): CarCustomization[] {
  const result: CarCustomization[] = [];
  for (let i = 0; i < targetLen; i++) {
    const group = groups[i % groups.length];
    const item = group[Math.floor(i / groups.length) % group.length];
    result.push({ ...item });
  }
  return result;
}

const RAINBOW_CARS: readonly CarCustomization[] = RIVAL_PRESETS.map((car) => ({
  ...car,
  lightbar: 'none',
  sirenKind: 'none',
}));

export const FLEET_PRESETS: readonly FleetPresetMeta[] = [
  {
    id: 'rainbow',
    name: 'Rainbow HotWheels',
    subtitle: 'Colorful toy-box racers',
    hasSirens: false,
    cars: RAINBOW_CARS,
  },
  {
    id: 'police-chase',
    name: 'Police Chase Squad',
    subtitle: 'Interceptors chasing speedsters',
    hasSirens: true,
    cars: interleaveCars([POLICE_CRUISER_PRESETS, RAINBOW_CARS], 12),
  },
  {
    id: 'fire-rescue',
    name: 'Fire & Rescue',
    subtitle: 'Fire engines and EMS squads',
    hasSirens: true,
    cars: interleaveCars([FIRE_TRUCK_PRESETS, AMBULANCE_PRESETS], 8),
  },
  {
    id: 'emergency-mix',
    name: 'Emergency Mix',
    subtitle: 'Police, Fire & Ambulance',
    hasSirens: true,
    cars: interleaveCars([POLICE_CRUISER_PRESETS, FIRE_TRUCK_PRESETS, AMBULANCE_PRESETS], 12),
  },
  {
    id: 'muscle-monster',
    name: 'Muscle & Monster',
    subtitle: 'Lifted monster trucks & muscle',
    hasSirens: false,
    cars: MONSTER_MUSCLE_PRESETS,
  },
  {
    id: 'all-police',
    name: 'All Police Patrol',
    subtitle: 'Full squad with flashing bars',
    hasSirens: true,
    cars: POLICE_CRUISER_PRESETS,
  },
  {
    id: 'christmas-campers',
    name: 'Christmas Campers',
    subtitle: 'Colorful holiday camper parade',
    hasSirens: false,
    cars: SANTA_CAMPER_PRESETS,
  },
];

function customSlotToCustomization(slot: CustomFleetSlot, index: number): CarCustomization {
  return {
    name: slot.name?.trim() || `Unit ${index + 1}`,
    chassis: slot.chassis,
    paintHex: slot.paintHex,
    accentHex: slot.accentHex,
    livery: slot.livery,
    wheels: 'chrome-5spoke',
    windowTintHex: '#0F1B2E',
    hasSunroof: false,
    weightBias: 0.55,
    gripBias: 0.56,
    downforceBias: 0.52,
    lightbar: slot.lightbar,
    sirenKind: slot.sirenKind,
  };
}

export function fleetHasEmergencyVehicles(
  fleetId: FleetPresetId,
  customSlots: CustomFleetSlot[],
): boolean {
  if (fleetId === 'custom') {
    return customSlots.some((s) => s.sirenKind !== 'none' || s.lightbar !== 'none');
  }
  const found = FLEET_PRESETS.find((f) => f.id === fleetId);
  return found ? found.hasSirens : false;
}

export function resolveFleetRoster(
  fleetId: FleetPresetId,
  carCount: number,
  customSlots: CustomFleetSlot[],
  playerCar: CarCustomization,
  includePlayerCar: boolean,
): CarCustomization[] {
  const count = Math.max(1, Math.min(16, Math.round(carCount)));
  const useCustom = fleetId === 'custom' && customSlots.length > 0;
  const fallbackFleet = FLEET_PRESETS[0];
  const activeFleet = FLEET_PRESETS.find((f) => f.id === fleetId) ?? fallbackFleet;

  const roster: CarCustomization[] = [];
  if (includePlayerCar) {
    roster.push({
      ...playerCar,
      lightbar: playerCar.lightbar ?? 'none',
      sirenKind: playerCar.sirenKind ?? 'none',
    });
  }

  let fleetIdx = 0;
  while (roster.length < count) {
    if (useCustom) {
      roster.push(customSlotToCustomization(customSlots[fleetIdx % customSlots.length], fleetIdx));
    } else {
      const car = activeFleet.cars[fleetIdx % activeFleet.cars.length];
      roster.push({ ...car });
    }
    fleetIdx++;
  }

  return roster;
}
