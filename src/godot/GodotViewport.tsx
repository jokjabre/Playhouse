import { useEffect, useMemo, useRef, useState } from 'react';
import { computeFramedViewport } from '../rendering/framingController';
import { createViewportInputController, type TouchDriveInput } from '../rendering/inputController';
import {
  createMediaRecorderEngine,
  type RecorderStatus,
  triggerVideoDownload,
} from '../rendering/recorder';
import type {
  CameraMode,
  CustomCameraRig,
  GamePhase,
  GraphicsProfileSource,
  GraphicsTier,
  LightingMode,
  RenderDiagnostics,
  ShowPreset,
  SirenMode,
  UiTier,
  ViewportFraming,
} from '../types';
import {
  type GodotBridgeClient,
  type GodotBridgeMode,
  type GodotLoadProgress,
  type GodotMockState,
  loadGodotWebEngine,
  resolveGodotBaseUrl,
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
  autoPilot: boolean;
  paused: boolean;
  cameraMode: CameraMode;
  customCamera: CustomCameraRig;
  lightingMode: LightingMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  muted: boolean;
  viewportFraming: ViewportFraming;
  cleanRecordingMode?: boolean;
  baseUrl?: string;
  shuffleTrackSignal?: number;
  sirenPulseSignal?: number;
  nextShowSignal?: number;
  recorderRef?: { current: ViewportRecorderHandle | null };
  touchInputRef?: { current: TouchDriveInput };
  onGraphicsProfileResolved?: (tier: GraphicsTier, source: GraphicsProfileSource) => void;
  onRecorderStateChange?: (status: RecorderStatus, elapsedSec: number) => void;
  onDiagnosticsUpdate?: (diag: RenderDiagnostics) => void;
  onRoundFinished?: () => void;
  onToggleDrawer: () => void;
  onCloseOverlay: () => void;
  onCameraCycle: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onToggleMute: () => void;
  onToggleCleanTv: () => void;
  onToggleCleanMode: () => void;
  onTogglePause: () => void;
  onRestartRequest: () => void;
  onShuffleTrack: () => void;
  onPulseSiren?: () => void;
  onAudioUnlocked?: () => void;
  onCanvasTap?: () => void;
}

interface PreviewCarVisual {
  offset: number;
  lane: number;
  color: string;
  emergency: boolean;
}

const FLEET_PALETTES: Record<string, string[]> = {
  rainbow: ['#ef4444', '#f97316', '#facc15', '#22c55e', '#38bdf8', '#a855f7'],
  'police-chase': ['#1e293b', '#f8fafc', '#2563eb', '#ef4444'],
  'fire-rescue': ['#dc2626', '#ef4444', '#f97316', '#facc15'],
  'emergency-mix': ['#1e293b', '#dc2626', '#f8fafc', '#2563eb'],
  'muscle-monster': ['#f97316', '#ec4899', '#84cc16', '#06b6d4'],
  'all-police': ['#0f172a', '#1e3a8a', '#f8fafc', '#334155'],
};

function buildPreviewPalette(preset: ShowPreset | null): PreviewCarVisual[] {
  const count = Math.max(2, Math.min(12, preset?.carCount ?? 6));
  const fleetId = preset?.fleetId ?? 'rainbow';
  const colors = FLEET_PALETTES[fleetId] ?? FLEET_PALETTES.rainbow;
  const isEmergencyFleet =
    fleetId === 'police-chase' ||
    fleetId === 'fire-rescue' ||
    fleetId === 'emergency-mix' ||
    fleetId === 'all-police';

  const cars: PreviewCarVisual[] = [];
  for (let i = 0; i < count; i++) {
    const customSlot = preset?.fleetId === 'custom' ? preset.customFleetSlots[i] : undefined;
    cars.push({
      offset: (i / count) * 0.85,
      lane: ((i % 3) - 1) * 0.32,
      color: customSlot?.paintHex ?? colors[i % colors.length],
      emergency: Boolean(
        customSlot ? customSlot.lightbar !== 'none' : isEmergencyFleet || i % 4 === 0,
      ),
    });
  }
  return cars;
}

