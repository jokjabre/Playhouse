import { DEFAULT_PLAYER_CAR } from "../entities";
import { DEFAULT_PHYSICS_CONFIG } from "../physics";
import type {
  CarCustomization,
  CustomTrackConfig,
  GraphicsQuality,
  PhysicsConfig,
  PhysicsPreset,
  PhysicsSectionId,
  SectionPreset,
  ShowPreset,
} from "../types";
import { pickPhysicsSection, sanitizeCustomTrackConfig, sanitizePhysicsConfig } from "./physicsConfigIo";
import { DEFAULT_CUSTOM_TRACK_CONFIG, PHYSICS_SECTION_IDS, PHYSICS_SECTION_META } from "./physicsPresets";
import { sanitizeShowPreset } from "./showPresetIo";
import { BUILTIN_SHOW_PRESETS, cloneShowPreset, getFactoryShowPreset } from "./showPresets";

const CAR_KEY = 'apex-diecast-car-v1';
const BESTS_KEY = 'apex-diecast-bests-v1';
const PHYSICS_DEFAULT_KEY = 'apex-diecast-physics-default-v1';
const PHYSICS_FACTORY_KEY = 'apex-diecast-physics-factory-v1';
const PHYSICS_FACTORY_MIGRATED_KEY = 'apex-diecast-factory-migrated-v1';
const PHYSICS_PRESETS_KEY = 'apex-diecast-physics-presets-v1';
const SECTION_PRESETS_KEY = 'apex-diecast-section-presets-v1';
const CUSTOM_TRACK_KEY = 'apex-diecast-custom-track-v1';
const ACTIVE_SHOW_KEY = 'playhouse-active-show-v1';
const USER_SHOW_PRESETS_KEY = 'playhouse-user-shows-v1';
const FAVORITE_SHOW_IDS_KEY = 'playhouse-favorite-shows-v1';
const GRAPHICS_QUALITY_KEY = 'playhouse-graphics-quality-v1';

const VALID_GRAPHICS_QUALITIES: readonly GraphicsQuality[] = ['high', 'medium', 'tv-low'];

export function loadGraphicsQuality(): GraphicsQuality | null {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return null;
    const raw = window.localStorage.getItem(GRAPHICS_QUALITY_KEY);
    if (!raw) return null;
    return VALID_GRAPHICS_QUALITIES.includes(raw as GraphicsQuality)
      ? (raw as GraphicsQuality)
      : null;
  } catch {
    return null;
  }
}

export function saveGraphicsQuality(quality: GraphicsQuality): void {
  try {
    if (!VALID_GRAPHICS_QUALITIES.includes(quality)) return;
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(GRAPHICS_QUALITY_KEY, quality);
    }
  } catch {
    // Ignore storage quota errors
  }
}

export function clearGraphicsQuality(): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.removeItem(GRAPHICS_QUALITY_KEY);
    }
  } catch {
    // Ignore storage quota errors
  }
}


export function loadCustomTrackConfig(): CustomTrackConfig {
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return { ...DEFAULT_CUSTOM_TRACK_CONFIG };
    }
    const raw = window.localStorage.getItem(CUSTOM_TRACK_KEY);
    if (!raw) return { ...DEFAULT_CUSTOM_TRACK_CONFIG };
    return sanitizeCustomTrackConfig(JSON.parse(raw) as Partial<CustomTrackConfig>);
  } catch {
    return { ...DEFAULT_CUSTOM_TRACK_CONFIG };
  }
}

export function saveCustomTrackConfig(config: CustomTrackConfig): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(CUSTOM_TRACK_KEY, JSON.stringify(sanitizeCustomTrackConfig(config)));
    }
  } catch {
    // Ignore storage quota errors
  }
}


