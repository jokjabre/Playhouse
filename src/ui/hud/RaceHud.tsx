import {
  Camera,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Pause,
  Shuffle,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import type { CameraMode, SimMode } from '../../types';

export interface TouchDriveInput {
  steer: number;
  tuck: boolean;
  brake: boolean;
}

interface RaceHudProps {
  simMode: SimMode;
  countdownNum: number;
  autoPilot: boolean;
  cameraMode: CameraMode;
  cleanTvView: boolean;
  controlsVisible: boolean;
  muted: boolean;
  touchInputRef?: { current: TouchDriveInput };
  onSelectCamera: (mode: CameraMode) => void;
  onShuffleTrack: () => void;
  onToggleMute: () => void;
  onPause: () => void;
  onUserInteract: () => void;
}

const CAMERA_MODES: Array<{ id: CameraMode; shortLabel: string }> = [
  { id: 'tv', shortLabel: 'TV' },
  { id: 'action', shortLabel: 'Action' },
  { id: 'spin', shortLabel: 'Spin' },
  { id: 'flyby', shortLabel: 'Flyby' },
  { id: 'chase', shortLabel: 'Chase' },
  { id: 'hood', shortLabel: 'Hood' },
  { id: 'broadcast', shortLabel: 'Wide' },
  { id: 'orbit', shortLabel: 'Orbit' },
];

export function RaceHud({
  simMode,
  countdownNum,
  autoPilot,
  cameraMode,
  cleanTvView,
  controlsVisible,
  muted,
  touchInputRef,
  onSelectCamera,
  onShuffleTrack,
  onToggleMute,
  onPause,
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

  const cycleCamera = () => {
    const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
    onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
  };

  const activeCameraShort = CAMERA_MODES.find((m) => m.id === cameraMode)?.shortLabel ?? 'TV';
  const showCountdown = simMode === 'race' && !autoPilot && countdownNum > 0;

  const isDemo = simMode === 'demo';
  const hideBar = !isDemo && cleanTvView && !controlsVisible;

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
      {/* Top Action Bar (Top-Left in Demo Lab so right side stays clear; Top-Right in Race/TV) */}
      <div
        data-hud-controls="true"
        data-hud-hidden={hideBar ? 'true' : undefined}
        aria-hidden={hideBar ? 'true' : undefined}
        onPointerDown={onUserInteract}
        onFocusCapture={onUserInteract}
        className={`flex items-center gap-2 transition-opacity duration-300 ${
          isDemo ? 'self-start mt-10' : 'self-end'
        } ${hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'}`}
      >
        {!isDemo && (
          <button
            type="button"
            aria-label="New Track"
            title="New Track"
            onClick={() => {
              onUserInteract();
              onShuffleTrack();
            }}
            className={`${btnBase} text-sky-300`}
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.82)' }}
          >
            <Shuffle className="w-5 h-5" />
          </button>
        )}

        <button
          type="button"
          aria-label={`Camera: ${activeCameraShort}`}
          title="Cycle Camera"
          onClick={() => {
            onUserInteract();
            cycleCamera();
          }}
          className={`${btnBase} px-3 gap-1.5`}
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.82)' }}
        >
          <Camera className="w-5 h-5 shrink-0" />
          <span className="hidden sm:inline font-display font-bold text-xs tracking-wide">
            {activeCameraShort}
          </span>
        </button>

        <button
          type="button"
          aria-label={muted ? 'Unmute Audio' : 'Mute Audio'}
          title={muted ? 'Unmute' : 'Mute'}
          onClick={() => {
            onUserInteract();
            onToggleMute();
          }}
          className={btnBase}
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.82)' }}
        >
          {muted ? (
            <VolumeX className="w-5 h-5 text-slate-400" />
          ) : (
            <Volume2 className="w-5 h-5" />
          )}
        </button>

        <button
          type="button"
          data-tv-autofocus="true"
          aria-label="Pause Menu"
          title="Pause"
          onClick={() => {
            onUserInteract();
            onPause();
          }}
          className={btnBase}
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.82)' }}
        >
          <Pause className="w-5 h-5" />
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

      {/* Subtle Touch Driving Pads (Only in Manual Drive on touch devices) */}
      {!isDemo && !autoPilot && isCoarsePointer && (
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
              className="w-16 h-16 rounded-full border border-white/25 text-white/90 active:scale-95 active:bg-white/20 flex items-center justify-center shadow-lg"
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
