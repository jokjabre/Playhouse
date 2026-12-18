import assert from 'node:assert/strict';
import test from 'node:test';
import {
  CHUNK_RELOAD_COOLDOWN_MS,
  CHUNK_RELOAD_STORAGE_KEY,
  importWithChunkRecovery,
  isChunkLoadError,
  tryChunkRecoveryReload,
  type StorageLike,
} from './chunkRecovery';

function createMemoryStorage(): StorageLike {
  const map = new Map<string, string>();
  return {
    getItem: (key) => map.get(key) ?? null,
    setItem: (key, value) => {
      map.set(key, value);
    },
  };
}

test('isChunkLoadError detects dynamic import and chunk load errors across browsers', () => {
  assert.equal(
    isChunkLoadError(
      new TypeError(
        'error loading dynamically imported module: https://jokjabre.github.io/Playhouse/assets/QuickDrawer-B0I7DfDw.js',
      ),
    ),
    true,
  );
  assert.equal(
    isChunkLoadError(new TypeError('Failed to fetch dynamically imported module: /assets/Foo.js')),
    true,
  );
  assert.equal(isChunkLoadError(new TypeError('Importing a module script failed.')), true);
  assert.equal(isChunkLoadError(new Error('Unable to preload CSS for assets/index.css')), true);
  assert.equal(isChunkLoadError(new Error('Normal application logic error')), false);
  assert.equal(isChunkLoadError(null), false);
});

test('tryChunkRecoveryReload activates waiting SW, reloads once, and suppresses loops within cooldown', async () => {
  const storage = createMemoryStorage();
  let swActivated = 0;
  let reloadCalls = 0;
  let currentNow = 100_000;

  const first = tryChunkRecoveryReload({
    storage,
    now: () => currentNow,
    activateWaitingServiceWorker: async () => {
      swActivated += 1;
    },
    reload: () => {
      reloadCalls += 1;
    },
  });

  assert.equal(first, true);
  assert.equal(storage.getItem(CHUNK_RELOAD_STORAGE_KEY), '100000');

  // Wait a microtask tick for promise chain to resolve
  await new Promise((r) => setTimeout(r, 10));
  assert.equal(swActivated, 1);
  assert.equal(reloadCalls, 1);

  // Within cooldown: must NOT reload again
  currentNow += CHUNK_RELOAD_COOLDOWN_MS - 1;
  const second = tryChunkRecoveryReload({
    storage,
    now: () => currentNow,
    activateWaitingServiceWorker: async () => {
      swActivated += 1;
    },
    reload: () => {
      reloadCalls += 1;
    },
  });
  assert.equal(second, false);

  // Explicit force bypasses cooldown (e.g., user clicks Reload App button)
  const forced = tryChunkRecoveryReload({
    storage,
    now: () => currentNow,
    force: true,
    activateWaitingServiceWorker: async () => {
      swActivated += 1;
    },
    reload: () => {
      reloadCalls += 1;
    },
  });
  assert.equal(forced, true);
  await new Promise((r) => setTimeout(r, 10));
  assert.equal(swActivated, 2);
  assert.equal(reloadCalls, 2);
});

test('importWithChunkRecovery retries once on transient chunk error and succeeds', async () => {
  let attempts = 0;
  const result = await importWithChunkRecovery(
    async () => {
      attempts += 1;
      if (attempts === 1) {
        throw new TypeError('error loading dynamically imported module: /assets/StudioDrawer.js');
      }
      return { default: 'StudioDrawer' };
    },
    { retryDelayMs: 0 },
  );

  assert.equal(attempts, 2);
  assert.deepEqual(result, { default: 'StudioDrawer' });
});

test('importWithChunkRecovery rethrows non-chunk errors immediately without retrying or reloading', async () => {
  let attempts = 0;
  let reloaded = false;

  await assert.rejects(
    importWithChunkRecovery(
      async () => {
        attempts += 1;
        throw new RangeError('Unexpected runtime bug');
      },
      {
        storage: createMemoryStorage(),
        retryDelayMs: 0,
        reload: () => {
          reloaded = true;
        },
      },
    ),
    /Unexpected runtime bug/,
  );

  assert.equal(attempts, 1);
  assert.equal(reloaded, false);
});

test('importWithChunkRecovery triggers guarded reload on persistent stale chunk and rethrows if already reloaded', async () => {
  const storage = createMemoryStorage();
  let reloadCount = 0;
  const staleError = new TypeError(
    'error loading dynamically imported module: https://jokjabre.github.io/Playhouse/assets/QuickDrawer-B0I7DfDw.js',
  );

  // First failure after retry triggers guarded reload (and keeps Suspense pending)
  const pending = importWithChunkRecovery(
    async () => {
      throw staleError;
    },
    {
      storage,
      now: () => 50_000,
      retryDelayMs: 0,
      activateWaitingServiceWorker: async () => {},
      reload: () => {
        reloadCount += 1;
      },
    },
  );

  await new Promise((r) => setTimeout(r, 15));
  assert.equal(reloadCount, 1);
  void pending;

  // Second failure within cooldown rethrows cleanly to ErrorBoundary instead of looping
  await assert.rejects(
    importWithChunkRecovery(
      async () => {
        throw staleError;
      },
      {
        storage,
        now: () => 51_000,
        retryDelayMs: 0,
        activateWaitingServiceWorker: async () => {},
        reload: () => {
          reloadCount += 1;
        },
      },
    ),
    /error loading dynamically imported module/,
  );
  assert.equal(reloadCount, 1);
});
