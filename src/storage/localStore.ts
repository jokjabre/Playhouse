import { DEFAULT_PLAYER_CAR } from '../entities';
import type { CarCustomization, GraphicsQuality, ShowPreset } from '../types';
import { sanitizeShowPreset } from './showPresetIo';
import { BUILTIN_SHOW_PRESETS, cloneShowPreset, getFactoryShowPreset } from './showPresets';

const CAR_KEY = 'apex-diecast-car-v1';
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
