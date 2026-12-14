import { DEFAULT_PHYSICS_CONFIG } from "../physics";
import type {
  CustomTrackConfig,
  PhysicsConfig,
  PhysicsSectionId,
  SectionedSaveFile,
} from "../types";
import {
  DEFAULT_CUSTOM_TRACK_CONFIG,
  PHYSICS_SECTION_IDS,
  PHYSICS_SECTION_META,
} from "./physicsPresets";

export function sanitizeCustomTrackConfig(
  partial?: Partial<CustomTrackConfig> | null,
): CustomTrackConfig {
  const clampInt = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.round(Math.max(lo, Math.min(hi, n)));
  };
  const d = DEFAULT_CUSTOM_TRACK_CONFIG;
  const p = partial ?? {};
  return {
    slopes: clampInt(p.slopes, d.slopes, 0, 10),
    straights: clampInt(p.straights, d.straights, 0, 10),
    hills: clampInt(p.hills, d.hills, 0, 10),
    jumps: clampInt(p.jumps, d.jumps, 0, 10),
    loops: clampInt(p.loops, d.loops, 0, 10),
    turns: clampInt(p.turns, d.turns, 0, 10),
    helixes: clampInt(p.helixes, d.helixes, 0, 10),
    boosters: clampInt(p.boosters, d.boosters, 0, 10),
    lengthMeters: clampInt(p.lengthMeters, d.lengthMeters, 100, 650),
    oceanJump: clampInt(p.oceanJump, d.oceanJump, 0, 10),
  };
}


export function sanitizePhysicsConfig(partial?: Partial<PhysicsConfig> | null): PhysicsConfig {
  const num = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.max(lo, Math.min(hi, n));
  };
  const bool = (v: unknown, fallback: boolean): boolean => (typeof v === 'boolean' ? v : fallback);
  const hex = (v: unknown, fallback: string): string =>
    typeof v === 'string' && /^#[0-9a-fA-F]{6}$/.test(v.trim()) ? v.trim().toUpperCase() : fallback;
  const d = DEFAULT_PHYSICS_CONFIG;
  const p = partial ?? {};
  return {
    gravity: num(p.gravity, d.gravity, 6, 32),
    carWeight: num(p.carWeight, d.carWeight, 0.5, 2.0),
    rollingResistance: num(p.rollingResistance, d.rollingResistance, 0.1, 2.5),
    airDrag: num(p.airDrag, d.airDrag, 0.1, 2.5),
    downforce: num(p.downforce, d.downforce, 0.0, 2.5),
    crestGrip: num(p.crestGrip, d.crestGrip, 0.0, 25.0),
    lateralDamping: num(p.lateralDamping, d.lateralDamping, 0.2, 3.0),
    sideSlideScale: num(p.sideSlideScale, d.sideSlideScale, 0.0, 1.0),
    edgeAvoidance: num(p.edgeAvoidance, d.edgeAvoidance, 0.0, 1.5),
    bounceRestitution: num(p.bounceRestitution, d.bounceRestitution, 0.05, 0.85),
    angularDamping: num(p.angularDamping, d.angularDamping, 0.1, 2.5),
    flipPrevention: num(p.flipPrevention, d.flipPrevention, 0.0, 1.0),
    railHeight: num(p.railHeight, d.railHeight, 0.25, 1.0),
    railVaultThreshold: num(p.railVaultThreshold, d.railVaultThreshold, 5.0, 25.0),
    boosterStrength: num(p.boosterStrength, d.boosterStrength, 0.5, 1.6),
    rubberBanding: num(p.rubberBanding, d.rubberBanding, 0.0, 1.0),
    minCarSpeed: num(p.minCarSpeed, d.minCarSpeed, 0.0, 18.0),
    trackLanes: Math.round(num(p.trackLanes, d.trackLanes, 1, 10)),
    transparentTrack: bool(p.transparentTrack, d.transparentTrack),
    transparentLoops: bool(p.transparentLoops, d.transparentLoops),
    transparentRails: bool(p.transparentRails, d.transparentRails),
    simSpeed: num(
      p.simSpeed ?? (p as Record<string, unknown>)['demo' + 'TimeScale'],
      d.simSpeed,
      0.35,
      1.4,
    ),
    lightingMode:
      p.lightingMode === 'day' || p.lightingMode === 'sunset' || p.lightingMode === 'night'
        ? p.lightingMode
        : d.lightingMode,
    cameraSide: num(p.cameraSide, d.cameraSide, -18.0, 18.0),
    cameraHeight: num(p.cameraHeight, d.cameraHeight, 1.5, 24.0),
    cameraBack: num(p.cameraBack, d.cameraBack, -16.0, 24.0),
    visualExposure: num(p.visualExposure, d.visualExposure, 0.7, 1.8),
    visualSunIntensity: num(p.visualSunIntensity, d.visualSunIntensity, 0.6, 3.2),
    visualAmbientIntensity: num(p.visualAmbientIntensity, d.visualAmbientIntensity, 0.5, 2.2),
    visualReflection: num(p.visualReflection, d.visualReflection, 0.0, 1.5),
    visualCarMetalness: num(p.visualCarMetalness, d.visualCarMetalness, 0.0, 0.85),
    visualCarRoughness: num(p.visualCarRoughness, d.visualCarRoughness, 0.12, 0.85),
    visualCarClearcoat: num(p.visualCarClearcoat, d.visualCarClearcoat, 0.0, 1.0),
    visualTrackOpacity: num(p.visualTrackOpacity, d.visualTrackOpacity, 0.15, 0.85),
    visualBloom: num(p.visualBloom, d.visualBloom, 0.0, 0.6),
    visualTrackColor: hex(p.visualTrackColor, d.visualTrackColor),
    visualOceanColor: hex(p.visualOceanColor, d.visualOceanColor),
    visualSkyColor: hex(p.visualSkyColor, d.visualSkyColor),
  };
}

