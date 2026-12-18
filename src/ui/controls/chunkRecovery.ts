export const CHUNK_RELOAD_STORAGE_KEY = 'playhouse_chunk_reload_at';
export const CHUNK_RELOAD_COOLDOWN_MS = 15_000;
const DEFAULT_RETRY_DELAY_MS = 250;
const SW_ACTIVATION_TIMEOUT_MS = 400;

export interface StorageLike {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
}

export interface ChunkRecoveryDeps {
  storage?: StorageLike | null;
  now?: () => number;
  cooldownMs?: number;
  force?: boolean;
  activateWaitingServiceWorker?: () => Promise<void>;
  reload?: () => void;
}

export interface ChunkImportDeps extends ChunkRecoveryDeps {
  retryDelayMs?: number;
  sleep?: (ms: number) => Promise<void>;
}

const CHUNK_ERROR_PATTERNS: readonly RegExp[] = [
  /error loading dynamically imported module/i,
  /failed to fetch dynamically imported module/i,
  /importing a module script failed/i,
  /loading chunk [\w-]+ failed/i,
  /loading css chunk [\w-]+ failed/i,
  /unable to preload css/i,
  /chunkloaderror/i,
];

function extractErrorMessage(error: unknown): string {
  if (typeof error === 'string') return error;
  if (error instanceof Error) {
    return `${error.name}: ${error.message}`;
  }
  if (error && typeof error === 'object' && 'message' in error) {
    const msg = (error as { message?: unknown }).message;
    if (typeof msg === 'string') return msg;
  }
  return '';
}

/**
 * Returns true when an error indicates a failed dynamic JS/CSS chunk import
 * (typically caused by a new deployment invalidating an older hashed chunk URL
 * or a transient network hiccup while fetching a lazy route/drawer).
 */
export function isChunkLoadError(error: unknown): boolean {
  const text = extractErrorMessage(error);
  if (!text) return false;
  return CHUNK_ERROR_PATTERNS.some((pattern) => pattern.test(text));
}

function getDefaultStorage(): StorageLike | null {
  try {
    if (typeof window !== 'undefined' && window.sessionStorage) {
      return window.sessionStorage;
    }
  } catch {
    // Ignore SecurityError in restricted/private storage contexts.
  }
  return null;
}

function defaultActivateWaitingServiceWorker(): Promise<void> {
  if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) {
    return Promise.resolve();
  }
  const swContainer = navigator.serviceWorker;
  if (typeof swContainer.getRegistration !== 'function') {
    return Promise.resolve();
  }

  return new Promise<void>((resolve) => {
    let settled = false;
    const finish = () => {
      if (settled) return;
      settled = true;
      resolve();
    };

    const timer =
      typeof window !== 'undefined'
        ? window.setTimeout(finish, SW_ACTIVATION_TIMEOUT_MS)
        : null;
    const clearAndFinish = () => {
      if (timer !== null && typeof window !== 'undefined') {
        window.clearTimeout(timer);
      }
      finish();
    };

    void swContainer
      .getRegistration()
      .then((registration) => {
        const waiting = registration?.waiting;
        if (!waiting) {
          clearAndFinish();
          return;
        }
        swContainer.addEventListener('controllerchange', clearAndFinish, { once: true });
        try {
          waiting.postMessage({ type: 'SKIP_WAITING' });
        } catch {
          clearAndFinish();
        }
      })
      .catch(clearAndFinish);
  });
}

function defaultReload(): void {
  if (typeof window !== 'undefined' && window.location) {
    window.location.reload();
  }
}

function defaultSleep(ms: number): Promise<void> {
  return new Promise((resolve) => {
    setTimeout(resolve, ms);
  });
}

/**
 * Triggers a single cooldown-guarded page reload to recover from stale hashed
 * module chunks after a new deployment. Signals any waiting Service Worker to
 * activate first so the reload immediately loads the matching fresh assets.
 *
 * Returns `true` if a reload was initiated, or `false` if suppressed by cooldown.
 */
export function tryChunkRecoveryReload(deps: ChunkRecoveryDeps = {}): boolean {
  const storage = deps.storage !== undefined ? deps.storage : getDefaultStorage();
  const now = deps.now ? deps.now() : Date.now();
  const cooldownMs = deps.cooldownMs ?? CHUNK_RELOAD_COOLDOWN_MS;
  const force = Boolean(deps.force);

  if (!force && storage) {
    try {
      const rawPrev = storage.getItem(CHUNK_RELOAD_STORAGE_KEY);
      if (rawPrev !== null) {
        const prev = Number(rawPrev);
        if (Number.isFinite(prev) && now - prev < cooldownMs) {
          return false;
        }
      }
    } catch {
      // Ignore storage read errors and continue with recovery.
    }
  }

  if (storage) {
    try {
      storage.setItem(CHUNK_RELOAD_STORAGE_KEY, String(now));
    } catch {
      // Ignore storage write errors.
    }
  }

  const activateSw = deps.activateWaitingServiceWorker ?? defaultActivateWaitingServiceWorker;
  const reload = deps.reload ?? defaultReload;

  void Promise.resolve()
    .then(() => activateSw())
    .catch(() => {})
    .finally(() => {
      reload();
    });

  return true;
}

/**
 * Wraps a dynamic `import()` factory with one automatic retry for transient
 * network blips and a single guarded page reload if the chunk URL has gone stale
 * after a new deployment. Non-chunk errors propagate immediately to ErrorBoundary.
 */
export async function importWithChunkRecovery<T>(
  loader: () => Promise<T>,
  deps: ChunkImportDeps = {},
): Promise<T> {
  try {
    return await loader();
  } catch (firstError) {
    if (!isChunkLoadError(firstError)) {
      throw firstError;
    }

    const delayMs = deps.retryDelayMs ?? DEFAULT_RETRY_DELAY_MS;
    if (delayMs > 0) {
      const sleep = deps.sleep ?? defaultSleep;
      await sleep(delayMs);
    }

    try {
      return await loader();
    } catch (secondError) {
      if (isChunkLoadError(secondError) && tryChunkRecoveryReload(deps)) {
        // Keep React Suspense pending while the browser reloads to avoid flashing a crash screen.
        return new Promise<T>(() => {});
      }
      throw secondError;
    }
  }
}
