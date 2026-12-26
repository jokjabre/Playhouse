import type {
  CameraMode,
  CarCustomization,
  CustomCameraRig,
  DriveMode,
  FinaleBindingMode,
  GarageViewOptions,
  HudTelemetry,
  LightingMode,
  PhysicsConfig,
  QualityMode,
  ResolvedScene,
  Scene,
  SceneComboPatch,
  SirenKind,
  SirenMode,
  SoundPackId,
} from '../types';
import {
  bootEngineWithPrefetchedWasm,
  defaultLoadScript,
  EXECUTABLE_BASENAME,
  isChunkedWasmDevEnabled,
  normalizeGodotBaseUrl,
  prefetchChunkedGzipWasm,
  prefetchStaticGzipWasm,
  probeGodotWebScript,
  resolveGodotBaseUrl,
  type GodotEngineInternalConfig,
  type GodotFactory,
  type GodotProbeResult,
  type GodotRuntimeModule,
  type GodotWebEngineConstructor,
  type GodotWebEngineInstance,
} from './godotWasmLoader';

export {
  normalizeGodotBaseUrl,
  prefetchChunkedGzipWasm,
  prefetchStaticGzipWasm,
  probeGodotWebScript,
  resolveGodotBaseUrl,
  type GodotEngineInternalConfig,
  type GodotFactory,
  type GodotProbeResult,
  type GodotRuntimeModule,
  type GodotWebEngineConstructor,
  type GodotWebEngineInstance,
};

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
  activeSceneId?: string;
  activeSceneName?: string;
}

export interface GodotStateChangedPayload {
  activeSceneId?: string;
  activeSceneName?: string;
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
  stageId?: string;
  eventId?: string;
  finaleId?: string;
  activeFinaleBinding?: FinaleBindingMode | string;
  inGarage?: boolean;
}

export interface GodotDiagnosticsPayload {
  fps: number;
  drawCalls: number;
  triangles: number;
  canvasWidth: number;
  canvasHeight: number;
  simMs?: number;
  visMs?: number;
  substeps?: number;
  gpuTier?: string;
  cpuBudget?: string;
}

export interface GodotRoundFinishedPayload {
  sceneId?: string;
  sceneName?: string;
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
  scoringMode?: string;
  standings?: Array<{
    id: string;
    name: string;
    isPlayer: boolean;
    paintHex: string;
    finished: boolean;
    finishTime: number;
    progress: number;
    topSpeedKmh: number;
    score?: number;
    eliminated?: boolean;
    teamId?: string;
    finishReason?: string;
  }>;
}

export type GodotHudTelemetryPayload = HudTelemetry;

export type GodotEventType =
  | 'ready'
  | 'stateChanged'
  | 'diagnostics'
  | 'hudTelemetry'
  | 'roundFinished';

export type GodotEvent =
  | { type: 'ready'; payload: GodotReadyPayload }
  | { type: 'stateChanged'; payload: GodotStateChangedPayload }
  | { type: 'diagnostics'; payload: GodotDiagnosticsPayload }
  | { type: 'hudTelemetry'; payload: GodotHudTelemetryPayload }
  | { type: 'roundFinished'; payload: GodotRoundFinishedPayload };

export type GodotEventListener = (event: GodotEvent) => void;

/**
 * Exact JS -> Godot contract exposed on `window.PlayhouseGodot` by `tv-godot/src/web/web_bridge.gd`.
 */
