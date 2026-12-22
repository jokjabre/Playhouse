import sceneCatalogContract from '@contracts/scene-catalog.json';
import type {
  CarCustomization,
  CustomFleetSlot,
  FleetMeta,
  FleetPresetId,
  SceneCatalog,
} from '../types';
import {
  PRESET_POOLS,
  RIVAL_PRESETS,
  templateToCarCustomization,
} from './carPresets';
import { resolveFleetSlot, slotHasRandomizedEmergency } from './carSlotResolver';

const catalog = sceneCatalogContract as unknown as Readonly<SceneCatalog>;

export const FLEET_PRESETS: readonly FleetMeta[] = catalog.fleets;

function resolvePoolByName(poolName: string): readonly CarCustomization[] {
  if (poolName === 'rival-cars') return RIVAL_PRESETS;
  return PRESET_POOLS[poolName] ?? RIVAL_PRESETS;
}

export function resolveFleetBaseRoster(fleetId: string): CarCustomization[] {
  const fleet = catalog.fleets.find((f) => f.id === fleetId) ?? catalog.fleets[0];
  if (!fleet) return [...RIVAL_PRESETS];

  if (Array.isArray(fleet.cars) && fleet.cars.length > 0) {
    return fleet.cars.map(templateToCarCustomization);
  }

  const recipe = fleet.recipe;
  if (!recipe || recipe.mode === 'rival-cars') {
    return [...RIVAL_PRESETS];
  }

  if (recipe.mode === 'cars') {
    return recipe.cars.map(templateToCarCustomization);
  }

  if (recipe.mode === 'pool') {
    return [...resolvePoolByName(recipe.pool)];
  }

  if (recipe.mode === 'interleave') {
    const pools = recipe.pools.map(resolvePoolByName).filter((p) => p.length > 0);
    if (pools.length === 0) return [...RIVAL_PRESETS];
    const total = Math.max(1, Math.min(32, Math.round(recipe.count)));
    const result: CarCustomization[] = [];
    for (let i = 0; i < total; i += 1) {
      const pool = pools[i % pools.length];
      const itemIndex = Math.floor(i / pools.length) % pool.length;
      result.push(pool[itemIndex]);
    }
    return result;
  }

  return [...RIVAL_PRESETS];
}

export function fleetHasEmergencyVehicles(
  fleetId: FleetPresetId | string,
  customSlots: CustomFleetSlot[] = [],
): boolean {
  if (fleetId === 'custom') {
    return customSlots.some(
      (slot) => slot.emergencyGear !== 'none' || slotHasRandomizedEmergency(slot),
    );
  }
  const fleet = catalog.fleets.find((f) => f.id === fleetId);
  return Boolean(fleet?.hasSirens);
}

export function resolveFleetRoster(
  fleetId: FleetPresetId | string,
  count: number,
  customSlots: CustomFleetSlot[] = [],
  rng: () => number = Math.random,
): CarCustomization[] {
  const safeCount = Math.max(1, Math.min(16, Math.round(count)));

  if (fleetId === 'custom' && customSlots.length > 0) {
    const out: CarCustomization[] = [];
    for (let i = 0; i < safeCount; i += 1) {
      const slot = customSlots[i % customSlots.length];
      out.push(resolveFleetSlot(slot, rng, `Custom Car ${i + 1}`));
    }
    return out;
  }

  const base = resolveFleetBaseRoster(fleetId === 'custom' ? 'rainbow' : fleetId);
  const out: CarCustomization[] = [];
  for (let i = 0; i < safeCount; i += 1) {
    const item = base[i % base.length];
    out.push({ ...item });
  }
  return out;
}
