import type { CustomFleetSlot, SavedCarPack } from '../types';
import { sanitizeCustomFleetSlot } from './sceneIo';
import { SCENE_CATALOG } from './sceneCatalog';

export const CAR_PACKS_STORAGE_KEY = 'playhouse-car-packs-v1';
export const MAX_CAR_PACK_SLOTS = 16;

function safeLocalStorage(): Storage | null {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      return window.localStorage;
    }
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis) {
      const storage = (globalThis as { localStorage?: Storage }).localStorage;
      return storage ?? null;
    }
  } catch {
    return null;
  }
  return null;
}

function generatePackId(): string {
  const rand = Math.random().toString(36).slice(2, 8);
  return `pack-${Date.now().toString(36)}-${rand}`;
}

export function sanitizePackName(raw: unknown, fallback = 'Custom Pack'): string {
  if (typeof raw !== 'string') return fallback;
  const cleaned = raw.trim().replace(/\s+/g, ' ').slice(0, 48);
  return cleaned.length > 0 ? cleaned : fallback;
}

export function sanitizePackDescription(raw: unknown): string | undefined {
  if (typeof raw !== 'string') return undefined;
  const cleaned = raw.trim().slice(0, 240);
  return cleaned.length > 0 ? cleaned : undefined;
}

export function sanitizePackTags(raw: unknown): string[] | undefined {
  if (!Array.isArray(raw)) return undefined;
  const seen = new Set<string>();
  const tags: string[] = [];
  for (const item of raw) {
    if (typeof item !== 'string') continue;
    const tag = item.trim().toLowerCase().slice(0, 24);
    if (!tag || seen.has(tag)) continue;
    seen.add(tag);
    tags.push(tag);
    if (tags.length >= 8) break;
  }
  return tags.length > 0 ? tags : undefined;
}

export function sanitizeCarPackSlots(rawSlots: unknown): CustomFleetSlot[] {
  if (!Array.isArray(rawSlots)) return [];
  const slots: CustomFleetSlot[] = [];
  for (const entry of rawSlots) {
    const clean = sanitizeCustomFleetSlot(entry, SCENE_CATALOG);
    if (clean) {
      slots.push(clean);
      if (slots.length >= MAX_CAR_PACK_SLOTS) break;
    }
  }
  // Ensure at most one driver pin
  let driverSeen = false;
  return slots.map((slot) => {
    if (!slot.isDriver) return slot;
    if (driverSeen) {
      const rest = { ...slot };
      delete rest.isDriver;
      return rest;
    }
    driverSeen = true;
    return slot;
  });
}

export function sanitizeCarPack(raw: unknown): SavedCarPack | null {
  if (!raw || typeof raw !== 'object') return null;
  const obj = raw as Record<string, unknown>;
  const slots = sanitizeCarPackSlots(obj.slots);
  if (slots.length === 0) return null;

  const now = Date.now();
  const createdAt =
    typeof obj.createdAt === 'number' && Number.isFinite(obj.createdAt) && obj.createdAt > 0
      ? Math.round(obj.createdAt)
      : now;
  const updatedAt =
    typeof obj.updatedAt === 'number' && Number.isFinite(obj.updatedAt) && obj.updatedAt > 0
      ? Math.round(obj.updatedAt)
      : createdAt;

  const id =
    typeof obj.id === 'string' && obj.id.trim().length > 0
      ? obj.id.trim().slice(0, 80)
      : generatePackId();
  const name = sanitizePackName(obj.name ?? obj.title, 'Custom Pack');
  const description = sanitizePackDescription(obj.description);
  const tags = sanitizePackTags(obj.tags);
  const authorName =
    typeof obj.authorName === 'string' && obj.authorName.trim().length > 0
      ? obj.authorName.trim().slice(0, 40)
      : undefined;
  const sourceCommunityId =
    typeof obj.sourceCommunityId === 'string' && obj.sourceCommunityId.trim().length > 0
      ? obj.sourceCommunityId.trim().slice(0, 80)
      : undefined;

  return {
    id,
    name,
    ...(description ? { description } : {}),
    ...(tags ? { tags } : {}),
    slots,
    createdAt,
    updatedAt,
    ...(authorName ? { authorName } : {}),
    ...(sourceCommunityId ? { sourceCommunityId } : {}),
  };
}

