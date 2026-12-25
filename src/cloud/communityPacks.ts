import {
  sanitizeCarPackSlots,
  sanitizePackDescription,
  sanitizePackTags,
} from '../storage';
import type { CommunityCarPackRecord, CustomFleetSlot } from '../types';
import { getCloudAvailability, getFirebaseServices } from './firebaseClient';
import {
  decodeFirestoreDocument,
  encodeFirestoreFields,
  extractDocumentId,
  type FirestoreDocument,
} from './firestoreRest';

export const COMMUNITY_PACKS_CACHE_STORAGE_KEY = 'playhouse-community-packs-cache-v1';
export const LIKED_PACKS_STORAGE_KEY = 'playhouse-liked-packs-v1';
const MAX_CACHED_PACKS = 60;
const COLLECTION_NAME = 'community_packs';

export interface CommunityPackQueryOptions {
  search?: string;
  tag?: string | null;
  sortBy?: 'newest' | 'likes';
  limit?: number;
}

export interface PublishCommunityPackInput {
  title: string;
  authorName: string;
  description?: string;
  tags?: string[];
  slots: CustomFleetSlot[];
}

export type PublishCommunityPackResult =
  | { ok: true; record: CommunityCarPackRecord }
  | { ok: false; error: string };

export type DeleteCommunityPackResult = { ok: true } | { ok: false; error: string };

export interface CommunityPacksTransport {
  queryPacks(opts: CommunityPackQueryOptions): Promise<CommunityCarPackRecord[]>;
  createPack(record: Omit<CommunityCarPackRecord, 'id'>): Promise<string>;
  deletePack(id: string): Promise<DeleteCommunityPackResult>;
  incrementLike?(id: string): Promise<void>;
}

const memoryStorage = new Map<string, string>();

function readStorageItem(key: string): string | null {
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      return globalThis.localStorage.getItem(key);
    }
  } catch {
    // Fall back to in-memory storage when localStorage is unavailable or blocked.
  }
  return memoryStorage.get(key) ?? null;
}

function writeStorageItem(key: string, value: string): void {
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      globalThis.localStorage.setItem(key, value);
      return;
    }
  } catch {
    // Fall back to in-memory storage when localStorage is full or unavailable.
  }
  memoryStorage.set(key, value);
}

export function clearCommunityPacksLocalCache(): void {
  memoryStorage.delete(COMMUNITY_PACKS_CACHE_STORAGE_KEY);
  memoryStorage.delete(LIKED_PACKS_STORAGE_KEY);
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      globalThis.localStorage.removeItem(COMMUNITY_PACKS_CACHE_STORAGE_KEY);
      globalThis.localStorage.removeItem(LIKED_PACKS_STORAGE_KEY);
    }
  } catch {
    // Ignore storage removal errors.
  }
}

function stripUndefinedDeep<T>(value: T): T {
  if (Array.isArray(value)) {
    return value.map((item) => stripUndefinedDeep(item)) as unknown as T;
  }
  if (value !== null && typeof value === 'object') {
    const clean: Record<string, unknown> = {};
    for (const [key, val] of Object.entries(value as Record<string, unknown>)) {
      if (val !== undefined) {
        clean[key] = stripUndefinedDeep(val);
      }
    }
    return clean as T;
  }
  return value;
}

function sanitizeCommunityPackRecord(
  raw: unknown,
  fallbackId?: string,
): CommunityCarPackRecord | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const id =
    typeof obj.id === 'string' && obj.id.trim().length > 0 ? obj.id.trim() : (fallbackId ?? '');
  if (!id) return null;

  const slots = sanitizeCarPackSlots(obj.slots);
  if (slots.length === 0) return null;

  const title =
    typeof obj.title === 'string' && obj.title.trim().length > 0
      ? obj.title.trim().slice(0, 48)
      : 'Untitled Pack';
  const authorName =
    typeof obj.authorName === 'string' && obj.authorName.trim().length > 0
      ? obj.authorName.trim().slice(0, 24)
      : 'Anonymous';
  const authorUid = typeof obj.authorUid === 'string' ? obj.authorUid.trim().slice(0, 128) : '';
  const description = sanitizePackDescription(obj.description) ?? '';
  const tags = sanitizePackTags(obj.tags) ?? [];
  const likes =
    typeof obj.likes === 'number' && Number.isFinite(obj.likes) && obj.likes >= 0
      ? Math.floor(obj.likes)
      : 0;
  const createdAt =
    typeof obj.createdAt === 'number' && Number.isFinite(obj.createdAt)
      ? Math.floor(obj.createdAt)
      : Date.now();

  return {
    id,
    authorUid,
    authorName,
    title,
    description,
    tags,
    likes,
    createdAt,
    slots,
  };
}

