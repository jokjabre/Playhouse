import {
  getEventMeta,
  getFinaleMeta,
  getFleetMeta,
  getLookThemeMeta,
  getPhysicsProfileMeta,
  getStageMeta,
  getTrackStyleMeta,
  resolveScene,
  sanitizeScene,
} from '../storage';
import type { CommunityQueryOptions, CommunitySceneRecord, Scene } from '../types';
import { getFirebaseServices } from './firebaseClient';
import {
  decodeFirestoreDocument,
  encodeFirestoreFields,
  extractDocumentId,
  type FirestoreDocument,
} from './firestoreRest';

export const COMMUNITY_CACHE_STORAGE_KEY = 'playhouse-community-cache-v5';
export const LIKED_SCENES_STORAGE_KEY = 'playhouse-liked-scenes-v5';
const MAX_CACHED_SCENES = 60;
const COLLECTION_NAME = 'community_scenes';

export interface CommunityTransport {
  queryScenes(opts: CommunityQueryOptions): Promise<CommunitySceneRecord[]>;
  fetchScene(id: string): Promise<CommunitySceneRecord | null>;
  createScene(record: Omit<CommunitySceneRecord, 'id'>): Promise<string>;
  incrementLike(id: string): Promise<void>;
}

export interface PublishCommunitySceneInput {
  scene: Scene;
  authorName: string;
  title: string;
  description?: string;
  tags?: string[];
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

export function clearCommunityLocalCache(): void {
  memoryStorage.delete(COMMUNITY_CACHE_STORAGE_KEY);
  memoryStorage.delete(LIKED_SCENES_STORAGE_KEY);
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      globalThis.localStorage.removeItem(COMMUNITY_CACHE_STORAGE_KEY);
      globalThis.localStorage.removeItem(LIKED_SCENES_STORAGE_KEY);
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

function sanitizeTags(rawTags?: unknown): string[] {
  if (!Array.isArray(rawTags)) return [];
  const seen = new Set<string>();
  const clean: string[] = [];
  for (const item of rawTags) {
    if (typeof item !== 'string') continue;
    const normalized = item.trim().toLowerCase().slice(0, 24);
    if (!normalized || seen.has(normalized)) continue;
    seen.add(normalized);
    clean.push(normalized);
    if (clean.length >= 6) break;
  }
  return clean;
}

function sanitizeCommunityRecord(raw: unknown, fallbackId?: string): CommunitySceneRecord | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const id =
    typeof obj.id === 'string' && obj.id.trim().length > 0 ? obj.id.trim() : (fallbackId ?? '');
  if (!id) return null;

  const title =
    typeof obj.title === 'string' && obj.title.trim().length > 0
      ? obj.title.trim().slice(0, 48)
      : 'Untitled Scene';
  const authorName =
    typeof obj.authorName === 'string' && obj.authorName.trim().length > 0
      ? obj.authorName.trim().slice(0, 24)
      : 'Anonymous';
  const authorUid = typeof obj.authorUid === 'string' ? obj.authorUid.trim().slice(0, 128) : '';
  const description =
    typeof obj.description === 'string' ? obj.description.trim().slice(0, 140) : '';
  const tags = sanitizeTags(obj.tags);
  const featured = Boolean(obj.featured);
  const likes =
    typeof obj.likes === 'number' && Number.isFinite(obj.likes) && obj.likes >= 0
      ? Math.floor(obj.likes)
      : 0;
  const createdAt =
    typeof obj.createdAt === 'number' && Number.isFinite(obj.createdAt)
      ? Math.floor(obj.createdAt)
      : Date.now();

  const rawScene =
    obj.scene && typeof obj.scene === 'object' ? (obj.scene as Partial<Scene>) : undefined;
  const scene = sanitizeScene({
    ...(rawScene ?? {}),
    id: rawScene?.id && rawScene.id.trim().length > 0 ? rawScene.id : `community-${id}`,
    name: title,
    description,
    builtIn: false,
    tags,
  });

  return {
    id,
    authorUid,
    authorName,
    title,
    description,
    tags,
    featured,
    likes,
    createdAt,
    scene,
  };
}

function readCachedScenes(): CommunitySceneRecord[] {
  const raw = readStorageItem(COMMUNITY_CACHE_STORAGE_KEY);
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    const results: CommunitySceneRecord[] = [];
    for (const entry of parsed) {
      const clean = sanitizeCommunityRecord(entry);
      if (clean) results.push(clean);
      if (results.length >= MAX_CACHED_SCENES) break;
    }
    return results;
  } catch {
    return [];
  }
}