export function loadFactoryPhysics(): PhysicsConfig {
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return { ...DEFAULT_PHYSICS_CONFIG };
    }
    const factoryRaw = window.localStorage.getItem(PHYSICS_FACTORY_KEY);
    if (factoryRaw) {
      return sanitizePhysicsConfig(JSON.parse(factoryRaw) as Partial<PhysicsConfig>);
    }
    const alreadyMigrated = window.localStorage.getItem(PHYSICS_FACTORY_MIGRATED_KEY);
    if (!alreadyMigrated) {
      const savedDefaultRaw = window.localStorage.getItem(PHYSICS_DEFAULT_KEY);
      if (savedDefaultRaw) {
        const promoted = sanitizePhysicsConfig(JSON.parse(savedDefaultRaw) as Partial<PhysicsConfig>);
        window.localStorage.setItem(PHYSICS_FACTORY_KEY, JSON.stringify(promoted));
        window.localStorage.setItem(PHYSICS_FACTORY_MIGRATED_KEY, '1');
        return promoted;
      }
      window.localStorage.setItem(PHYSICS_FACTORY_MIGRATED_KEY, '1');
    }
    return { ...DEFAULT_PHYSICS_CONFIG };
  } catch {
    return { ...DEFAULT_PHYSICS_CONFIG };
  }
}

export function saveFactoryPhysics(config: PhysicsConfig): PhysicsConfig {
  const safe = sanitizePhysicsConfig(config);
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(PHYSICS_FACTORY_KEY, JSON.stringify(safe));
      window.localStorage.setItem(PHYSICS_FACTORY_MIGRATED_KEY, '1');
    }
  } catch {
    // Ignore storage quota errors
  }
  return safe;
}

export function loadDefaultRacePhysics(): PhysicsConfig {
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return { ...DEFAULT_PHYSICS_CONFIG };
    }
    const factory = loadFactoryPhysics();
    const raw = window.localStorage.getItem(PHYSICS_DEFAULT_KEY);
    if (!raw) return factory;
    return sanitizePhysicsConfig(JSON.parse(raw) as Partial<PhysicsConfig>);
  } catch {
    return { ...DEFAULT_PHYSICS_CONFIG };
  }
}

export function saveDefaultRacePhysics(config: PhysicsConfig): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(PHYSICS_DEFAULT_KEY, JSON.stringify(sanitizePhysicsConfig(config)));
    }
  } catch {
    // Ignore storage quota errors
  }
}

