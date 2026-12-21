import sceneCatalogContract from '../../contracts/scene-catalog.json';
import type {
  ChassisId,
  ChassisTagMeta,
  EventMeta,
  FinishBindingMode,
  FinishTypeMeta,
  LengthBucketMeta,
  LocationMeta,
  RaceTypeMeta,
  SceneCatalog,
  StageMeta,
  TopologyMeta,
  TrackStyleMeta,
  WidthBucketMeta,
} from '../types';
import { findLengthBucket, findWidthBucket } from './envelopeResolver';

export const DEFAULT_LOCATION_ID = 'over-sea';
export const DEFAULT_RACE_TYPE_ID = 'race';
export const DEFAULT_FINISH_TYPE_ID = 'water-splash';
export const ENDLESS_FINISH_TYPE_ID = 'none';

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

export function getStageMeta(
  stageId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): StageMeta | undefined {
  const id = typeof stageId === 'string' && stageId.trim().length > 0
    ? stageId.trim()
    : DEFAULT_LOCATION_ID;
  return catalog.stages.find((loc) => loc.id === id);
}

export function getLocationMeta(
  locationId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): LocationMeta | undefined {
  return getStageMeta(locationId, catalog);
}

export function getEventMeta(
  eventId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): EventMeta | undefined {
  const id = typeof eventId === 'string' && eventId.trim().length > 0
    ? eventId.trim()
    : DEFAULT_RACE_TYPE_ID;
  return catalog.events.find((rt) => rt.id === id);
}

export function getRaceTypeMeta(
  raceTypeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): RaceTypeMeta | undefined {
  return getEventMeta(raceTypeId, catalog);
}

export function getFinishTypeMeta(
  finishTypeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): FinishTypeMeta | undefined {
  const id = typeof finishTypeId === 'string' && finishTypeId.trim().length > 0
    ? finishTypeId.trim()
    : DEFAULT_FINISH_TYPE_ID;
  return catalog.finishes.find((ft) => ft.id === id);
}

export function getTopologyMeta(
  topologyId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): TopologyMeta | undefined {
  if (typeof topologyId !== 'string') return undefined;
  return catalog.topologies.find((t) => t.id === topologyId.trim());
}

export function getTrackStyleMeta(
  styleId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): TrackStyleMeta | undefined {
  if (typeof styleId !== 'string') return undefined;
  return catalog.trackStyles.find((s) => s.id === styleId.trim());
}

export function getLengthBucketForMeters(
  meters: number,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): LengthBucketMeta | undefined {
  return findLengthBucket(meters, catalog);
}

export function getWidthBucketForLanes(
  lanes: number,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): WidthBucketMeta | undefined {
  return findWidthBucket(lanes, catalog);
}

export function getChassisTagMeta(
  tagId: string,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): ChassisTagMeta | undefined {
  return catalog.chassisTags.find((t) => t.id === tagId);
}

export function getChassisForTag(
  tagId: string,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): ChassisId[] {
  const tag = getChassisTagMeta(tagId, catalog);
  return tag ? [...tag.chassis] : [];
}

export function resolveFinishBinding(
  locationId: string | null | undefined,
  finishTypeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): FinishBindingMode {
  const loc = getStageMeta(locationId, catalog) ?? getStageMeta(DEFAULT_LOCATION_ID, catalog);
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
