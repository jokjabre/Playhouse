export interface GodotRuntimeModule {
  initFS: (paths: string[]) => Promise<unknown>;
  initConfig: (config: Record<string, unknown>) => void;
  copyToFS: (path: string, buffer: ArrayBuffer | Uint8Array) => void;
  callMain: (args: string[]) => void;
  request_quit?: () => void;
}

export interface GodotEngineInternalConfig {
  persistentPaths?: string[];
  getModuleConfig: (loadPath: string, response: Response) => Record<string, unknown>;
  getGodotConfig: (cleanup: () => void) => Record<string, unknown>;
}

export type GodotFactory = (moduleConfig: Record<string, unknown>) => Promise<GodotRuntimeModule>;

export interface GodotWebEngineInstance {
  config?: GodotEngineInternalConfig;
  rtenv?: GodotRuntimeModule | null;
  init?: (basePath?: string) => Promise<void>;
  preloadFile?: (file: string, path?: string) => Promise<void>;
  start?: (overrides?: Record<string, unknown>) => Promise<void>;
  startGame(overrides?: Record<string, unknown>): Promise<void>;
  requestQuit?: () => void;
}

export interface GodotWebEngineConstructor {
  new (config?: Record<string, unknown>): GodotWebEngineInstance;
  unload?: () => void;
}

export interface GodotProbeResult {
  available: boolean;
  scriptUrl: string;
  reason?: string;
}

export const DEFAULT_GODOT_BASE_URL = './godot/';
export const EXECUTABLE_BASENAME = 'playhouse';
const WASM_CHUNK_BYTES = 1024 * 1024;
const WASM_CHUNK_CONCURRENCY = 2;

export function normalizeGodotBaseUrl(raw?: string): string | undefined {
  if (typeof raw !== 'string') return undefined;
  const trimmed = raw.trim();
  if (trimmed.length === 0) return undefined;
  return trimmed.endsWith('/') ? trimmed : `${trimmed}/`;
}

export function resolveGodotBaseUrl(explicitBaseUrl?: string): string {
  return normalizeGodotBaseUrl(explicitBaseUrl) ?? DEFAULT_GODOT_BASE_URL;
}

/**
 * Chunked-gzip WASM prefetching is only offered by Vite's dev/preview middleware
 * (`godotGzipStaticPlugin`) to stay under Cloud Run / AI Studio response-size limits.
 * Production builds (GitHub Pages) skip the `.chunks.json` probe completely to avoid
 * an unconditional 404 round-trip on every boot.
 */
export function isChunkedWasmDevEnabled(explicit?: boolean): boolean {
  if (typeof explicit === 'boolean') return explicit;
  try {
    return Boolean((import.meta as ImportMeta & { env?: { DEV?: boolean } }).env?.DEV);
  } catch {
    return false;
  }
}

function isHtmlContentType(contentType: string | null): boolean {
  if (!contentType) return false;
  return /text\/html|application\/xhtml/i.test(contentType);
}

function isJavaScriptContentType(contentType: string | null): boolean {
  if (!contentType) return false;
  return /javascript|ecmascript/i.test(contentType);
}

function getBoundGlobalFetch(): typeof fetch | null {
  return typeof globalThis.fetch === 'function' ? globalThis.fetch.bind(globalThis) : null;
}

async function probeWithGet(scriptUrl: string, activeFetch: typeof fetch): Promise<GodotProbeResult> {
  try {
    const res = await activeFetch(scriptUrl, { method: 'GET', cache: 'no-store' });
    if (!res.ok) {
      return { available: false, scriptUrl, reason: `http-${res.status}` };
    }
    const contentType = res.headers?.get?.('content-type') ?? null;
    if (isHtmlContentType(contentType)) {
      return { available: false, scriptUrl, reason: 'spa-html-fallback' };
    }
    const text = typeof res.text === 'function' ? await res.text() : '';
    const trimmed = text.trimStart();
    if (trimmed.startsWith('<!') || trimmed.startsWith('<html') || trimmed.startsWith('<HTML')) {
      return { available: false, scriptUrl, reason: 'spa-html-fallback' };
    }
    if (trimmed.length === 0) {
      return { available: false, scriptUrl, reason: 'empty-script' };
    }
    return { available: true, scriptUrl };
  } catch {
    return { available: false, scriptUrl, reason: 'network-error' };
  }
}

/**
 * Probes `${baseUrl}playhouse.js` safely without getting fooled by Vite/SPA HTML fallbacks.
 */
