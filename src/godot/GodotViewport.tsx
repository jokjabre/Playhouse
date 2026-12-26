import { useEffect, useMemo, useRef, useState } from 'react';
import { APP_NAME } from '../appMeta';
import { attachDevAudioHotSwap } from './devAudioHotSwap';
import { computeFramedViewport } from '../rendering/framingController';
import {
  computeEffectivePixelRatio,
  detectGraphicsProfile,
  type GraphicsProfile,
} from '../rendering/graphicsProfile';
import { createViewportInputController, type TouchDriveInput } from '../rendering/inputController';
import {
  createMediaRecorderEngine,
  type RecorderStatus,
  type RecordingFormat,
  triggerVideoDownload,
} from '../rendering/recorder';
import type {
  CameraMode,
  CarCustomization,
  CustomCameraRig,
  DriveMode,
  FpsCapSetting,
  GamePhase,
  GarageCameraPreset,
  GarageViewOptions,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  HudTelemetry,
  LightingMode,
  QualityMode,
  RenderDiagnostics,
  Scene,
  SirenKind,
  SirenMode,
  SoundPackId,
  UiTier,
  ViewportFraming,
} from '../types';
import {
  type GodotBridgeClient,
  type GodotBridgeMode,
  type GodotLoadProgress,
  loadGodotWebEngine,
  normalizeGodotBaseUrl,
} from './godotBridge';
import { createWsGodotBridgeClient, parseWsHostUrl } from './wsBridgeClient';
import { useGodotBridgeSync } from './useGodotBridgeSync';

export interface ViewportRecorderHandle {
  getCanvas?: () => HTMLCanvasElement | null;
  isSupported: () => boolean;
  startRecording: (fileNameBase?: string, preferredFormat?: RecordingFormat) => Promise<void>;
  stopRecording: () => Promise<void>;
  getStatus: () => RecorderStatus;
  getElapsedSec: () => number;
}

export interface GarageBridgeHandle {
  enterGarage: (car: CarCustomization, view?: GarageViewOptions) => void;
  updateGarageCar: (car: CarCustomization) => void;
  setGarageView: (view: GarageViewOptions) => void;
  pulseGarageSiren: (sirenKind?: SirenKind) => void;
  exitGarage: () => void;
}

const GARAGE_PRESET_ANGLES: Record<
  GarageCameraPreset,
  { yaw: number; pitch: number; dist: number }
> = {
  'three-quarter': { yaw: 0.62, pitch: 0.3, dist: 3.55 },
  side: { yaw: 1.57, pitch: 0.18, dist: 3.7 },
  top: { yaw: 0.35, pitch: 1.24, dist: 3.85 },
  rear: { yaw: -2.52, pitch: 0.3, dist: 3.55 },
};

function clampNumber(value: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, value));
}

export interface GodotViewportProps {
  scene: Scene;
  proceduralSeed: number;
  raceRunId: number;
  phase: GamePhase;
  uiTier: UiTier;
  driveMode: DriveMode;
  autoPilot: boolean;
  paused: boolean;
  cameraMode: CameraMode;
  customCamera: CustomCameraRig;
  lightingMode: LightingMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  soundPack: SoundPackId;
  muted: boolean;
  autoVariety?: boolean;
  garageView?: GarageViewOptions | null;
  viewportFraming: ViewportFraming;
  graphicsQuality?: GraphicsQuality | null;
  qualityMode?: QualityMode;
  fpsCap?: FpsCapSetting;
  diagnosticScale?: number;
  cleanRecordingMode?: boolean;
  baseUrl?: string;
  shuffleTrackSignal?: number;
  sirenPulseSignal?: number;
  nextSceneSignal?: number;
  garageBridgeRef?: { current: GarageBridgeHandle | null };
  nudgePackRef?: { current: ((kind: 'drop' | 'rail-kick' | 'speed-pulse') => void) | null };
  recorderRef?: { current: ViewportRecorderHandle | null };
  touchInputRef?: { current: TouchDriveInput };
  syncDriveInputRef?: { current: (() => void) | null };
  onGarageOrbitChange?: (patch: {
    orbitYaw: number;
    orbitPitch: number;
    zoomDist: number;
    autoSpin: boolean;
  }) => void;
  onGraphicsProfileResolved?: (tier: GraphicsTier, source: GraphicsProfileSource) => void;
  onAutoQualityCalibrated?: (quality: GraphicsQuality) => void;
  onRecorderStateChange?: (status: RecorderStatus, elapsedSec: number) => void;
  onRecorderError?: (message: string) => void;
  onDiagnosticsUpdate?: (diag: RenderDiagnostics) => void;
  onHudTelemetry?: (telemetry: HudTelemetry) => void;
  onRoundFinished?: () => void;
  onToggleDrawer: () => void;
  onCloseOverlay: () => void;
  onCameraCycle: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onToggleMute: () => void;
  onToggleCleanTv: () => void;
  onToggleCleanMode: () => void;
  onToggleRecord?: () => void;
  onTogglePause: () => void;
  onRestartRequest: () => void;
  onShuffleTrack: () => void;
  onPulseSiren?: () => void;
  onAudioUnlocked?: () => void;
  onCanvasTap?: () => void;
  onEngineReadyChange?: (ready: boolean) => void;
}

