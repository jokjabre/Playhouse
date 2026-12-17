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
  triggerVideoDownload,
} from '../rendering/recorder';
import type {
  CameraMode,
  CarCustomization,
  CustomCameraRig,
  DriveMode,
  GamePhase,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  LightingMode,
  QualityMode,
  RenderDiagnostics,
  ShowPreset,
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

export interface ViewportRecorderHandle {
  getCanvas?: () => HTMLCanvasElement | null;
  isSupported: () => boolean;
  startRecording: (fileNameBase?: string) => Promise<void>;
  stopRecording: () => Promise<void>;
  getStatus: () => RecorderStatus;
  getElapsedSec: () => number;
}

export interface GodotViewportProps {
  showPreset: ShowPreset;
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
  playerCar?: CarCustomization | null;
  viewportFraming: ViewportFraming;
  graphicsQuality?: GraphicsQuality | null;
  qualityMode?: QualityMode;
  cleanRecordingMode?: boolean;
  baseUrl?: string;
  shuffleTrackSignal?: number;
  sirenPulseSignal?: number;
  nextShowSignal?: number;
  nudgePackRef?: { current: ((kind: 'drop' | 'rail-kick' | 'speed-pulse') => void) | null };
  recorderRef?: { current: ViewportRecorderHandle | null };
  touchInputRef?: { current: TouchDriveInput };
  syncDriveInputRef?: { current: (() => void) | null };
  onGraphicsProfileResolved?: (tier: GraphicsTier, source: GraphicsProfileSource) => void;
  onRecorderStateChange?: (status: RecorderStatus, elapsedSec: number) => void;
  onRecorderError?: (message: string) => void;
  onDiagnosticsUpdate?: (diag: RenderDiagnostics) => void;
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

  const explicitBaseUrl = useMemo(() => normalizeGodotBaseUrl(props.baseUrl), [props.baseUrl]);

  const [bridgeMode, setBridgeMode] = useState<GodotBridgeMode>('loading');
  const [retryCount, setRetryCount] = useState<number>(0);
  const [loadProgress, setLoadProgress] = useState<GodotLoadProgress>({
    phase: 'probing',
    loadedBytes: 0,
    totalBytes: 0,
    percent: 5,
    message: `Initializing ${APP_NAME} Godot engine...`,
  });

  // Structural signature for full preset reloads (granular live controls use dedicated bridge methods).
  // Only track-geometry physics fields (trackLanes, railHeight) trigger a full course rebuild;
  // all other physics/visual sliders, lighting, colors, and transparency stream live via setPhysicsConfig().
  const structuralPresetKey = useMemo(() => {
    const p = props.showPreset;
    return JSON.stringify({
      id: p.id,
      name: p.name,
      trackStyleId: p.trackStyleId,
      customTrack: p.customTrack,
      carCount: p.carCount,
      startMode: p.startMode,
      fleetId: p.fleetId,
      customFleetSlots: p.fleetId === 'custom' ? p.customFleetSlots : [],
      trackLanes: p.physics.trackLanes,
      railHeight: p.physics.railHeight,
      runMode: p.runMode,
      finishMode: p.finishMode,
      locationId: p.locationId,
      seed: props.proceduralSeed,
      runId: props.raceRunId,
    });
  }, [props.showPreset, props.proceduralSeed, props.raceRunId]);

  const livePhysicsKey = useMemo(
    () => JSON.stringify(props.showPreset.physics),
    [props.showPreset.physics],
  );

  const playerCarKey = useMemo(
    () => (props.playerCar ? JSON.stringify(props.playerCar) : 'null'),
    [props.playerCar],
  );

  const customCameraKey = useMemo(() => JSON.stringify(props.customCamera), [props.customCamera]);
  const lastStructuralKeyRef = useRef<string>('');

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

    const bridge = loadGodotWebEngine(canvas, {
      baseUrl: explicitBaseUrl,
      embeddedMode: true,
      onProgress: (progress) => {
        setLoadProgress(progress);
        if (progress.phase === 'ready') {
          setBridgeMode('godot');
        } else if (progress.phase === 'error') {
          setBridgeMode('error');
        }
      },
    });
    bridgeRef.current = bridge;

    let detachDevAudio: (() => void) | null = null;
    const unsubscribe = bridge.subscribeEvents((event) => {
      if (event.type === 'ready') {
        setBridgeMode('godot');
        applyFramingLayout();
        if (import.meta.hot && !detachDevAudio) {
          detachDevAudio = attachDevAudioHotSwap(bridge);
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
          maxFps: profile.maxFps || 60,
        });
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
        startRecording: async (fileNameBase?: string) => {
          const activeCanvas = canvasRef.current;
          if (!activeCanvas) {
            throw new Error('Godot viewport canvas is not mounted.');
          }
          await recorderEngine.start({
            canvas: activeCanvas,
            targetFps: 60,
            fileNameBase,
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
          recTicker = window.setInterval(() => {
            if (recorderEngine.getStatus() === 'recording') {
              propsRef.current.onRecorderStateChange?.(
                'recording',
                Math.floor(recorderEngine.getElapsedSec()),
              );
            }
          }, 250);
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
        bridgeRef.current?.pulseSiren();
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

    const handleCanvasTouchStart = (e: TouchEvent) => {
      propsRef.current.onAudioUnlocked?.();
      e.preventDefault();
    };
    const handleCanvasTouchEnd = (e: TouchEvent) => {
      if (propsRef.current.driveMode === 'auto' && e.touches.length === 0) {
        propsRef.current.onCanvasTap?.();
      }
    };
    canvas.addEventListener('touchstart', handleCanvasTouchStart, { passive: false });
    canvas.addEventListener('touchend', handleCanvasTouchEnd, { passive: true });

    return () => {
      const wasActive = recorderEngine.getStatus() !== 'idle';
      clearRecTicker();
      resizeObserver.disconnect();
      canvas.removeEventListener('touchstart', handleCanvasTouchStart);
      canvas.removeEventListener('touchend', handleCanvasTouchEnd);
      if (propsRef.current.syncDriveInputRef) {
        propsRef.current.syncDriveInputRef.current = null;
      }
      if (propsRef.current.nudgePackRef) {
        propsRef.current.nudgePackRef.current = null;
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
  }, [explicitBaseUrl, retryCount]);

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

  // Sync structural preset changes to Godot without recreating the engine
  useEffect(() => {
    const bridge = bridgeRef.current;
    if (!bridge) return;
    lastStructuralKeyRef.current = structuralPresetKey;
    const payload: ShowPreset = {
      ...propsRef.current.showPreset,
      lockedSeed: propsRef.current.proceduralSeed,
    };
    bridge.loadPreset(payload);
  }, [structuralPresetKey, explicitBaseUrl, retryCount]);

  // Stream live physics, color, lighting-theme, and transparency updates without restarting the race
  useEffect(() => {
    const bridge = bridgeRef.current;
    if (!bridge) return;
    if (lastStructuralKeyRef.current !== structuralPresetKey) return;
    bridge.setPhysicsConfig(propsRef.current.showPreset.physics);
  }, [livePhysicsKey, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setPlayerCar(propsRef.current.playerCar ?? null);
  }, [playerCarKey, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setAutoVariety(Boolean(props.autoVariety));
  }, [props.autoVariety, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setPaused(props.paused);
  }, [props.paused, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setCameraMode(props.cameraMode);
  }, [props.cameraMode, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setCustomCamera(propsRef.current.customCamera);
  }, [customCameraKey, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setLightingMode(props.lightingMode);
  }, [props.lightingMode, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setSirenMode(props.sirenMode, props.emergencyLightsEnabled);
  }, [props.sirenMode, props.emergencyLightsEnabled, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setSimSpeed(props.simSpeed);
  }, [props.simSpeed, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setSoundPack(props.soundPack);
  }, [props.soundPack, explicitBaseUrl, retryCount]);

  useEffect(() => {
    const resolvedQuality: QualityMode = props.qualityMode ?? props.graphicsQuality ?? 'auto';
    bridgeRef.current?.setQualityMode(resolvedQuality);
  }, [props.qualityMode, props.graphicsQuality, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setMuted(props.muted);
  }, [props.muted, explicitBaseUrl, retryCount]);

  useEffect(() => {
    bridgeRef.current?.setDriveMode(props.driveMode);
    bridgeRef.current?.setDriveInput(0, 0, false, 0);
  }, [props.driveMode, explicitBaseUrl, retryCount]);

  useEffect(() => {
    if (props.paused || props.uiTier !== 'live' || props.driveMode === 'auto') {
      bridgeRef.current?.setDriveInput(0, 0, false, 0);
    }
  }, [props.paused, props.uiTier, props.driveMode]);

  useEffect(() => {
    if (props.shuffleTrackSignal && props.shuffleTrackSignal > 0) {
      bridgeRef.current?.shuffleTrack();
    }
  }, [props.shuffleTrackSignal]);

  useEffect(() => {
    if (props.sirenPulseSignal && props.sirenPulseSignal > 0) {
      bridgeRef.current?.pulseSiren();
    }
  }, [props.sirenPulseSignal]);

  useEffect(() => {
    if (props.nextShowSignal && props.nextShowSignal > 0) {
      bridgeRef.current?.nextShow();
    }
  }, [props.nextShowSignal]);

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
