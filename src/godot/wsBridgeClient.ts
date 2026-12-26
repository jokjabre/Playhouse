/**
 * Headless WebSocket Studio bridge client matching `contracts/stream-protocol.md` §6.
 * Zero React imports — implements `GodotBridgeClient` so the existing React Studio,
 * Workshop, Garage, and Settings UI can control a native desktop PC Host without
 * loading Godot WASM/PCK assets.
 */
import {
  encodeWsCommandEnvelope,
  parseWsAckEnvelope,
  parseWsEventEnvelope,
} from '../cloud/streamProtocol';
import type {
  CameraMode,
  CarCustomization,
  CustomCameraRig,
  DriveMode,
  GarageViewOptions,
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
  type GodotBridgeClient,
  type GodotBridgeMode,
  type GodotEvent,
  type GodotEventListener,
  type GodotLoadProgress,
  serializeGarageViewOptions,
  toTypedGodotEvent,
} from './godotBridge';

export interface WebSocketLike {
  readonly readyState: number;
  onopen: ((ev: unknown) => void) | null;
  onmessage: ((ev: { data: unknown }) => void) | null;
  onerror: ((ev: unknown) => void) | null;
  onclose: ((ev: unknown) => void) | null;
  send(data: string): void;
  close(): void;
}

export interface WsBridgeClientOptions {
  embeddedMode?: boolean;
  onProgress?: (progress: GodotLoadProgress) => void;
  createWebSocket?: (url: string) => WebSocketLike;
  reconnectBaseMs?: number;
  reconnectMaxMs?: number;
}

interface PendingWsCommand {
  method: string;
  args: unknown[];
}

const WS_OPEN = 1;
const DEFAULT_RECONNECT_BASE_MS = 800;
const DEFAULT_RECONNECT_MAX_MS = 5000;

export function parseWsHostUrl(search: string): string | null {
  if (!search) return null;
  const params = new URLSearchParams(search);
  const raw = params.get('host');
  if (!raw) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'ws:' && parsed.protocol !== 'wss:') {
      return null;
    }
    if (!parsed.hostname) return null;
    return parsed.toString();
  } catch {
    return null;
  }
}

