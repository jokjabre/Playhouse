import sceneCatalogContract from '@contracts/scene-catalog.json';
import type {
  CarSizeBucketMeta,
  ChassisId,
  ChassisMeta,
  EmergencyGearId,
  EmergencyGearMeta,
  EventMeta,
  FinaleBindingMode,
  FinaleMeta,
  FleetMeta,
  LengthBucketMeta,
  LightingMode,
  LookThemeMeta,
  PhysicsProfileMeta,
  SceneCatalog,
  SoundPackMeta,
  StageMeta,
  TopologyMeta,
  ToyBoxMeta,
  TrackStyleMeta,
  TrackTypeMeta,
  WidthBucketMeta,
} from '../types';

export const MIN_SIM_SPEED = 0.25;
export const MAX_SIM_SPEED = 1.5;
export const DEFAULT_SIM_SPEED = 1.0;

export const BASE_CAR_WIDTH_M = 0.72;
export const MIN_CAR_WIDTH_M = 0.45;
export const MAX_CAR_WIDTH_M = 1.8;
export const MIN_TRACK_WIDTH_M = 1.4;
export const MAX_TRACK_WIDTH_M = 16.0;
export const MIN_RAIL_HEIGHT_M = 0.25;
export const MAX_RAIL_HEIGHT_M = 1.5;
export const MIN_CAR_CLEARANCE_FACTOR = 1.35;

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

export const DEFAULT_STAGE_ID: string = SCENE_CATALOG.defaults.scene.stage.id;
export const DEFAULT_TRACK_TYPE_ID: string = SCENE_CATALOG.defaults.scene.track.id;
export const DEFAULT_EVENT_ID: string = SCENE_CATALOG.defaults.scene.event.id;
export const DEFAULT_FINALE_ID: string = SCENE_CATALOG.defaults.scene.finale.id;
export const ENDLESS_FINALE_ID = 'none';

export function clampSimSpeed(value: unknown, fallback = DEFAULT_SIM_SPEED): number {
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(MIN_SIM_SPEED, Math.min(MAX_SIM_SPEED, Math.round(n * 100) / 100));
}

export function clampTrackWidthMeters(
  widthMeters: number,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): number {
  const minW = catalog.widthBuckets[0]?.minMeters ?? MIN_TRACK_WIDTH_M;
  const maxW =
    catalog.widthBuckets[catalog.widthBuckets.length - 1]?.maxMeters ?? MAX_TRACK_WIDTH_M;
  if (!Number.isFinite(widthMeters)) return catalog.defaults.track.widthMeters;
  return Math.round(Math.max(minW, Math.min(maxW, widthMeters)) * 100) / 100;
}

export function clampCarWidthMeters(
  carWidthMeters: number,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): number {
  const minW = catalog.carSizeBuckets[0]?.minMeters ?? MIN_CAR_WIDTH_M;
  const maxW =
    catalog.carSizeBuckets[catalog.carSizeBuckets.length - 1]?.maxMeters ?? MAX_CAR_WIDTH_M;
  if (!Number.isFinite(carWidthMeters)) {
    return catalog.defaults.carWidthMeters ?? BASE_CAR_WIDTH_M;
  }
  return Math.round(Math.max(minW, Math.min(maxW, carWidthMeters)) * 100) / 100;
}

export function createFreshSeed(): number {
  return Math.floor(Math.random() * 899999 + 100000);
}

export function getStageMeta(
  stageId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): StageMeta | undefined {
  const id =
    typeof stageId === 'string' && stageId.trim().length > 0
      ? stageId.trim()
      : catalog.defaults.scene.stage.id;
  return catalog.stages.find((stage) => stage.id === id);
}

export function getTrackTypeMeta(
  trackTypeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): TrackTypeMeta | undefined {
  const id =
    typeof trackTypeId === 'string' && trackTypeId.trim().length > 0
      ? trackTypeId.trim()
      : catalog.defaults.scene.track.id;
  return catalog.trackTypes.find((t) => t.id === id);
}

export function getEventMeta(
  eventId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): EventMeta | undefined {
  const id =
    typeof eventId === 'string' && eventId.trim().length > 0
      ? eventId.trim()
      : catalog.defaults.scene.event.id;
  return catalog.events.find((event) => event.id === id);
}