function writeAllCarPacks(packs: SavedCarPack[]): void {
  const storage = safeLocalStorage();
  if (!storage) return;
  try {
    storage.setItem(CAR_PACKS_STORAGE_KEY, JSON.stringify(packs));
  } catch {
    // Ignore quota / private browsing failures.
  }
}

export function loadSavedCarPacks(): SavedCarPack[] {
  const storage = safeLocalStorage();
  if (!storage) return [];
  try {
    const raw = storage.getItem(CAR_PACKS_STORAGE_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    const out: SavedCarPack[] = [];
    for (const item of parsed) {
      const clean = sanitizeCarPack(item);
      if (clean) out.push(clean);
    }
    return out.sort((a, b) => b.updatedAt - a.updatedAt);
  } catch {
    return [];
  }
}

export function saveCarPack(
  input: Omit<SavedCarPack, 'id' | 'createdAt' | 'updatedAt'> & {
    id?: string;
    createdAt?: number;
    updatedAt?: number;
  },
): SavedCarPack | null {
  const now = Date.now();
  const cleanSlots = sanitizeCarPackSlots(input.slots);
  if (cleanSlots.length === 0) return null;

  const existing = loadSavedCarPacks();
  const matchIdx = input.id ? existing.findIndex((p) => p.id === input.id) : -1;
  const createdAt =
    matchIdx >= 0
      ? existing[matchIdx].createdAt
      : typeof input.createdAt === 'number' && Number.isFinite(input.createdAt)
        ? Math.round(input.createdAt)
        : now;

  const pack: SavedCarPack = {
    id: matchIdx >= 0 ? existing[matchIdx].id : input.id?.trim() || generatePackId(),
    name: sanitizePackName(input.name, 'Custom Pack'),
    ...(sanitizePackDescription(input.description)
      ? { description: sanitizePackDescription(input.description) }
      : {}),
    ...(sanitizePackTags(input.tags) ? { tags: sanitizePackTags(input.tags) } : {}),
    slots: cleanSlots,
    createdAt,
    updatedAt: now,
    ...(input.authorName?.trim() ? { authorName: input.authorName.trim().slice(0, 40) } : {}),
    ...(input.sourceCommunityId?.trim()
      ? { sourceCommunityId: input.sourceCommunityId.trim().slice(0, 80) }
      : {}),
  };

  const next = matchIdx >= 0
    ? existing.map((p, idx) => (idx === matchIdx ? pack : p))
    : [pack, ...existing];
  writeAllCarPacks(next);
  return pack;
}

export function renameCarPack(id: string, name: string): SavedCarPack | null {
  const existing = loadSavedCarPacks();
  const idx = existing.findIndex((p) => p.id === id);
  if (idx < 0) return null;
  const updated: SavedCarPack = {
    ...existing[idx],
    name: sanitizePackName(name, existing[idx].name),
    updatedAt: Date.now(),
  };
  const next = existing.map((p, i) => (i === idx ? updated : p));
  writeAllCarPacks(next);
  return updated;
}

export function duplicateCarPack(id: string): SavedCarPack | null {
  const existing = loadSavedCarPacks();
  const source = existing.find((p) => p.id === id);
  if (!source) return null;
  return saveCarPack({
    name: `${source.name} Copy`.slice(0, 48),
    description: source.description,
    tags: source.tags,
    slots: source.slots.map((s) => ({
      ...s,
      ...(Array.isArray(s.randomFields) ? { randomFields: [...s.randomFields] } : {}),
    })),
    authorName: source.authorName,
  });
}

export function deleteCarPack(id: string): SavedCarPack[] {
  const next = loadSavedCarPacks().filter((p) => p.id !== id);
  writeAllCarPacks(next);
  return next;
}

export function serializeCarPackJson(pack: SavedCarPack): string {
  const clean = sanitizeCarPack(pack);
  return JSON.stringify(
    {
      schemaVersion: SCENE_CATALOG.schemaVersion,
      kind: 'playhouse-car-pack',
      ...(clean ?? pack),
    },
    null,
    2,
  );
}

export function parseAndSanitizeCarPackJson(raw: string): SavedCarPack | null {
  try {
    const parsed = JSON.parse(raw);
    return sanitizeCarPack(parsed);
  } catch {
    return null;
  }
}
