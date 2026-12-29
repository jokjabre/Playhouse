import type { FpsCapSetting, GraphicsQuality, Scene } from '../types';
import { sanitizeScene } from './sceneIo';
import { BUILTIN_SCENES, cloneScene, getFactoryScene } from './scenes';

const ACTIVE_SCENE_KEY = 'playhouse-active-scene-v5';
const USER_SCENES_KEY = 'playhouse-user-scenes-v5';
const FAVORITE_SCENE_IDS_KEY = 'playhouse-favorite-scenes-v5';
const GRAPHICS_QUALITY_KEY = 'playhouse-graphics-quality-v1';
const FPS_CAP_KEY = 'playhouse-fps-cap-v1';

const VALID_GRAPHICS_QUALITIES: readonly GraphicsQuality[] = ['ultra', 'high', 'medium', 'low'];

export function normalizeFpsCap(raw: number): FpsCapSetting {
  if (!Number.isFinite(raw) || raw <= 0) return 0;
  if (raw <= 30) return 30;
  return 60;
}

export function loadFpsCap(): FpsCapSetting {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return 60;
    const raw = window.localStorage.getItem(FPS_CAP_KEY);
    if (raw === null || raw.trim() === '') return 60;
    const parsed = Number(raw);
    return Number.isFinite(parsed) ? normalizeFpsCap(parsed) : 60;
  } catch {
    return 60;
  }
}

export function saveFpsCap(cap: FpsCapSetting): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(FPS_CAP_KEY, String(normalizeFpsCap(cap)));
    }
  } catch {
    // Ignore storage quota errors
  }
}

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

export function loadActiveSession(): Scene {
  const defaultScene =
    BUILTIN_SCENES.length > 0 ? cloneScene(BUILTIN_SCENES[0]) : getFactoryScene();
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return defaultScene;
    }
    const raw = window.localStorage.getItem(ACTIVE_SCENE_KEY);
    if (raw) {
      return sanitizeScene(JSON.parse(raw) as Partial<Scene>, defaultScene);
    }
    return defaultScene;
  } catch {
    return defaultScene;
  }
}

export function saveActiveSession(scene: Scene): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(ACTIVE_SCENE_KEY, JSON.stringify(sanitizeScene(scene)));
    }
  } catch {
    // Ignore storage quota errors
  }
}

export function loadUserScenes(): Scene[] {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return [];
    const raw = window.localStorage.getItem(USER_SCENES_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed
      .filter((item): item is Partial<Scene> => Boolean(item && typeof item === 'object'))
      .map((item) => sanitizeScene({ ...item, builtIn: false }))
      .slice(0, 40);
  } catch {
    return [];
  }
}

export function saveUserScene(scene: Scene): Scene[] {
  const existing = loadUserScenes();
  const clean = sanitizeScene({
    ...scene,
    id:
      scene.id && !scene.builtIn
        ? scene.id
        : `user-scene-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
    builtIn: false,
    createdAt: scene.createdAt ?? Date.now(),
  });
  const idx = existing.findIndex((item) => item.id === clean.id);
  const updated =
    idx >= 0
      ? existing.map((item, i) => (i === idx ? clean : item))
      : [clean, ...existing].slice(0, 40);
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(USER_SCENES_KEY, JSON.stringify(updated));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function deleteUserScene(id: string): Scene[] {
  const updated = loadUserScenes().filter((item) => item.id !== id);
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(USER_SCENES_KEY, JSON.stringify(updated));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function loadFavoriteSceneIds(): string[] {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return [];
    const raw = window.localStorage.getItem(FAVORITE_SCENE_IDS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.filter((id): id is string => typeof id === 'string' && id.length > 0);
  } catch {
    return [];
  }
}

export function toggleFavoriteSceneId(id: string): string[] {
  const current = loadFavoriteSceneIds();
  const exists = current.includes(id);
  const updated = exists ? current.filter((item) => item !== id) : [id, ...current];
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(FAVORITE_SCENE_IDS_KEY, JSON.stringify(updated));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function resetToFactoryScene(): Scene {
  return getFactoryScene();
}