export function physicsSectionEquals(
  a: PhysicsConfig,
  b: PhysicsConfig,
  section: PhysicsSectionId,
): boolean {
  for (const k of PHYSICS_SECTION_META[section].keys) {
    const va = a[k];
    const vb = b[k];
    if (typeof va === 'boolean' || typeof vb === 'boolean' || typeof va === 'string' || typeof vb === 'string') {
      if (va !== vb) return false;
    } else if (Math.abs(va - vb) > 1e-3) {
      return false;
    }
  }
  return true;
}

export function physicsConfigsEqual(a: PhysicsConfig, b: PhysicsConfig): boolean {
  return PHYSICS_SECTION_IDS.every((sec) => physicsSectionEquals(a, b, sec));
}

export function pickPhysicsSection(
  config: Partial<PhysicsConfig>,
  section: PhysicsSectionId,
): Partial<PhysicsConfig> {
  const safe = sanitizePhysicsConfig(config);
  const out: Partial<PhysicsConfig> = {};
  for (const k of PHYSICS_SECTION_META[section].keys) {
    (out as Record<string, number | boolean | string>)[k] = safe[k];
  }
  return out;
}

export function mergePhysicsSections(
  base: PhysicsConfig,
  source: Partial<PhysicsConfig>,
  sections: PhysicsSectionId[],
): PhysicsConfig {
  const safeBase = sanitizePhysicsConfig(base);
  const next: Record<string, number | boolean | string> = { ...safeBase };
  const safeSource = sanitizePhysicsConfig({ ...safeBase, ...source });
  for (const sec of sections) {
    for (const k of PHYSICS_SECTION_META[sec].keys) {
      if (Object.prototype.hasOwnProperty.call(source, k)) {
        next[k] = safeSource[k];
      }
    }
  }
  return sanitizePhysicsConfig(next as Partial<PhysicsConfig>);
}

export function buildSectionedSaveFile(
  config: PhysicsConfig,
  sections: PhysicsSectionId[] = PHYSICS_SECTION_IDS,
): SectionedSaveFile {
  const safe = sanitizePhysicsConfig(config);
  const outSections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>> = {};
  for (const sec of sections) {
    outSections[sec] = pickPhysicsSection(safe, sec);
  }
  return {
    app: 'apex-diecast-physics',
    version: 2,
    exportedAt: new Date().toISOString(),
    sections: outSections,
  };
}

export function parseSectionedSaveFile(raw: unknown): {
  sections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>>;
  availableSections: PhysicsSectionId[];
} | null {
  if (!raw || typeof raw !== 'object') return null;
  const obj = raw as Record<string, unknown>;
  const sections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>> = {};
  const availableSections: PhysicsSectionId[] = [];

  // Format v2: explicit { sections: { speed: {...}, physics: {...}, ... } }
  if (obj.sections && typeof obj.sections === 'object' && !Array.isArray(obj.sections)) {
    const rawSections = obj.sections as Record<string, unknown>;
    for (const sec of PHYSICS_SECTION_IDS) {
      const secData = rawSections[sec];
      if (!secData || typeof secData !== 'object' || Array.isArray(secData)) continue;
      const rec = secData as Record<string, unknown>;
      const validKeys = PHYSICS_SECTION_META[sec].keys.filter((k) =>
        Object.prototype.hasOwnProperty.call(rec, k),
      );
      if (validKeys.length === 0) continue;
      const safeFull = sanitizePhysicsConfig(rec as Partial<PhysicsConfig>);
      const cleanSec: Partial<PhysicsConfig> = {};
      for (const k of validKeys) {
        (cleanSec as Record<string, number | boolean | string>)[k] = safeFull[k];
      }
      sections[sec] = cleanSec;
      availableSections.push(sec);
    }
    return availableSections.length > 0 ? { sections, availableSections } : null;
  }

  // Legacy v1 fallback: { config: {...} } or flat PhysicsConfig object -> split cleanly into sections!
  const flatSource =
    obj.config && typeof obj.config === 'object' && !Array.isArray(obj.config)
      ? (obj.config as Record<string, unknown>)
      : obj;

  for (const sec of PHYSICS_SECTION_IDS) {
    const validKeys = PHYSICS_SECTION_META[sec].keys.filter((k) =>
      Object.prototype.hasOwnProperty.call(flatSource, k),
    );
    if (validKeys.length === 0) continue;
    const safeFull = sanitizePhysicsConfig(flatSource as Partial<PhysicsConfig>);
    const cleanSec: Partial<PhysicsConfig> = {};
    for (const k of validKeys) {
      (cleanSec as Record<string, number | boolean | string>)[k] = safeFull[k];
    }
    sections[sec] = cleanSec;
    availableSections.push(sec);
  }

  return availableSections.length > 0 ? { sections, availableSections } : null;
}

export function applyParsedFileSections(
  base: PhysicsConfig,
  parsedSections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>>,
  selectedSections: PhysicsSectionId[],
): PhysicsConfig {
  let result = sanitizePhysicsConfig(base);
  for (const sec of selectedSections) {
    const secPatch = parsedSections[sec];
    if (secPatch) {
      result = mergePhysicsSections(result, secPatch, [sec]);
    }
  }
  return result;
}

/**
 * Loads the active Factory Settings baseline.
 * On first load after upgrading, if the user already has saved default race physics in localStorage,
 * those saved defaults are automatically promoted to become the persistent Factory Settings!
 */
