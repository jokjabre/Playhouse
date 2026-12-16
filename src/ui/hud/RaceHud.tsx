import {
  Camera,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Radio,
  Shuffle,
  Siren,
  SlidersHorizontal,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import { APP_NAME } from '../../appMeta';
import type { CameraMode, SimMode, SirenMode } from '../../types';

export interface TouchDriveInput {
  steer: number;
  tuck: boolean;
  brake: boolean;
}

interface RaceHudProps {
  showName?: string;
  simMode?: SimMode;
  countdownNum: number;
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

export function RaceHud({
  showName = APP_NAME,
  countdownNum,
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
  onSelectCamera,
  onShuffleTrack,
  onCycleSiren,
  onToggleMute,
  onOpenDrawer,
  onPause,
  onUnlockAudio,
  onUserInteract,
}: RaceHudProps) {
  const [isCoarsePointer, setIsCoarsePointer] = useState(false);

  useEffect(() => {
    if (typeof window === 'undefined' || !window.matchMedia) return;
    const mq = window.matchMedia('(pointer: coarse)');
    const update = () => setIsCoarsePointer(mq.matches);
    update();
    mq.addEventListener?.('change', update);
    return () => mq.removeEventListener?.('change', update);
  }, []);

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

  const setSteer = (val: number) => {
    if (touchInputRef) touchInputRef.current.steer = val;
  };
  const setTuck = (val: boolean) => {
    if (touchInputRef) touchInputRef.current.tuck = val;
  };

  const btnBase =
    'min-w-[44px] min-h-[44px] sm:min-w-[48px] sm:min-h-[48px] rounded-xl border border-white/15 text-white hover:bg-slate-800/95 active:scale-95 flex items-center justify-center cursor-pointer shadow-xl transition-all';

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between safe-area-inset">
      {isRemotePaired && (
        <div
          data-testid="hud-remote-paired-indicator"
          aria-label="Phone remote paired"
          title="Live Remote Paired"
          className="fixed top-3 left-3 z-20 pointer-events-none inline-flex items-center gap-1.5 rounded-full border border-emerald-400/40 px-2.5 py-1 text-emerald-300 shadow-lg"
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.72)' }}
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
        className={`flex items-center flex-wrap justify-end gap-2 self-end transition-opacity duration-300 ${
          hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
        }`}
      >
        <button
          type="button"
          data-testid="hud-show-badge"
          aria-label={`Active Show: ${showName}. Open Show Controls`}
          title={`Show: ${showName}`}
          onClick={handleOpenMenu}
          className={`${btnBase} px-3 gap-2 max-w-[200px]`}
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.84)' }}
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
          className={`${btnBase} text-sky-300`}
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.84)' }}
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
          className={`${btnBase} px-3 gap-1.5`}
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.84)' }}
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
            className={`${btnBase} px-3 gap-1.5 ${
              sirenMode === 'off'
                ? 'text-slate-400'
                : sirenMode === 'continuous'
                  ? 'border-red-400/60 text-red-200'
                  : 'border-amber-400/50 text-amber-200'
            }`}
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.84)' }}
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
          className={btnBase}
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.84)' }}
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
        <div className="self-center mb-2 pointer-events-auto">
          <button
            type="button"
            data-testid="hud-unlock-sound"
            onClick={() => {
              onUserInteract();
              onUnlockAudio?.();
            }}
            className="min-h-[40px] px-4 py-1.5 rounded-full border border-white/20 text-xs font-display font-bold tracking-wide text-slate-100 shadow-lg flex items-center gap-2 cursor-pointer hover:bg-slate-800/95 active:scale-95 transition-all"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.82)' }}
          >
            <Volume2 className="w-4 h-4 text-[#FACC15]" />
            <span>Tap anywhere for Sound</span>
          </button>
        </div>
      )}

      {/* Subtle Touch Driving Pads (Only in Manual Drive on touch devices) */}
      {!autoPilot && isCoarsePointer && (
        <div className="flex items-end justify-between w-full pb-1">
          <button
            type="button"
            aria-label="Steer Left"
            onPointerDown={(e) => {
              e.stopPropagation();
              setSteer(-1);
            }}
            onPointerUp={() => setSteer(0)}
            onPointerCancel={() => setSteer(0)}
            onPointerLeave={() => setSteer(0)}
            className="pointer-events-auto w-16 h-16 rounded-full border border-white/25 text-white/90 active:scale-95 active:bg-white/20 flex items-center justify-center shadow-lg"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.45)', touchAction: 'none' }}
          >
            <ChevronLeft className="w-8 h-8" />
          </button>

          <div className="flex items-center gap-3 pointer-events-auto">
            <button
              type="button"
              aria-label="Aero Tuck Boost"
              onPointerDown={(e) => {
                e.stopPropagation();
                setTuck(true);
              }}
              onPointerUp={() => setTuck(false)}
              onPointerCancel={() => setTuck(false)}
              onPointerLeave={() => setTuck(false)}
              className="w-14 h-14 rounded-full border border-[#FF5A0A]/70 text-[#FF8547] active:scale-95 active:bg-[#FF5A0A]/30 flex items-center justify-center shadow-lg"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.48)', touchAction: 'none' }}
            >
              <ChevronUp className="w-7 h-7" />
            </button>

            <button
              type="button"
              aria-label="Steer Right"
              onPointerDown={(e) => {
                e.stopPropagation();
                setSteer(1);
              }}
              onPointerUp={() => setSteer(0)}
              onPointerCancel={() => setSteer(0)}
              onPointerLeave={() => setSteer(0)}
              className="pointer-events-auto w-16 h-16 rounded-full border border-white/25 text-white/90 active:scale-95 active:bg-white/20 flex items-center justify-center shadow-lg"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.45)', touchAction: 'none' }}
            >
              <ChevronRight className="w-8 h-8" />
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
