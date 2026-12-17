import type {
  CameraMode,
  CarCustomization,
  CustomCameraRig,
  DriveMode,
  LightingMode,
  PhysicsConfig,
  QualityMode,
  ShowPreset,
  SirenMode,
  SoundPackId,
} from '../types';

export type GodotBridgeMode = 'loading' | 'godot' | 'error' | 'disposed';

export type GodotLoadPhase = 'probing' | 'loading' | 'ready' | 'error';

export interface GodotLoadProgress {
  phase: GodotLoadPhase;
  loadedBytes: number;
  totalBytes: number;
  percent: number;
  message: string;
}

export interface GodotReadyPayload {
  engine: 'godot';
  version?: string;
  embedded?: boolean;
  renderer?: string;
  activePresetId?: string;
  activePresetName?: string;
}

export interface GodotStateChangedPayload {
  activePresetId?: string;
  activePresetName?: string;
  paused?: boolean;
  cameraMode?: CameraMode | string;
  lightingMode?: LightingMode | string;
  sirenMode?: SirenMode | string;
  soundPack?: SoundPackId | string;
  qualityMode?: QualityMode | string;
  driveMode?: DriveMode | string;
  emergencyLightsEnabled?: boolean;
  simSpeed?: number;
  muted?: boolean;
  embedded?: boolean;
  trackShuffleCount?: number;
  sirenPulseAt?: number;
}

export interface GodotDiagnosticsPayload {
  fps: number;
  drawCalls: number;
  triangles: number;
  canvasWidth: number;
  canvasHeight: number;
}

export interface GodotRoundFinishedPayload {
  presetId?: string;
  presetName?: string;
  elapsedSec?: number;
  winnerName?: string;
  courseId?: string;
  courseName?: string;
  playerRank?: number;
  totalRacers?: number;
  playerFinishTime?: number;
  personalBestTime?: number | null;
  isNewBest?: boolean;
  topSpeedKmh?: number;
  peakGForce?: number;
  standings?: Array<{
    id: string;
    name: string;
    isPlayer: boolean;
    paintHex: string;
    finished: boolean;
    finishTime: number;
    progress: number;
    topSpeedKmh: number;
  }>;
}

export type GodotEventType = 'ready' | 'stateChanged' | 'diagnostics' | 'roundFinished';

export type GodotEvent =
  | { type: 'ready'; payload: GodotReadyPayload }
  | { type: 'stateChanged'; payload: GodotStateChangedPayload }
  | { type: 'diagnostics'; payload: GodotDiagnosticsPayload }
  | { type: 'roundFinished'; payload: GodotRoundFinishedPayload };

export type GodotEventListener = (event: GodotEvent) => void;

/**
 * Exact JS -> Godot contract exposed on `window.PlayhouseGodot` by `tv-godot/src/web/web_bridge.gd`.
 */
export interface PlayhouseGodotWindowApi {
  loadPreset(presetJson: string): void;
  setPaused(paused: boolean): void;
  nextShow(): void;
  shuffleTrack(): void;
  setCameraMode(mode: string): void;
  setCustomCamera(rigJson: string): void;
  setLightingMode(mode: string): void;
  setSirenMode(mode: string, lightsEnabled: boolean): void;
  pulseSiren(): void;
  setSimSpeed(speed: number): void;
  setSoundPack(packId: string): void;
  loadWavClip(packId: string, clipKey: string, base64Wav: string): void;
  setQualityMode(quality: string): void;
  setMuted(muted: boolean): void;
  setEmbeddedMode(embedded: boolean): void;
  setDriveMode?(mode: string): void;
  setDriveInput?(steer: number, throttle: number, brake: boolean, airPitch: number): void;
  setPhysicsConfig?(physicsJson: string): void;
  setAutoVariety?(enabled: boolean): void;
  setPlayerCar?(carJson: string | null): void;
  nudgePack?(kind: string): void;
  setCameraPointer?(orbitAngle: number, zoomOffset: number): void;
}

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