function readCachedPacks(): CommunityCarPackRecord[] {
  const raw = readStorageItem(COMMUNITY_PACKS_CACHE_STORAGE_KEY);
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    const results: CommunityCarPackRecord[] = [];
    for (const entry of parsed) {
      const clean = sanitizeCommunityPackRecord(entry);
      if (clean) results.push(clean);
      if (results.length >= MAX_CACHED_PACKS) break;
    }
    return results;
  } catch {
    return [];
  }
}

function writeCachedPacks(records: CommunityCarPackRecord[]): void {
  const trimmed = records.slice(0, MAX_CACHED_PACKS);
  writeStorageItem(COMMUNITY_PACKS_CACHE_STORAGE_KEY, JSON.stringify(trimmed));
}

function mergeIntoCache(incoming: CommunityCarPackRecord[]): void {
  if (incoming.length === 0) return;
  const byId = new Map<string, CommunityCarPackRecord>();
  for (const existing of readCachedPacks()) {
    byId.set(existing.id, existing);
  }
  for (const item of incoming) {
    byId.set(item.id, item);
  }
  const merged = Array.from(byId.values())
    .sort((a, b) => b.createdAt - a.createdAt)
    .slice(0, MAX_CACHED_PACKS);
  writeCachedPacks(merged);
}

function removeFromCache(id: string): void {
  const cached = readCachedPacks();
  const next = cached.filter((item) => item.id !== id);
  if (next.length !== cached.length) {
    writeCachedPacks(next);
  }
}

export function filterCommunityPacks(
  records: CommunityCarPackRecord[],
  opts?: CommunityPackQueryOptions,
): CommunityCarPackRecord[] {
  const search = opts?.search?.trim().toLowerCase() ?? '';
  const tag = opts?.tag?.trim().toLowerCase() ?? '';
  const sortBy = opts?.sortBy ?? 'newest';
  const maxItems =
    typeof opts?.limit === 'number' && Number.isFinite(opts.limit) && opts.limit > 0
      ? Math.min(Math.floor(opts.limit), MAX_CACHED_PACKS)
      : MAX_CACHED_PACKS;

  const filtered = records.filter((record) => {
    if (tag && tag !== 'all') {
      const hasTag = record.tags.some((t) => t.toLowerCase() === tag);
      if (!hasTag) return false;
    }
    if (search) {
      const slotTerms = record.slots.flatMap((slot) => [
        slot.name ?? '',
        slot.chassis,
        slot.preferredRole ?? '',
      ]);
      const haystack = [
        record.title,
        record.description,
        record.authorName,
        ...record.tags,
        ...slotTerms,
      ]
        .join(' ')
        .toLowerCase();
      if (!haystack.includes(search)) return false;
    }
    return true;
  });

  filtered.sort((a, b) => {
    if (sortBy === 'likes') {
      if (b.likes !== a.likes) return b.likes - a.likes;
      return b.createdAt - a.createdAt;
    }
    return b.createdAt - a.createdAt;
  });

  return filtered.slice(0, maxItems);
}

