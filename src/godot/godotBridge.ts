import type {
  CameraMode,
  CustomCameraRig,
  LightingMode,
  ShowPreset,
  SirenMode,
} from '../types';

export type GodotBridgeMode = 'loading' | 'godot' | 'mock' | 'disposed';

export type GodotLoadPhase = 'probing' | 'loading' | 'ready' | 'mock' | 'error';

export interface GodotLoadProgress {
  phase: GodotLoadPhase;
  loadedBytes: number;
  totalBytes: number;
  percent: number;
  message: string;
}

export interface GodotReadyPayload {
  engine: 'godot' | 'mock';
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
  setMuted(muted: boolean): void;
  setEmbeddedMode(embedded: boolean): void;
}

export interface GodotWebEngineInstance {
  startGame(overrides?: Record<string, unknown>): Promise<void>;
  requestQuit?: () => void;
}

export type GodotWebEngineConstructor = new (
  config?: Record<string, unknown>,
) => GodotWebEngineInstance;

export interface GodotBridgeWindowLike {
  PlayhouseGodot?: PlayhouseGodotWindowApi;
  onPlayhouseGodotEvent?: (type: string, payloadJson?: string | Record<string, unknown>) => void;
  Engine?: GodotWebEngineConstructor;
}

export interface GodotCanvasLike {
  width: number;
  height: number;
}

export interface GodotMockState {
  activePresetId: string;
  activePresetName: string;
  activePreset: ShowPreset | null;
  paused: boolean;
  cameraMode: CameraMode;
  customCamera: CustomCameraRig | null;
  lightingMode: LightingMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  muted: boolean;
  embeddedMode: boolean;
  trackShuffleCount: number;
  nextShowCount: number;
  sirenPulseAt: number;
}

export interface GodotProbeResult {
  available: boolean;
  scriptUrl: string;
  reason?: string;
}

export interface GodotBridgeDeps {
  fetchFn?: typeof fetch;
  windowObj?: GodotBridgeWindowLike;
  loadScript?: (src: string) => Promise<void>;
  setIntervalFn?: (fn: () => void, ms: number) => ReturnType<typeof setInterval>;
  clearIntervalFn?: (id: ReturnType<typeof setInterval>) => void;
  setTimeoutFn?: (fn: () => void, ms: number) => ReturnType<typeof setTimeout>;
  clearTimeoutFn?: (id: ReturnType<typeof setTimeout>) => void;
}

export interface LoadGodotEngineOptions {
  baseUrl?: string;
  embeddedMode?: boolean;
  allowMockFallback?: boolean;
  diagnosticsIntervalMs?: number;
  onProgress?: (progress: GodotLoadProgress) => void;
  deps?: GodotBridgeDeps;
}

export interface GodotBridgeClient {
  readonly mode: GodotBridgeMode;
  readonly isReady: boolean;
  readonly baseUrl: string;
  readonly fallbackReason: string | null;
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
  setMuted(muted: boolean): void;
  setEmbeddedMode(embedded: boolean): void;
  subscribeEvents(listener: GodotEventListener): () => void;
  getQueuedCommandCount(): number;
  getMockState(): GodotMockState | null;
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
  | { method: 'setMuted'; args: [boolean] }
  | { method: 'setEmbeddedMode'; args: [boolean] };

const DEFAULT_GODOT_BASE_URL = './godot/';
const EXECUTABLE_BASENAME = 'playhouse';
const DEFAULT_DIAGNOSTICS_INTERVAL_MS = 500;

function readEnvGodotBaseUrl(): string | undefined {
  try {
    const raw: unknown = import.meta.env.VITE_GODOT_WEB_BASE_URL;
    return typeof raw === 'string' && raw.trim().length > 0 ? raw.trim() : undefined;
  } catch {
    return undefined;
  }
}

export function resolveGodotBaseUrl(explicitBaseUrl?: string): string {
  const candidate =
    typeof explicitBaseUrl === 'string' && explicitBaseUrl.trim().length > 0
      ? explicitBaseUrl.trim()
      : readEnvGodotBaseUrl() ?? DEFAULT_GODOT_BASE_URL;
  return candidate.endsWith('/') ? candidate : `${candidate}/`;
}

function isHtmlContentType(contentType: string | null): boolean {
  if (!contentType) return false;
  return /text\/html|application\/xhtml/i.test(contentType);
}

function isJavaScriptContentType(contentType: string | null): boolean {
  if (!contentType) return false;
  return /javascript|ecmascript/i.test(contentType);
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
  const activeFetch = fetchFn ?? (typeof globalThis.fetch === 'function' ? globalThis.fetch : null);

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
        engine: payload.engine === 'mock' ? 'mock' : 'godot',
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
    case 'setMuted':
      api.setMuted(cmd.args[0]);
      return;
    case 'setEmbeddedMode':
      api.setEmbeddedMode(cmd.args[0]);
      return;
  }
}

