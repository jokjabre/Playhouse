import type { PhysicsConfig, TrackConfig, VisualsConfig } from '../types';
import {
  MAX_RAIL_HEIGHT_M,
  MAX_TRACK_WIDTH_M,
  MIN_RAIL_HEIGHT_M,
  MIN_TRACK_WIDTH_M,
  SCENE_CATALOG,
} from './sceneCatalog';

export const DEFAULT_PHYSICS_CONFIG: Readonly<PhysicsConfig> = SCENE_CATALOG.defaults.physics;
export const DEFAULT_VISUALS_CONFIG: Readonly<VisualsConfig> = SCENE_CATALOG.defaults.visuals;
export const DEFAULT_TRACK_CONFIG: Readonly<TrackConfig> = SCENE_CATALOG.defaults.track;

function clampNum(v: unknown, fallback: number, lo: number, hi: number): number {
  const n = typeof v === 'number' ? v : Number(v);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(lo, Math.min(hi, n));
}

function clampInt(v: unknown, fallback: number, lo: number, hi: number): number {
  return Math.round(clampNum(v, fallback, lo, hi));
}

function clampBool(v: unknown, fallback: boolean): boolean {
  return typeof v === 'boolean' ? v : fallback;
}

function clampHex(v: unknown, fallback: string): string {
  return typeof v === 'string' && /^#[0-9a-fA-F]{6}$/.test(v.trim())
    ? v.trim().toUpperCase()
    : fallback;
}

export function sanitizeTrackConfig(
  partial?: Partial<TrackConfig> | null,
  base: TrackConfig = DEFAULT_TRACK_CONFIG,
): TrackConfig {
  const minMeters = SCENE_CATALOG.lengthBuckets[0]?.minMeters ?? 120;
  const maxMeters =
    SCENE_CATALOG.lengthBuckets[SCENE_CATALOG.lengthBuckets.length - 1]?.maxMeters ?? 1000;
  const minWidth = SCENE_CATALOG.widthBuckets[0]?.minMeters ?? MIN_TRACK_WIDTH_M;
  const maxWidth =
    SCENE_CATALOG.widthBuckets[SCENE_CATALOG.widthBuckets.length - 1]?.maxMeters ??
    MAX_TRACK_WIDTH_M;
  const p = partial ?? {};
  return {
    slopes: clampInt(p.slopes, base.slopes, 0, 10),
    straights: clampInt(p.straights, base.straights, 0, 10),
    hills: clampInt(p.hills, base.hills, 0, 10),
    jumps: clampInt(p.jumps, base.jumps, 0, 10),
    loops: clampInt(p.loops, base.loops, 0, 10),
    turns: clampInt(p.turns, base.turns, 0, 10),
    helixes: clampInt(p.helixes, base.helixes, 0, 10),
    narrowings: clampInt(p.narrowings, base.narrowings ?? 4, 0, 10),
    hazards: clampInt(p.hazards, base.hazards ?? 4, 0, 10),
    disabledHazards: Array.isArray(p.disabledHazards)
      ? Array.from(
          new Set(
            p.disabledHazards
              .filter((x): x is string => typeof x === 'string' && x.trim().length > 0)
              .map((x) => x.trim()),
          ),
        )
      : [...(base.disabledHazards ?? [])],
    lengthMeters: clampInt(p.lengthMeters, base.lengthMeters, minMeters, maxMeters),
    widthMeters: Math.round(clampNum(p.widthMeters, base.widthMeters, minWidth, maxWidth) * 100) / 100,
    railHeightMeters:
      Math.round(
        clampNum(p.railHeightMeters, base.railHeightMeters, MIN_RAIL_HEIGHT_M, MAX_RAIL_HEIGHT_M) *
          100,
      ) / 100,
    elevationProfile:
      p.elevationProfile === 'downhill' ||
      p.elevationProfile === 'rolling' ||
      p.elevationProfile === 'flat' ||
      p.elevationProfile === 'any'
        ? p.elevationProfile
        : (base.elevationProfile ?? 'any'),
  };
}

export function sanitizeVisualsConfig(
  partial?: Partial<VisualsConfig> | null,
  base: VisualsConfig = DEFAULT_VISUALS_CONFIG,
): VisualsConfig {
  const p = partial ?? {};
  return {
    exposure: clampNum(p.exposure, base.exposure, 0.7, 1.8),
    sunIntensity: clampNum(p.sunIntensity, base.sunIntensity, 0.6, 3.2),
    ambientIntensity: clampNum(p.ambientIntensity, base.ambientIntensity, 0.5, 2.2),
    reflection: clampNum(p.reflection, base.reflection, 0.0, 1.5),
    carMetalness: clampNum(p.carMetalness, base.carMetalness, 0.0, 0.85),
    carRoughness: clampNum(p.carRoughness, base.carRoughness, 0.12, 0.85),
    carClearcoat: clampNum(p.carClearcoat, base.carClearcoat, 0.0, 1.0),
    bloom: clampNum(p.bloom, base.bloom, 0.0, 0.6),
    surfaceColor: clampHex(p.surfaceColor, base.surfaceColor),
    skyColor: clampHex(p.skyColor, base.skyColor),
  };
}

export function sanitizePhysicsConfig(
  partial?: Partial<PhysicsConfig> | null,
  base: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
): PhysicsConfig {
  const p = partial ?? {};
  return {
    gravity: clampNum(p.gravity, base.gravity, 6, 32),
    carWeight: clampNum(p.carWeight, base.carWeight, 0.5, 2.0),
    rollingResistance: clampNum(p.rollingResistance, base.rollingResistance, 0.1, 2.5),
    airDrag: clampNum(p.airDrag, base.airDrag, 0.1, 2.5),
    downforce: clampNum(p.downforce, base.downforce, 0.0, 2.5),
    crestGrip: clampNum(p.crestGrip, base.crestGrip, 0.0, 25.0),
    lateralDamping: clampNum(p.lateralDamping, base.lateralDamping, 0.2, 3.0),
    sideSlideScale: clampNum(p.sideSlideScale, base.sideSlideScale, 0.0, 1.0),
    edgeAvoidance: clampNum(p.edgeAvoidance, base.edgeAvoidance, 0.0, 1.5),
    bounceRestitution: clampNum(p.bounceRestitution, base.bounceRestitution, 0.05, 0.85),
    angularDamping: clampNum(p.angularDamping, base.angularDamping, 0.1, 2.5),
    flipPrevention: clampNum(p.flipPrevention, base.flipPrevention, 0.0, 1.0),
    railVaultThreshold: clampNum(p.railVaultThreshold, base.railVaultThreshold, 5.0, 25.0),
    preventFallOffTrack: clampBool(p.preventFallOffTrack, base.preventFallOffTrack),
    rubberBanding: clampNum(p.rubberBanding, base.rubberBanding, 0.0, 1.0),
    minCarSpeed: clampNum(p.minCarSpeed, base.minCarSpeed, 0.0, 18.0),
  };
}