export function loadSavedPhysicsPresets(): PhysicsPreset[] {
  try {
    const raw = window.localStorage.getItem(PHYSICS_PRESETS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed
      .filter((item): item is PhysicsPreset => Boolean(item && typeof item.name === 'string'))
      .map((item) => ({
        id: String(item.id || `preset-${Date.now()}`),
        name: item.name.trim().slice(0, 40) || 'Custom Setup',
        config: sanitizePhysicsConfig(item.config),
        builtIn: false,
        savedAt: typeof item.savedAt === 'number' ? item.savedAt : Date.now(),
      }));
  } catch {
    return [];
  }
}

export function saveCustomPhysicsPreset(name: string, config: PhysicsConfig): PhysicsPreset[] {
  const cleanName = name.trim().slice(0, 40) || 'My Physics Setup';
  const existing = loadSavedPhysicsPresets();
  const safeCfg = sanitizePhysicsConfig(config);
  const idx = existing.findIndex((p) => p.name.toLowerCase() === cleanName.toLowerCase());
  const nextEntry: PhysicsPreset = {
    id: idx >= 0 ? existing[idx].id : `user-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
    name: cleanName,
    config: safeCfg,
    builtIn: false,
    savedAt: Date.now(),
  };
  const updated =
    idx >= 0
      ? existing.map((p, i) => (i === idx ? nextEntry : p))
      : [nextEntry, ...existing].slice(0, 24);
  try {
    window.localStorage.setItem(PHYSICS_PRESETS_KEY, JSON.stringify(updated));
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function deleteCustomPhysicsPreset(id: string): PhysicsPreset[] {
  const updated = loadSavedPhysicsPresets().filter((p) => p.id !== id);
  try {
    window.localStorage.setItem(PHYSICS_PRESETS_KEY, JSON.stringify(updated));
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

function emptySectionPresetMap(): Record<PhysicsSectionId, SectionPreset[]> {
  return {
    speed: [],
    physics: [],
    grip: [],
    track: [],
    camera: [],
    visuals: [],
  };
}

export function loadSavedSectionPresets(): Record<PhysicsSectionId, SectionPreset[]> {
  const empty = emptySectionPresetMap();
  try {
    if (typeof window === 'undefined' || !window.localStorage) return empty;
    const raw = window.localStorage.getItem(SECTION_PRESETS_KEY);
    if (!raw) return empty;
    const parsed = JSON.parse(raw) as Partial<Record<PhysicsSectionId, unknown>>;
    if (!parsed || typeof parsed !== 'object') return empty;
    const result = emptySectionPresetMap();
    for (const sec of PHYSICS_SECTION_IDS) {
      const list = parsed[sec];
      if (!Array.isArray(list)) continue;
      result[sec] = list
        .filter((item): item is SectionPreset => Boolean(item && typeof item.name === 'string'))
        .map((item) => ({
          id: String(item.id || `sec-${sec}-${Date.now()}`),
          section: sec,
          name: item.name.trim().slice(0, 40) || 'Custom Preset',
          values: pickPhysicsSection(item.values ?? {}, sec),
          builtIn: false,
          savedAt: typeof item.savedAt === 'number' ? item.savedAt : Date.now(),
        }));
    }
    return result;
  } catch {
    return empty;
  }
}

export function saveCustomSectionPreset(
  section: PhysicsSectionId,
  name: string,
  config: PhysicsConfig,
): Record<PhysicsSectionId, SectionPreset[]> {
  const cleanName = name.trim().slice(0, 40) || `My ${PHYSICS_SECTION_META[section].label}`;
  const all = loadSavedSectionPresets();
  const existing = all[section];
  const values = pickPhysicsSection(config, section);
  const idx = existing.findIndex((p) => p.name.toLowerCase() === cleanName.toLowerCase());
  const nextEntry: SectionPreset = {
    id: idx >= 0 ? existing[idx].id : `user-${section}-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
    section,
    name: cleanName,
    values,
    builtIn: false,
    savedAt: Date.now(),
  };
  const updatedList =
    idx >= 0
      ? existing.map((p, i) => (i === idx ? nextEntry : p))
      : [nextEntry, ...existing].slice(0, 24);
  const updatedAll = { ...all, [section]: updatedList };
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(SECTION_PRESETS_KEY, JSON.stringify(updatedAll));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updatedAll;
}

export function deleteCustomSectionPreset(
  section: PhysicsSectionId,
  id: string,
): Record<PhysicsSectionId, SectionPreset[]> {
  const all = loadSavedSectionPresets();
  const updatedAll = {
    ...all,
    [section]: all[section].filter((p) => p.id !== id),
  };
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(SECTION_PRESETS_KEY, JSON.stringify(updatedAll));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updatedAll;
}

export function loadSavedCar(): CarCustomization {
  try {
    const raw = window.localStorage.getItem(CAR_KEY);
    if (!raw) return { ...DEFAULT_PLAYER_CAR };
    const parsed = JSON.parse(raw) as Partial<CarCustomization>;
    return {
      ...DEFAULT_PLAYER_CAR,
      ...parsed,
      windowTintHex:
        typeof parsed.windowTintHex === 'string' && parsed.windowTintHex.trim().length > 0
          ? parsed.windowTintHex
          : DEFAULT_PLAYER_CAR.windowTintHex,
      hasSunroof:
        typeof parsed.hasSunroof === 'boolean' ? parsed.hasSunroof : DEFAULT_PLAYER_CAR.hasSunroof,
    };
  } catch {
    return { ...DEFAULT_PLAYER_CAR };
  }
}

export function saveCarCustomization(custom: CarCustomization): void {
  try {
    window.localStorage.setItem(CAR_KEY, JSON.stringify(custom));
  } catch {
    // Ignore storage quota errors
  }
}

export function loadPersonalBests(): Record<string, number> {
  try {
    const raw = window.localStorage.getItem(BESTS_KEY);
    if (!raw) return {};
    return JSON.parse(raw) as Record<string, number>;
  } catch {
    return {};
  }
}

export function recordPersonalBest(courseId: string, timeSec: number): {
  best: number;
  isNewBest: boolean;
} {
  const bests = loadPersonalBests();
  const prev = bests[courseId];
  if (prev === undefined || timeSec < prev) {
    bests[courseId] = timeSec;
    try {
      window.localStorage.setItem(BESTS_KEY, JSON.stringify(bests));
    } catch {
      // ignore
    }
    return { best: timeSec, isNewBest: true };
  }
  return { best: prev, isNewBest: false };
}

export function loadActiveSession(): ShowPreset {
  const defaultShow = cloneShowPreset(BUILTIN_SHOW_PRESETS[0]);
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return defaultShow;
    }
    const raw = window.localStorage.getItem(ACTIVE_SHOW_KEY);
    if (raw) {
      return sanitizeShowPreset(JSON.parse(raw) as Partial<ShowPreset>, defaultShow);
    }
    const legacyPhysRaw = window.localStorage.getItem(PHYSICS_DEFAULT_KEY);
    if (legacyPhysRaw) {
      const legacyPhys = sanitizePhysicsConfig(JSON.parse(legacyPhysRaw) as Partial<PhysicsConfig>);
      const migrated = sanitizeShowPreset(
        {
          ...defaultShow,
          simSpeed: legacyPhys.simSpeed,
          lightingMode: legacyPhys.lightingMode,
          physics: legacyPhys,
        },
        defaultShow,
      );
      window.localStorage.setItem(ACTIVE_SHOW_KEY, JSON.stringify(migrated));
      return migrated;
    }
    return defaultShow;
  } catch {
    return defaultShow;
  }
}

