import assert from 'node:assert/strict';
import test from 'node:test';
import type { CommunityShowRecord, ShowPreset } from '../types';
import { getFactoryShowPreset } from '../storage/showPresets';
import {
  clearCommunityLocalCache,
  getCommunityShowById,
  likeCommunityShow,
  listCommunityShows,
  publishCommunityShow,
  type CommunityTransport,
} from './communityPresets';

function makeMockRecord(overrides: Partial<CommunityShowRecord> = {}): CommunityShowRecord {
  const basePreset = getFactoryShowPreset();
  return {
    id: overrides.id ?? 'show-1',
    authorUid: overrides.authorUid ?? 'uid-1',
    authorName: overrides.authorName ?? 'ParentOne',
    title: overrides.title ?? 'Sunset Police Parade',
    description: overrides.description ?? 'Flashing patrol cars at sunset',
    tags: overrides.tags ?? ['police', 'sunset'],
    featured: overrides.featured ?? false,
    likes: overrides.likes ?? 5,
    createdAt: overrides.createdAt ?? 1_700_000_000_000,
    preset: overrides.preset ?? {
      ...basePreset,
      name: overrides.title ?? 'Sunset Police Parade',
      fleetId: 'police-chase',
      lightingMode: 'sunset',
    },
  };
}

function createInMemoryTransport(initial: CommunityShowRecord[] = []): CommunityTransport & {
  records: CommunityShowRecord[];
} {
  const records = initial.map((r) => ({ ...r }));
  let seq = records.length;

  return {
    records,
    async queryShows() {
      return records.map((r) => ({ ...r }));
    },
    async fetchShow(id: string) {
      const found = records.find((r) => r.id === id);
      return found ? { ...found } : null;
    },
    async createShow(record) {
      seq += 1;
      const id = `mock-show-${seq}`;
      records.push({ id, ...record });
      return id;
    },
    async incrementLike(id: string) {
      const found = records.find((r) => r.id === id);
      if (found) found.likes += 1;
    },
  };
}

test('publishCommunityShow rejects invalid titles/authors and sanitizes ShowPreset & tags', async () => {
  clearCommunityLocalCache();
  const transport = createInMemoryTransport();
  const dirtyPreset = {
    ...getFactoryShowPreset(),
    carCount: 99,
    simSpeed: 9.9,
    lightingMode: 'invalid-mode',
  } as unknown as ShowPreset;

  const emptyTitle = await publishCommunityShow(
    { preset: dirtyPreset, authorName: 'Dad', title: '   ' },
    transport,
  );
  assert.ok('error' in emptyTitle);

  const shortTitle = await publishCommunityShow(
    { preset: dirtyPreset, authorName: 'Dad', title: 'A' },
    transport,
  );
  assert.ok('error' in shortTitle);

  const emptyAuthor = await publishCommunityShow(
    { preset: dirtyPreset, authorName: '  ', title: 'Valid Title' },
    transport,
  );
  assert.ok('error' in emptyAuthor);

  const okResult = await publishCommunityShow(
    {
      preset: dirtyPreset,
      authorName: '  SuperDad  ',
      title: '  Ocean Stunts  ',
      description: 'Fun jumps',
      tags: ['Police', 'SUNSET', 'police', 'stunts', 'night', 'extra-ignored'],
    },
    transport,
  );
  assert.ok('id' in okResult);
  assert.equal(transport.records.length, 1);

  const saved = transport.records[0];
  assert.equal(saved.title, 'Ocean Stunts');
  assert.equal(saved.authorName, 'SuperDad');
  assert.deepEqual(saved.tags, ['police', 'sunset', 'stunts', 'night']);
  assert.equal(saved.preset.carCount, 16);
  assert.equal(saved.preset.simSpeed, 1.4);
  assert.equal(saved.preset.lightingMode, 'day');
});

