import {
  Camera,
  Car,
  ChevronDown,
  Circle,
  EyeOff,
  Gauge,
  Loader2,
  Moon,
  Pause,
  Play,
  RotateCcw,
  Settings,
  Shuffle,
  Siren,
  SlidersHorizontal,
  Square,
  Sun,
  Sunset,
  Tv,
  Volume2,
  VolumeX,
  Wrench,
} from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { APP_NAME } from '../../appMeta';
import type { TouchDriveInput } from '../../rendering/inputController';
import type { RecorderStatus } from '../../rendering/recorder/types';
import type {
  CameraMode,
  DriveMode,
  LightingMode,
  SimMode,
  SirenMode,
  ViewportFraming,
} from '../../types';

export type { TouchDriveInput };

interface RaceHudProps {
  showName?: string;
  simMode?: SimMode;
  countdownNum: number;
  driveMode: DriveMode;
  autoPilot: boolean;
  cameraMode: CameraMode;
  cleanTvView: boolean;
  cleanRecordingMode?: boolean;
  controlsVisible: boolean;
  muted: boolean;
  hasEmergencyVehicles?: boolean;
  sirenMode?: SirenMode;
  audioNeedsUnlock?: boolean;
  isRemotePaired?: boolean;
  isPaused?: boolean;
  simSpeed?: number;
  lightingMode?: LightingMode;
  viewportFraming?: ViewportFraming;
  recorderSupported?: boolean;
  recorderStatus?: RecorderStatus;
  recordedSeconds?: number;
  remoteRoomCode?: string | null;
  hasSavedTvCode?: boolean;
  perfWarning?: boolean;
  inspectorOpen?: boolean;
  touchInputRef?: { current: TouchDriveInput };
  onTouchDriveChange?: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onShuffleTrack: () => void;
  onCycleSiren?: () => void;
  onToggleMute: () => void;
  onOpenShows?: () => void;
  onOpenInspector?: () => void;
  onOpenSettings?: () => void;
  onOpenGarage?: () => void;
  onTogglePause?: () => void;
  onRestart?: () => void;
  onCycleSpeed?: () => void;
  onCycleLighting?: () => void;
  onCycleDriveMode?: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onOpenDrawer?: () => void;
  onPause?: () => void;
  onUnlockAudio?: () => void;
  onUserInteract: () => void;
}

const CAMERA_MODES: Array<{ id: CameraMode; shortLabel: string }> = [
  { id: 'auto', shortLabel: 'Auto' },
  { id: 'tv', shortLabel: 'TV 3/4' },
  { id: 'chase', shortLabel: 'Chase' },
  { id: 'front', shortLabel: 'Front' },
  { id: 'flyby', shortLabel: 'Flyby' },
  { id: 'hood', shortLabel: 'Hood' },
  { id: 'custom', shortLabel: 'Custom' },
];

const SIREN_LABELS: Record<SirenMode, string> = {
  off: 'Off',
  smart: 'Smart',
  continuous: 'On',
};

const LIGHTING_META: Record<LightingMode, { label: string; icon: typeof Sun; toneClass: string }> = {
  day: { label: 'Day', icon: Sun, toneClass: 'text-amber-300' },
  sunset: { label: 'Sunset', icon: Sunset, toneClass: 'text-orange-300' },
  night: { label: 'Night', icon: Moon, toneClass: 'text-sky-300' },
};

const DRIVE_META: Record<DriveMode, { label: string; icon: typeof Tv; toneClass: string }> = {
  auto: { label: 'Auto', icon: Tv, toneClass: 'text-emerald-300' },
  simple: { label: 'Simple', icon: Car, toneClass: 'text-[#FF8547]' },
  expert: { label: 'Expert', icon: Gauge, toneClass: 'text-amber-300' },
};

const FRAMING_OPTIONS: Array<{ id: ViewportFraming; label: string }> = [
  { id: 'fill', label: 'Fill' },
  { id: '16:9', label: '16:9' },
  { id: '9:16', label: '9:16' },
];

const TOP_HUD_WAKE_PX = 76;
const QUICK_TAP_MAX_MS = 240;
const QUICK_TAP_MAX_DRAG_PX = 18;