function writeCachedScenes(records: CommunitySceneRecord[]): void {
  const trimmed = records.slice(0, MAX_CACHED_SCENES);
  writeStorageItem(COMMUNITY_CACHE_STORAGE_KEY, JSON.stringify(trimmed));
}

function mergeIntoCache(incoming: CommunitySceneRecord[]): void {
  if (incoming.length === 0) return;
  const byId = new Map<string, CommunitySceneRecord>();
  for (const existing of readCachedScenes()) {
    byId.set(existing.id, existing);
  }
  for (const item of incoming) {
    byId.set(item.id, item);
  }
  const merged = Array.from(byId.values())
    .sort((a, b) => b.createdAt - a.createdAt)
    .slice(0, MAX_CACHED_SCENES);
  writeCachedScenes(merged);
}

function collectCatalogTagsForScene(scene: Scene): Set<string> {
  const resolved = resolveScene(scene);
  const tags = new Set<string>();

  for (const t of resolved.tags) tags.add(t.toLowerCase());
  tags.add(resolved.lightingMode);
  tags.add(resolved.stage.id);
  tags.add(resolved.event.id);
  tags.add(resolved.finale.id);
  tags.add(resolved.track.id);
  tags.add(resolved.track.style);
  tags.add(resolved.fleetId);

  const stageMeta = getStageMeta(resolved.stage.id);
  stageMeta?.tags.forEach((t) => tags.add(t.toLowerCase()));
  stageMeta?.capabilities.forEach((c) => tags.add(c.toLowerCase()));

  const eventMeta = getEventMeta(resolved.event.id);
  eventMeta?.tags.forEach((t) => tags.add(t.toLowerCase()));

  const finaleMeta = getFinaleMeta(resolved.finale.id);
  finaleMeta?.traits.forEach((t) => tags.add(t.toLowerCase()));
  if (finaleMeta?.nativeCapability) {
    tags.add(finaleMeta.nativeCapability.toLowerCase());
  }

  const fleetMeta = getFleetMeta(resolved.fleetId);
  fleetMeta?.tags.forEach((t) => tags.add(t.toLowerCase()));

  const styleMeta = getTrackStyleMeta(resolved.track.style);
  styleMeta?.traits.forEach((t) => tags.add(t.toLowerCase()));

  const lookMeta = getLookThemeMeta(resolved.lookThemeId);
  lookMeta?.tags.forEach((t) => tags.add(t.toLowerCase()));

  const physicsMeta = getPhysicsProfileMeta(resolved.physicsProfileId);
  physicsMeta?.tags.forEach((t) => tags.add(t.toLowerCase()));

  return tags;
}

function matchesCommunityTag(record: CommunitySceneRecord, rawTag: string): boolean {
  const tag = rawTag.trim().toLowerCase();
  if (!tag || tag === 'all') return true;
  if (record.tags.some((t) => t.toLowerCase() === tag)) return true;

  const catalogTags = collectCatalogTagsForScene(record.scene);
  if (catalogTags.has(tag)) return true;
  if (tag === 'sunset-night') {
    return catalogTags.has('sunset') || catalogTags.has('night');
  }
  if (tag === 'water') {
    return catalogTags.has('water-splash') || catalogTags.has('open-water');
  }
  return false;
}

