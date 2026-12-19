import sceneCatalogContract from '../../contracts/scene-catalog.json';
import type {
  FinishBindingMode,
  FinishTypeMeta,
  LocationMeta,
  RaceTypeMeta,
  SceneCatalog,
} from '../types';

export const DEFAULT_LOCATION_ID = 'over-sea';
export const DEFAULT_RACE_TYPE_ID = 'race';
export const DEFAULT_FINISH_TYPE_ID = 'ocean-splash';
export const ENDLESS_FINISH_TYPE_ID = 'endless';

function deepFreezeRecord(value: unknown): void {
  if (Array.isArray(value)) {
    for (const item of value) deepFreezeRecord(item);
    Object.freeze(value);
    return;
  }
  if (value && typeof value === 'object') {
    for (const nested of Object.values(value as Record<string, unknown>)) {
      deepFreezeRecord(nested);
    }
    Object.freeze(value);
  }
}

function cloneJsonValue<T>(value: T): T {
  if (Array.isArray(value)) {
    return value.map((item) => cloneJsonValue(item)) as unknown as T;
  }
  if (value && typeof value === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      out[k] = cloneJsonValue(v);
    }
    return out as T;
  }
  return value;
}

const rawCatalog = cloneJsonValue(sceneCatalogContract as unknown as SceneCatalog);
deepFreezeRecord(rawCatalog);

export const SCENE_CATALOG: Readonly<SceneCatalog> = rawCatalog;

export function getLocationMeta(
  locationId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): LocationMeta | undefined {
  const id = typeof locationId === 'string' && locationId.trim().length > 0
    ? locationId.trim()
    : DEFAULT_LOCATION_ID;
  return catalog.locations.find((loc) => loc.id === id);
}

export function getRaceTypeMeta(
  raceTypeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): RaceTypeMeta | undefined {
  const id = typeof raceTypeId === 'string' && raceTypeId.trim().length > 0
    ? raceTypeId.trim()
    : DEFAULT_RACE_TYPE_ID;
  return catalog.raceTypes.find((rt) => rt.id === id);
}

export function getFinishTypeMeta(
  finishTypeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): FinishTypeMeta | undefined {
  const id = typeof finishTypeId === 'string' && finishTypeId.trim().length > 0
    ? finishTypeId.trim()
    : DEFAULT_FINISH_TYPE_ID;
  return catalog.finishTypes.find((ft) => ft.id === id);
}

export function resolveFinishBinding(
  locationId: string | null | undefined,
  finishTypeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): FinishBindingMode {
  const loc = getLocationMeta(locationId, catalog) ?? getLocationMeta(DEFAULT_LOCATION_ID, catalog);
  const fin = getFinishTypeMeta(finishTypeId, catalog) ?? getFinishTypeMeta(DEFAULT_FINISH_TYPE_ID, catalog);
  if (!fin) return 'none';

  const requiredCap = fin.nativeCapability;
  if (requiredCap && requiredCap.length > 0) {
    if (loc && loc.capabilities.includes(requiredCap)) {
      return 'native';
    }
    if (fin.adaptiveRigId && fin.adaptiveRigId.length > 0) {
      return 'adaptive';
    }
    return 'none';
  }

  if (fin.adaptiveRigId && fin.adaptiveRigId.length > 0) {
    return 'adaptive';
  }
  return 'none';
}