function isTouchInsideUiControl(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  return Boolean(
    target.closest('[data-hud-controls="true"], [role="dialog"], button, input, select, a'),
  );
}

function formatDuration(totalSec: number): string {
  const clamped = Math.max(0, Math.floor(totalSec));
  const mins = Math.floor(clamped / 60);
  const secs = clamped % 60;
  return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}

function getSettingsTitle(
  remoteRoomCode: string | null,
  isRemotePaired: boolean,
  hasSavedTvCode: boolean,
  perfWarning: boolean,
): string {
  const statusParts: string[] = [];
  if (remoteRoomCode) {
    statusParts.push(`Paired: ${remoteRoomCode}`);
  } else if (isRemotePaired) {
    statusParts.push('Remote Paired');
  } else if (hasSavedTvCode) {
    statusParts.push('Saved TV');
  }
  if (perfWarning) {
    statusParts.push('Low FPS');
  }
  return statusParts.length > 0 ? `Settings (${statusParts.join(' · ')})` : 'Settings';
}

function useIsDesktop(): boolean {
  const [isDesktop, setIsDesktop] = useState(() =>
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(min-width: 768px)').matches
      : true,
  );

  useEffect(() => {
    if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return;
    const mq = window.matchMedia('(min-width: 768px)');
    const update = () => setIsDesktop(mq.matches);
    update();
    mq.addEventListener('change', update);
    return () => mq.removeEventListener('change', update);
  }, []);

  return isDesktop;
}