export function GodotViewport(props: GodotViewportProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const bridgeRef = useRef<GodotBridgeClient | null>(null);
  const graphicsProfileRef = useRef<GraphicsProfile>(
    detectGraphicsProfile(typeof window !== 'undefined' ? window.location.search : '', {
      savedQuality: props.graphicsQuality ?? null,
    }),
  );
  const propsRef = useRef(props);
  propsRef.current = props;
  const garageOrbitRef = useRef<{ yaw: number; pitch: number; dist: number }>({
    yaw: 0.62,
    pitch: 0.3,
    dist: 3.55,
  });

  useEffect(() => {
    const view = props.garageView;
    if (!view) return;
    if (view.cameraPreset && GARAGE_PRESET_ANGLES[view.cameraPreset]) {
      const preset = GARAGE_PRESET_ANGLES[view.cameraPreset];
      garageOrbitRef.current = {
        yaw: typeof view.orbitYaw === 'number' ? view.orbitYaw : preset.yaw,
        pitch: typeof view.orbitPitch === 'number' ? clampNumber(view.orbitPitch, 0.14, 1.35) : preset.pitch,
        dist: typeof view.zoomDist === 'number' ? clampNumber(view.zoomDist, 2.2, 6.8) : preset.dist,
      };
      return;
    }
    if (typeof view.orbitYaw === 'number') {
      garageOrbitRef.current.yaw = view.orbitYaw;
    }
    if (typeof view.orbitPitch === 'number') {
      garageOrbitRef.current.pitch = clampNumber(view.orbitPitch, 0.14, 1.35);
    }
    if (typeof view.zoomDist === 'number') {
      garageOrbitRef.current.dist = clampNumber(view.zoomDist, 2.2, 6.8);
    }
  }, [props.garageView]);

  const explicitBaseUrl = useMemo(() => normalizeGodotBaseUrl(props.baseUrl), [props.baseUrl]);
  const wsHostUrl = useMemo(
    () => (typeof window !== 'undefined' ? parseWsHostUrl(window.location.search) : null),
    [],
  );

  const [bridgeMode, setBridgeMode] = useState<GodotBridgeMode>('loading');
  const [retryCount, setRetryCount] = useState<number>(0);
  const [loadProgress, setLoadProgress] = useState<GodotLoadProgress>({
    phase: 'probing',
    loadedBytes: 0,
    totalBytes: 0,
    percent: 5,
    message: wsHostUrl
      ? `Connecting to native Host ${wsHostUrl}...`
      : `Initializing ${APP_NAME} Godot engine...`,
  });

  const bootKey = `${wsHostUrl ?? explicitBaseUrl ?? ''}:${retryCount}`;

  // Mount & resize the framed canvas, boot Godot bridge, wire MediaRecorder & input controller once.
  useEffect(() => {
    const container = containerRef.current;
    const canvas = canvasRef.current;
    if (!container || !canvas) return;

    // Never initialize Godot WASM in Phone Remote mode even if mounted accidentally
    if (typeof window !== 'undefined' && new URLSearchParams(window.location.search).has('remote')) {
      return;
    }

    setBridgeMode('loading');
    propsRef.current.onEngineReadyChange?.(false);
    setLoadProgress({
      phase: 'probing',
      loadedBytes: 0,
      totalBytes: 0,
      percent: 5,
      message: `Initializing ${APP_NAME} Godot engine...`,
    });

    const toEvenPixels = (value: number): number => {
      const rounded = Math.max(2, Math.round(value));
      return rounded - (rounded % 2);
    };

    const applyFramingLayout = () => {
      const containerW = container.clientWidth || window.innerWidth;
      const containerH = Math.max(1, container.clientHeight || window.innerHeight);
      const rect = computeFramedViewport(containerW, containerH, propsRef.current.viewportFraming);
      const dpr = computeEffectivePixelRatio(graphicsProfileRef.current, rect.width, 1.0);
      const nextWidth = toEvenPixels(rect.width * dpr);
      const nextHeight = toEvenPixels(rect.height * dpr);

      canvas.style.width = `${rect.width}px`;
      canvas.style.height = `${rect.height}px`;
      canvas.style.left = `${rect.offsetX}px`;
      canvas.style.top = `${rect.offsetY}px`;
      if (canvas.width !== nextWidth) {
        canvas.width = nextWidth;
      }
      if (canvas.height !== nextHeight) {
        canvas.height = nextHeight;
      }
    };

    applyFramingLayout();
    const resizeObserver = new ResizeObserver(applyFramingLayout);
    resizeObserver.observe(container);

    const onProgress = (progress: GodotLoadProgress) => {
      setLoadProgress(progress);
      if (progress.phase === 'ready') {
        setBridgeMode('godot');
        propsRef.current.onEngineReadyChange?.(true);
      } else if (progress.phase === 'error') {
        setBridgeMode('error');
        propsRef.current.onEngineReadyChange?.(false);
      }
    };

    const bridge = wsHostUrl
      ? createWsGodotBridgeClient(wsHostUrl, {
          embeddedMode: true,
          onProgress,
        })
      : loadGodotWebEngine(canvas, {
          baseUrl: explicitBaseUrl,
          embeddedMode: true,
          onProgress,
        });
    bridgeRef.current = bridge;

    let detachDevAudio: (() => void) | null = null;
    const unsubscribe = bridge.subscribeEvents((event) => {
      if (event.type === 'ready') {
        setBridgeMode('godot');
        applyFramingLayout();
        if (!wsHostUrl && import.meta.hot && !detachDevAudio) {
          detachDevAudio = attachDevAudioHotSwap(bridge);
        }
        return;
      }
      if (event.type === 'stateChanged') {
        const nextMode = event.payload.qualityMode;
        const isConcreteQuality =
          nextMode === 'ultra' ||
          nextMode === 'high' ||
          nextMode === 'medium' ||
          nextMode === 'tv-low';
        if (
          isConcreteQuality &&
          propsRef.current.graphicsQuality == null &&
          propsRef.current.qualityMode === 'auto'
        ) {
          propsRef.current.onAutoQualityCalibrated?.(nextMode);
        }
        return;
      }
      if (event.type === 'diagnostics') {
        const profile = graphicsProfileRef.current;
        propsRef.current.onDiagnosticsUpdate?.({
          fps: Math.round(event.payload.fps),
          tier: profile.tier,
          isWebGl2: profile.isWebGl2,
          gpuRenderer:
            profile.gpuRenderer && profile.gpuRenderer !== 'unknown'
              ? `Godot 4.4 (${profile.gpuRenderer})`
              : 'Godot 4.4 WebGL2 (WASM)',
          canvasWidth: event.payload.canvasWidth || canvas.width,
          canvasHeight: event.payload.canvasHeight || canvas.height,
          drawCalls: event.payload.drawCalls,
          triangles: event.payload.triangles,
          maxFps: propsRef.current.fpsCap ?? profile.maxFps,
          simMs: event.payload.simMs,
          visMs: event.payload.visMs,
          substeps: event.payload.substeps,
          gpuTier: event.payload.gpuTier,
          cpuBudget: event.payload.cpuBudget,
        });
        return;
      }
      if (event.type === 'hudTelemetry') {
        propsRef.current.onHudTelemetry?.(event.payload);
        return;
      }
      if (event.type === 'roundFinished') {
        propsRef.current.onRoundFinished?.();
      }
    });

    // Wire MediaRecorder directly to the Godot WebGL2 canvas
    const recorderEngine = createMediaRecorderEngine();
    let recTicker: number | null = null;
    const clearRecTicker = () => {
      if (recTicker !== null) {
        window.clearInterval(recTicker);
        recTicker = null;
      }
    };

    if (propsRef.current.recorderRef) {
      propsRef.current.recorderRef.current = {
        getCanvas: () => canvasRef.current,
        isSupported: () => recorderEngine.isSupported(),
        getStatus: () => recorderEngine.getStatus(),
        getElapsedSec: () => recorderEngine.getElapsedSec(),
        startRecording: async (fileNameBase?: string, preferredFormat?: RecordingFormat) => {
          const activeCanvas = canvasRef.current;
          if (!activeCanvas) {
            throw new Error('Godot viewport canvas is not mounted.');
          }
          await recorderEngine.start({
            canvas: activeCanvas,
            targetFps: 60,
            fileNameBase,
            preferredFormat,
            onUnexpectedStop: (err) => {
              clearRecTicker();
              propsRef.current.onRecorderStateChange?.('idle', 0);
              propsRef.current.onRecorderError?.(
                err?.message || 'Recording stopped unexpectedly.',
              );
            },
          });
          propsRef.current.onRecorderStateChange?.('recording', 0);
          clearRecTicker();
          let lastReportedSec = 0;
          recTicker = window.setInterval(() => {
            if (recorderEngine.getStatus() === 'recording') {
              const nextSec = Math.floor(recorderEngine.getElapsedSec());
              if (nextSec !== lastReportedSec) {
                lastReportedSec = nextSec;
                propsRef.current.onRecorderStateChange?.('recording', nextSec);
              }
            }
          }, 500);
        },
        stopRecording: async () => {
          clearRecTicker();
          if (recorderEngine.getStatus() !== 'recording') {
            propsRef.current.onRecorderStateChange?.('idle', 0);
            return;
          }
          propsRef.current.onRecorderStateChange?.(
            'finalizing',
            Math.floor(recorderEngine.getElapsedSec()),
          );
          try {
            const result = await recorderEngine.stop();
            triggerVideoDownload(result.blob, result.suggestedFilename);
          } finally {
            propsRef.current.onRecorderStateChange?.('idle', 0);
          }
        },
      };
    }

    const pushDriveInput = (input: TouchDriveInput) => {
      bridgeRef.current?.setDriveInput(input.steer, input.throttle, input.brake, input.airPitch);
    };

    const pushCameraPointer = (orbitAngle: number, zoomOffset: number) => {
      bridgeRef.current?.setCameraPointer(orbitAngle, zoomOffset);
    };

    if (propsRef.current.nudgePackRef) {
      propsRef.current.nudgePackRef.current = (kind) => {
        bridgeRef.current?.nudgePack(kind);
      };
    }

    if (propsRef.current.garageBridgeRef) {
      propsRef.current.garageBridgeRef.current = {
        enterGarage: (car, view) => bridgeRef.current?.enterGarage(car, view),
        updateGarageCar: (car) => bridgeRef.current?.updateGarageCar(car),
        setGarageView: (view) => bridgeRef.current?.setGarageView(view),
        pulseGarageSiren: (sirenKind) => bridgeRef.current?.pulseGarageSiren(sirenKind),
        exitGarage: () => bridgeRef.current?.exitGarage(),
      };
    }

    const inputCtrl = createViewportInputController(canvas, () => ({
      phase: propsRef.current.phase,
      uiTier: propsRef.current.uiTier,
      driveMode: propsRef.current.driveMode,
      autoPilot: propsRef.current.autoPilot,
      touchInput: propsRef.current.touchInputRef?.current,
      onDriveInputChange: pushDriveInput,
      onCameraPointerChange: pushCameraPointer,
      onToggleDrawer: propsRef.current.onToggleDrawer,
      onCloseOverlay: propsRef.current.onCloseOverlay,
      onCameraCycle: propsRef.current.onCameraCycle,
      onSelectCamera: propsRef.current.onSelectCamera,
      onToggleCleanTv: propsRef.current.onToggleCleanTv,
      onToggleCleanMode: propsRef.current.onToggleCleanMode,
      onToggleRecord: propsRef.current.onToggleRecord,
      onTogglePause: propsRef.current.onTogglePause,
      onShuffleTrack: propsRef.current.onShuffleTrack,
      onToggleMute: propsRef.current.onToggleMute,
      onRestartRequest: propsRef.current.onRestartRequest,
      onPulseSiren: () => {
        propsRef.current.onPulseSiren?.();
      },
      onCanvasTap: propsRef.current.onCanvasTap,
      onUnlockAudio: () => propsRef.current.onAudioUnlocked?.(),
    }));

    if (propsRef.current.syncDriveInputRef) {
      propsRef.current.syncDriveInputRef.current = () => {
        pushDriveInput(inputCtrl.getManualDriveInput());
      };
    }

    // Interactive Garage Showroom camera orbit (mouse drag / 1-finger touch) & zoom (wheel / 2-finger pinch)
    let isGarageMouseDragging = false;
    let lastGaragePointerX = 0;
    let lastGaragePointerY = 0;
    let lastTouchX = 0;
    let lastTouchY = 0;
    let lastPinchDist = 0;

    const pushGarageOrbit = () => {
      const orbit = garageOrbitRef.current;
      const patch = {
        orbitYaw: orbit.yaw,
        orbitPitch: orbit.pitch,
        zoomDist: orbit.dist,
        autoSpin: false,
      };
      bridgeRef.current?.setGarageView(patch);
      propsRef.current.onGarageOrbitChange?.(patch);
    };

    const handleGaragePointerDown = (e: PointerEvent) => {
      if (propsRef.current.uiTier !== 'garage' || e.pointerType === 'touch') return;
      propsRef.current.onAudioUnlocked?.();
      isGarageMouseDragging = true;
      lastGaragePointerX = e.clientX;
      lastGaragePointerY = e.clientY;
    };

    const handleGaragePointerMove = (e: PointerEvent) => {
      if (!isGarageMouseDragging || propsRef.current.uiTier !== 'garage') return;
      const dx = e.clientX - lastGaragePointerX;
      const dy = e.clientY - lastGaragePointerY;
      lastGaragePointerX = e.clientX;
      lastGaragePointerY = e.clientY;
      if (dx === 0 && dy === 0) return;
      garageOrbitRef.current.yaw -= dx * 0.0085;
      garageOrbitRef.current.pitch = clampNumber(
        garageOrbitRef.current.pitch + dy * 0.0065,
        0.14,
        1.35,
      );
      pushGarageOrbit();
    };

    const handleGaragePointerUp = () => {
      isGarageMouseDragging = false;
    };

    const handleGarageWheel = (e: WheelEvent) => {
      if (propsRef.current.uiTier !== 'garage') return;
      e.preventDefault();
      const step = Math.sign(e.deltaY) * 0.32;
      garageOrbitRef.current.dist = clampNumber(garageOrbitRef.current.dist + step, 2.2, 6.8);
      pushGarageOrbit();
    };

    const handleCanvasTouchStart = (e: TouchEvent) => {
      propsRef.current.onAudioUnlocked?.();
      e.preventDefault();
      if (propsRef.current.uiTier === 'garage') {
        if (e.touches.length === 1) {
          lastTouchX = e.touches[0].clientX;
          lastTouchY = e.touches[0].clientY;
          lastPinchDist = 0;
        } else if (e.touches.length >= 2) {
          lastPinchDist = Math.hypot(
            e.touches[0].clientX - e.touches[1].clientX,
            e.touches[0].clientY - e.touches[1].clientY,
          );
        }
      }
    };

    const handleCanvasTouchMove = (e: TouchEvent) => {
      if (propsRef.current.uiTier !== 'garage') return;
      e.preventDefault();
      if (e.touches.length === 1) {
        const dx = e.touches[0].clientX - lastTouchX;
        const dy = e.touches[0].clientY - lastTouchY;
        lastTouchX = e.touches[0].clientX;
        lastTouchY = e.touches[0].clientY;
        if (dx === 0 && dy === 0) return;
        garageOrbitRef.current.yaw -= dx * 0.01;
        garageOrbitRef.current.pitch = clampNumber(
          garageOrbitRef.current.pitch + dy * 0.0075,
          0.14,
          1.35,
        );
        pushGarageOrbit();
      } else if (e.touches.length >= 2) {
        const nextDist = Math.hypot(
          e.touches[0].clientX - e.touches[1].clientX,
          e.touches[0].clientY - e.touches[1].clientY,
        );
        if (lastPinchDist > 0) {
          const delta = (lastPinchDist - nextDist) * 0.012;
          garageOrbitRef.current.dist = clampNumber(
            garageOrbitRef.current.dist + delta,
            2.2,
            6.8,
          );
          pushGarageOrbit();
        }
        lastPinchDist = nextDist;
      }
    };

    const handleCanvasTouchEnd = (e: TouchEvent) => {
      if (propsRef.current.uiTier === 'garage') {
        if (e.touches.length === 1) {
          lastTouchX = e.touches[0].clientX;
          lastTouchY = e.touches[0].clientY;
        }
        lastPinchDist = 0;
        return;
      }
      if (propsRef.current.driveMode === 'auto' && e.touches.length === 0) {
        propsRef.current.onCanvasTap?.();
      }
    };

    canvas.addEventListener('pointerdown', handleGaragePointerDown);
    window.addEventListener('pointermove', handleGaragePointerMove);
    window.addEventListener('pointerup', handleGaragePointerUp);
    window.addEventListener('blur', handleGaragePointerUp);
    canvas.addEventListener('wheel', handleGarageWheel, { passive: false });
    canvas.addEventListener('touchstart', handleCanvasTouchStart, { passive: false });
    canvas.addEventListener('touchmove', handleCanvasTouchMove, { passive: false });
    canvas.addEventListener('touchend', handleCanvasTouchEnd, { passive: true });

    return () => {
      const wasActive = recorderEngine.getStatus() !== 'idle';
      clearRecTicker();
      resizeObserver.disconnect();
      canvas.removeEventListener('pointerdown', handleGaragePointerDown);
      window.removeEventListener('pointermove', handleGaragePointerMove);
      window.removeEventListener('pointerup', handleGaragePointerUp);
      window.removeEventListener('blur', handleGaragePointerUp);
      canvas.removeEventListener('wheel', handleGarageWheel);
      canvas.removeEventListener('touchstart', handleCanvasTouchStart);
      canvas.removeEventListener('touchmove', handleCanvasTouchMove);
      canvas.removeEventListener('touchend', handleCanvasTouchEnd);
      if (propsRef.current.syncDriveInputRef) {
        propsRef.current.syncDriveInputRef.current = null;
      }
      if (propsRef.current.nudgePackRef) {
        propsRef.current.nudgePackRef.current = null;
      }
      if (propsRef.current.garageBridgeRef) {
        propsRef.current.garageBridgeRef.current = null;
      }
      inputCtrl.dispose();
      recorderEngine.dispose();
      if (wasActive) {
        propsRef.current.onRecorderStateChange?.('idle', 0);
      }
      if (propsRef.current.recorderRef) {
        propsRef.current.recorderRef.current = null;
      }
      detachDevAudio?.();
      detachDevAudio = null;
      unsubscribe();
      bridge.dispose();
      bridgeRef.current = null;
    };
  }, [explicitBaseUrl, wsHostUrl, retryCount]);

  // Re-evaluate graphics profile and reframe canvas whenever ViewportFraming or graphicsQuality changes
  useEffect(() => {
    const profile = detectGraphicsProfile(
      typeof window !== 'undefined' ? window.location.search : '',
      { savedQuality: props.graphicsQuality ?? null },
    );
    graphicsProfileRef.current = profile;
    propsRef.current.onGraphicsProfileResolved?.(profile.tier, profile.source);

    const container = containerRef.current;
    const canvas = canvasRef.current;
    if (!container || !canvas) return;
    const containerW = container.clientWidth || window.innerWidth;
    const containerH = Math.max(1, container.clientHeight || window.innerHeight);
    const rect = computeFramedViewport(containerW, containerH, props.viewportFraming);
    const dpr = computeEffectivePixelRatio(profile, rect.width, 1.0);
    const nextWidth = Math.max(2, Math.round(rect.width * dpr) - (Math.round(rect.width * dpr) % 2));
    const nextHeight = Math.max(
      2,
      Math.round(rect.height * dpr) - (Math.round(rect.height * dpr) % 2),
    );
    canvas.style.width = `${rect.width}px`;
    canvas.style.height = `${rect.height}px`;
    canvas.style.left = `${rect.offsetX}px`;
    canvas.style.top = `${rect.offsetY}px`;
    if (canvas.width !== nextWidth) {
      canvas.width = nextWidth;
    }
    if (canvas.height !== nextHeight) {
      canvas.height = nextHeight;
    }
  }, [props.viewportFraming, props.graphicsQuality]);

  useGodotBridgeSync({
    bridgeRef,
    bootKey,
    scene: props.scene,
    proceduralSeed: props.proceduralSeed,
    raceRunId: props.raceRunId,
    uiTier: props.uiTier,
    driveMode: props.driveMode,
    paused: props.paused,
    cameraMode: props.cameraMode,
    customCamera: props.customCamera,
    lightingMode: props.lightingMode,
    sirenMode: props.sirenMode,
    emergencyLightsEnabled: props.emergencyLightsEnabled,
    simSpeed: props.simSpeed,
    soundPack: props.soundPack,
    muted: props.muted,
    autoVariety: props.autoVariety,
    graphicsQuality: props.graphicsQuality,
    qualityMode: props.qualityMode,
    fpsCap: props.fpsCap,
    diagnosticScale: props.diagnosticScale,
    shuffleTrackSignal: props.shuffleTrackSignal,
    sirenPulseSignal: props.sirenPulseSignal,
    nextSceneSignal: props.nextSceneSignal,
  });

  const showLoadingOverlay = loadProgress.phase === 'probing' || loadProgress.phase === 'loading';
  const showErrorOverlay = loadProgress.phase === 'error';

  return (
    <div
      ref={containerRef}
      data-testid="godot-viewport"
      data-engine-mode={bridgeMode}
      data-framing={props.viewportFraming}
      onContextMenu={(e) => e.preventDefault()}
      className="fixed inset-0 bg-slate-950 overflow-hidden no-touch-callout"
    >
      <canvas
        ref={canvasRef}
        id="playhouse-godot-canvas"
        data-testid="godot-canvas"
        onContextMenu={(e) => e.preventDefault()}
        className="block absolute no-touch-callout"
      />

      {wsHostUrl && bridgeMode === 'godot' && (
        <div
          data-testid="native-host-studio-banner"
          className="absolute inset-0 flex flex-col items-center justify-center bg-slate-950/90 px-6 text-center pointer-events-none"
        >
          <div className="max-w-md space-y-2 rounded-2xl border border-slate-700/70 bg-slate-900/80 px-6 py-5 shadow-xl">
            <div className="font-display text-base font-bold text-white">
              Native PC Host Connected
            </div>
            <p className="text-xs font-mono text-slate-300 break-all">{wsHostUrl}</p>
            <p className="text-xs text-slate-400">
              Controls and Studio edits apply live to the native GPU engine. Watch video on the
              PC Host window or open the Web Receiver.
            </p>
          </div>
        </div>
      )}

      {showLoadingOverlay && (
        <div
          data-testid="godot-loading-overlay"
          role="status"
          aria-live="polite"
          className="absolute inset-0 z-10 flex flex-col items-center justify-center bg-slate-950/88 backdrop-blur-sm px-6 text-center"
        >
          <div className="w-full max-w-xs space-y-3">
            <div className="font-display font-bold text-base tracking-wide text-white">
              {APP_NAME} 3D Engine
            </div>
            <div className="w-full h-2 rounded-full bg-slate-800 overflow-hidden">
              <div
                className="h-full bg-[#FF5A0A] transition-all duration-200"
                style={{ width: `${Math.max(5, Math.min(100, loadProgress.percent))}%` }}
              />
            </div>
            <div className="flex items-center justify-between text-xs text-slate-300 font-telemetry">
              <span>{loadProgress.message}</span>
              <span>{Math.round(loadProgress.percent)}%</span>
            </div>
          </div>
        </div>
      )}

      {showErrorOverlay && (
        <div
          data-testid="godot-error-overlay"
          role="alert"
          className="absolute inset-0 z-20 flex flex-col items-center justify-center bg-slate-950/92 backdrop-blur-sm px-6 text-center"
        >
          <div className="w-full max-w-md space-y-4 rounded-2xl border border-red-500/30 bg-slate-900/90 p-6 shadow-2xl">
            <div className="font-display font-bold text-lg tracking-wide text-white">
              {APP_NAME} 3D Engine Failed to Load
            </div>
            <p className="text-xs font-mono text-red-200 break-words">{loadProgress.message}</p>
            <button
              type="button"
              onClick={() => setRetryCount((c) => c + 1)}
              className="rounded-xl bg-[#FF5A0A] px-4 py-2 text-sm font-semibold text-white hover:bg-[#ff6d24] cursor-pointer"
            >
              Retry
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