function createMockGodotApi(
  emitEvent: (type: GodotEventType, payload: Record<string, unknown>) => void,
): { api: PlayhouseGodotWindowApi; getState: () => GodotMockState } {
  const state: GodotMockState = {
    activePresetId: 'mock-show',
    activePresetName: 'Playhouse GIS Preview',
    activePreset: null,
    paused: false,
    cameraMode: 'auto',
    customCamera: null,
    lightingMode: 'day',
    sirenMode: 'smart',
    emergencyLightsEnabled: true,
    simSpeed: 0.78,
    muted: false,
    embeddedMode: true,
    trackShuffleCount: 0,
    nextShowCount: 0,
    sirenPulseAt: 0,
  };

  const emitStateChanged = () => {
    emitEvent('stateChanged', {
      activePresetId: state.activePresetId,
      activePresetName: state.activePresetName,
      paused: state.paused,
      cameraMode: state.cameraMode,
      lightingMode: state.lightingMode,
      sirenMode: state.sirenMode,
      emergencyLightsEnabled: state.emergencyLightsEnabled,
      simSpeed: state.simSpeed,
      muted: state.muted,
      trackShuffleCount: state.trackShuffleCount,
      sirenPulseAt: state.sirenPulseAt,
    });
  };

  const api: PlayhouseGodotWindowApi = {
    loadPreset(presetJson: string) {
      try {
        const parsed = JSON.parse(presetJson) as Partial<ShowPreset>;
        if (typeof parsed.id === 'string') state.activePresetId = parsed.id;
        if (typeof parsed.name === 'string') state.activePresetName = parsed.name;
        if (typeof parsed.cameraMode === 'string') state.cameraMode = parsed.cameraMode as CameraMode;
        if (typeof parsed.lightingMode === 'string') {
          state.lightingMode = parsed.lightingMode as LightingMode;
        }
        if (typeof parsed.sirenMode === 'string') state.sirenMode = parsed.sirenMode as SirenMode;
        if (typeof parsed.emergencyLightsEnabled === 'boolean') {
          state.emergencyLightsEnabled = parsed.emergencyLightsEnabled;
        }
        if (typeof parsed.simSpeed === 'number' && Number.isFinite(parsed.simSpeed)) {
          state.simSpeed = parsed.simSpeed;
        }
        if (parsed.customCamera) {
          state.customCamera = parsed.customCamera;
        }
        state.activePreset = parsed as ShowPreset;
      } catch {
        // Ignore malformed preset JSON in mock mode
      }
      emitStateChanged();
    },
    setPaused(paused: boolean) {
      state.paused = Boolean(paused);
      emitStateChanged();
    },
    nextShow() {
      state.nextShowCount += 1;
      emitStateChanged();
    },
    shuffleTrack() {
      state.trackShuffleCount += 1;
      emitStateChanged();
    },
    setCameraMode(mode: string) {
      state.cameraMode = mode as CameraMode;
      emitStateChanged();
    },
    setCustomCamera(rigJson: string) {
      try {
        state.customCamera = JSON.parse(rigJson) as CustomCameraRig;
      } catch {
        // Ignore invalid JSON
      }
      emitStateChanged();
    },
    setLightingMode(mode: string) {
      state.lightingMode = mode as LightingMode;
      emitStateChanged();
    },
    setSirenMode(mode: string, lightsEnabled: boolean) {
      state.sirenMode = mode as SirenMode;
      state.emergencyLightsEnabled = Boolean(lightsEnabled);
      emitStateChanged();
    },
    pulseSiren() {
      state.sirenPulseAt = Date.now();
      emitStateChanged();
    },
    setSimSpeed(speed: number) {
      if (Number.isFinite(speed)) {
        state.simSpeed = speed;
        emitStateChanged();
      }
    },
    setMuted(muted: boolean) {
      state.muted = Boolean(muted);
      emitStateChanged();
    },
    setEmbeddedMode(embedded: boolean) {
      state.embeddedMode = Boolean(embedded);
    },
  };

  return {
    api,
    getState: () => ({ ...state }),
  };
}