async function createFirestorePacksTransport(): Promise<CommunityPacksTransport | null> {
  const services = await getFirebaseServices();
  if (!services) return null;

  const { projectId, uid, firestoreRequest } = services;

  return {
    async queryPacks(opts: CommunityPackQueryOptions): Promise<CommunityCarPackRecord[]> {
      const orderField = opts.sortBy === 'likes' ? 'likes' : 'createdAt';
      const maxCount = Math.min(opts.limit ?? MAX_CACHED_PACKS, MAX_CACHED_PACKS);
      const res = await firestoreRequest('documents:runQuery', {
        method: 'POST',
        requireAuth: false,
        body: JSON.stringify({
          structuredQuery: {
            from: [{ collectionId: COLLECTION_NAME }],
            orderBy: [{ field: { fieldPath: orderField }, direction: 'DESCENDING' }],
            limit: maxCount,
          },
        }),
      });
      if (!res.ok) {
        throw new Error(`Community packs query failed (${res.status})`);
      }
      const rows = (await res.json()) as Array<{ document?: FirestoreDocument }>;
      const items: CommunityCarPackRecord[] = [];
      if (Array.isArray(rows)) {
        for (const row of rows) {
          if (!row?.document) continue;
          const docId = extractDocumentId(row.document.name);
          const clean = sanitizeCommunityPackRecord(decodeFirestoreDocument(row.document), docId);
          if (clean) items.push(clean);
        }
      }
      return items;
    },

    async createPack(record: Omit<CommunityCarPackRecord, 'id'>): Promise<string> {
      const payload = stripUndefinedDeep({
        ...record,
        authorUid: uid,
      });
      const res = await firestoreRequest(`documents/${COLLECTION_NAME}`, {
        method: 'POST',
        body: JSON.stringify(encodeFirestoreFields(payload as Record<string, unknown>)),
      });
      if (!res.ok) {
        throw new Error(`Create car pack failed (${res.status})`);
      }
      const created = (await res.json()) as FirestoreDocument;
      const id = extractDocumentId(created.name);
      if (!id) {
        throw new Error('Missing created document ID');
      }
      return id;
    },

    async deletePack(id: string): Promise<DeleteCommunityPackResult> {
      const encodedId = encodeURIComponent(id);
      const getRes = await firestoreRequest(`documents/${COLLECTION_NAME}/${encodedId}`, {
        method: 'GET',
        requireAuth: false,
      });
      if (getRes.status === 404) {
        return { ok: false, error: 'Car pack not found.' };
      }
      if (!getRes.ok) {
        return { ok: false, error: `Could not verify car pack (${getRes.status}).` };
      }

      const doc = (await getRes.json()) as FirestoreDocument;
      const decoded = decodeFirestoreDocument(doc);
      const docAuthorUid =
        typeof decoded.authorUid === 'string' ? decoded.authorUid.trim() : '';
      if (!docAuthorUid || docAuthorUid !== uid) {
        return { ok: false, error: 'You can only delete car packs you published.' };
      }

      const delRes = await firestoreRequest(`documents/${COLLECTION_NAME}/${encodedId}`, {
        method: 'DELETE',
      });
      if (delRes.status === 404) {
        return { ok: false, error: 'Car pack not found.' };
      }
      if (!delRes.ok) {
        return { ok: false, error: `Could not delete car pack (${delRes.status}).` };
      }
      return { ok: true };
    },

    async incrementLike(id: string): Promise<void> {
      const docPath = `projects/${projectId}/databases/(default)/documents/${COLLECTION_NAME}/${id}`;
      const res = await firestoreRequest('documents:commit', {
        method: 'POST',
        body: JSON.stringify({
          writes: [
            {
              transform: {
                document: docPath,
                fieldTransforms: [
                  {
                    fieldPath: 'likes',
                    increment: { integerValue: '1' },
                  },
                ],
              },
            },
          ],
        }),
      });
      if (!res.ok) {
        throw new Error(`Increment pack like failed (${res.status})`);
      }
    },
  };
}

async function resolveTransport(
  transport?: CommunityPacksTransport | null,
): Promise<CommunityPacksTransport | null> {
  if (transport !== undefined) {
    return transport;
  }
  if (getCloudAvailability() !== 'ready') {
    return null;
  }
  return createFirestorePacksTransport();
}

function getUnavailableErrorMessage(): string {
  const availability = getCloudAvailability();
  if (availability === 'unconfigured') {
    return 'Cloud community is not configured.';
  }
  return 'Cloud community is offline or not configured.';
}