export function createWsGodotBridgeClient(
  wsUrl: string,
  options: WsBridgeClientOptions = {},
): GodotBridgeClient {
  const embeddedMode = options.embeddedMode ?? true;
  const reconnectBaseMs = options.reconnectBaseMs ?? DEFAULT_RECONNECT_BASE_MS;
  const reconnectMaxMs = options.reconnectMaxMs ?? DEFAULT_RECONNECT_MAX_MS;
  const createSocket =
    options.createWebSocket ?? ((url: string) => new WebSocket(url) as unknown as WebSocketLike);

  let mode: GodotBridgeMode = 'loading';
  let isReady = false;
  let disposed = false;
  let errorMessage: string | null = null;
  let socket: WebSocketLike | null = null;
  let reconnectTimer: ReturnType<typeof setTimeout> | null = null;
  let reconnectAttempts = 0;
  let nextCmdId = 1;

  const listeners = new Set<GodotEventListener>();
  const commandQueue: PendingWsCommand[] = [];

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
        // Isolate subscriber errors so one listener never disrupts the bridge
      }
    }
  };

  const sendRawCommand = (method: string, args: unknown[]) => {
    if (!socket || socket.readyState !== WS_OPEN) return false;
    const id = nextCmdId++;
    const payload = encodeWsCommandEnvelope(method, args, id);
    try {
      socket.send(payload);
      return true;
    } catch {
      return false;
    }
  };

  const flushQueue = () => {
    if (disposed || !isReady) return;
    while (commandQueue.length > 0) {
      const next = commandQueue[0];
      if (!sendRawCommand(next.method, next.args)) {
        break;
      }
      commandQueue.shift();
    }
  };

  const sendOrQueue = (method: string, args: unknown[]) => {
    if (disposed) return;
    if (isReady && sendRawCommand(method, args)) {
      return;
    }
    commandQueue.push({ method, args });
  };

  const clearReconnectTimer = () => {
    if (reconnectTimer !== null) {
      clearTimeout(reconnectTimer);
      reconnectTimer = null;
    }
  };

  const scheduleReconnect = () => {
    if (disposed || reconnectTimer !== null) return;
    const delay = Math.min(reconnectMaxMs, reconnectBaseMs * Math.pow(2, reconnectAttempts));
    reconnectAttempts = Math.min(reconnectAttempts + 1, 6);
    reconnectTimer = setTimeout(() => {
      reconnectTimer = null;
      connect();
    }, delay);
  };

  const handleMessage = (rawData: unknown) => {
    if (disposed || typeof rawData !== 'string') return;

    const eventEnvelope = parseWsEventEnvelope(rawData);
    if (eventEnvelope) {
      const typed = toTypedGodotEvent(eventEnvelope.event, eventEnvelope.payload);
      if (!typed) return;
      if (typed.type === 'ready') {
        isReady = true;
        mode = 'godot';
        errorMessage = null;
        if (embeddedMode) {
          sendRawCommand('setEmbeddedMode', [true]);
        }
        flushQueue();
        notifyProgress({
          phase: 'ready',
          loadedBytes: 1,
          totalBytes: 1,
          percent: 100,
          message: `Connected to native Host (${wsUrl})`,
        });
      }
      emitToListeners(typed);
      return;
    }

    // Ack envelopes are parsed/validated and safely ignored if no pending promise map is attached.
    parseWsAckEnvelope(rawData);
  };

  const connect = () => {
    if (disposed) return;
    clearReconnectTimer();
    notifyProgress({
      phase: 'loading',
      loadedBytes: 0,
      totalBytes: 0,
      percent: 25,
      message: `Connecting to native Host ${wsUrl}...`,
    });

    let ws: WebSocketLike;
    try {
      ws = createSocket(wsUrl);
    } catch (err) {
      const reason = err instanceof Error ? err.message : 'ws-connect-failed';
      mode = 'error';
      errorMessage = reason;
      notifyProgress({
        phase: 'error',
        loadedBytes: 0,
        totalBytes: 0,
        percent: 0,
        message: reason,
      });
      scheduleReconnect();
      return;
    }

    socket = ws;
    ws.onopen = () => {
      if (disposed || socket !== ws) return;
      reconnectAttempts = 0;
      errorMessage = null;
      notifyProgress({
        phase: 'loading',
        loadedBytes: 0,
        totalBytes: 0,
        percent: 75,
        message: 'Connected — waiting for Host state...',
      });
    };
    ws.onmessage = (ev) => {
      if (disposed || socket !== ws) return;
      handleMessage(ev.data);
    };
    ws.onerror = () => {
      if (disposed || socket !== ws) return;
      errorMessage = `WebSocket error talking to ${wsUrl}`;
    };
    ws.onclose = () => {
      if (disposed || socket !== ws) return;
      socket = null;
      isReady = false;
      mode = 'loading';
      notifyProgress({
        phase: 'loading',
        loadedBytes: 0,
        totalBytes: 0,
        percent: 20,
        message: `Reconnecting to native Host ${wsUrl}...`,
      });
      scheduleReconnect();
    };
  };

  connect();

  return {
    get mode() {
      return mode;
    },
    get isReady() {
      return isReady;
    },
    get baseUrl() {
      return wsUrl;
    },
    get errorMessage() {
      return errorMessage;
    },
    loadScene(scene: Scene | ResolvedScene | string) {
      sendOrQueue('loadScene', [typeof scene === 'string' ? scene : JSON.stringify(scene)]);
    },
    setPaused(paused: boolean) {
      sendOrQueue('setPaused', [Boolean(paused)]);
    },
    nextScene() {
      sendOrQueue('nextScene', []);
    },
    shuffleTrack() {
      sendOrQueue('shuffleTrack', []);
    },
    setCameraMode(cameraMode: CameraMode | string) {
      sendOrQueue('setCameraMode', [String(cameraMode)]);
    },
    setCustomCamera(rig: CustomCameraRig | string) {
      sendOrQueue('setCustomCamera', [typeof rig === 'string' ? rig : JSON.stringify(rig)]);
    },
    setLightingMode(lightingMode: LightingMode | string) {
      sendOrQueue('setLightingMode', [String(lightingMode)]);
    },
    setSirenMode(sirenMode: SirenMode | string, lightsEnabled: boolean) {
      sendOrQueue('setSirenMode', [String(sirenMode), Boolean(lightsEnabled)]);
    },
    pulseSiren() {
      sendOrQueue('pulseSiren', []);
    },
    setSimSpeed(speed: number) {
      sendOrQueue('setSimSpeed', [Number(speed)]);
    },
    setSoundPack(packId: SoundPackId | string) {
      sendOrQueue('setSoundPack', [String(packId)]);
    },
    loadWavClip(packId: SoundPackId | string, clipKey: string, base64Wav: string) {
      sendOrQueue('loadWavClip', [String(packId), String(clipKey), String(base64Wav)]);
    },
    setQualityMode(quality: QualityMode | string) {
      sendOrQueue('setQualityMode', [String(quality)]);
    },
    setFpsCap(cap: number) {
      const normalized = !Number.isFinite(cap) || cap <= 0 ? 0 : cap <= 30 ? 30 : 60;
      sendOrQueue('setFpsCap', [normalized]);
    },
    setDiagnosticScale(scale: number) {
      const clamped =
        !Number.isFinite(scale) || scale <= 0 ? 0 : Math.max(0.25, Math.min(2.0, scale));
      sendOrQueue('setDiagnosticScale', [clamped]);
    },
    setMuted(muted: boolean) {
      sendOrQueue('setMuted', [Boolean(muted)]);
    },
    setEmbeddedMode(embedded: boolean) {
      sendOrQueue('setEmbeddedMode', [Boolean(embedded)]);
    },
    setDriveMode(driveMode: DriveMode | string) {
      sendOrQueue('setDriveMode', [String(driveMode)]);
    },
    setDriveInput(steer: number, throttle: number, brake: boolean, airPitch: number) {
      if (disposed || !isReady) return;
      sendRawCommand('setDriveInput', [
        Number.isFinite(steer) ? Math.max(-1, Math.min(1, steer)) : 0,
        Number.isFinite(throttle) ? Math.max(0, Math.min(1, throttle)) : 0,
        Boolean(brake),
        Number.isFinite(airPitch) ? Math.max(-1, Math.min(1, airPitch)) : 0,
      ]);
    },
    setPhysicsConfig(physics: Partial<PhysicsConfig> | string) {
      sendOrQueue('setPhysicsConfig', [
        typeof physics === 'string' ? physics : JSON.stringify(physics),
      ]);
    },
    setAutoVariety(enabled: boolean) {
      sendOrQueue('setAutoVariety', [Boolean(enabled)]);
    },
    nudgePack(kind: 'drop' | 'rail-kick' | 'speed-pulse') {
      sendOrQueue('nudgePack', [kind]);
    },
    setCameraPointer(orbitAngle: number, zoomOffset: number) {
      if (disposed || !isReady) return;
      sendRawCommand('setCameraPointer', [
        Number.isFinite(orbitAngle) ? orbitAngle : 0,
        Number.isFinite(zoomOffset) ? zoomOffset : 0,
      ]);
    },
    setSceneCombo(combo: SceneComboPatch | string) {
      sendOrQueue('setSceneCombo', [typeof combo === 'string' ? combo : JSON.stringify(combo)]);
    },
    enterGarage(car: CarCustomization | string, view?: GarageViewOptions | string) {
      const carJson = typeof car === 'string' ? car : JSON.stringify(car);
      if (view !== undefined) {
        sendOrQueue('enterGarage', [carJson, serializeGarageViewOptions(view)]);
      } else {
        sendOrQueue('enterGarage', [carJson]);
      }
    },
    updateGarageCar(car: CarCustomization | string) {
      sendOrQueue('updateGarageCar', [typeof car === 'string' ? car : JSON.stringify(car)]);
    },
    setGarageView(view: GarageViewOptions | string) {
      sendOrQueue('setGarageView', [serializeGarageViewOptions(view)]);
    },
    pulseGarageSiren(sirenKind?: SirenKind | string) {
      sendOrQueue('pulseGarageSiren', sirenKind !== undefined ? [String(sirenKind)] : []);
    },
    exitGarage() {
      sendOrQueue('exitGarage', []);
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
      clearReconnectTimer();
      commandQueue.length = 0;
      listeners.clear();
      if (socket) {
        try {
          socket.close();
        } catch {
          // Ignore close errors during teardown
        }
        socket = null;
      }
    },
  };
}