export interface GodotBridgeWindowLike {
  PlayhouseGodot?: PlayhouseGodotWindowApi;
  onPlayhouseGodotEvent?: (type: string, payloadJson?: string | Record<string, unknown>) => void;
  Engine?: GodotWebEngineConstructor;
  Godot?: GodotFactory;
}

export interface GodotCanvasLike {
  width: number;
  height: number;
}

export interface GodotProbeResult {
  available: boolean;
  scriptUrl: string;
  reason?: string;
}

export interface GodotResolvedProbeResult extends GodotProbeResult {
  baseUrl: string;
}

export interface GodotBridgeDeps {
  fetchFn?: typeof fetch;
  windowObj?: GodotBridgeWindowLike;
  loadScript?: (src: string) => Promise<void>;
  envBaseUrl?: string;
}

export interface LoadGodotEngineOptions {
  baseUrl?: string;
  embeddedMode?: boolean;
  onProgress?: (progress: GodotLoadProgress) => void;
  deps?: GodotBridgeDeps;
}

export interface GodotBridgeClient {
  readonly mode: GodotBridgeMode;
  readonly isReady: boolean;
  readonly baseUrl: string;
  readonly errorMessage: string | null;
  loadPreset(preset: ShowPreset | string): void;
  setPaused(paused: boolean): void;
  nextShow(): void;
  shuffleTrack(): void;
  setCameraMode(mode: CameraMode | string): void;
  setCustomCamera(rig: CustomCameraRig | string): void;
  setLightingMode(mode: LightingMode | string): void;
  setSirenMode(mode: SirenMode | string, lightsEnabled: boolean): void;
  pulseSiren(): void;
  setSimSpeed(speed: number): void;
  setSoundPack(packId: SoundPackId | string): void;
  loadWavClip(packId: SoundPackId | string, clipKey: string, base64Wav: string): void;
  setQualityMode(quality: QualityMode | string): void;
  setMuted(muted: boolean): void;
  setEmbeddedMode(embedded: boolean): void;
  setDriveMode(mode: DriveMode | string): void;
  setDriveInput(steer: number, throttle: number, brake: boolean, airPitch: number): void;
  setPhysicsConfig(physics: Partial<PhysicsConfig> | string): void;
  setAutoVariety(enabled: boolean): void;
  setPlayerCar(car: CarCustomization | string | null): void;
  nudgePack(kind: 'drop' | 'rail-kick' | 'speed-pulse'): void;
  setCameraPointer(orbitAngle: number, zoomOffset: number): void;
  subscribeEvents(listener: GodotEventListener): () => void;
  getQueuedCommandCount(): number;
  dispose(): void;
}

type QueuedCommand =
  | { method: 'loadPreset'; args: [string] }
  | { method: 'setPaused'; args: [boolean] }
  | { method: 'nextShow'; args: [] }
  | { method: 'shuffleTrack'; args: [] }
  | { method: 'setCameraMode'; args: [string] }
  | { method: 'setCustomCamera'; args: [string] }
  | { method: 'setLightingMode'; args: [string] }
  | { method: 'setSirenMode'; args: [string, boolean] }
  | { method: 'pulseSiren'; args: [] }
  | { method: 'setSimSpeed'; args: [number] }
  | { method: 'setSoundPack'; args: [string] }
  | { method: 'loadWavClip'; args: [string, string, string] }
  | { method: 'setQualityMode'; args: [string] }
  | { method: 'setMuted'; args: [boolean] }
  | { method: 'setEmbeddedMode'; args: [boolean] }
  | { method: 'setDriveMode'; args: [string] }
  | { method: 'setPhysicsConfig'; args: [string] }
  | { method: 'setAutoVariety'; args: [boolean] }
  | { method: 'setPlayerCar'; args: [string | null] }
  | { method: 'nudgePack'; args: ['drop' | 'rail-kick' | 'speed-pulse'] };