export async function probeGodotWebScript(
  baseUrl?: string,
  fetchFn?: typeof fetch,
): Promise<GodotProbeResult> {
  const resolvedBase = resolveGodotBaseUrl(baseUrl);
  const scriptUrl = `${resolvedBase}${EXECUTABLE_BASENAME}.js`;
  const activeFetch = fetchFn ?? getBoundGlobalFetch();

  if (!activeFetch) {
    return { available: false, scriptUrl, reason: 'fetch-unavailable' };
  }

  try {
    const headRes = await activeFetch(scriptUrl, { method: 'HEAD', cache: 'no-store' });
    if (headRes.status === 405 || headRes.status === 501) {
      return probeWithGet(scriptUrl, activeFetch);
    }
    if (!headRes.ok) {
      return { available: false, scriptUrl, reason: `http-${headRes.status}` };
    }
    const contentType = headRes.headers?.get?.('content-type') ?? null;
    if (isHtmlContentType(contentType)) {
      return { available: false, scriptUrl, reason: 'spa-html-fallback' };
    }
    if (isJavaScriptContentType(contentType)) {
      return { available: true, scriptUrl };
    }
    // Ambiguous or missing Content-Type on HEAD — verify body with GET to avoid SPA HTML.
    return probeWithGet(scriptUrl, activeFetch);
  } catch {
    return { available: false, scriptUrl, reason: 'network-error' };
  }
}

async function decompressGzipBytes(gzipped: Uint8Array): Promise<Uint8Array> {
  if (typeof DecompressionStream !== 'function' || typeof Response !== 'function') {
    throw new Error('Browser DecompressionStream is unavailable for chunked WASM.');
  }
  const copy = new Uint8Array(gzipped.byteLength);
  copy.set(gzipped);
  const stream = new Blob([copy]).stream().pipeThrough(new DecompressionStream('gzip'));
  const buffer = await new Response(stream).arrayBuffer();
  return new Uint8Array(buffer);
}

/**
 * When the dev host exposes a chunked-gzip JSON manifest (`${wasmUrl}.chunks.json`),
 * downloads the gzipped WASM in 1 MiB `200 OK` chunks, decompresses it natively via
 * `DecompressionStream('gzip')`, and returns a ready `application/wasm` Response.
 * Returns `null` when the host does not offer the chunked-gzip endpoint.
 */
export async function prefetchChunkedGzipWasm(
  wasmUrl: string,
  fetchFn?: typeof fetch,
  onProgress?: (loadedBytes: number, totalBytes: number) => void,
): Promise<Response | null> {
  const activeFetch = fetchFn ?? getBoundGlobalFetch();
  if (!activeFetch || typeof DecompressionStream !== 'function' || typeof Response !== 'function') {
    return null;
  }

  const manifestUrl = `${wasmUrl}.chunks.json`;
  const gzUrl = `${wasmUrl}.gz`;
  let totalGzipBytes = 0;
  let chunkSize = WASM_CHUNK_BYTES;

  try {
    const manifestRes = await activeFetch(manifestUrl, { method: 'GET', cache: 'no-store' });
    const contentType = manifestRes.headers?.get?.('content-type') ?? '';
    if (!manifestRes.ok || !/json/i.test(contentType)) {
      return null;
    }
    const manifest = (await manifestRes.json()) as {
      totalBytes?: unknown;
      chunkSize?: unknown;
    };
    totalGzipBytes = Number(manifest?.totalBytes ?? 0);
    const manifestChunkSize = Number(manifest?.chunkSize ?? WASM_CHUNK_BYTES);
    if (Number.isFinite(manifestChunkSize) && manifestChunkSize >= 65536) {
      chunkSize = manifestChunkSize;
    }
    if (!Number.isFinite(totalGzipBytes) || totalGzipBytes <= 0) {
      return null;
    }
  } catch {
    return null;
  }

  const chunkCount = Math.ceil(totalGzipBytes / chunkSize);
  const chunks = new Array<Uint8Array>(chunkCount);
  let loadedBytes = 0;
  let nextChunkIdx = 0;

  const worker = async () => {
    while (nextChunkIdx < chunkCount) {
      const idx = nextChunkIdx++;
      const chunkUrl = `${gzUrl}?chunk=${idx}&size=${chunkSize}`;
      const res = await activeFetch(chunkUrl, { method: 'GET', cache: 'no-store' });
      if (!res.ok) {
        throw new Error(`Failed loading WASM chunk ${idx} (http-${res.status})`);
      }
      const bytes = new Uint8Array(await res.arrayBuffer());
      chunks[idx] = bytes;
      loadedBytes += bytes.byteLength;
      onProgress?.(loadedBytes, totalGzipBytes);
    }
  };

  const workers = Array.from({ length: Math.min(WASM_CHUNK_CONCURRENCY, chunkCount) }, () => worker());
  await Promise.all(workers);

  const combined = new Uint8Array(loadedBytes);
  let offset = 0;
  for (const part of chunks) {
    combined.set(part, offset);
    offset += part.byteLength;
  }

  const wasmBytes = await decompressGzipBytes(combined);
  const wasmCopy = new Uint8Array(wasmBytes.byteLength);
  wasmCopy.set(wasmBytes);
  return new Response(wasmCopy, {
    status: 200,
    headers: { 'content-type': 'application/wasm' },
  });
}