export function getFinaleMeta(
  finaleId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): FinaleMeta | undefined {
  const id =
    typeof finaleId === 'string' && finaleId.trim().length > 0
      ? finaleId.trim()
      : catalog.defaults.scene.finale.id;
  return catalog.finales.find((finale) => finale.id === id);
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

export function getLengthBucketMeta(
  bucketId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): LengthBucketMeta | undefined {
  if (typeof bucketId !== 'string') return undefined;
  return catalog.lengthBuckets.find((b) => b.id === bucketId.trim());
}

export function getWidthBucketMeta(
  bucketId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): WidthBucketMeta | undefined {
  if (typeof bucketId !== 'string') return undefined;
  return catalog.widthBuckets.find((b) => b.id === bucketId.trim());
}

export function getCarSizeBucketMeta(
  bucketId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): CarSizeBucketMeta | undefined {
  if (typeof bucketId !== 'string') return undefined;
  return catalog.carSizeBuckets.find((b) => b.id === bucketId.trim());
}

export function getLengthBucketForMeters(
  meters: number,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): LengthBucketMeta | undefined {
  for (const b of catalog.lengthBuckets) {
    if (meters >= b.minMeters && meters <= b.maxMeters) return b;
  }
  if (meters < (catalog.lengthBuckets[0]?.minMeters ?? 120)) {
    return catalog.lengthBuckets[0];
  }
  return catalog.lengthBuckets[catalog.lengthBuckets.length - 1];
}

export function getWidthBucketForMeters(
  meters: number,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): WidthBucketMeta | undefined {
  for (const b of catalog.widthBuckets) {
    if (meters >= b.minMeters && meters <= b.maxMeters) return b;
  }
  if (meters < (catalog.widthBuckets[0]?.minMeters ?? MIN_TRACK_WIDTH_M)) {
    return catalog.widthBuckets[0];
  }
  return catalog.widthBuckets[catalog.widthBuckets.length - 1];
}

export function getCarSizeBucketForWidth(
  widthMeters: number,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): CarSizeBucketMeta | undefined {
  for (const b of catalog.carSizeBuckets) {
    if (widthMeters >= b.minMeters && widthMeters <= b.maxMeters) return b;
  }
  if (widthMeters < (catalog.carSizeBuckets[0]?.minMeters ?? MIN_CAR_WIDTH_M)) {
    return catalog.carSizeBuckets[0];
  }
  return catalog.carSizeBuckets[catalog.carSizeBuckets.length - 1];
}

export function getChassisMeta(
  chassisId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): ChassisMeta | undefined {
  if (typeof chassisId !== 'string') return undefined;
  return catalog.chassis.find((c) => c.id === chassisId.trim());
}

export function getChassisIdsForTag(
  tag: string,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): ChassisId[] {
  const normalized = tag.trim().toLowerCase();
  if (!normalized) return [];
  return catalog.chassis
    .filter((c) => c.tags.some((t) => t.toLowerCase() === normalized))
    .map((c) => c.id);
}

export function getEmergencyGearMeta(
  gearId: EmergencyGearId | string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): EmergencyGearMeta | undefined {
  const id = typeof gearId === 'string' && gearId.trim().length > 0 ? gearId.trim() : 'none';
  return catalog.carOptions.emergencyGear.find((g) => g.id === id);
}

export function getFleetMeta(
  fleetId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): FleetMeta | undefined {
  if (typeof fleetId !== 'string') return undefined;
  return catalog.fleets.find((f) => f.id === fleetId.trim());
}

export function getSoundPackMeta(
  soundPackId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): SoundPackMeta | undefined {
  const id =
    typeof soundPackId === 'string' && soundPackId.trim().length > 0
      ? soundPackId.trim()
      : catalog.defaults.scene.toyBox.soundPackId;
  return catalog.soundPacks.find((sp) => sp.id === id);
}

export function getPhysicsProfileMeta(
  profileId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): PhysicsProfileMeta | undefined {
  const id =
    typeof profileId === 'string' && profileId.trim().length > 0
      ? profileId.trim()
      : catalog.defaults.scene.toyBox.physicsProfileId;
  return catalog.physicsProfiles.find((p) => p.id === id);
}

export function getLookThemeMeta(
  themeId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): LookThemeMeta | undefined {
  const id =
    typeof themeId === 'string' && themeId.trim().length > 0
      ? themeId.trim()
      : catalog.defaults.scene.toyBox.lookThemeId;
  return catalog.lookThemes.find((t) => t.id === id);
}

export function getDefaultLookThemeForLighting(
  lighting: LightingMode,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): LookThemeMeta {
  const mappedId = catalog.defaults.defaultLookThemeByLighting[lighting];
  const byId = catalog.lookThemes.find((t) => t.id === mappedId);
  if (byId) return byId;
  const byLighting = catalog.lookThemes.find((t) => t.lightingMode === lighting);
  return byLighting ?? catalog.lookThemes[0];
}

export function getToyBoxMeta(
  toyBoxId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): ToyBoxMeta | undefined {
  if (typeof toyBoxId !== 'string' || toyBoxId.trim().length === 0) return undefined;
  return catalog.toyBoxes.find((tb) => tb.id === toyBoxId.trim());
}

export function resolveFinaleBinding(
  stageId: string | null | undefined,
  finaleId: string | null | undefined,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): FinaleBindingMode {
  const stage = getStageMeta(stageId, catalog) ?? getStageMeta(DEFAULT_STAGE_ID, catalog);
  const finale = getFinaleMeta(finaleId, catalog) ?? getFinaleMeta(DEFAULT_FINALE_ID, catalog);
  if (!finale) return 'none';

  const requiredCap = finale.nativeCapability;
  if (requiredCap && requiredCap.length > 0) {
    if (stage && stage.capabilities.includes(requiredCap)) {
      return 'native';
    }
    if (finale.adaptiveRigId && finale.adaptiveRigId.length > 0) {
      return 'adaptive';
    }
    return 'none';
  }

  if (finale.adaptiveRigId && finale.adaptiveRigId.length > 0) {
    return 'adaptive';
  }
  return 'none';
}