test('listCommunityShows filters by search, tag, featuredOnly, and sortBy cleanly', async () => {
  clearCommunityLocalCache();
  const base = getFactoryShowPreset();
  const transport = createInMemoryTransport([
    makeMockRecord({
      id: 'a',
      title: 'Police Sunset Chase',
      tags: ['police', 'sunset'],
      featured: true,
      likes: 12,
      createdAt: 1000,
      preset: { ...base, fleetId: 'police-chase', lightingMode: 'sunset' },
    }),
    makeMockRecord({
      id: 'b',
      title: 'One-by-One Fire Run',
      tags: ['fire', 'one-by-one'],
      featured: false,
      likes: 25,
      createdAt: 2000,
      preset: { ...base, fleetId: 'fire-rescue', startMode: 'show', lightingMode: 'day' },
    }),
    makeMockRecord({
      id: 'c',
      title: 'Midnight Monster Splash',
      tags: ['night', 'stunts'],
      featured: true,
      likes: 4,
      createdAt: 3000,
      preset: { ...base, fleetId: 'muscle-monster', lightingMode: 'night' },
    }),
  ]);

  const bySearch = await listCommunityShows({ search: 'fire' }, transport);
  assert.equal(bySearch.fromCache, false);
  assert.deepEqual(
    bySearch.items.map((i) => i.id),
    ['b'],
  );

  const byTag = await listCommunityShows({ tag: 'police' }, transport);
  assert.deepEqual(
    byTag.items.map((i) => i.id),
    ['a'],
  );

  const featuredByLikes = await listCommunityShows(
    { featuredOnly: true, sortBy: 'likes' },
    transport,
  );
  assert.deepEqual(
    featuredByLikes.items.map((i) => i.id),
    ['a', 'c'],
  );
});

test('getCommunityShowById returns sanitized preset and null for missing IDs', async () => {
  clearCommunityLocalCache();
  const dirtyRecord = makeMockRecord({
    id: 'dirty-1',
    preset: {
      ...getFactoryShowPreset(),
      carCount: 0,
      simSpeed: 0.01,
    },
  });
  const transport = createInMemoryTransport([dirtyRecord]);

  const found = await getCommunityShowById('dirty-1', transport);
  assert.ok(found);
  assert.equal(found.preset.carCount, 1);
  assert.equal(found.preset.simSpeed, 0.35);

  const missing = await getCommunityShowById('does-not-exist', transport);
  assert.equal(missing, null);
});

test('offline fallback returns cached records when transport throws or is null and deduplicates likes', async () => {
  clearCommunityLocalCache();
  const onlineTransport = createInMemoryTransport([
    makeMockRecord({ id: 'cached-1', title: 'Cached Police Show', tags: ['police'], likes: 3 }),
    makeMockRecord({
      id: 'cached-2',
      title: 'Cached Beach Day',
      description: 'Sunny ocean parade',
      tags: ['day'],
      likes: 1,
      preset: { ...getFactoryShowPreset(), fleetId: 'rainbow', lightingMode: 'day' },
    }),
  ]);

  // Populate cache while online
  const first = await listCommunityShows({}, onlineTransport);
  assert.equal(first.fromCache, false);
  assert.equal(first.items.length, 2);

  // Transport throws -> seamlessly returns cache
  const throwingTransport: CommunityTransport = {
    async queryShows() {
      throw new Error('offline');
    },
    async fetchShow() {
      throw new Error('offline');
    },
    async createShow() {
      throw new Error('offline');
    },
    async incrementLike() {
      throw new Error('offline');
    },
  };

  const offlineFromThrow = await listCommunityShows({ search: 'police' }, throwingTransport);
  assert.equal(offlineFromThrow.fromCache, true);
  assert.deepEqual(
    offlineFromThrow.items.map((i) => i.id),
    ['cached-1'],
  );

  // Transport null -> seamlessly returns cache
  const offlineFromNull = await listCommunityShows({}, null);
  assert.equal(offlineFromNull.fromCache, true);
  assert.equal(offlineFromNull.items.length, 2);

  const cachedById = await getCommunityShowById('cached-2', null);
  assert.ok(cachedById);
  assert.equal(cachedById.title, 'Cached Beach Day');

  // Like deduplication
  const firstLike = await likeCommunityShow('cached-1', onlineTransport);
  const secondLike = await likeCommunityShow('cached-1', onlineTransport);
  assert.equal(firstLike, true);
  assert.equal(secondLike, false);
  assert.equal(onlineTransport.records[0].likes, 4);
});