/**
 * Loads the Godot 4 WebAssembly engine onto `canvas` (or activates the lightweight GIS mock bridge
 * when `playhouse.js` is absent) and returns a typed, queue-safe `GodotBridgeClient`.
 */
export function loadGodotWebEngine(
  canvas: GodotCanvasLike | null,
  options: LoadGodotEngineOptions = {},
): GodotBridgeClient {
  const resolvedBaseUrl = resolveGodotBaseUrl(options.baseUrl);
  const embeddedMode = options.embeddedMode ?? true;
  const allowMockFallback = options.allowMockFallback ?? true;
  const diagnosticsIntervalMs = options.diagnosticsIntervalMs ?? DEFAULT_DIAGNOSTICS_INTERVAL_MS;
  const deps = options.deps ?? {};
  const win: GodotBridgeWindowLike =
    deps.windowObj ??
    (typeof window !== 'undefined' ? (window as unknown as GodotBridgeWindowLike) : {});
  const setIntervalFn = deps.setIntervalFn ?? globalThis.setInterval.bind(globalThis);
  const clearIntervalFn = deps.clearIntervalFn ?? globalThis.clearInterval.bind(globalThis);
  const setTimeoutFn = deps.setTimeoutFn ?? globalThis.setTimeout.bind(globalThis);
  const clearTimeoutFn = deps.clearTimeoutFn ?? globalThis.clearTimeout.bind(globalThis);
  const scriptLoader = deps.loadScript ?? defaultLoadScript;

  let mode: GodotBridgeMode = 'loading';
  let isReady = false;
  let disposed = false;
  let fallbackReason: string | null = null;
  let activeEngine: GodotWebEngineInstance | null = null;
  let mockApi: PlayhouseGodotWindowApi | null = null;
  let mockStateGetter: (() => GodotMockState) | null = null;
  let diagnosticsTimer: ReturnType<typeof setInterval> | null = null;
  let mockReadyTimer: ReturnType<typeof setTimeout> | null = null;

  const listeners = new Set<GodotEventListener>();
  const commandQueue: QueuedCommand[] = [];

  const notifyProgress = (progress: GodotLoadProgress) => {
    if (disposed) return;
    options.onProgress?.(progress);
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
    if (mode === 'mock') return mockApi;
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
      if (mode === 'loading') {
        mode = event.payload.engine === 'mock' ? 'mock' : 'godot';
      }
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
        phase: mode === 'mock' ? 'mock' : 'ready',
        loadedBytes: 1,
        totalBytes: 1,
        percent: 100,
        message: mode === 'mock' ? 'GIS Preview Mode active' : 'Godot Web engine ready',
      });
    }

    emitToListeners(event);
  };

  const prevWindowHandler = win.onPlayhouseGodotEvent;
  win.onPlayhouseGodotEvent = handleBridgeEvent;

  const activateMockFallback = (reason: string) => {
    if (disposed) return;
    fallbackReason = reason;
    mode = 'mock';
    const mock = createMockGodotApi((type, payload) => {
      handleBridgeEvent(type, payload);
    });
    mockApi = mock.api;
    mockStateGetter = mock.getState;

    notifyProgress({
      phase: 'mock',
      loadedBytes: 0,
      totalBytes: 0,
      percent: 100,
      message: 'GIS Preview Mode (No local Godot WASM)',
    });

    mockReadyTimer = setTimeoutFn(() => {
      mockReadyTimer = null;
      if (disposed) return;
      handleBridgeEvent('ready', { engine: 'mock', version: 'gis-preview-1', embedded: embeddedMode });

      const emitDiag = () => {
        if (disposed) return;
        const w = canvas?.width || 1280;
        const h = canvas?.height || 720;
        handleBridgeEvent('diagnostics', {
          fps: 60,
          drawCalls: 18,
          triangles: 14200,
          canvasWidth: w,
          canvasHeight: h,
        });
      };

      emitDiag();
      if (diagnosticsIntervalMs > 0) {
        diagnosticsTimer = setIntervalFn(emitDiag, diagnosticsIntervalMs);
      }
    }, 0);
  };

  const boot = async () => {
    notifyProgress({
      phase: 'probing',
      loadedBytes: 0,
      totalBytes: 0,
      percent: 5,
      message: 'Checking for Godot Web engine...',
    });

    const probe = await probeGodotWebScript(resolvedBaseUrl, deps.fetchFn);
    if (disposed) return;

    if (!probe.available) {
      if (allowMockFallback) {
        activateMockFallback(probe.reason ?? 'not-found');
      } else {
        notifyProgress({
          phase: 'error',
          loadedBytes: 0,
          totalBytes: 0,
          percent: 0,
          message: `Godot Web script unavailable (${probe.reason ?? 'not-found'})`,
        });
      }
      return;
    }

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

      const executablePath = `${resolvedBaseUrl}${EXECUTABLE_BASENAME}`;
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

      await activeEngine.startGame({
        canvas,
        executable: executablePath,
        onProgress: onEngineProgress,
      });

      if (disposed) return;
      // If the Godot scene registered window.PlayhouseGodot synchronously without emitting ready yet,
      // wait for its `ready` event; if `ready` already arrived, flushQueue has already run.
      if (!isReady && win.PlayhouseGodot) {
        handleBridgeEvent('ready', { engine: 'godot', embedded: embeddedMode });
      }
    } catch (err) {
      if (disposed) return;
      const reason = err instanceof Error ? err.message : 'godot-load-failed';
      if (allowMockFallback) {
        activateMockFallback(reason);
      } else {
        notifyProgress({
          phase: 'error',
          loadedBytes: 0,
          totalBytes: 0,
          percent: 0,
          message: reason,
        });
      }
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
      return resolvedBaseUrl;
    },
    get fallbackReason() {
      return fallbackReason;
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
    setMuted(muted: boolean) {
      sendOrQueue({ method: 'setMuted', args: [Boolean(muted)] });
    },
    setEmbeddedMode(embedded: boolean) {
      sendOrQueue({ method: 'setEmbeddedMode', args: [Boolean(embedded)] });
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
    getMockState() {
      return mockStateGetter ? mockStateGetter() : null;
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      mode = 'disposed';
      isReady = false;
      commandQueue.length = 0;
      listeners.clear();
      if (mockReadyTimer !== null) {
        clearTimeoutFn(mockReadyTimer);
        mockReadyTimer = null;
      }
      if (diagnosticsTimer !== null) {
        clearIntervalFn(diagnosticsTimer);
        diagnosticsTimer = null;
      }
      if (win.onPlayhouseGodotEvent === handleBridgeEvent) {
        win.onPlayhouseGodotEvent = prevWindowHandler;
      }
      try {
        activeEngine?.requestQuit?.();
      } catch {
        // Ignore quit errors on teardown
      }
      activeEngine = null;
      mockApi = null;
      mockStateGetter = null;
    },
  };
}