export interface PlayhouseGodotWindowApi {
  loadScene(sceneJson: string): void;
  setPaused(paused: boolean): void;
  nextScene(): void;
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
  setFpsCap?(cap: number): void;
  setDiagnosticScale?(scale: number): void;
  setMuted(muted: boolean): void;
  setEmbeddedMode(embedded: boolean): void;
  setDriveMode?(mode: string): void;
  setDriveInput?(steer: number, throttle: number, brake: boolean, airPitch: number): void;
  setPhysicsConfig?(physicsJson: string): void;
  setAutoVariety?(enabled: boolean): void;
  nudgePack?(kind: string): void;
  setCameraPointer?(orbitAngle: number, zoomOffset: number): void;
  setSceneCombo?(comboJson: string): void;
  enterGarage?(carJson: string, viewJson?: string): void;
  updateGarageCar?(carJson: string): void;
  setGarageView?(viewJson: string): void;
  pulseGarageSiren?(sirenKind?: string): void;
  exitGarage?(): void;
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

export interface GodotBridgeDeps {
  fetchFn?: typeof fetch;
  windowObj?: GodotBridgeWindowLike;
  loadScript?: (src: string) => Promise<void>;
  /** Override dev-only chunked-gzip WASM prefetching (defaults to `import.meta.env.DEV`). */
  enableChunkedWasm?: boolean;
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
  loadScene(scene: Scene | ResolvedScene | string): void;
  setPaused(paused: boolean): void;
  nextScene(): void;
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
  setFpsCap(cap: number): void;
  setDiagnosticScale(scale: number): void;
  setMuted(muted: boolean): void;
  setEmbeddedMode(embedded: boolean): void;
  setDriveMode(mode: DriveMode | string): void;
  setDriveInput(steer: number, throttle: number, brake: boolean, airPitch: number): void;
  setPhysicsConfig(physics: Partial<PhysicsConfig> | string): void;
  setAutoVariety(enabled: boolean): void;
  nudgePack(kind: 'drop' | 'rail-kick' | 'speed-pulse'): void;
  setCameraPointer(orbitAngle: number, zoomOffset: number): void;
  setSceneCombo(combo: SceneComboPatch | string): void;
  enterGarage(car: CarCustomization | string, view?: GarageViewOptions | string): void;
  updateGarageCar(car: CarCustomization | string): void;
  setGarageView(view: GarageViewOptions | string): void;
  pulseGarageSiren(sirenKind?: SirenKind | string): void;
  exitGarage(): void;
  subscribeEvents(listener: GodotEventListener): () => void;
  getQueuedCommandCount(): number;
  dispose(): void;
}

type QueuedCommand =
  | { method: 'loadScene'; args: [string] }
  | { method: 'setPaused'; args: [boolean] }
  | { method: 'nextScene'; args: [] }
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
  | { method: 'setFpsCap'; args: [number] }
  | { method: 'setDiagnosticScale'; args: [number] }
  | { method: 'setMuted'; args: [boolean] }
  | { method: 'setEmbeddedMode'; args: [boolean] }
  | { method: 'setDriveMode'; args: [string] }
  | { method: 'setPhysicsConfig'; args: [string] }
  | { method: 'setAutoVariety'; args: [boolean] }
  | { method: 'nudgePack'; args: ['drop' | 'rail-kick' | 'speed-pulse'] }
  | { method: 'setSceneCombo'; args: [string] }
  | { method: 'enterGarage'; args: [string, string?] }
  | { method: 'updateGarageCar'; args: [string] }
  | { method: 'setGarageView'; args: [string] }
  | { method: 'pulseGarageSiren'; args: [string?] }
  | { method: 'exitGarage'; args: [] };

const VALID_GARAGE_TRANSITION_DIRS = new Set<string>(['prev', 'next', 'none']);

export function serializeGarageViewOptions(view: GarageViewOptions | string): string {
  if (typeof view === 'string') return view;
  const out: GarageViewOptions = { ...view };
  if (out.transitionDir !== undefined && !VALID_GARAGE_TRANSITION_DIRS.has(out.transitionDir)) {
    delete out.transitionDir;
  }
  if (out.transitionNonce !== undefined) {
    if (typeof out.transitionNonce === 'number' && Number.isFinite(out.transitionNonce)) {
      out.transitionNonce = Math.trunc(out.transitionNonce);
    } else {
      delete out.transitionNonce;
    }
  }
  return JSON.stringify(out);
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

export function toTypedGodotEvent(type: string, rawPayload?: string | Record<string, unknown>): GodotEvent | null {
  const payload = parseEventPayload(rawPayload);

  if (type === 'ready') {
    return {
      type: 'ready',
      payload: {
        engine: 'godot',
        version: typeof payload.version === 'string' ? payload.version : undefined,
        embedded: typeof payload.embedded === 'boolean' ? payload.embedded : undefined,
        renderer: typeof payload.renderer === 'string' ? payload.renderer : undefined,
        activeSceneId:
          typeof payload.activeSceneId === 'string' ? payload.activeSceneId : undefined,
        activeSceneName:
          typeof payload.activeSceneName === 'string' ? payload.activeSceneName : undefined,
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
        simMs:
          typeof payload.simMs === 'number' && Number.isFinite(payload.simMs)
            ? payload.simMs
            : undefined,
        visMs:
          typeof payload.visMs === 'number' && Number.isFinite(payload.visMs)
            ? payload.visMs
            : undefined,
        substeps:
          typeof payload.substeps === 'number' && Number.isFinite(payload.substeps)
            ? payload.substeps
            : undefined,
        gpuTier: typeof payload.gpuTier === 'string' && payload.gpuTier ? payload.gpuTier : undefined,
        cpuBudget:
          typeof payload.cpuBudget === 'string' && payload.cpuBudget ? payload.cpuBudget : undefined,
      },
    };
  }

  if (type === 'hudTelemetry') {
    const hud = Array.isArray(payload.hud)
      ? payload.hud.filter((item): item is string => typeof item === 'string')
      : [];
    const groupStatus: Record<string, number> = {};
    if (
      payload.groupStatus &&
      typeof payload.groupStatus === 'object' &&
      !Array.isArray(payload.groupStatus)
    ) {
      for (const [k, v] of Object.entries(payload.groupStatus as Record<string, unknown>)) {
        if (typeof v === 'number' && Number.isFinite(v)) {
          groupStatus[k] = v;
        }
      }
    }
    return {
      type: 'hudTelemetry',
      payload: {
        hud,
        eventId: typeof payload.eventId === 'string' ? payload.eventId : undefined,
        lapCurrent:
          typeof payload.lapCurrent === 'number' && Number.isFinite(payload.lapCurrent)
            ? payload.lapCurrent
            : undefined,
        lapTotal:
          typeof payload.lapTotal === 'number' && Number.isFinite(payload.lapTotal)
            ? payload.lapTotal
            : undefined,
        countdownSec:
          typeof payload.countdownSec === 'number' && Number.isFinite(payload.countdownSec)
            ? payload.countdownSec
            : undefined,
        leaderScore:
          typeof payload.leaderScore === 'number' && Number.isFinite(payload.leaderScore)
            ? payload.leaderScore
            : undefined,
        aliveCount:
          typeof payload.aliveCount === 'number' && Number.isFinite(payload.aliveCount)
            ? payload.aliveCount
            : undefined,
        totalCount:
          typeof payload.totalCount === 'number' && Number.isFinite(payload.totalCount)
            ? payload.totalCount
            : undefined,
        groupStatus: Object.keys(groupStatus).length > 0 ? groupStatus : undefined,
      },
    };
  }

  if (type === 'roundFinished') {
    return {
      type: 'roundFinished',
      payload: {
        sceneId: typeof payload.sceneId === 'string' ? payload.sceneId : undefined,
        sceneName: typeof payload.sceneName === 'string' ? payload.sceneName : undefined,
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
        scoringMode: typeof payload.scoringMode === 'string' ? payload.scoringMode : undefined,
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
    case 'loadScene':
      api.loadScene(cmd.args[0]);
      return;
    case 'setPaused':
      api.setPaused(cmd.args[0]);
      return;
    case 'nextScene':
      api.nextScene();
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
    case 'setFpsCap':
      api.setFpsCap?.(cmd.args[0]);
      return;
    case 'setDiagnosticScale':
      api.setDiagnosticScale?.(cmd.args[0]);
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
    case 'nudgePack':
      api.nudgePack?.(cmd.args[0]);
      return;
    case 'setSceneCombo':
      api.setSceneCombo?.(cmd.args[0]);
      return;
    case 'enterGarage':
      if (cmd.args[1] !== undefined) {
        api.enterGarage?.(cmd.args[0], cmd.args[1]);
      } else {
        api.enterGarage?.(cmd.args[0]);
      }
      return;
    case 'updateGarageCar':
      api.updateGarageCar?.(cmd.args[0]);
      return;
    case 'setGarageView':
      api.setGarageView?.(cmd.args[0]);
      return;
    case 'pulseGarageSiren':
      if (cmd.args[0] !== undefined) {
        api.pulseGarageSiren?.(cmd.args[0]);
      } else {
        api.pulseGarageSiren?.();
      }
      return;
    case 'exitGarage':
      api.exitGarage?.();
      return;
  }
}

/**
 * Loads the Godot 4 WebAssembly engine onto `canvas` and returns a typed, queue-safe
 * `GodotBridgeClient`. Reports explicit errors when engine artifacts are unavailable.
 */
export function loadGodotWebEngine(
  canvas: GodotCanvasLike | null,
  options: LoadGodotEngineOptions = {},
): GodotBridgeClient {
  const deps = options.deps ?? {};
  const activeBaseUrl = resolveGodotBaseUrl(options.baseUrl);
  const embeddedMode = options.embeddedMode ?? true;
  const win: GodotBridgeWindowLike =
    deps.windowObj ??
    (typeof window !== 'undefined' ? (window as unknown as GodotBridgeWindowLike) : {});
  const scriptLoader = deps.loadScript ?? defaultLoadScript;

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
    const event = toTypedGodotEvent(type, payloadJson);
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

    const probe = await probeGodotWebScript(activeBaseUrl, deps.fetchFn);
    if (disposed) return;

    if (!probe.available) {
      reportError(`Godot Web script unavailable at ${probe.scriptUrl} (${probe.reason ?? 'not-found'})`);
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
        const canBootPrefetched =
          typeof win.Godot === 'function' &&
          typeof activeEngine.config?.getModuleConfig === 'function' &&
          typeof activeEngine.config?.getGodotConfig === 'function';
        const chunkedEnabled = isChunkedWasmDevEnabled(deps.enableChunkedWasm);

        let prefetchedWasm: Response | null = null;
        if (canBootPrefetched) {
          if (chunkedEnabled) {
            prefetchedWasm = await prefetchChunkedGzipWasm(
              wasmUrl,
              deps.fetchFn,
              (loaded, total) => onEngineProgress(loaded, total),
            );
          }
          if (!prefetchedWasm) {
            prefetchedWasm = await prefetchStaticGzipWasm(
              wasmUrl,
              deps.fetchFn,
              (loaded, total) => onEngineProgress(loaded, total),
            );
          }
        }
        if (disposed) return;

        if (prefetchedWasm && canBootPrefetched && typeof win.Godot === 'function') {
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
            cacheMode: chunkedEnabled ? 'no-store' : 'default',
            tryStaticGzipPack: !chunkedEnabled,
            isDisposed: () => disposed,
          });
        } else {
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
    loadScene(scene: Scene | ResolvedScene | string) {
      const json = typeof scene === 'string' ? scene : JSON.stringify(scene);
      sendOrQueue({ method: 'loadScene', args: [json] });
    },
    setPaused(paused: boolean) {
      sendOrQueue({ method: 'setPaused', args: [Boolean(paused)] });
    },
    nextScene() {
      sendOrQueue({ method: 'nextScene', args: [] });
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
    setFpsCap(cap: number) {
      const normalized = !Number.isFinite(cap) || cap <= 0 ? 0 : cap <= 30 ? 30 : 60;
      sendOrQueue({ method: 'setFpsCap', args: [normalized] });
    },
    setDiagnosticScale(scale: number) {
      const clamped =
        !Number.isFinite(scale) || scale <= 0 ? 0 : Math.max(0.25, Math.min(2.0, scale));
      sendOrQueue({ method: 'setDiagnosticScale', args: [clamped] });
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
    setSceneCombo(combo: SceneComboPatch | string) {
      const json = typeof combo === 'string' ? combo : JSON.stringify(combo);
      sendOrQueue({ method: 'setSceneCombo', args: [json] });
    },
    enterGarage(car: CarCustomization | string, view?: GarageViewOptions | string) {
      const carJson = typeof car === 'string' ? car : JSON.stringify(car);
      if (view !== undefined) {
        const viewJson = serializeGarageViewOptions(view);
        sendOrQueue({ method: 'enterGarage', args: [carJson, viewJson] });
      } else {
        sendOrQueue({ method: 'enterGarage', args: [carJson] });
      }
    },
    updateGarageCar(car: CarCustomization | string) {
      const carJson = typeof car === 'string' ? car : JSON.stringify(car);
      sendOrQueue({ method: 'updateGarageCar', args: [carJson] });
    },
    setGarageView(view: GarageViewOptions | string) {
      const viewJson = serializeGarageViewOptions(view);
      sendOrQueue({ method: 'setGarageView', args: [viewJson] });
    },
    pulseGarageSiren(sirenKind?: SirenKind | string) {
      if (sirenKind !== undefined) {
        sendOrQueue({ method: 'pulseGarageSiren', args: [String(sirenKind)] });
      } else {
        sendOrQueue({ method: 'pulseGarageSiren', args: [] });
      }
    },
    exitGarage() {
      sendOrQueue({ method: 'exitGarage', args: [] });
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
