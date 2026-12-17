import {
  Camera,
  Radio,
  Shuffle,
  Siren,
  SlidersHorizontal,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import { APP_NAME } from '../../appMeta';
import type { TouchDriveInput } from '../../rendering/inputController';
import type { CameraMode, DriveMode, SimMode, SirenMode } from '../../types';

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
  touchInputRef?: { current: TouchDriveInput };
  onTouchDriveChange?: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onShuffleTrack: () => void;
  onCycleSiren?: () => void;
  onToggleMute: () => void;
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

const TOP_HUD_WAKE_PX = 76;
const QUICK_TAP_MAX_MS = 240;
const QUICK_TAP_MAX_DRAG_PX = 18;

function isTouchInsideUiControl(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  return Boolean(
    target.closest('[data-hud-controls="true"], [role="dialog"], button, input, select, a'),
  );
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
  touchInputRef,
  onTouchDriveChange,
  onSelectCamera,
  onShuffleTrack,
  onCycleSiren,
  onToggleMute,
  onOpenDrawer,
  onPause,
  onUnlockAudio,
  onUserInteract,
}: RaceHudProps) {
  const [activeTouchSteer, setActiveTouchSteer] = useState<-1 | 0 | 1>(0);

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

  if (cleanRecordingMode) {
    return null;
  }

  const cycleCamera = () => {
    const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
    onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
  };

  const handleOpenMenu = () => {
    onUserInteract();
    if (onOpenDrawer) {
      onOpenDrawer();
    } else if (onPause) {
      onPause();
    }
  };

  const activeCameraShort = CAMERA_MODES.find((m) => m.id === cameraMode)?.shortLabel ?? 'TV';
  const showCountdown = !autoPilot && countdownNum > 0;
  const hideBar = cleanTvView && !controlsVisible;

  const btnBase =
    'min-w-[44px] min-h-[44px] sm:min-w-[48px] sm:min-h-[48px] rounded-xl border border-white/15 text-white hover:bg-slate-800/95 active:scale-95 flex items-center justify-center cursor-pointer shadow-xl transition-all';

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between safe-area-inset no-touch-callout">
      {/* Subtle active-side edge highlight while steering by touch (no corner buttons) */}
      {driveMode !== 'auto' && activeTouchSteer === -1 && (
        <div
          data-testid="touch-steer-left-indicator"
          aria-hidden="true"
          className="fixed inset-y-0 left-0 w-10 pointer-events-none bg-gradient-to-r from-[#FF5A0A]/25 to-transparent"
        />
      )}
      {driveMode !== 'auto' && activeTouchSteer === 1 && (
        <div
          data-testid="touch-steer-right-indicator"
          aria-hidden="true"
          className="fixed inset-y-0 right-0 w-10 pointer-events-none bg-gradient-to-l from-[#FF5A0A]/25 to-transparent"
        />
      )}

      {isRemotePaired && (
        <div
          data-testid="hud-remote-paired-indicator"
          aria-label="Phone remote paired"
          title="Live Remote Paired"
          className="fixed top-3 left-3 z-20 pointer-events-none inline-flex items-center gap-1.5 rounded-full border border-emerald-400/40 px-2.5 py-1 text-emerald-300 shadow-lg bg-slate-900/75"
        >
          <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse" aria-hidden="true" />
          <Radio className="w-3.5 h-3.5" aria-hidden="true" />
        </div>
      )}

      {/* Top-Right Action Bar */}
      <div
        data-hud-controls="true"
        data-hud-hidden={hideBar ? 'true' : undefined}
        aria-hidden={hideBar ? 'true' : undefined}
        onPointerDown={onUserInteract}
        onFocusCapture={onUserInteract}
        className={`relative z-20 flex items-center flex-wrap justify-end gap-2 self-end transition-opacity duration-300 ${
          hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
        }`}
      >
        <button
          type="button"
          data-testid="hud-show-badge"
          aria-label={`Active Show: ${showName}. Open Show Controls`}
          title={`Show: ${showName}`}
          onClick={handleOpenMenu}
          className={`${btnBase} px-3 gap-2 max-w-[200px] bg-slate-900/85`}
        >
          <span className="w-2 h-2 rounded-full bg-[#FF5A0A] shrink-0" aria-hidden="true" />
          <span className="font-display font-bold text-xs tracking-wide truncate">{showName}</span>
        </button>

        <button
          type="button"
          data-testid="hud-new-track"
          aria-label="New Track"
          title="New Track"
          onClick={() => {
            onUserInteract();
            onShuffleTrack();
          }}
          className={`${btnBase} text-sky-300 bg-slate-900/85`}
        >
          <Shuffle className="w-5 h-5" />
        </button>

        <button
          type="button"
          data-testid="hud-camera-cycle"
          aria-label={`Camera: ${activeCameraShort}`}
          title="Cycle Camera"
          onClick={() => {
            onUserInteract();
            cycleCamera();
          }}
          className={`${btnBase} px-3 gap-1.5 bg-slate-900/85`}
        >
          <Camera className="w-5 h-5 shrink-0" />
          <span className="hidden sm:inline font-display font-bold text-xs tracking-wide">
            {activeCameraShort}
          </span>
        </button>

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
            className={`${btnBase} px-3 gap-1.5 bg-slate-900/85 ${
              sirenMode === 'off'
                ? 'text-slate-400'
                : sirenMode === 'continuous'
                  ? 'border-red-400/60 text-red-200'
                  : 'border-amber-400/50 text-amber-200'
            }`}
          >
            <Siren className="w-5 h-5 shrink-0" />
            <span className="hidden sm:inline font-display font-bold text-xs tracking-wide">
              {SIREN_LABELS[sirenMode]}
            </span>
          </button>
        )}

        <button
          type="button"
          data-testid="hud-mute-toggle"
          aria-label={muted ? 'Unmute Audio' : 'Mute Audio'}
          title={muted ? 'Unmute' : 'Mute'}
          onClick={() => {
            onUserInteract();
            onToggleMute();
          }}
          className={`${btnBase} bg-slate-900/85`}
        >
          {muted ? (
            <VolumeX className="w-5 h-5 text-slate-400" />
          ) : (
            <Volume2 className="w-5 h-5" />
          )}
        </button>

        <button
          type="button"
          data-testid="hud-menu-button"
          data-tv-autofocus="true"
          aria-label="Open Show Controls"
          title="Show Controls"
          onClick={handleOpenMenu}
          className={`${btnBase} bg-[#FF5A0A]/90 border-[#FF8547]/70 hover:bg-[#FF5A0A]`}
        >
          <SlidersHorizontal className="w-5 h-5" />
        </button>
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