export function saveActiveSession(preset: ShowPreset): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(ACTIVE_SHOW_KEY, JSON.stringify(sanitizeShowPreset(preset)));
    }
  } catch {
    // Ignore storage quota errors
  }
}

export function loadUserShowPresets(): ShowPreset[] {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return [];
    const raw = window.localStorage.getItem(USER_SHOW_PRESETS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed
      .filter((item): item is Partial<ShowPreset> => Boolean(item && typeof item === 'object'))
      .map((item) => sanitizeShowPreset({ ...item, builtIn: false }))
      .slice(0, 40);
  } catch {
    return [];
  }
}

export function saveUserShowPreset(preset: ShowPreset): ShowPreset[] {
  const existing = loadUserShowPresets();
  const clean = sanitizeShowPreset({
    ...preset,
    id:
      preset.id && !preset.builtIn
        ? preset.id
        : `user-show-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
    builtIn: false,
    createdAt: preset.createdAt ?? Date.now(),
  });
  const idx = existing.findIndex((item) => item.id === clean.id);
  const updated =
    idx >= 0
      ? existing.map((item, i) => (i === idx ? clean : item))
      : [clean, ...existing].slice(0, 40);
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(USER_SHOW_PRESETS_KEY, JSON.stringify(updated));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function deleteUserShowPreset(id: string): ShowPreset[] {
  const updated = loadUserShowPresets().filter((item) => item.id !== id);
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(USER_SHOW_PRESETS_KEY, JSON.stringify(updated));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function loadFavoritePresetIds(): string[] {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return [];
    const raw = window.localStorage.getItem(FAVORITE_SHOW_IDS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.filter((id): id is string => typeof id === 'string' && id.length > 0);
  } catch {
    return [];
  }
}

export function toggleFavoritePresetId(id: string): string[] {
  const current = loadFavoritePresetIds();
  const exists = current.includes(id);
  const updated = exists ? current.filter((item) => item !== id) : [id, ...current];
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(FAVORITE_SHOW_IDS_KEY, JSON.stringify(updated));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function resetToFactoryShowPreset(): ShowPreset {
  return getFactoryShowPreset();
}