function drawMockPreviewFrame(
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  elapsedSec: number,
  state: GodotMockState,
  seed: number,
): void {
  const lighting = state.lightingMode;
  const skyGrad = ctx.createLinearGradient(0, 0, 0, height * 0.62);
  if (lighting === 'night') {
    skyGrad.addColorStop(0, '#020617');
    skyGrad.addColorStop(1, '#1e293b');
  } else if (lighting === 'sunset') {
    skyGrad.addColorStop(0, '#1e1b4b');
    skyGrad.addColorStop(0.55, '#c2410c');
    skyGrad.addColorStop(1, '#fb923c');
  } else {
    skyGrad.addColorStop(0, '#38bdf8');
    skyGrad.addColorStop(1, '#bae6fd');
  }
  ctx.fillStyle = skyGrad;
  ctx.fillRect(0, 0, width, height);

  // Horizon ocean band
  const horizonY = height * 0.56;
  const oceanGrad = ctx.createLinearGradient(0, horizonY, 0, height);
  if (lighting === 'night') {
    oceanGrad.addColorStop(0, '#0f172a');
    oceanGrad.addColorStop(1, '#020617');
  } else if (lighting === 'sunset') {
    oceanGrad.addColorStop(0, '#7c2d12');
    oceanGrad.addColorStop(1, '#0f172a');
  } else {
    oceanGrad.addColorStop(0, '#0284c7');
    oceanGrad.addColorStop(1, '#0369a1');
  }
  ctx.fillStyle = oceanGrad;
  ctx.fillRect(0, horizonY, width, height - horizonY);

  // Subtle animated ocean shimmer lines
  ctx.strokeStyle =
    lighting === 'night'
      ? 'rgba(148, 163, 184, 0.14)'
      : lighting === 'sunset'
        ? 'rgba(253, 186, 116, 0.25)'
        : 'rgba(224, 242, 254, 0.25)';
  ctx.lineWidth = 1.5;
  for (let row = 0; row < 7; row++) {
    const y = horizonY + 14 + row * ((height - horizonY) / 7.5);
    const waveShift = Math.sin(elapsedSec * 1.4 + row * 0.9) * 28;
    ctx.beginPath();
    ctx.moveTo(width * 0.08 + waveShift, y);
    ctx.lineTo(width * 0.92 + waveShift * 0.5, y);
    ctx.stroke();
  }

  // Stylized coastal coaster ribbon driven by seed & camera mode
  const seedPhase = ((seed + state.trackShuffleCount * 37) % 100) * 0.0628;
  const ampY = height * (state.cameraMode === 'flyby' ? 0.14 : 0.11);
  const trackCenterY = height * 0.54;
  const trackHalfHeight = Math.max(18, Math.min(34, height * 0.042));

  const sampleTrackY = (u: number) =>
    trackCenterY +
    Math.sin(u * Math.PI * 2.2 + seedPhase) * ampY +
    Math.cos(u * Math.PI * 4.4 - seedPhase * 0.6) * (ampY * 0.35);

  // Orange translucent track ribbon
  ctx.save();
  ctx.beginPath();
  const steps = 48;
  for (let i = 0; i <= steps; i++) {
    const u = i / steps;
    const x = u * width;
    const y = sampleTrackY(u) - trackHalfHeight;
    if (i === 0) ctx.moveTo(x, y);
    else ctx.lineTo(x, y);
  }
  for (let i = steps; i >= 0; i--) {
    const u = i / steps;
    const x = u * width;
    const y = sampleTrackY(u) + trackHalfHeight;
    ctx.lineTo(x, y);
  }
  ctx.closePath();
  ctx.fillStyle = state.activePreset?.physics.transparentTrack
    ? 'rgba(255, 90, 10, 0.48)'
    : 'rgba(255, 90, 10, 0.86)';
  ctx.fill();
  ctx.lineWidth = 3;
  ctx.strokeStyle = '#ffedd5';
  ctx.stroke();
  ctx.restore();

  // Miniature die-cast cars gliding along the ribbon
  const cars = buildPreviewPalette(state.activePreset);
  const speedScale = Math.max(0.35, state.simSpeed || 0.78);
  const sirenFlashOn =
    state.emergencyLightsEnabled &&
    (state.sirenMode !== 'off' || Date.now() - state.sirenPulseAt < 4500);

  for (let i = 0; i < cars.length; i++) {
    const car = cars[i];
    const u = (elapsedSec * 0.14 * speedScale + car.offset) % 1;
    const x = u * width;
    const y = sampleTrackY(u) + car.lane * trackHalfHeight * 1.4;
    const uNext = Math.min(1, u + 0.01);
    const angle = Math.atan2(sampleTrackY(uNext) - sampleTrackY(u), (uNext - u) * width);

    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(angle);

    // Car body
    ctx.fillStyle = car.color;
    ctx.strokeStyle = '#0f172a';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.roundRect(-16, -7, 32, 14, 5);
    ctx.fill();
    ctx.stroke();

    // Windshield highlight
    ctx.fillStyle = 'rgba(226, 232, 240, 0.72)';
    ctx.fillRect(-3, -4.5, 9, 9);

    // Emergency lightbar flash
    if (car.emergency && sirenFlashOn) {
      const flashRed = Math.floor(elapsedSec * 12 + i) % 2 === 0;
      ctx.fillStyle = flashRed ? '#ef4444' : '#38bdf8';
      ctx.beginPath();
      ctx.arc(-5, 0, 4.2, 0, Math.PI * 2);
      ctx.fill();
    }

    ctx.restore();
  }

  // Subtle centered show telemetry badge inside preview canvas
  const badgeW = Math.min(width - 32, 340);
  const badgeH = 54;
  const bx = (width - badgeW) / 2;
  const by = height * 0.22;
  ctx.save();
  ctx.fillStyle = 'rgba(15, 23, 42, 0.62)';
  ctx.strokeStyle = 'rgba(148, 163, 184, 0.28)';
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.roundRect(bx, by, badgeW, badgeH, 12);
  ctx.fill();
  ctx.stroke();

  ctx.fillStyle = '#f8fafc';
  ctx.font = '700 13px system-ui, -apple-system, sans-serif';
  ctx.textAlign = 'center';
  ctx.fillText(state.activePresetName || 'Playhouse Studio', width / 2, by + 22);

  ctx.fillStyle = '#cbd5e1';
  ctx.font = '500 11px ui-monospace, SFMono-Regular, monospace';
  const statusLine = `${state.cameraMode.toUpperCase()} · ${state.lightingMode.toUpperCase()} · ${speedScale.toFixed(2)}x${state.paused ? ' · PAUSED' : ''}`;
  ctx.fillText(statusLine, width / 2, by + 40);
  ctx.restore();
}