export async function listCommunityPacks(
  opts: CommunityPackQueryOptions = {},
  transport?: CommunityPacksTransport | null,
): Promise<CommunityCarPackRecord[]> {
  const activeTransport = await resolveTransport(transport);
  if (!activeTransport) {
    return filterCommunityPacks(readCachedPacks(), opts);
  }

  try {
    const rawItems = await activeTransport.queryPacks(opts);
    const sanitized = rawItems
      .map((item) => sanitizeCommunityPackRecord(item))
      .filter((item): item is CommunityCarPackRecord => item !== null);
    mergeIntoCache(sanitized);
    return filterCommunityPacks(sanitized, opts);
  } catch {
    return filterCommunityPacks(readCachedPacks(), opts);
  }
}

export async function publishCommunityPack(
  input: PublishCommunityPackInput,
  transport?: CommunityPacksTransport | null,
): Promise<PublishCommunityPackResult> {
  const title = input.title.trim();
  if (title.length < 2 || title.length > 48) {
    return { ok: false, error: 'Pack title must be between 2 and 48 characters.' };
  }

  const authorName = input.authorName.trim();
  if (authorName.length < 1 || authorName.length > 24) {
    return { ok: false, error: 'Author name must be between 1 and 24 characters.' };
  }

  const slots = sanitizeCarPackSlots(input.slots);
  if (slots.length === 0) {
    return { ok: false, error: 'Car pack must contain at least one valid car slot.' };
  }

  const description = sanitizePackDescription(input.description) ?? '';
  const tags = sanitizePackTags(input.tags) ?? [];

  const activeTransport = await resolveTransport(transport);
  if (!activeTransport) {
    return { ok: false, error: getUnavailableErrorMessage() };
  }

  try {
    const services = transport === undefined ? await getFirebaseServices() : null;
    const createdAt = Date.now();
    const recordWithoutId: Omit<CommunityCarPackRecord, 'id'> = stripUndefinedDeep({
      authorUid: services?.uid ?? 'local-author',
      authorName,
      title,
      description,
      tags,
      likes: 0,
      createdAt,
      slots,
    });

    const id = await activeTransport.createPack(recordWithoutId);
    const sanitizedRecord = sanitizeCommunityPackRecord({ id, ...recordWithoutId }, id);
    if (!sanitizedRecord) {
      return { ok: false, error: 'Published car pack failed validation.' };
    }
    mergeIntoCache([sanitizedRecord]);
    return { ok: true, record: sanitizedRecord };
  } catch {
    return { ok: false, error: 'Could not publish right now. Please try again when online.' };
  }
}

export async function deleteCommunityPack(
  id: string,
  transport?: CommunityPacksTransport | null,
): Promise<DeleteCommunityPackResult> {
  const cleanId = id.trim();
  if (!cleanId) {
    return { ok: false, error: 'Missing car pack ID.' };
  }

  const activeTransport = await resolveTransport(transport);
  if (!activeTransport) {
    return { ok: false, error: getUnavailableErrorMessage() };
  }

  try {
    const result = await activeTransport.deletePack(cleanId);
    if (result.ok) {
      removeFromCache(cleanId);
    }
    return result;
  } catch {
    return { ok: false, error: 'Could not delete car pack right now. Please try again when online.' };
  }
}

export function getLikedPackIds(): string[] {
  const raw = readStorageItem(LIKED_PACKS_STORAGE_KEY);
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.filter((id): id is string => typeof id === 'string' && id.trim().length > 0);
  } catch {
    return [];
  }
}

export function isCommunityPackLiked(id: string): boolean {
  return getLikedPackIds().includes(id);
}

export async function likeCommunityPack(
  id: string,
  transport?: CommunityPacksTransport | null,
): Promise<boolean> {
  const cleanId = id.trim();
  if (!cleanId) return false;

  const liked = getLikedPackIds();
  if (liked.includes(cleanId)) {
    return false;
  }

  const activeTransport = await resolveTransport(transport);
  if (!activeTransport?.incrementLike) {
    return false;
  }

  try {
    await activeTransport.incrementLike(cleanId);
    const nextLiked = [...liked, cleanId];
    writeStorageItem(LIKED_PACKS_STORAGE_KEY, JSON.stringify(nextLiked));

    const cached = readCachedPacks();
    const idx = cached.findIndex((item) => item.id === cleanId);
    if (idx >= 0) {
      cached[idx] = { ...cached[idx], likes: cached[idx].likes + 1 };
      writeCachedPacks(cached);
    }
    return true;
  } catch {
    return false;
  }
}