export function filterCommunityScenes(
  records: CommunitySceneRecord[],
  opts?: CommunityQueryOptions,
): CommunitySceneRecord[] {
  const search = opts?.search?.trim().toLowerCase() ?? '';
  const tag = opts?.tag?.trim().toLowerCase() ?? '';
  const featuredOnly = Boolean(opts?.featuredOnly);
  const sortBy = opts?.sortBy ?? 'newest';
  const maxItems =
    typeof opts?.limit === 'number' && Number.isFinite(opts.limit) && opts.limit > 0
      ? Math.min(Math.floor(opts.limit), MAX_CACHED_SCENES)
      : MAX_CACHED_SCENES;

  const filtered = records.filter((record) => {
    if (featuredOnly && !record.featured) return false;
    if (tag && !matchesCommunityTag(record, tag)) return false;
    if (search) {
      const resolved = resolveScene(record.scene);
      const haystack = [
        record.title,
        record.description,
        record.authorName,
        resolved.stage.id,
        resolved.event.id,
        resolved.finale.id,
        resolved.fleetId,
        resolved.lightingMode,
        resolved.track.id,
        resolved.track.style,
        ...record.tags,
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

async function createFirestoreCommunityTransport(): Promise<CommunityTransport | null> {
  const services = await getFirebaseServices();
  if (!services) return null;

  const { projectId, uid, firestoreRequest } = services;

  return {
    async queryScenes(opts: CommunityQueryOptions): Promise<CommunitySceneRecord[]> {
      const orderField = opts.sortBy === 'likes' ? 'likes' : 'createdAt';
      const maxCount = Math.min(opts.limit ?? MAX_CACHED_SCENES, MAX_CACHED_SCENES);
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
        throw new Error(`Community query failed (${res.status})`);
      }
      const rows = (await res.json()) as Array<{ document?: FirestoreDocument }>;
      const items: CommunitySceneRecord[] = [];
      if (Array.isArray(rows)) {
        for (const row of rows) {
          if (!row?.document) continue;
          const docId = extractDocumentId(row.document.name);
          const clean = sanitizeCommunityRecord(decodeFirestoreDocument(row.document), docId);
          if (clean) items.push(clean);
        }
      }
      return items;
    },

    async fetchScene(id: string): Promise<CommunitySceneRecord | null> {
      const res = await firestoreRequest(
        `documents/${COLLECTION_NAME}/${encodeURIComponent(id)}`,
        { method: 'GET', requireAuth: false },
      );
      if (res.status === 404) return null;
      if (!res.ok) {
        throw new Error(`Fetch scene failed (${res.status})`);
      }
      const doc = (await res.json()) as FirestoreDocument;
      return sanitizeCommunityRecord(decodeFirestoreDocument(doc), extractDocumentId(doc.name) || id);
    },

    async createScene(record: Omit<CommunitySceneRecord, 'id'>): Promise<string> {
      const payload = stripUndefinedDeep({
        ...record,
        authorUid: uid,
      });
      const res = await firestoreRequest(`documents/${COLLECTION_NAME}`, {
        method: 'POST',
        body: JSON.stringify(encodeFirestoreFields(payload as Record<string, unknown>)),
      });
      if (!res.ok) {
        throw new Error(`Create scene failed (${res.status})`);
      }
      const created = (await res.json()) as FirestoreDocument;
      const id = extractDocumentId(created.name);
      if (!id) {
        throw new Error('Missing created document ID');
      }
      return id;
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
        throw new Error(`Increment like failed (${res.status})`);
      }
    },
  };
}

async function resolveTransport(
  transport?: CommunityTransport | null,
): Promise<CommunityTransport | null> {
  if (transport !== undefined) {
    return transport;
  }
  return createFirestoreCommunityTransport();
}

export async function listCommunityScenes(
  opts: CommunityQueryOptions = {},
  transport?: CommunityTransport | null,
): Promise<{ items: CommunitySceneRecord[]; fromCache: boolean }> {
  const activeTransport = await resolveTransport(transport);
  if (!activeTransport) {
    return {
      items: filterCommunityScenes(readCachedScenes(), opts),
      fromCache: true,
    };
  }

  try {
    const rawItems = await activeTransport.queryScenes(opts);
    const sanitized = rawItems
      .map((item) => sanitizeCommunityRecord(item))
      .filter((item): item is CommunitySceneRecord => item !== null);
    mergeIntoCache(sanitized);
    return {
      items: filterCommunityScenes(sanitized, opts),
      fromCache: false,
    };
  } catch {
    return {
      items: filterCommunityScenes(readCachedScenes(), opts),
      fromCache: true,
    };
  }
}

export async function getCommunitySceneById(
  id: string,
  transport?: CommunityTransport | null,
): Promise<CommunitySceneRecord | null> {
  const cleanId = id.trim();
  if (!cleanId) return null;

  const activeTransport = await resolveTransport(transport);
  if (activeTransport) {
    try {
      const remote = await activeTransport.fetchScene(cleanId);
      if (remote) {
        const sanitized = sanitizeCommunityRecord(remote, cleanId);
        if (sanitized) {
          mergeIntoCache([sanitized]);
          return sanitized;
        }
      }
      return null;
    } catch {
      // Fall through to offline cache on network/transport failure.
    }
  }

  const cached = readCachedScenes().find((entry) => entry.id === cleanId);
  return cached ? sanitizeCommunityRecord(cached, cleanId) : null;
}

export async function publishCommunityScene(
  input: PublishCommunitySceneInput,
  transport?: CommunityTransport | null,
): Promise<{ id: string } | { error: string }> {
  const title = input.title.trim();
  if (title.length < 2 || title.length > 48) {
    return { error: 'Scene title must be between 2 and 48 characters.' };
  }

  const authorName = input.authorName.trim();
  if (authorName.length < 1 || authorName.length > 24) {
    return { error: 'Author name must be between 1 and 24 characters.' };
  }

  const description = (input.description ?? '').trim().slice(0, 140);
  const tags = sanitizeTags(input.tags);
  const createdAt = Date.now();
  const sanitizedScene = sanitizeScene({
    ...input.scene,
    name: title,
    description,
    tags,
    builtIn: false,
    createdAt,
  });

  const activeTransport = await resolveTransport(transport);
  if (!activeTransport) {
    return { error: 'Cloud community is offline or not configured.' };
  }

  try {
    const services = transport === undefined ? await getFirebaseServices() : null;
    const recordWithoutId: Omit<CommunitySceneRecord, 'id'> = stripUndefinedDeep({
      authorUid: services?.uid ?? 'local-author',
      authorName,
      title,
      description,
      tags,
      featured: false,
      likes: 0,
      createdAt,
      scene: sanitizedScene,
    });

    const id = await activeTransport.createScene(recordWithoutId);
    mergeIntoCache([{ id, ...recordWithoutId }]);
    return { id };
  } catch {
    return { error: 'Could not publish right now. Please try again when online.' };
  }
}

export function getLikedSceneIds(): string[] {
  const raw = readStorageItem(LIKED_SCENES_STORAGE_KEY);
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.filter((id): id is string => typeof id === 'string' && id.trim().length > 0);
  } catch {
    return [];
  }
}

export function isCommunitySceneLiked(id: string): boolean {
  return getLikedSceneIds().includes(id);
}

export async function likeCommunityScene(
  id: string,
  transport?: CommunityTransport | null,
): Promise<boolean> {
  const cleanId = id.trim();
  if (!cleanId) return false;

  const liked = getLikedSceneIds();
  if (liked.includes(cleanId)) {
    return false;
  }

  const activeTransport = await resolveTransport(transport);
  if (!activeTransport) {
    return false;
  }

  try {
    await activeTransport.incrementLike(cleanId);
    const nextLiked = [...liked, cleanId];
    writeStorageItem(LIKED_SCENES_STORAGE_KEY, JSON.stringify(nextLiked));

    const cached = readCachedScenes();
    const idx = cached.findIndex((item) => item.id === cleanId);
    if (idx >= 0) {
      cached[idx] = { ...cached[idx], likes: cached[idx].likes + 1 };
      writeCachedScenes(cached);
    }
    return true;
  } catch {
    return false;
  }
}