const DEFAULT_GODOT_BASE_URL = './godot/';
const EXECUTABLE_BASENAME = 'playhouse';
const WASM_CHUNK_BYTES = 1024 * 1024;
const WASM_CHUNK_CONCURRENCY = 2;

export function normalizeGodotBaseUrl(raw?: string): string | undefined {
  if (typeof raw !== 'string') return undefined;
  const trimmed = raw.trim();
  if (trimmed.length === 0) return undefined;
  return trimmed.endsWith('/') ? trimmed : `${trimmed}/`;
}

function readEnvGodotBaseUrl(): string | undefined {
  try {
    const raw: unknown = import.meta.env.VITE_GODOT_WEB_BASE_URL;
    return normalizeGodotBaseUrl(typeof raw === 'string' ? raw : undefined);
  } catch {
    return undefined;
  }
}

export function resolveGodotBaseUrl(explicitBaseUrl?: string): string {
  return normalizeGodotBaseUrl(explicitBaseUrl) ?? DEFAULT_GODOT_BASE_URL;
}

/**
 * Returns candidate Godot base URLs in local-first priority order:
 * 1. Explicit `baseUrl` prop/option (if non-empty)
 * 2. Local `./godot/` bundle (when present) -> `VITE_GODOT_WEB_BASE_URL` fallback (if configured)
 */