export function GodotViewport(props: GodotViewportProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const bridgeRef = useRef<GodotBridgeClient | null>(null);
  const propsRef = useRef(props);
  propsRef.current = props;

  const resolvedBaseUrl = useMemo(() => resolveGodotBaseUrl(props.baseUrl), [props.baseUrl]);

  const [bridgeMode, setBridgeMode] = useState<GodotBridgeMode>('loading');
  const [bannerDismissed, setBannerDismissed] = useState<boolean>(false);
  const [loadProgress, setLoadProgress] = useState<GodotLoadProgress>({
    phase: 'probing',
    loadedBytes: 0,
    totalBytes: 0,
    percent: 5,
    message: 'Initializing Playhouse Godot engine...',
  });

  // Structural signature for full preset reloads (granular live controls use dedicated bridge methods)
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
      physics: p.physics,
      runMode: p.runMode,
      finishMode: p.finishMode,
      locationId: p.locationId,
      seed: props.proceduralSeed,
      runId: props.raceRunId,
    });
  }, [props.showPreset, props.proceduralSeed, props.raceRunId]);

  const customCameraKey = useMemo(() => JSON.stringify(props.customCamera), [props.customCamera]);

  // Mount & resize the framed canvas, boot Godot bridge, wire MediaRecorder & input controller once.
  useEffect(() => {
    const container = containerRef.current;
    const canvas = canvasRef.current;
    if (!container || !canvas) return;

    // Never initialize Godot WASM in Phone Remote mode even if mounted accidentally
    if (typeof window !== 'undefined' && new URLSearchParams(window.location.search).has('remote')) {
      return;
    }

    const applyFramingLayout = () => {
      const containerW = container.clientWidth || window.innerWidth;
      const containerH = Math.max(1, container.clientHeight || window.innerHeight);
      const rect = computeFramedViewport(containerW, containerH, propsRef.current.viewportFraming);
      const dpr = Math.min(2, typeof window !== 'undefined' ? window.devicePixelRatio || 1 : 1);

      canvas.style.width = `${rect.width}px`;
      canvas.style.height = `${rect.height}px`;
      canvas.style.left = `${rect.offsetX}px`;
      canvas.style.top = `${rect.offsetY}px`;
      canvas.width = Math.max(1, Math.round(rect.width * dpr));
      canvas.height = Math.max(1, Math.round(rect.height * dpr));
    };

    applyFramingLayout();
    const resizeObserver = new ResizeObserver(applyFramingLayout);
    resizeObserver.observe(container);

    const bridge = loadGodotWebEngine(canvas, {
      baseUrl: resolvedBaseUrl,
      embeddedMode: true,
      allowMockFallback: true,
      onProgress: (progress) => {
        setLoadProgress(progress);
        if (progress.phase === 'mock') {
          setBridgeMode('mock');
        } else if (progress.phase === 'ready') {
          setBridgeMode('godot');
        }
      },
    });
    bridgeRef.current = bridge;

    const unsubscribe = bridge.subscribeEvents((event) => {
      if (event.type === 'ready') {
        const nextMode = event.payload.engine === 'mock' ? 'mock' : 'godot';
        setBridgeMode(nextMode);
        if (nextMode === 'mock') {
          propsRef.current.onGraphicsProfileResolved?.('software', 'software');
        }
        return;
      }
      if (event.type === 'diagnostics') {
        propsRef.current.onDiagnosticsUpdate?.({
          fps: Math.round(event.payload.fps),
          tier: bridge.mode === 'mock' ? 'software' : 'high',
          isWebGl2: bridge.mode !== 'mock',
          gpuRenderer:
            bridge.mode === 'mock' ? 'GIS Preview (Mock Bridge)' : 'Godot 4.4 WebGL2 (WASM)',
          canvasWidth: event.payload.canvasWidth || canvas.width,
          canvasHeight: event.payload.canvasHeight || canvas.height,
          drawCalls: event.payload.drawCalls,
          triangles: event.payload.triangles,
          maxFps: 60,
        });
        return;
      }
      if (event.type === 'roundFinished') {
        propsRef.current.onRoundFinished?.();
      }
    });

    // Wire MediaRecorder directly to the Godot WebGL2 (or GIS preview) canvas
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
          if (recorderEngine.getStatus() !== 'recording') return;
          clearRecTicker();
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

    const inputCtrl = createViewportInputController(canvas, () => ({
      phase: propsRef.current.phase,
      uiTier: propsRef.current.uiTier,
      autoPilot: propsRef.current.autoPilot,
      touchInput: propsRef.current.touchInputRef?.current,
      onToggleDrawer: propsRef.current.onToggleDrawer,
      onCloseOverlay: propsRef.current.onCloseOverlay,
      onCameraCycle: propsRef.current.onCameraCycle,
      onSelectCamera: propsRef.current.onSelectCamera,
      onToggleCleanTv: propsRef.current.onToggleCleanTv,
      onToggleCleanMode: propsRef.current.onToggleCleanMode,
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

    return () => {
      clearRecTicker();
      resizeObserver.disconnect();
      inputCtrl.dispose();
      recorderEngine.dispose();
      if (propsRef.current.recorderRef) {
        propsRef.current.recorderRef.current = null;
      }
      unsubscribe();
      bridge.dispose();
      bridgeRef.current = null;
    };
  }, [resolvedBaseUrl]);

  // Reframe canvas immediately whenever ViewportFraming changes
  useEffect(() => {
    const container = containerRef.current;
    const canvas = canvasRef.current;
    if (!container || !canvas) return;
    const containerW = container.clientWidth || window.innerWidth;
    const containerH = Math.max(1, container.clientHeight || window.innerHeight);
    const rect = computeFramedViewport(containerW, containerH, props.viewportFraming);
    const dpr = Math.min(2, typeof window !== 'undefined' ? window.devicePixelRatio || 1 : 1);
    canvas.style.width = `${rect.width}px`;
    canvas.style.height = `${rect.height}px`;
    canvas.style.left = `${rect.offsetX}px`;
    canvas.style.top = `${rect.offsetY}px`;
    canvas.width = Math.max(1, Math.round(rect.width * dpr));
    canvas.height = Math.max(1, Math.round(rect.height * dpr));
  }, [props.viewportFraming]);

  // Sync structural preset changes to Godot without recreating the engine
  useEffect(() => {
    const bridge = bridgeRef.current;
    if (!bridge) return;
    const payload: ShowPreset = {
      ...propsRef.current.showPreset,
      lockedSeed: propsRef.current.proceduralSeed,
    };
    bridge.loadPreset(payload);
  }, [structuralPresetKey, resolvedBaseUrl]);

  useEffect(() => {
    bridgeRef.current?.setPaused(props.paused);
  }, [props.paused, resolvedBaseUrl]);

  useEffect(() => {
    bridgeRef.current?.setCameraMode(props.cameraMode);
  }, [props.cameraMode, resolvedBaseUrl]);

  useEffect(() => {
    bridgeRef.current?.setCustomCamera(propsRef.current.customCamera);
  }, [customCameraKey, resolvedBaseUrl]);

  useEffect(() => {
    bridgeRef.current?.setLightingMode(props.lightingMode);
  }, [props.lightingMode, resolvedBaseUrl]);

  useEffect(() => {
    bridgeRef.current?.setSirenMode(props.sirenMode, props.emergencyLightsEnabled);
  }, [props.sirenMode, props.emergencyLightsEnabled, resolvedBaseUrl]);

  useEffect(() => {
    bridgeRef.current?.setSimSpeed(props.simSpeed);
  }, [props.simSpeed, resolvedBaseUrl]);

  useEffect(() => {
    bridgeRef.current?.setMuted(props.muted);
  }, [props.muted, resolvedBaseUrl]);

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

  // Animated 2D preview loop ONLY in GIS mock fallback mode (never touches canvas context in Godot mode)
  useEffect(() => {
    if (bridgeMode !== 'mock') return;
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    let rafId = 0;
    let simElapsed = 0;
    let lastTs = performance.now();
    let lastDrawTs = 0;

    const frame = (ts: number) => {
      rafId = window.requestAnimationFrame(frame);
      if (lastDrawTs > 0 && ts - lastDrawTs < 32) {
        return;
      }
      const dt = Math.min(0.08, Math.max(0, (ts - lastTs) / 1000));
      lastTs = ts;
      lastDrawTs = ts;
      const mockState = bridgeRef.current?.getMockState();
      if (mockState) {
        if (!mockState.paused) {
          simElapsed += dt;
        }
        const cssW = Math.max(1, canvas.clientWidth || canvas.width);
        const cssH = Math.max(1, canvas.clientHeight || canvas.height);
        const scaleX = canvas.width / cssW;
        const scaleY = canvas.height / cssH;
        ctx.setTransform(scaleX, 0, 0, scaleY, 0, 0);
        drawMockPreviewFrame(
          ctx,
          cssW,
          cssH,
          simElapsed,
          mockState,
          propsRef.current.proceduralSeed,
        );
      }
    };

    rafId = window.requestAnimationFrame(frame);
    return () => {
      window.cancelAnimationFrame(rafId);
    };
  }, [bridgeMode]);

  const showLoadingOverlay = loadProgress.phase === 'probing' || loadProgress.phase === 'loading';
  const showMockBanner = bridgeMode === 'mock' && !bannerDismissed && !props.cleanRecordingMode;

  return (
    <div
      ref={containerRef}
      data-testid="godot-viewport"
      data-engine-mode={bridgeMode}
      data-framing={props.viewportFraming}
      className="fixed inset-0 bg-slate-950 overflow-hidden select-none"
    >
      <canvas
        ref={canvasRef}
        id="playhouse-godot-canvas"
        data-testid="godot-canvas"
        className="block absolute touch-none"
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
              Playhouse 3D Engine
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

      {showMockBanner && (
        <div
          data-testid="gis-preview-banner"
          role="status"
          className="fixed bottom-3 left-3 z-30 max-w-[min(calc(100vw-1.5rem),34rem)] flex items-center gap-2.5 rounded-xl bg-slate-950/88 border border-amber-400/40 px-3.5 py-2 text-xs text-amber-100 shadow-xl backdrop-blur-md"
        >
          <span className="w-2 h-2 rounded-full bg-amber-400 shrink-0" aria-hidden="true" />
          <span className="leading-snug">
            <strong className="font-display text-amber-300">GIS Preview Mode</strong>{' '}
            <span className="text-slate-300">
              (No local WASM — set{' '}
              <code className="font-mono text-[11px] text-amber-200">VITE_GODOT_WEB_BASE_URL</code>{' '}
              or run <code className="font-mono text-[11px] text-amber-200">build-web.sh</code>)
            </span>
          </span>
          <button
            type="button"
            aria-label="Dismiss GIS Preview Mode banner"
            onClick={() => setBannerDismissed(true)}
            className="ml-1 shrink-0 rounded-lg px-2 py-1 text-[11px] font-semibold text-slate-300 hover:text-white hover:bg-slate-800 cursor-pointer"
          >
            Hide
          </button>
        </div>
      )}
    </div>
  );
}
