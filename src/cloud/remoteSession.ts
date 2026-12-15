import { normalizeRoomCode, ROOM_CODE_LENGTH } from './remoteChannel';

export const TV_ROOM_CODE_STORAGE_KEY = 'playhouse_tv_room_code_v1';

function getSafeStorage(): Storage | null {
  try {
    if (typeof globalThis === 'undefined' || !('localStorage' in globalThis)) {
      return null;
    }
    return globalThis.localStorage ?? null;
  } catch {
    return null;
  }
}

export function getSavedTvRoomCode(): string | null {
  const storage = getSafeStorage();
  if (!storage) return null;
  try {
    const raw = storage.getItem(TV_ROOM_CODE_STORAGE_KEY);
    if (!raw) return null;
    const normalized = normalizeRoomCode(raw);
    return normalized.length === ROOM_CODE_LENGTH ? normalized : null;
  } catch {
    return null;
  }
}

export function saveTvRoomCode(rawCode: string): string | null {
  const normalized = normalizeRoomCode(rawCode);
  if (normalized.length !== ROOM_CODE_LENGTH) return null;
  const storage = getSafeStorage();
  if (storage) {
    try {
      storage.setItem(TV_ROOM_CODE_STORAGE_KEY, normalized);
    } catch {
      // Ignore storage quota or private-mode errors
    }
  }
  return normalized;
}

export function clearSavedTvRoomCode(): void {
  const storage = getSafeStorage();
  if (!storage) return;
  try {
    storage.removeItem(TV_ROOM_CODE_STORAGE_KEY);
  } catch {
    // Ignore storage access errors
  }
}