export function resolveGodotBaseUrlCandidates(
  explicitBaseUrl?: string,
  envBaseUrl?: string,
): string[] {
  const explicit = normalizeGodotBaseUrl(explicitBaseUrl);
  if (explicit) {
    return [explicit];
  }

  const candidates: string[] = [DEFAULT_GODOT_BASE_URL];
  const resolvedEnv =
    envBaseUrl !== undefined ? normalizeGodotBaseUrl(envBaseUrl) : readEnvGodotBaseUrl();
  if (resolvedEnv && resolvedEnv !== DEFAULT_GODOT_BASE_URL) {
    candidates.push(resolvedEnv);
  }
  return candidates;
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

/**
 * Probes candidate Godot base URLs in priority order and returns the first available script.
 */
export async function probeGodotWebCandidates(
  candidates: readonly string[],
  fetchFn?: typeof fetch,
): Promise<GodotResolvedProbeResult> {
  const normalizedList = candidates
    .map((candidate) => normalizeGodotBaseUrl(candidate))
    .filter((candidate): candidate is string => Boolean(candidate));
  const effectiveCandidates =
    normalizedList.length > 0 ? normalizedList : [DEFAULT_GODOT_BASE_URL];

  let lastResult: GodotResolvedProbeResult = {
    available: false,
    baseUrl: effectiveCandidates[0],
    scriptUrl: `${effectiveCandidates[0]}${EXECUTABLE_BASENAME}.js`,
    reason: 'not-found',
  };

  for (const candidate of effectiveCandidates) {
    const probe = await probeGodotWebScript(candidate, fetchFn);
    if (probe.available) {
      return { ...probe, baseUrl: candidate };
    }
    lastResult = { ...probe, baseUrl: candidate };
  }

  return lastResult;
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
 * When the host exposes a chunked-gzip JSON manifest (`${wasmUrl}.chunks.json`),
 * downloads the gzipped WASM in 1 MiB `200 OK` chunks, decompresses it natively via
 * `DecompressionStream('gzip')`, and returns a ready `application/wasm` Response.
 * Returns `null` when the host does not offer the chunked-gzip endpoint (e.g. static CDNs).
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

interface BootPrefetchedWasmParams {
  engine: GodotWebEngineInstance;
  godotFactory: GodotFactory;
  executablePath: string;
  packUrl: string;
  virtualPackPath: string;
  prefetchedWasm: Response;
  fetchFn?: typeof fetch;
  isDisposed: () => boolean;
}

/**
 * Boots Godot directly from an already-downloaded WASM Response and `.pck` URL via
 * `window.Godot(moduleConfig)` + `WebAssembly.instantiate`, without mutating `window.fetch`
 * (which may be a non-configurable getter-only property inside iframe sandboxes).
 */
async function bootEngineWithPrefetchedWasm(params: BootPrefetchedWasmParams): Promise<void> {
  const {
    engine,
    godotFactory,
    executablePath,
    packUrl,
    virtualPackPath,
    prefetchedWasm,
    fetchFn,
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

  const [wasmBuffer, packRes] = await Promise.all([
    prefetchedWasm.arrayBuffer(),
    activeFetch(packUrl, { method: 'GET', cache: 'no-store' }),
  ]);
  if (isDisposed()) return;
  if (!packRes.ok) {
    throw new Error(`Failed loading ${packUrl} (http-${packRes.status})`);
  }
  const packBuffer = await packRes.arrayBuffer();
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

function defaultLoadScript(src: string): Promise<void> {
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

function parseEventPayload(raw?: string | Record<string, unknown>): Record<string, unknown> {
  if (!raw) return {};
  if (typeof raw === 'object') return raw;
  try {
    const parsed: unknown = JSON.parse(raw);
    return parsed && typeof parsed === 'object' ? (parsed as Record<string, unknown>) : {};
  } catch {
    return {};
  }
}

function toTypedEvent(type: string, rawPayload?: string | Record<string, unknown>): GodotEvent | null {
  const payload = parseEventPayload(rawPayload);

  if (type === 'ready') {
    return {
      type: 'ready',
      payload: {
        engine: 'godot',
        version: typeof payload.version === 'string' ? payload.version : undefined,
        embedded: typeof payload.embedded === 'boolean' ? payload.embedded : undefined,
        renderer: typeof payload.renderer === 'string' ? payload.renderer : undefined,
        activePresetId:
          typeof payload.activePresetId === 'string' ? payload.activePresetId : undefined,
        activePresetName:
          typeof payload.activePresetName === 'string' ? payload.activePresetName : undefined,
      },
    };
  }

  if (type === 'stateChanged') {
    return {
      type: 'stateChanged',
      payload: payload as GodotStateChangedPayload,
    };
  }

  if (type === 'diagnostics') {
    return {
      type: 'diagnostics',
      payload: {
        fps: Number(payload.fps) || 0,
        drawCalls: Number(payload.drawCalls) || 0,
        triangles: Number(payload.triangles) || 0,
        canvasWidth: Number(payload.canvasWidth) || 0,
        canvasHeight: Number(payload.canvasHeight) || 0,
      },
    };
  }

  if (type === 'roundFinished') {
    return {
      type: 'roundFinished',
      payload: {
        presetId: typeof payload.presetId === 'string' ? payload.presetId : undefined,
        presetName: typeof payload.presetName === 'string' ? payload.presetName : undefined,
        elapsedSec: typeof payload.elapsedSec === 'number' ? payload.elapsedSec : undefined,
        winnerName: typeof payload.winnerName === 'string' ? payload.winnerName : undefined,
        courseId: typeof payload.courseId === 'string' ? payload.courseId : undefined,
        courseName: typeof payload.courseName === 'string' ? payload.courseName : undefined,
        playerRank: typeof payload.playerRank === 'number' ? payload.playerRank : undefined,
        totalRacers: typeof payload.totalRacers === 'number' ? payload.totalRacers : undefined,
        playerFinishTime:
          typeof payload.playerFinishTime === 'number' ? payload.playerFinishTime : undefined,
        personalBestTime:
          typeof payload.personalBestTime === 'number' || payload.personalBestTime === null
            ? (payload.personalBestTime as number | null)
            : undefined,
        isNewBest: typeof payload.isNewBest === 'boolean' ? payload.isNewBest : undefined,
        topSpeedKmh: typeof payload.topSpeedKmh === 'number' ? payload.topSpeedKmh : undefined,
        peakGForce: typeof payload.peakGForce === 'number' ? payload.peakGForce : undefined,
        standings: Array.isArray(payload.standings)
          ? (payload.standings as GodotRoundFinishedPayload['standings'])
          : undefined,
      },
    };
  }

  return null;
}

function dispatchCommandToApi(api: PlayhouseGodotWindowApi, cmd: QueuedCommand): void {
  switch (cmd.method) {
    case 'loadPreset':
      api.loadPreset(cmd.args[0]);
      return;
    case 'setPaused':
      api.setPaused(cmd.args[0]);
      return;
    case 'nextShow':
      api.nextShow();
      return;
    case 'shuffleTrack':
      api.shuffleTrack();
      return;
    case 'setCameraMode':
      api.setCameraMode(cmd.args[0]);
      return;
    case 'setCustomCamera':
      api.setCustomCamera(cmd.args[0]);
      return;
    case 'setLightingMode':
      api.setLightingMode(cmd.args[0]);
      return;
    case 'setSirenMode':
      api.setSirenMode(cmd.args[0], cmd.args[1]);
      return;
    case 'pulseSiren':
      api.pulseSiren();
      return;
    case 'setSimSpeed':
      api.setSimSpeed(cmd.args[0]);
      return;
    case 'setSoundPack':
      api.setSoundPack(cmd.args[0]);
      return;
    case 'loadWavClip':
      api.loadWavClip?.(cmd.args[0], cmd.args[1], cmd.args[2]);
      return;
    case 'setQualityMode':
      api.setQualityMode(cmd.args[0]);
      return;
    case 'setMuted':
      api.setMuted(cmd.args[0]);
      return;
    case 'setEmbeddedMode':
      api.setEmbeddedMode(cmd.args[0]);
      return;
    case 'setDriveMode':
      api.setDriveMode?.(cmd.args[0]);
      return;
    case 'setPhysicsConfig':
      api.setPhysicsConfig?.(cmd.args[0]);
      return;
    case 'setAutoVariety':
      api.setAutoVariety?.(cmd.args[0]);
      return;
    case 'setPlayerCar':
      api.setPlayerCar?.(cmd.args[0]);
      return;
    case 'nudgePack':
      api.nudgePack?.(cmd.args[0]);
      return;
  }
}

/**
 * Loads the Godot 4 WebAssembly engine onto `canvas` and returns a typed, queue-safe
 * `GodotBridgeClient`. Reports explicit errors instead of falling back to a 2D mock.
 */
export function loadGodotWebEngine(
  canvas: GodotCanvasLike | null,
  options: LoadGodotEngineOptions = {},
): GodotBridgeClient {
  const deps = options.deps ?? {};
  const baseUrlCandidates = resolveGodotBaseUrlCandidates(options.baseUrl, deps.envBaseUrl);
  const embeddedMode = options.embeddedMode ?? true;
  const win: GodotBridgeWindowLike =
    deps.windowObj ??
    (typeof window !== 'undefined' ? (window as unknown as GodotBridgeWindowLike) : {});
  const scriptLoader = deps.loadScript ?? defaultLoadScript;

  let activeBaseUrl = baseUrlCandidates[0] ?? DEFAULT_GODOT_BASE_URL;
  let mode: GodotBridgeMode = 'loading';
  let isReady = false;
  let disposed = false;
  let errorMessage: string | null = null;
  let activeEngine: GodotWebEngineInstance | null = null;

  const listeners = new Set<GodotEventListener>();
  const commandQueue: QueuedCommand[] = [];

  const notifyProgress = (progress: GodotLoadProgress) => {
    if (disposed) return;
    options.onProgress?.(progress);
  };

  const reportError = (reason: string) => {
    if (disposed) return;
    mode = 'error';
    errorMessage = reason;
    notifyProgress({
      phase: 'error',
      loadedBytes: 0,
      totalBytes: 0,
      percent: 0,
      message: reason,
    });
  };

  const emitToListeners = (event: GodotEvent) => {
    if (disposed) return;
    for (const listener of listeners) {
      try {
        listener(event);
      } catch {
        // Isolate subscriber errors so one UI listener never breaks the bridge
      }
    }
  };

  const getActiveApi = (): PlayhouseGodotWindowApi | null => {
    if (mode === 'godot') return win.PlayhouseGodot ?? null;
    return null;
  };

  const flushQueue = () => {
    if (disposed || !isReady) return;
    const api = getActiveApi();
    if (!api) return;
    while (commandQueue.length > 0) {
      const next = commandQueue.shift();
      if (!next) break;
      try {
        dispatchCommandToApi(api, next);
      } catch {
        // Keep flushing remaining commands even if one call throws
      }
    }
  };

  const sendOrQueue = (cmd: QueuedCommand) => {
    if (disposed) return;
    if (isReady) {
      const api = getActiveApi();
      if (api) {
        try {
          dispatchCommandToApi(api, cmd);
        } catch {
          // Swallow host bridge call exceptions to preserve React stability
        }
        return;
      }
    }
    commandQueue.push(cmd);
  };

  const handleBridgeEvent = (type: string, payloadJson?: string | Record<string, unknown>) => {
    if (disposed) return;
    const event = toTypedEvent(type, payloadJson);
    if (!event) return;

    if (event.type === 'ready') {
      isReady = true;
      mode = 'godot';
      const api = getActiveApi();
      if (api && embeddedMode) {
        try {
          api.setEmbeddedMode(true);
        } catch {
          // Ignore optional embedded-mode error
        }
      }
      flushQueue();
      notifyProgress({
        phase: 'ready',
        loadedBytes: 1,
        totalBytes: 1,
        percent: 100,
        message: 'Godot Web engine ready',
      });
    }

    emitToListeners(event);
  };

  const prevWindowHandler = win.onPlayhouseGodotEvent;
  win.onPlayhouseGodotEvent = handleBridgeEvent;

  const boot = async () => {
    notifyProgress({
      phase: 'probing',
      loadedBytes: 0,
      totalBytes: 0,
      percent: 5,
      message: 'Checking for Godot Web engine...',
    });

    const probe = await probeGodotWebCandidates(baseUrlCandidates, deps.fetchFn);
    if (disposed) return;

    if (!probe.available) {
      reportError(`Godot Web script unavailable at ${probe.scriptUrl} (${probe.reason ?? 'not-found'})`);
      return;
    }

    activeBaseUrl = probe.baseUrl;

    notifyProgress({
      phase: 'loading',
      loadedBytes: 0,
      totalBytes: 0,
      percent: 15,
      message: 'Loading Godot WebAssembly engine...',
    });

    try {
      if (typeof win.Engine !== 'function') {
        await scriptLoader(probe.scriptUrl);
      }
      if (disposed) return;

      const EngineCtor = win.Engine;
      if (typeof EngineCtor !== 'function') {
        throw new Error('Godot Web Engine constructor was not registered by playhouse.js');
      }

      const executablePath = `${activeBaseUrl}${EXECUTABLE_BASENAME}`;
      const wasmUrl = `${executablePath}.wasm`;
      const packUrl = `${executablePath}.pck`;
      const virtualPackPath = `${EXECUTABLE_BASENAME}.pck`;
      const onEngineProgress = (current: number, total: number) => {
        if (disposed) return;
        const safeTotal = Number.isFinite(total) && total > 0 ? total : 0;
        const safeCurrent = Number.isFinite(current) && current > 0 ? current : 0;
        const percent =
          safeTotal > 0 ? Math.min(99, Math.max(15, Math.round((safeCurrent / safeTotal) * 100))) : 50;
        notifyProgress({
          phase: 'loading',
          loadedBytes: safeCurrent,
          totalBytes: safeTotal,
          percent,
          message: 'Downloading Godot WebAssembly...',
        });
      };

      mode = 'godot';
      activeEngine = new EngineCtor({
        canvas,
        executable: executablePath,
        canvasResizePolicy: 0,
        focusCanvas: false,
        onProgress: onEngineProgress,
      });

      if (
        typeof activeEngine.init === 'function' &&
        typeof activeEngine.preloadFile === 'function' &&
        typeof activeEngine.start === 'function'
      ) {
        const prefetchedWasm = await prefetchChunkedGzipWasm(
          wasmUrl,
          deps.fetchFn,
          (loaded, total) => onEngineProgress(loaded, total),
        );
        if (disposed) return;

        if (
          prefetchedWasm &&
          typeof win.Godot === 'function' &&
          typeof activeEngine.config?.getModuleConfig === 'function' &&
          typeof activeEngine.config?.getGodotConfig === 'function'
        ) {
          notifyProgress({
            phase: 'loading',
            loadedBytes: 98,
            totalBytes: 100,
            percent: 98,
            message: 'Starting Godot 3D engine...',
          });
          await bootEngineWithPrefetchedWasm({
            engine: activeEngine,
            godotFactory: win.Godot,
            executablePath,
            packUrl,
            virtualPackPath,
            prefetchedWasm,
            fetchFn: deps.fetchFn,
            isDisposed: () => disposed,
          });
        } else {
          // Preload the remote/subpath .pck into a clean MEMFS filename so Godot's
          // Emscripten FS.mkdirTree never chokes on `./godot/` or `https://...` paths.
          await Promise.all([
            activeEngine.init(executablePath),
            activeEngine.preloadFile(packUrl, virtualPackPath),
          ]);
          if (disposed) return;
          await activeEngine.start({
            canvas,
            args: ['--main-pack', virtualPackPath],
            onProgress: onEngineProgress,
          });
        }
      } else {
        await activeEngine.startGame({
          canvas,
          executable: executablePath,
          onProgress: onEngineProgress,
        });
      }

      if (disposed) return;
      if (!isReady && win.PlayhouseGodot) {
        handleBridgeEvent('ready', { engine: 'godot', embedded: embeddedMode });
      }
    } catch (err) {
      if (disposed) return;
      try {
        win.Engine?.unload?.();
      } catch {
        // Ignore cleanup errors
      }
      const reason = err instanceof Error ? err.message : 'godot-load-failed';
      reportError(reason);
    }
  };

  void boot();

  return {
    get mode() {
      return mode;
    },
    get isReady() {
      return isReady;
    },
    get baseUrl() {
      return activeBaseUrl;
    },
    get errorMessage() {
      return errorMessage;
    },
    loadPreset(preset: ShowPreset | string) {
      const json = typeof preset === 'string' ? preset : JSON.stringify(preset);
      sendOrQueue({ method: 'loadPreset', args: [json] });
    },
    setPaused(paused: boolean) {
      sendOrQueue({ method: 'setPaused', args: [Boolean(paused)] });
    },
    nextShow() {
      sendOrQueue({ method: 'nextShow', args: [] });
    },
    shuffleTrack() {
      sendOrQueue({ method: 'shuffleTrack', args: [] });
    },
    setCameraMode(cameraMode: CameraMode | string) {
      sendOrQueue({ method: 'setCameraMode', args: [String(cameraMode)] });
    },
    setCustomCamera(rig: CustomCameraRig | string) {
      const json = typeof rig === 'string' ? rig : JSON.stringify(rig);
      sendOrQueue({ method: 'setCustomCamera', args: [json] });
    },
    setLightingMode(lightingMode: LightingMode | string) {
      sendOrQueue({ method: 'setLightingMode', args: [String(lightingMode)] });
    },
    setSirenMode(sirenMode: SirenMode | string, lightsEnabled: boolean) {
      sendOrQueue({ method: 'setSirenMode', args: [String(sirenMode), Boolean(lightsEnabled)] });
    },
    pulseSiren() {
      sendOrQueue({ method: 'pulseSiren', args: [] });
    },
    setSimSpeed(speed: number) {
      sendOrQueue({ method: 'setSimSpeed', args: [Number(speed)] });
    },
    setSoundPack(packId: SoundPackId | string) {
      sendOrQueue({ method: 'setSoundPack', args: [String(packId)] });
    },
    loadWavClip(packId: SoundPackId | string, clipKey: string, base64Wav: string) {
      sendOrQueue({
        method: 'loadWavClip',
        args: [String(packId), String(clipKey), String(base64Wav)],
      });
    },
    setQualityMode(quality: QualityMode | string) {
      sendOrQueue({ method: 'setQualityMode', args: [String(quality)] });
    },
    setMuted(muted: boolean) {
      sendOrQueue({ method: 'setMuted', args: [Boolean(muted)] });
    },
    setEmbeddedMode(embedded: boolean) {
      sendOrQueue({ method: 'setEmbeddedMode', args: [Boolean(embedded)] });
    },
    setDriveMode(driveMode: DriveMode | string) {
      sendOrQueue({ method: 'setDriveMode', args: [String(driveMode)] });
    },
    setDriveInput(steer: number, throttle: number, brake: boolean, airPitch: number) {
      if (disposed || !isReady) return;
      const api = getActiveApi();
      if (!api?.setDriveInput) return;
      try {
        api.setDriveInput(
          Number.isFinite(steer) ? Math.max(-1, Math.min(1, steer)) : 0,
          Number.isFinite(throttle) ? Math.max(0, Math.min(1, throttle)) : 0,
          Boolean(brake),
          Number.isFinite(airPitch) ? Math.max(-1, Math.min(1, airPitch)) : 0,
        );
      } catch {
        // Swallow host bridge call exceptions to preserve React stability
      }
    },
    setPhysicsConfig(physics: Partial<PhysicsConfig> | string) {
      const json = typeof physics === 'string' ? physics : JSON.stringify(physics);
      sendOrQueue({ method: 'setPhysicsConfig', args: [json] });
    },
    setAutoVariety(enabled: boolean) {
      sendOrQueue({ method: 'setAutoVariety', args: [Boolean(enabled)] });
    },
    setPlayerCar(car: CarCustomization | string | null) {
      const json = car === null ? null : typeof car === 'string' ? car : JSON.stringify(car);
      sendOrQueue({ method: 'setPlayerCar', args: [json] });
    },
    nudgePack(kind: 'drop' | 'rail-kick' | 'speed-pulse') {
      sendOrQueue({ method: 'nudgePack', args: [kind] });
    },
    setCameraPointer(orbitAngle: number, zoomOffset: number) {
      if (disposed || !isReady) return;
      const api = getActiveApi();
      if (!api?.setCameraPointer) return;
      try {
        api.setCameraPointer(
          Number.isFinite(orbitAngle) ? orbitAngle : 0,
          Number.isFinite(zoomOffset) ? zoomOffset : 0,
        );
      } catch {
        // Swallow host bridge call exceptions to preserve React stability
      }
    },
    subscribeEvents(listener: GodotEventListener) {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
    getQueuedCommandCount() {
      return commandQueue.length;
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      mode = 'disposed';
      isReady = false;
      commandQueue.length = 0;
      listeners.clear();
      if (win.onPlayhouseGodotEvent === handleBridgeEvent) {
        win.onPlayhouseGodotEvent = prevWindowHandler;
      }
      try {
        activeEngine?.requestQuit?.();
      } catch {
        // Ignore quit errors on teardown
      }
      activeEngine = null;
    },
  };
}
