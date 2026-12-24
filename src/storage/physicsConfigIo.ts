import type { CustomTrackConfig, PhysicsConfig } from '../types';
import { clampSimSpeed, SCENE_CATALOG } from './sceneCatalog';

export const DEFAULT_PHYSICS_CONFIG: Readonly<PhysicsConfig> = SCENE_CATALOG.defaults.physics;
export const DEFAULT_CUSTOM_TRACK_CONFIG: Readonly<CustomTrackConfig> =
  SCENE_CATALOG.defaults.customTrack;

export function sanitizeCustomTrackConfig(
  partial?: Partial<CustomTrackConfig> | null,
  base: CustomTrackConfig = DEFAULT_CUSTOM_TRACK_CONFIG,
): CustomTrackConfig {
  const clampInt = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.round(Math.max(lo, Math.min(hi, n)));
  };
  const minMeters = SCENE_CATALOG.lengthBuckets[0]?.minMeters ?? 120;
  const maxMeters =
    SCENE_CATALOG.lengthBuckets[SCENE_CATALOG.lengthBuckets.length - 1]?.maxMeters ?? 1000;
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
    holes: clampInt(p.holes, base.holes ?? 4, 0, 10),
    brokenTrack: clampInt(p.brokenTrack, base.brokenTrack ?? 4, 0, 10),
    lengthMeters: clampInt(p.lengthMeters, base.lengthMeters, minMeters, maxMeters),
    elevationProfile:
      p.elevationProfile === 'downhill' ||
      p.elevationProfile === 'rolling' ||
      p.elevationProfile === 'flat' ||
      p.elevationProfile === 'any'
        ? p.elevationProfile
        : (base.elevationProfile ?? 'any'),
  };
}

export function sanitizePhysicsConfig(
  partial?: Partial<PhysicsConfig> | null,
  base: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
): PhysicsConfig {
  const num = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.max(lo, Math.min(hi, n));
  };
  const bool = (v: unknown, fallback: boolean): boolean => (typeof v === 'boolean' ? v : fallback);
  const hex = (v: unknown, fallback: string): string =>
    typeof v === 'string' && /^#[0-9a-fA-F]{6}$/.test(v.trim()) ? v.trim().toUpperCase() : fallback;

  const minLanes = SCENE_CATALOG.widthBuckets[0]?.minLanes ?? 1;
  const maxLanes =
    SCENE_CATALOG.widthBuckets[SCENE_CATALOG.widthBuckets.length - 1]?.maxLanes ?? 10;
  const p = partial ?? {};

  return {
    gravity: num(p.gravity, base.gravity, 6, 32),
    carWeight: num(p.carWeight, base.carWeight, 0.5, 2.0),
    rollingResistance: num(p.rollingResistance, base.rollingResistance, 0.1, 2.5),
    airDrag: num(p.airDrag, base.airDrag, 0.1, 2.5),
    downforce: num(p.downforce, base.downforce, 0.0, 2.5),
    crestGrip: num(p.crestGrip, base.crestGrip, 0.0, 25.0),
    lateralDamping: num(p.lateralDamping, base.lateralDamping, 0.2, 3.0),
    sideSlideScale: num(p.sideSlideScale, base.sideSlideScale, 0.0, 1.0),
    edgeAvoidance: num(p.edgeAvoidance, base.edgeAvoidance, 0.0, 1.5),
    bounceRestitution: num(p.bounceRestitution, base.bounceRestitution, 0.05, 0.85),
    angularDamping: num(p.angularDamping, base.angularDamping, 0.1, 2.5),
    flipPrevention: num(p.flipPrevention, base.flipPrevention, 0.0, 1.0),
    railHeight: num(p.railHeight, base.railHeight, 0.25, 1.0),
    railVaultThreshold: num(p.railVaultThreshold, base.railVaultThreshold, 5.0, 25.0),
    preventFallOffTrack: bool(p.preventFallOffTrack, base.preventFallOffTrack),
    rubberBanding: num(p.rubberBanding, base.rubberBanding, 0.0, 1.0),
    minCarSpeed: num(p.minCarSpeed, base.minCarSpeed, 0.0, 18.0),
    trackLanes: Math.round(num(p.trackLanes, base.trackLanes, minLanes, maxLanes)),
    clearTrack: bool(p.clearTrack, base.clearTrack),
    simSpeed: clampSimSpeed(p.simSpeed, base.simSpeed),
    lightingMode:
      p.lightingMode === 'day' || p.lightingMode === 'sunset' || p.lightingMode === 'night'
        ? p.lightingMode
        : base.lightingMode,
    visualExposure: num(p.visualExposure, base.visualExposure, 0.7, 1.8),
    visualSunIntensity: num(p.visualSunIntensity, base.visualSunIntensity, 0.6, 3.2),
    visualAmbientIntensity: num(p.visualAmbientIntensity, base.visualAmbientIntensity, 0.5, 2.2),
    visualReflection: num(p.visualReflection, base.visualReflection, 0.0, 1.5),
    visualCarMetalness: num(p.visualCarMetalness, base.visualCarMetalness, 0.0, 0.85),
    visualCarRoughness: num(p.visualCarRoughness, base.visualCarRoughness, 0.12, 0.85),
    visualCarClearcoat: num(p.visualCarClearcoat, base.visualCarClearcoat, 0.0, 1.0),
    visualTrackOpacity: num(p.visualTrackOpacity, base.visualTrackOpacity, 0.15, 0.85),
    visualBloom: num(p.visualBloom, base.visualBloom, 0.0, 0.6),
    visualTrackColor: hex(p.visualTrackColor, base.visualTrackColor),
    visualOceanColor: hex(p.visualOceanColor, base.visualOceanColor),
    visualSkyColor: hex(p.visualSkyColor, base.visualSkyColor),
  };
}