export function RaceHud({
  showName = APP_NAME,
  countdownNum,
  driveMode,
  autoPilot,
  cameraMode,
  cleanTvView,
  cleanRecordingMode = false,
  controlsVisible,
  muted,
  hasEmergencyVehicles = false,
  sirenMode = 'smart',
  audioNeedsUnlock = false,
  isRemotePaired = false,
  isPaused = false,
  simSpeed = 0.8,
  lightingMode = 'day',
  viewportFraming = 'fill',
  recorderSupported = false,
  recorderStatus = 'idle',
  recordedSeconds = 0,
  remoteRoomCode = null,
  hasSavedTvCode = false,
  perfWarning = false,
  inspectorOpen = false,
  touchInputRef,
  onTouchDriveChange,
  onSelectCamera,
  onShuffleTrack,
  onCycleSiren,
  onToggleMute,
  onOpenShows,
  onOpenInspector,
  onOpenSettings,
  onOpenGarage,
  onTogglePause,
  onRestart,
  onCycleSpeed,
  onCycleLighting,
  onCycleDriveMode,
  onChangeFraming,
  onToggleCleanMode,
  onStartRecord,
  onStopRecord,
  onOpenDrawer,
  onPause,
  onUnlockAudio,
  onUserInteract,
}: RaceHudProps) {
  const [activeTouchSteer, setActiveTouchSteer] = useState<-1 | 0 | 1>(0);
  const [captureMenuOpen, setCaptureMenuOpen] = useState(false);
  const captureContainerRef = useRef<HTMLDivElement | null>(null);
  const isDesktop = useIsDesktop();

  // Full-screen left/right half touch steering on touch devices (no small corner buttons,
  // and non-passive touchstart + contextmenu prevention eliminates long-press haptics/right-click).
  useEffect(() => {
    if (cleanRecordingMode || driveMode === 'auto') {
      if (touchInputRef) {
        touchInputRef.current.steer = 0;
        touchInputRef.current.throttle = 0;
        touchInputRef.current.brake = false;
        touchInputRef.current.airPitch = 0;
      }
      setActiveTouchSteer(0);
      onTouchDriveChange?.();
      return;
    }

    const activeFingers = new Map<number, -1 | 1>();
    let tapFingerId: number | null = null;
    let tapStartTime = 0;
    let tapStartX = 0;
    let tapStartY = 0;
    let tapMoved = false;

    const resolveHalf = (clientX: number): -1 | 1 => {
      const halfW = (typeof window !== 'undefined' ? window.innerWidth : 1) * 0.5;
      return clientX < halfW ? -1 : 1;
    };

    const syncTouchSteer = () => {
      let sum = 0;
      for (const dir of activeFingers.values()) {
        sum += dir;
      }
      const nextSteer: -1 | 0 | 1 = sum < 0 ? -1 : sum > 0 ? 1 : 0;
      if (touchInputRef) {
        touchInputRef.current.steer = nextSteer;
        touchInputRef.current.throttle = 0;
        touchInputRef.current.brake = false;
        touchInputRef.current.airPitch = 0;
      }
      setActiveTouchSteer(nextSteer);
      onTouchDriveChange?.();
    };

    const clearAllTouches = () => {
      activeFingers.clear();
      tapFingerId = null;
      tapMoved = false;
      syncTouchSteer();
    };

    const handleTouchStart = (e: TouchEvent) => {
      if (isTouchInsideUiControl(e.target)) return;
      e.preventDefault();
      onUnlockAudio?.();

      for (let i = 0; i < e.changedTouches.length; i++) {
        const t = e.changedTouches[i];
        activeFingers.set(t.identifier, resolveHalf(t.clientX));
        if (tapFingerId === null) {
          tapFingerId = t.identifier;
          tapStartTime = performance.now();
          tapStartX = t.clientX;
          tapStartY = t.clientY;
          tapMoved = false;
        }
      }
      syncTouchSteer();
    };

    const handleTouchMove = (e: TouchEvent) => {
      if (activeFingers.size === 0) return;
      e.preventDefault();
      let changed = false;
      for (let i = 0; i < e.changedTouches.length; i++) {
        const t = e.changedTouches[i];
        if (!activeFingers.has(t.identifier)) continue;
        const nextDir = resolveHalf(t.clientX);
        if (activeFingers.get(t.identifier) !== nextDir) {
          activeFingers.set(t.identifier, nextDir);
          changed = true;
        }
        if (
          t.identifier === tapFingerId &&
          Math.hypot(t.clientX - tapStartX, t.clientY - tapStartY) > QUICK_TAP_MAX_DRAG_PX
        ) {
          tapMoved = true;
        }
      }
      if (changed) {
        syncTouchSteer();
      }
    };

    const handleTouchEnd = (e: TouchEvent) => {
      if (activeFingers.size === 0) return;
      for (let i = 0; i < e.changedTouches.length; i++) {
        const t = e.changedTouches[i];
        activeFingers.delete(t.identifier);
        if (t.identifier === tapFingerId) {
          const elapsed = performance.now() - tapStartTime;
          if (
            !tapMoved &&
            elapsed <= QUICK_TAP_MAX_MS &&
            tapStartY <= TOP_HUD_WAKE_PX &&
            t.clientY <= TOP_HUD_WAKE_PX
          ) {
            onUserInteract();
          }
          tapFingerId = null;
        }
      }
      syncTouchSteer();
    };

    const handleContextMenu = (e: Event) => {
      if (isTouchInsideUiControl(e.target)) return;
      e.preventDefault();
    };

    window.addEventListener('touchstart', handleTouchStart, { passive: false });
    window.addEventListener('touchmove', handleTouchMove, { passive: false });
    window.addEventListener('touchend', handleTouchEnd, { passive: true });
    window.addEventListener('touchcancel', clearAllTouches, { passive: true });
    window.addEventListener('contextmenu', handleContextMenu);
    window.addEventListener('blur', clearAllTouches);

    return () => {
      window.removeEventListener('touchstart', handleTouchStart);
      window.removeEventListener('touchmove', handleTouchMove);
      window.removeEventListener('touchend', handleTouchEnd);
      window.removeEventListener('touchcancel', clearAllTouches);
      window.removeEventListener('contextmenu', handleContextMenu);
      window.removeEventListener('blur', clearAllTouches);
      if (touchInputRef) {
        touchInputRef.current.steer = 0;
        touchInputRef.current.throttle = 0;
        touchInputRef.current.brake = false;
        touchInputRef.current.airPitch = 0;
      }
      setActiveTouchSteer(0);
      onTouchDriveChange?.();
    };
  }, [cleanRecordingMode, driveMode, touchInputRef, onTouchDriveChange, onUnlockAudio, onUserInteract]);

  useEffect(() => {
    if (!captureMenuOpen) return;

    const handlePointerDown = (e: PointerEvent) => {
      const container = captureContainerRef.current;
      if (container && e.target instanceof Node && !container.contains(e.target)) {
        setCaptureMenuOpen(false);
      }
    };
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setCaptureMenuOpen(false);
      }
    };

    document.addEventListener('pointerdown', handlePointerDown);
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('pointerdown', handlePointerDown);
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [captureMenuOpen]);

  if (cleanRecordingMode) {
    return null;
  }

  const cycleCamera = () => {
    const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
    onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
  };

  const handleOpenMenu = () => {
    onUserInteract();
    if (onOpenInspector) {
      onOpenInspector();
    } else if (onOpenDrawer) {
      onOpenDrawer();
    } else if (onPause) {
      onPause();
    }
  };

  const handleOpenShows = () => {
    onUserInteract();
    if (onOpenShows) {
      onOpenShows();
    } else {
      handleOpenMenu();
    }
  };

  const handleTogglePause = () => {
    onUserInteract();
    if (onTogglePause) {
      onTogglePause();
    } else {
      onPause?.();
    }
  };

  const activeCameraShort = CAMERA_MODES.find((m) => m.id === cameraMode)?.shortLabel ?? 'TV';
  const showCountdown = !autoPilot && countdownNum > 0;
  const hideBar = cleanTvView && !controlsVisible;
  const lightingMeta = LIGHTING_META[lightingMode] ?? LIGHTING_META.day;
  const LightingIcon = lightingMeta.icon;
  const driveMeta = DRIVE_META[driveMode] ?? DRIVE_META.auto;
  const DriveIcon = driveMeta.icon;
  const isDrivingManual = driveMode !== 'auto';
  const isRecording = recorderStatus === 'recording';
  const isFinalizing = recorderStatus === 'finalizing';
  const hasTvOrRemoteActive = Boolean(remoteRoomCode || isRemotePaired || hasSavedTvCode);

  const toolBtnBase =
    'min-w-[34px] min-h-[34px] sm:min-w-[38px] sm:min-h-[38px] md:min-w-[40px] md:min-h-[40px] rounded-xl border border-white/15 text-white bg-slate-900/85 backdrop-blur-md hover:bg-slate-800/95 active:scale-95 flex items-center justify-center cursor-pointer shadow-xl transition-all';

  const pillBtnBase =
    'h-9 px-2.5 rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-all active:scale-95';

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between safe-area-inset no-touch-callout">
      {/* Subtle active-side edge highlight while steering by touch (no corner buttons) */}
      {isDrivingManual && activeTouchSteer === -1 && (
        <div
          data-testid="touch-steer-left-indicator"
          aria-hidden="true"
          className="fixed inset-y-0 left-0 w-10 pointer-events-none bg-gradient-to-r from-[#FF5A0A]/25 to-transparent"
        />
      )}
      {isDrivingManual && activeTouchSteer === 1 && (
        <div
          data-testid="touch-steer-right-indicator"
          aria-hidden="true"
          className="fixed inset-y-0 right-0 w-10 pointer-events-none bg-gradient-to-l from-[#FF5A0A]/25 to-transparent"
        />
      )}

      {/* 3-Zone Top Toolbar */}
      <div className="relative z-20 w-full flex items-center justify-between gap-2">
        {/* Left Zone: Empty in W1 (Lineup launcher added in W2) */}
        <div className="pointer-events-none flex items-center gap-2 shrink-0 min-w-0" />

        {/* Center Zone (Desktop >= 768px): Floating Control Pill */}
        <div
          data-hud-controls="true"
          data-hud-hidden={hideBar ? 'true' : undefined}
          aria-hidden={hideBar ? 'true' : undefined}
          onPointerDown={onUserInteract}
          onFocusCapture={onUserInteract}
          className={`hidden md:flex items-center gap-1 px-1.5 py-1 rounded-2xl bg-slate-900/85 backdrop-blur-md border border-white/15 shadow-xl text-white transition-opacity duration-300 ${
            hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
          }`}
        >
          <button
            type="button"
            data-testid={isDesktop ? 'hud-show-badge' : undefined}
            aria-label={`Active Show: ${showName}. Open Shows & Community`}
            title={`Shows: ${showName}`}
            onClick={handleOpenShows}
            className={`${pillBtnBase} max-w-[140px] lg:max-w-[190px] bg-slate-800/75 hover:bg-slate-700/90 border border-white/10 text-white`}
          >
            <span className="w-2 h-2 rounded-full bg-[#FF5A0A] shrink-0" aria-hidden="true" />
            <span className="truncate">{showName}</span>
          </button>

          <div className="w-px h-5 bg-white/10 mx-0.5 shrink-0" aria-hidden="true" />

          {/* Playback Transport */}
          <button
            type="button"
            data-testid="hud-play-pause"
            aria-label={isPaused ? 'Resume Show' : 'Pause Show'}
            title={isPaused ? 'Play (P)' : 'Pause (P)'}
            onClick={handleTogglePause}
            className={`${pillBtnBase} w-9 px-0 ${
              isPaused
                ? 'bg-amber-500/25 text-amber-200 border border-amber-400/50'
                : 'text-slate-100 hover:bg-slate-800/90'
            }`}
          >
            {isPaused ? <Play className="w-4 h-4 fill-current" /> : <Pause className="w-4 h-4" />}
          </button>

          <button
            type="button"
            data-testid="hud-restart"
            aria-label="Restart Show"
            title="Restart (R)"
            onClick={() => {
              onUserInteract();
              onRestart?.();
            }}
            className={`${pillBtnBase} w-9 px-0 text-slate-100 hover:bg-slate-800/90`}
          >
            <RotateCcw className="w-4 h-4" />
          </button>

          <button
            type="button"
            data-testid={isDesktop ? 'hud-new-track' : undefined}
            aria-label="New Track"
            title="New Track (N)"
            onClick={() => {
              onUserInteract();
              onShuffleTrack();
            }}
            className={`${pillBtnBase} w-9 px-0 text-sky-300 hover:bg-slate-800/90`}
          >
            <Shuffle className="w-4 h-4" />
          </button>

          <div className="w-px h-5 bg-white/10 mx-0.5 shrink-0" aria-hidden="true" />

          {/* Speed Quick-Cycle */}
          <button
            type="button"
            data-testid="hud-speed-cycle"
            aria-label={`Simulation speed: ${simSpeed.toFixed(2)}x. Cycle speed`}
            title="Cycle Speed (Slow / Normal / Fast)"
            onClick={() => {
              onUserInteract();
              onCycleSpeed?.();
            }}
            className={`${pillBtnBase} text-slate-100 hover:bg-slate-800/90 font-telemetry`}
          >
            <Gauge className="w-3.5 h-3.5 text-amber-300 shrink-0" />
            <span>{simSpeed.toFixed(2)}×</span>
          </button>

          {/* Lighting Quick-Cycle */}
          <button
            type="button"
            data-testid="hud-lighting-cycle"
            aria-label={`Lighting: ${lightingMeta.label}. Cycle lighting`}
            title={`Lighting: ${lightingMeta.label} (Click to cycle)`}
            onClick={() => {
              onUserInteract();
              onCycleLighting?.();
            }}
            className={`${pillBtnBase} text-slate-100 hover:bg-slate-800/90`}
          >
            <LightingIcon className={`w-3.5 h-3.5 shrink-0 ${lightingMeta.toneClass}`} />
            <span className="hidden lg:inline">{lightingMeta.label}</span>
          </button>

          <div className="w-px h-5 bg-white/10 mx-0.5 shrink-0" aria-hidden="true" />

          {/* Drive Mode Pill + Garage Shortcut */}
          <button
            type="button"
            data-testid="hud-drive-mode-cycle"
            aria-label={`Drive Mode: ${driveMeta.label}. Cycle drive mode`}
            title={`Drive Mode: ${driveMeta.label} (Click to cycle)`}
            onClick={() => {
              onUserInteract();
              onCycleDriveMode?.();
            }}
            className={`${pillBtnBase} ${
              isDrivingManual
                ? 'bg-[#FF5A0A]/25 border border-[#FF5A0A]/50 text-white'
                : 'text-slate-100 hover:bg-slate-800/90'
            }`}
          >
            <DriveIcon className={`w-3.5 h-3.5 shrink-0 ${driveMeta.toneClass}`} />
            <span className="hidden lg:inline">{driveMeta.label}</span>
          </button>

          <button
            type="button"
            data-testid="hud-garage-button"
            aria-label="Open Garage (Customize My Car)"
            title="Garage — Customize Car"
            onClick={() => {
              onUserInteract();
              onOpenGarage?.();
            }}
            className={`${pillBtnBase} w-9 px-0 ${
              isDrivingManual
                ? 'bg-[#FF5A0A]/25 border border-[#FF5A0A]/50 text-amber-200 hover:bg-[#FF5A0A]/35'
                : 'text-slate-200 hover:bg-slate-800/90'
            }`}
          >
            <Wrench className="w-4 h-4" />
          </button>
        </div>

        {/* Right Zone: Tool Launcher Rail (+ Compact Mobile Fallback) */}
        <div
          data-hud-controls="true"
          data-hud-hidden={hideBar ? 'true' : undefined}
          aria-hidden={hideBar ? 'true' : undefined}
          onPointerDown={onUserInteract}
          onFocusCapture={onUserInteract}
          className={`flex items-center justify-end gap-1 sm:gap-1.5 shrink-0 transition-opacity duration-300 ${
            hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
          }`}
        >
          {/* Mobile Fallback (< md): Show Badge + Shuffle */}
          <button
            type="button"
            data-testid={!isDesktop ? 'hud-show-badge' : undefined}
            aria-label={`Active Show: ${showName}. Open Shows & Community`}
            title={`Shows: ${showName}`}
            onClick={handleOpenShows}
            className={`${toolBtnBase} md:hidden px-2 sm:px-2.5 gap-1 sm:gap-1.5 max-w-[78px] sm:max-w-[116px]`}
          >
            <span className="w-2 h-2 rounded-full bg-[#FF5A0A] shrink-0" aria-hidden="true" />
            <span className="font-display font-bold text-xs tracking-wide truncate">{showName}</span>
          </button>

          <button
            type="button"
            data-testid={!isDesktop ? 'hud-new-track' : undefined}
            aria-label="New Track"
            title="New Track"
            onClick={() => {
              onUserInteract();
              onShuffleTrack();
            }}
            className={`${toolBtnBase} md:hidden text-sky-300`}
          >
            <Shuffle className="w-4 h-4" />
          </button>

          {/* Camera Cycle */}
          <button
            type="button"
            data-testid="hud-camera-cycle"
            aria-label={`Camera: ${activeCameraShort}`}
            title={`Cycle Camera (${activeCameraShort})`}
            onClick={() => {
              onUserInteract();
              cycleCamera();
            }}
            className={`${toolBtnBase} md:px-2.5 md:gap-1.5`}
          >
            <Camera className="w-4 h-4 shrink-0" />
            <span className="hidden lg:inline font-display font-bold text-xs tracking-wide">
              {activeCameraShort}
            </span>
          </button>

          {/* Siren Cycle */}
          {hasEmergencyVehicles && onCycleSiren && (
            <button
              type="button"
              data-testid="hud-siren-cycle"
              aria-label={`Sirens: ${SIREN_LABELS[sirenMode]}`}
              title={`Cycle Sirens (${SIREN_LABELS[sirenMode]})`}
              onClick={() => {
                onUserInteract();
                onCycleSiren();
              }}
              className={`${toolBtnBase} md:px-2.5 md:gap-1.5 ${
                sirenMode === 'off'
                  ? 'text-slate-400'
                  : sirenMode === 'continuous'
                    ? 'border-red-400/60 text-red-200'
                    : 'border-amber-400/50 text-amber-200'
              }`}
            >
              <Siren className="w-4 h-4 shrink-0" />
              <span className="hidden lg:inline font-display font-bold text-xs tracking-wide">
                {SIREN_LABELS[sirenMode]}
              </span>
            </button>
          )}

          {/* Mute Toggle */}
          <button
            type="button"
            data-testid="hud-mute-toggle"
            aria-label={muted ? 'Unmute Audio' : 'Mute Audio'}
            title={muted ? 'Unmute (M)' : 'Mute (M)'}
            onClick={() => {
              onUserInteract();
              onToggleMute();
            }}
            className={toolBtnBase}
          >
            {muted ? (
              <VolumeX className="w-4 h-4 text-slate-400" />
            ) : (
              <Volume2 className="w-4 h-4" />
            )}
          </button>

          {/* Desktop Record & Capture Control */}
          <div ref={captureContainerRef} className="relative hidden md:flex items-center">
            <div className="flex items-center rounded-xl border border-white/15 bg-slate-900/85 backdrop-blur-md shadow-xl overflow-hidden">
              <button
                type="button"
                data-testid="hud-record-button"
                disabled={!recorderSupported || isFinalizing}
                aria-label={
                  isRecording
                    ? `Stop recording (${formatDuration(recordedSeconds)})`
                    : 'Start recording'
                }
                title={
                  !recorderSupported
                    ? 'In-app recording requires MediaRecorder and canvas.captureStream support'
                    : isRecording
                      ? 'Stop recording and save video (J)'
                      : 'Start recording viewport video (J)'
                }
                onClick={() => {
                  onUserInteract();
                  if (isRecording) {
                    onStopRecord?.();
                  } else {
                    onStartRecord?.();
                  }
                }}
                className={`min-h-[40px] px-2.5 flex items-center justify-center gap-1.5 text-xs font-display font-bold transition-colors ${
                  !recorderSupported || isFinalizing
                    ? 'text-slate-500 cursor-not-allowed'
                    : isRecording
                      ? 'bg-red-600/90 hover:bg-red-500 text-white cursor-pointer'
                      : 'text-slate-100 hover:bg-slate-800/95 cursor-pointer'
                }`}
              >
                {isFinalizing ? (
                  <Loader2 className="w-3.5 h-3.5 animate-spin shrink-0" />
                ) : isRecording ? (
                  <>
                    <span
                      className="w-2 h-2 rounded-full bg-white animate-pulse shrink-0"
                      aria-hidden="true"
                    />
                    <Square className="w-3 h-3 fill-current shrink-0" />
                    <span className="font-telemetry">{formatDuration(recordedSeconds)}</span>
                  </>
                ) : (
                  <>
                    <Circle className="w-3.5 h-3.5 fill-red-500 text-red-500 shrink-0" />
                    <span className="hidden xl:inline">Rec</span>
                  </>
                )}
              </button>

              <div className="w-px h-5 bg-white/15" aria-hidden="true" />

              <button
                type="button"
                data-testid="hud-capture-popover-trigger"
                aria-expanded={captureMenuOpen}
                aria-haspopup="dialog"
                aria-label="Capture and framing options"
                title="Framing & Clean Mode"
                onClick={() => {
                  onUserInteract();
                  setCaptureMenuOpen((open) => !open);
                }}
                className={`min-h-[40px] px-1.5 flex items-center justify-center cursor-pointer transition-colors ${
                  captureMenuOpen
                    ? 'bg-slate-700 text-white'
                    : 'text-slate-300 hover:bg-slate-800/95 hover:text-white'
                }`}
              >
                <ChevronDown
                  className={`w-3.5 h-3.5 transition-transform ${captureMenuOpen ? 'rotate-180' : ''}`}
                />
              </button>
            </div>

            {captureMenuOpen && !hideBar && (
              <div
                role="dialog"
                aria-label="Capture and framing options"
                data-testid="hud-capture-popover"
                data-hud-controls="true"
                className="absolute right-0 top-full mt-2 w-60 rounded-2xl bg-slate-900/95 backdrop-blur-md border border-white/15 p-3 shadow-2xl z-30 space-y-2.5 text-slate-100"
              >
                <div className="space-y-1.5">
                  <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
                    Viewport Framing
                  </div>
                  <div
                    role="group"
                    aria-label="Viewport Framing"
                    className="grid grid-cols-3 gap-1"
                  >
                    {FRAMING_OPTIONS.map((opt) => {
                      const active = viewportFraming === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          aria-pressed={active}
                          data-testid={`hud-framing-${opt.id}`}
                          onClick={() => {
                            onUserInteract();
                            onChangeFraming?.(opt.id);
                          }}
                          className={`min-h-[32px] rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                            active
                              ? 'bg-sky-600 border-sky-400 text-white'
                              : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                          }`}
                        >
                          {opt.label}
                        </button>
                      );
                    })}
                  </div>
                </div>

                <button
                  type="button"
                  aria-pressed={cleanRecordingMode}
                  data-testid="hud-toggle-clean-mode"
                  onClick={() => {
                    onUserInteract();
                    setCaptureMenuOpen(false);
                    onToggleCleanMode?.();
                  }}
                  className="w-full min-h-[36px] px-2.5 rounded-xl border border-slate-700 bg-slate-800/90 hover:bg-slate-700 text-[11px] font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer transition-colors"
                >
                  <EyeOff className="w-3.5 h-3.5 shrink-0 text-amber-300" />
                  <span>Clean Mode (H)</span>
                </button>
              </div>
            )}
          </div>

          {/* Settings Button */}
          <button
            type="button"
            data-testid="hud-settings-button"
            aria-label="Settings"
            title={getSettingsTitle(remoteRoomCode, isRemotePaired, hasSavedTvCode, perfWarning)}
            onClick={() => {
              onUserInteract();
              if (onOpenSettings) {
                onOpenSettings();
              } else {
                handleOpenMenu();
              }
            }}
            className={`${toolBtnBase} relative`}
          >
            <Settings className="w-4 h-4 shrink-0" />
            {hasTvOrRemoteActive && (
              <span
                data-testid="hud-settings-remote-dot"
                aria-hidden="true"
                className="absolute top-1.5 right-1.5 w-2 h-2 rounded-full bg-emerald-400 ring-2 ring-slate-900"
              />
            )}
            {perfWarning && (
              <span
                data-testid="hud-settings-perf-dot"
                aria-hidden="true"
                className="absolute bottom-1.5 right-1.5 w-2 h-2 rounded-full bg-amber-400 ring-2 ring-slate-900"
              />
            )}
          </button>

          {/* Inspector Toggle Button */}
          <button
            type="button"
            data-testid="hud-menu-button"
            data-tv-autofocus="true"
            aria-label={inspectorOpen ? 'Close Studio Inspector' : 'Open Studio Inspector'}
            aria-expanded={inspectorOpen}
            title="Studio Inspector"
            onClick={handleOpenMenu}
            className={`${toolBtnBase} bg-[#FF5A0A]/90 border-[#FF8547]/70 hover:bg-[#FF5A0A] ${
              inspectorOpen ? 'ring-2 ring-amber-300/70' : ''
            }`}
          >
            <SlidersHorizontal className="w-4 h-4" />
          </button>
        </div>
      </div>

      {/* Brief Manual-Drive Start Countdown */}
      {showCountdown && (
        <div className="self-center my-auto text-center">
          <div className="font-display font-bold italic text-7xl sm:text-8xl text-[#FF5A0A] hud-text-stroke">
            {countdownNum > 0 ? countdownNum : 'GO!'}
          </div>
        </div>
      )}

      {/* Subtle Tap-for-Sound Unlock Banner */}
      {audioNeedsUnlock && !muted && (
        <div className="self-center mb-2 pointer-events-auto relative z-20">
          <button
            type="button"
            data-testid="hud-unlock-sound"
            onClick={() => {
              onUserInteract();
              onUnlockAudio?.();
            }}
            className="min-h-[40px] px-4 py-1.5 rounded-full border border-white/20 text-xs font-display font-bold tracking-wide text-slate-100 shadow-lg flex items-center gap-2 cursor-pointer bg-slate-900/85 hover:bg-slate-800/95 active:scale-95 transition-all"
          >
            <Volume2 className="w-4 h-4 text-[#FACC15]" />
            <span>Tap anywhere for Sound</span>
          </button>
        </div>
      )}
    </div>
  );
}