function isGzipMagic(bytes: Uint8Array): boolean {
  return bytes.byteLength >= 2 && bytes[0] === 0x1f && bytes[1] === 0x8b;
}

function isWasmMagic(bytes: Uint8Array): boolean {
  return (
    bytes.byteLength >= 4 &&
    bytes[0] === 0x00 &&
    bytes[1] === 0x61 &&
    bytes[2] === 0x73 &&
    bytes[3] === 0x6d
  );
}

/**
 * Fetches a static pre-compressed `${wasmUrl}.gz` artifact (e.g. on GitHub Pages where
 * Fastly skips on-the-fly compression for >10 MB files), streams download progress,
 * decompresses via `DecompressionStream('gzip')`, and returns an `application/wasm` Response.
 * Handles CDNs that transparently decompress `.gz` by checking WASM magic bytes.
 */
export async function prefetchStaticGzipWasm(
  wasmUrl: string,
  fetchFn?: typeof fetch,
  onProgress?: (loadedBytes: number, totalBytes: number) => void,
): Promise<Response | null> {
  const activeFetch = fetchFn ?? getBoundGlobalFetch();
  if (!activeFetch || typeof Response !== 'function') {
    return null;
  }

  const gzUrl = `${wasmUrl}.gz`;
  let res: Response;
  try {
    res = await activeFetch(gzUrl, { method: 'GET' });
  } catch {
    return null;
  }

  const contentType = res.headers?.get?.('content-type') ?? null;
  if (!res.ok || isHtmlContentType(contentType)) {
    return null;
  }

  const headerLength = Number(res.headers?.get?.('content-length') ?? 0);
  const totalBytes = Number.isFinite(headerLength) && headerLength > 0 ? headerLength : 0;

  let rawBytes: Uint8Array;
  if (res.body && typeof res.body.getReader === 'function') {
    const reader = res.body.getReader();
    const chunks: Uint8Array[] = [];
    let loadedBytes = 0;
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (value && value.byteLength > 0) {
        chunks.push(value);
        loadedBytes += value.byteLength;
        onProgress?.(loadedBytes, totalBytes || loadedBytes);
      }
    }
    rawBytes = new Uint8Array(loadedBytes);
    let offset = 0;
    for (const part of chunks) {
      rawBytes.set(part, offset);
      offset += part.byteLength;
    }
  } else {
    rawBytes = new Uint8Array(await res.arrayBuffer());
    onProgress?.(rawBytes.byteLength, totalBytes || rawBytes.byteLength);
  }

  let wasmBytes: Uint8Array;
  if (isGzipMagic(rawBytes)) {
    if (typeof DecompressionStream !== 'function') {
      return null;
    }
    wasmBytes = await decompressGzipBytes(rawBytes);
  } else if (isWasmMagic(rawBytes)) {
    wasmBytes = rawBytes;
  } else {
    return null;
  }

  const wasmCopy = new Uint8Array(wasmBytes.byteLength);
  wasmCopy.set(wasmBytes);
  return new Response(wasmCopy, {
    status: 200,
    headers: { 'content-type': 'application/wasm' },
  });
}

function isPckMagic(bytes: Uint8Array): boolean {
  return (
    bytes.byteLength >= 4 &&
    bytes[0] === 0x47 &&
    bytes[1] === 0x44 &&
    bytes[2] === 0x50 &&
    bytes[3] === 0x43
  );
}

async function fetchPackArrayBuffer(
  packUrl: string,
  activeFetch: typeof fetch,
  cacheMode: RequestCache,
  tryStaticGzip: boolean,
): Promise<ArrayBuffer> {
  if (tryStaticGzip) {
    try {
      const gzRes = await activeFetch(`${packUrl}.gz`, { method: 'GET', cache: cacheMode });
      const contentType = gzRes.headers?.get?.('content-type') ?? null;
      if (gzRes.ok && !isHtmlContentType(contentType)) {
        const rawBytes = new Uint8Array(await gzRes.arrayBuffer());
        if (isGzipMagic(rawBytes) && typeof DecompressionStream === 'function') {
          const decompressed = await decompressGzipBytes(rawBytes);
          const copy = new Uint8Array(decompressed.byteLength);
          copy.set(decompressed);
          return copy.buffer;
        }
        if (isPckMagic(rawBytes)) {
          const copy = new Uint8Array(rawBytes.byteLength);
          copy.set(rawBytes);
          return copy.buffer;
        }
      }
    } catch {
      // Fall back to uncompressed .pck
    }
  }

  const packRes = await activeFetch(packUrl, { method: 'GET', cache: cacheMode });
  if (!packRes.ok) {
    throw new Error(`Failed loading ${packUrl} (http-${packRes.status})`);
  }
  return packRes.arrayBuffer();
}

export interface BootPrefetchedWasmParams {
  engine: GodotWebEngineInstance;
  godotFactory: GodotFactory;
  executablePath: string;
  packUrl: string;
  virtualPackPath: string;
  prefetchedWasm: Response;
  fetchFn?: typeof fetch;
  cacheMode?: RequestCache;
  tryStaticGzipPack?: boolean;
  isDisposed: () => boolean;
}

/**
 * Boots Godot directly from an already-downloaded WASM Response and `.pck` URL via
 * `window.Godot(moduleConfig)` + `WebAssembly.instantiate`, without mutating `window.fetch`
 * (which may be a non-configurable getter-only property inside iframe sandboxes).
 */
export async function bootEngineWithPrefetchedWasm(params: BootPrefetchedWasmParams): Promise<void> {
  const {
    engine,
    godotFactory,
    executablePath,
    packUrl,
    virtualPackPath,
    prefetchedWasm,
    fetchFn,
    cacheMode = 'default',
    tryStaticGzipPack = false,
    isDisposed,
  } = params;
  const engineConfig = engine.config;
  if (!engineConfig) {
    throw new Error('Godot Engine internal config is unavailable.');
  }
  const activeFetch = fetchFn ?? getBoundGlobalFetch();
  if (!activeFetch) {
    throw new Error('Fetch API is unavailable to download Godot pack file.');
  }

  const [wasmBuffer, packBuffer] = await Promise.all([
    prefetchedWasm.arrayBuffer(),
    fetchPackArrayBuffer(packUrl, activeFetch, cacheMode, tryStaticGzipPack),
  ]);
  if (isDisposed()) return;

  let rejectInstantiate: ((err: Error) => void) | null = null;
  const instantiateFailure = new Promise<never>((_resolve, reject) => {
    rejectInstantiate = reject;
  });

  const moduleConfig = engineConfig.getModuleConfig(executablePath, prefetchedWasm);
  moduleConfig.instantiateWasm = (
    imports: WebAssembly.Imports,
    onSuccess: (instance: WebAssembly.Instance, module: WebAssembly.Module) => void,
  ) => {
    WebAssembly.instantiate(wasmBuffer, imports)
      .then((result) => {
        onSuccess(result.instance, result.module);
      })
      .catch((err) => {
        rejectInstantiate?.(err instanceof Error ? err : new Error(String(err)));
      });
    return {};
  };

  const rtenv = await Promise.race([godotFactory(moduleConfig), instantiateFailure]);
  if (isDisposed()) return;

  const persistentPaths = Array.isArray(engineConfig.persistentPaths)
    ? engineConfig.persistentPaths
    : ['/userfs'];
  await rtenv.initFS(persistentPaths);
  if (isDisposed()) return;

  engine.rtenv = rtenv;
  const godotConfig = engineConfig.getGodotConfig(() => {
    engine.rtenv = null;
  });
  rtenv.initConfig(godotConfig);
  rtenv.copyToFS(virtualPackPath, packBuffer);
  rtenv.callMain(['--main-pack', virtualPackPath]);
}

export function defaultLoadScript(src: string): Promise<void> {
  if (typeof document === 'undefined') {
    return Promise.reject(new Error('Document is unavailable to load Godot script.'));
  }

  const existing = document.querySelector<HTMLScriptElement>(
    `script[data-playhouse-godot-src="${CSS.escape ? CSS.escape(src) : src}"]`,
  );
  if (existing && existing.dataset.loaded === 'true') {
    return Promise.resolve();
  }

  return new Promise<void>((resolve, reject) => {
    const script = document.createElement('script');
    script.src = src;
    script.async = true;
    script.dataset.playhouseGodotSrc = src;
    script.onload = () => {
      script.dataset.loaded = 'true';
      resolve();
    };
    script.onerror = () => {
      script.remove();
      reject(new Error(`Failed to load Godot Web engine script at ${src}`));
    };
    document.head.appendChild(script);
  });
}
