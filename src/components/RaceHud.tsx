import {
  Bot,
  Camera,
  ChevronDown,
  ChevronUp,
  Eye,
  EyeOff,
  Infinity as InfinityIcon,
  Pause,
  RotateCcw,
  Shuffle,
  SlidersHorizontal,
  Volume2,
  VolumeX,
  X,
} from 'lucide-react';
import { useState } from 'react';
import type { CameraMode, HudTelemetry, LoopCountSetting, SimMode, SimPace } from '../sim/types';
import { CameraAxesControl, type CameraAxesValues } from './CameraAxesControl';

interface RaceHudProps {
  simMode: SimMode;
  courseName: string;
  isInfiniteTrack: boolean;
  loopCount: LoopCountSetting;
  simPace: SimPace;
  telemetry: HudTelemetry;
  cameraMode: CameraMode;
  cameraAxes: CameraAxesValues;
  factoryCameraAxes: CameraAxesValues;
  cleanTvView: boolean;
  muted: boolean;
  onSelectCamera: (mode: CameraMode) => void;
  onChangeCameraAxes: (patch: Partial<CameraAxesValues>) => void;
  onSelectPace: (pace: SimPace) => void;
  onToggleAutoPilot: () => void;
  onToggleCleanTv: () => void;
  onShuffleTrack: () => void;
  onToggleMute: () => void;
  onRestart: () => void;
  onPause: () => void;
}

const CAMERA_MODES: Array<{ id: CameraMode; label: string }> = [
  { id: 'tv', label: 'TV Director' },
  { id: 'chase', label: 'Chase' },
  { id: 'hood', label: 'Hood' },
  { id: 'broadcast', label: 'Broadcast' },
  { id: 'orbit', label: 'Orbit' },
];

const PACE_ORDER: SimPace[] = ['chill', 'gentle', 'smooth'];

function formatTimer(sec: number): string {
  const mins = Math.floor(sec / 60);
  const rem = sec % 60;
  return `${mins > 0 ? `${mins}:` : ''}${rem.toFixed(2).padStart(5, '0')}`;
}

export function RaceHud({
  simMode,
  courseName,
  isInfiniteTrack,
  loopCount,
  simPace,
  telemetry,
  cameraMode,
  cameraAxes,
  factoryCameraAxes,
  cleanTvView,
  muted,
  onSelectCamera,
  onChangeCameraAxes,
  onSelectPace,
  onToggleAutoPilot,
  onToggleCleanTv,
  onShuffleTrack,
  onToggleMute,
  onRestart,
  onPause,
}: RaceHudProps) {
  const [dockExpanded, setDockExpanded] = useState(false);
  const [cameraPopoverOpen, setCameraPopoverOpen] = useState(false);

  const countdownNum = Math.ceil(telemetry.countdown * 2.8);
  const showCountdown = telemetry.countdown > 0.02;
  const isEndless = loopCount === 'endless';
  const activeCameraLabel = CAMERA_MODES.find((m) => m.id === cameraMode)?.label ?? 'TV Director';

  const cyclePace = () => {
    const next = PACE_ORDER[(PACE_ORDER.indexOf(simPace) + 1) % PACE_ORDER.length];
    onSelectPace(next);
  };

  const renderCameraAxesPopover = () => {
    if (!cameraPopoverOpen) return null;
    return (
      <div
        data-testid="camera-axes-popover"
        className="pointer-events-auto self-end mt-2 w-[284px] max-w-[calc(100vw-20px)] rounded-lg border border-white/20 p-3 text-white shadow-2xl"
        style={{ backgroundColor: 'rgba(15, 23, 42, 0.94)' }}
      >
        <div className="flex items-center justify-between gap-2 pb-2 mb-2.5 border-b border-slate-700/80">
          <div className="flex items-center gap-1.5 min-w-0">
            <SlidersHorizontal className="w-3.5 h-3.5 text-[#FF5A0A] shrink-0" />
            <span className="text-xs font-display font-bold tracking-wide truncate">
              Camera Position
            </span>
            <span className="text-[10px] font-semibold px-1.5 py-0.5 rounded bg-slate-800 border border-slate-700 text-sky-300 shrink-0">
              {activeCameraLabel}
            </span>
          </div>
          <button
            type="button"
            aria-label="Close Camera Position Controls"
            onClick={() => setCameraPopoverOpen(false)}
            className="w-6 h-6 rounded hover:bg-slate-800 text-slate-400 hover:text-white flex items-center justify-center cursor-pointer shrink-0"
          >
            <X className="w-3.5 h-3.5" />
          </button>
        </div>

        {cameraMode === 'hood' && (
          <div className="mb-2.5 px-2 py-1.5 rounded bg-slate-800/80 border border-slate-700 flex items-center justify-between gap-2 text-[11px] text-slate-300">
            <span>Hood cam is mounted on the car.</span>
            <button
              type="button"
              onClick={() => onSelectCamera('tv')}
              className="px-2 py-0.5 rounded bg-[#FF5A0A] text-white font-display font-semibold cursor-pointer shrink-0"
            >
              TV Cam
            </button>
          </div>
        )}

        <CameraAxesControl
          compact
          values={cameraAxes}
          defaultValues={factoryCameraAxes}
          onChange={onChangeCameraAxes}
        />

        <div className="mt-2.5 pt-2 border-t border-slate-800 text-[10px] text-slate-400 flex items-center justify-between">
          <span>Auto-saved to Race Defaults</span>
          <button
            type="button"
            onClick={() => {
              const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
              onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
            }}
            className="text-sky-300 hover:text-sky-200 font-semibold cursor-pointer"
          >
            Next Cam →
          </button>
        </div>
      </div>
    );
  };

  // === ENDLESS DEMO TRACK PHYSICS LAB HUD (Compact top-left strip leaving right side for PhysicsLabPanel) ===
  if (simMode === 'demo') {
    return (
      <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between p-3 sm:p-4">
        <div className="flex items-center gap-1.5 pointer-events-auto self-start">
          <div
            className="h-10 px-3 rounded-md border border-white/15 text-white flex items-center gap-2.5 shadow-xl"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <InfinityIcon className="w-4 h-4 text-[#FACC15] shrink-0" />
            <span className="text-xs font-display font-bold tracking-wide text-white">
              DEMO STREAM
            </span>
            <span className="text-xs font-telemetry text-sky-300">
              {telemetry.distanceMeters}m
            </span>
            <span className="text-xs font-telemetry text-slate-300 hidden sm:inline">
              {telemetry.speedKmh} km/h · {telemetry.gForce.toFixed(1)}G
            </span>
          </div>

          <button
            type="button"
            tabIndex={-1}
            aria-label="Cycle Camera (C)"
            title="Camera [C]"
            onClick={(e) => {
              e.currentTarget.blur();
              const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
              onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
            }}
            className="h-10 px-2.5 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center gap-1.5 text-xs font-display font-semibold cursor-pointer shadow-xl"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <Camera className="w-4 h-4" />
            <span className="hidden sm:inline">
              {CAMERA_MODES.find((m) => m.id === cameraMode)?.label}
            </span>
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label={muted ? 'Unmute Audio (M)' : 'Mute Audio (M)'}
            title="Mute [M]"
            onClick={(e) => {
              e.currentTarget.blur();
              onToggleMute();
            }}
            className="w-10 h-10 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer shadow-xl"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            {muted ? <VolumeX className="w-4 h-4 text-slate-400" /> : <Volume2 className="w-4 h-4" />}
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label="Pause Demo (P)"
            title="Pause [P]"
            onClick={(e) => {
              e.currentTarget.blur();
              onPause();
            }}
            className="w-10 h-10 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer shadow-xl"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <Pause className="w-4 h-4" />
          </button>
        </div>

        <div className="hidden md:flex items-center gap-2 self-start">
          <span
            className="text-[11px] font-medium text-slate-200 px-2.5 py-1 rounded border border-white/10"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.78)' }}
          >
            Live Physics Sandbox · No Water · No Finish · C Camera · R Fresh Stream
          </span>
        </div>
      </div>
    );
  }

  // === CLEAN TV CARTOON VIEW (Minimal, unobstructed 98% viewport for watching on TV!) ===
  if (cleanTvView) {
    return (
      <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between p-2.5 sm:p-5">
        <div className="flex flex-wrap items-center justify-between gap-2">
          {/* Tiny subtle TV channel-bug style indicator in top-left */}
          <div
            className="rounded-md border border-white/15 px-2.5 sm:px-3 py-1.5 text-white flex items-center gap-2 min-w-0"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.72)' }}
          >
            {(isEndless || isInfiniteTrack) && (
              <span className="flex items-center gap-1 text-xs font-display font-bold text-sky-400 whitespace-nowrap">
                <InfinityIcon className="w-3.5 h-3.5 shrink-0" />
                <span>{isInfiniteTrack ? 'ENDLESS' : `STAGE ${telemetry.endlessStage}`}</span>
              </span>
            )}
            <span className="text-xs font-display font-semibold text-white truncate max-w-[130px] sm:max-w-[260px]">
              {courseName}
            </span>
            <span className="text-[11px] font-telemetry text-[#FACC15] whitespace-nowrap">
              {isInfiniteTrack
                ? `${telemetry.distanceMeters}m`
                : telemetry.carsInWater > 0
                  ? `In Ocean ${telemetry.carsInWater}/${telemetry.totalRacers}`
                  : telemetry.totalLoopsInTrack > 0
                    ? `Loops ${telemetry.loopsCleared}/${telemetry.totalLoopsInTrack}`
                    : `${Math.round(telemetry.progress * 100)}%`}
            </span>
          </div>

          {/* Discreet floating TV control strip (top-right) */}
          <div className="pointer-events-auto flex items-center gap-1 sm:gap-1.5 opacity-85 hover:opacity-100 transition-opacity ml-auto">
            <button
              type="button"
              tabIndex={-1}
              aria-label="Cycle Pace"
              title="Pace"
              onClick={(e) => {
                e.currentTarget.blur();
                cyclePace();
              }}
              className="h-9 px-2.5 rounded-md border border-white/15 text-xs font-display font-semibold text-white hover:bg-slate-800 cursor-pointer capitalize"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
            >
              {simPace}
            </button>
            <button
              type="button"
              tabIndex={-1}
              aria-label="New Track (N)"
              title="New Track [N]"
              onClick={(e) => {
                e.currentTarget.blur();
                onShuffleTrack();
              }}
              className="w-9 h-9 rounded-md border border-white/15 text-sky-300 hover:bg-slate-800 flex items-center justify-center cursor-pointer"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
            >
              <Shuffle className="w-4 h-4" />
            </button>
            <button
              type="button"
              tabIndex={-1}
              aria-label="Show Full HUD (H)"
              title="Show HUD [H]"
              onClick={(e) => {
                e.currentTarget.blur();
                onToggleCleanTv();
              }}
              className="w-9 h-9 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
            >
              <Eye className="w-4 h-4" />
            </button>
            <button
              type="button"
              tabIndex={-1}
              aria-label="Cycle Camera (C)"
              title="Camera [C]"
              onClick={(e) => {
                e.currentTarget.blur();
                const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
                onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
              }}
              className="w-9 h-9 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
            >
              <Camera className="w-4 h-4" />
            </button>
            <button
              type="button"
              tabIndex={-1}
              aria-label="Configure Camera Axes (X, Y, Z)"
              title="Camera Position (X / Y / Z)"
              onClick={(e) => {
                e.currentTarget.blur();
                setCameraPopoverOpen((v) => !v);
              }}
              className={`w-9 h-9 rounded-md border flex items-center justify-center cursor-pointer ${
                cameraPopoverOpen
                  ? 'bg-[#FF5A0A] border-[#FF7A38] text-white'
                  : 'border-white/15 text-white hover:bg-slate-800'
              }`}
              style={cameraPopoverOpen ? undefined : { backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
            >
              <SlidersHorizontal className="w-4 h-4" />
            </button>
            <button
              type="button"
              tabIndex={-1}
              aria-label={muted ? 'Unmute Audio (M)' : 'Mute Audio (M)'}
              title="Mute [M]"
              onClick={(e) => {
                e.currentTarget.blur();
                onToggleMute();
              }}
              className="w-9 h-9 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
            >
              {muted ? <VolumeX className="w-4 h-4 text-slate-400" /> : <Volume2 className="w-4 h-4" />}
            </button>
            <button
              type="button"
              tabIndex={-1}
              aria-label="Pause Race (P)"
              title="Pause [P]"
              onClick={(e) => {
                e.currentTarget.blur();
                onPause();
              }}
              className="w-9 h-9 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
            >
              <Pause className="w-4 h-4" />
            </button>
          </div>
        </div>

        <div className="flex flex-col items-end flex-1">{renderCameraAxesPopover()}</div>

        {/* Cheerful Endless Stage Transition Banner */}
        {telemetry.stageTransitionBanner && (
          <div className="self-center mb-8">
            <div
              className="px-5 py-2.5 rounded-lg border border-[#FACC15]/70 text-white font-display font-bold text-base sm:text-lg tracking-wide shadow-2xl"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.92)' }}
            >
              {telemetry.stageTransitionBanner}
            </div>
          </div>
        )}
      </div>
    );
  }

  // === STANDARD RACING TELEMETRY HUD ===
  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between p-3 sm:p-5">
      {/* TOP PERIMETER ROW */}
      <div className="flex items-start justify-between gap-2 sm:gap-4">
        {/* Top-Left: Position, Timer, Progress, Loop Counter & Compact Pack Standings */}
        <div
          className="rounded-lg border border-white/15 px-2.5 py-2 sm:px-3.5 sm:py-2.5 text-white min-w-[144px] sm:min-w-[242px]"
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
        >
          <div className="flex items-baseline justify-between gap-2 sm:gap-4">
            <div className="flex items-baseline gap-1">
              <span className="text-[10px] sm:text-[11px] font-semibold uppercase tracking-wider text-slate-400 mr-0.5">
                POS
              </span>
              <span
                data-testid="hud-rank"
                className="font-display font-bold text-2xl sm:text-3xl leading-none text-[#FF5A0A] font-telemetry"
              >
                {telemetry.rank}
              </span>
              <span className="font-telemetry text-xs sm:text-sm text-slate-400">
                /{telemetry.totalRacers}
              </span>
            </div>
            <div className="text-right">
              <div className="text-[9px] sm:text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                {isInfiniteTrack ? 'ENDLESS' : isEndless ? `STAGE ${telemetry.endlessStage}` : 'TIME'}
              </div>
              <div
                data-testid="hud-timer"
                className="font-telemetry font-bold text-sm sm:text-lg leading-tight text-white"
              >
                {formatTimer(telemetry.raceTime)}
              </div>
            </div>
          </div>

          {/* Course Progress & Loop Counter */}
          <div className="mt-1.5 sm:mt-2">
            <div className="flex justify-between text-[10px] sm:text-[11px] text-slate-400 mb-1 gap-2">
              <span className="truncate max-w-[96px] sm:max-w-[145px]">{courseName}</span>
              <span className="font-telemetry text-[#FACC15] whitespace-nowrap">
                {isInfiniteTrack ? (
                  `${telemetry.distanceMeters}m · ∞`
                ) : (
                  <>
                    {telemetry.totalLoopsInTrack > 0
                      ? `${telemetry.loopsCleared}/${telemetry.totalLoopsInTrack}L · `
                      : ''}
                    {Math.round(telemetry.progress * 100)}%
                  </>
                )}
              </span>
            </div>
            {!isInfiniteTrack && (
              <div className="h-1.5 w-full bg-slate-700 rounded-sm overflow-hidden">
                <div
                  className="h-full bg-[#FF5A0A] transition-transform origin-left duration-75"
                  style={{ width: `${Math.round(telemetry.progress * 100)}%` }}
                />
              </div>
            )}
          </div>

          {/* Compact 6-Car Live Pack Order */}
          <div className="mt-2 pt-2 border-t border-slate-700/80 space-y-0.5 hidden sm:block">
            {telemetry.standings.slice(0, 4).map((r, idx) => (
              <div
                key={r.id}
                className={`flex items-center justify-between text-[11px] px-1.5 py-0.5 rounded-sm ${
                  r.isPlayer ? 'bg-white/10 text-white font-semibold' : 'text-slate-300'
                }`}
              >
                <div className="flex items-center gap-1.5 min-w-0">
                  <span className="font-telemetry w-3 text-slate-400">{idx + 1}</span>
                  <span
                    className="w-2.5 h-2.5 rounded-xs shrink-0"
                    style={{ backgroundColor: r.paintHex }}
                    aria-hidden="true"
                  />
                  <span className="truncate">{r.name}</span>
                </div>
                <span className="font-telemetry text-[10px] text-slate-400">
                  {Math.round(r.progress * 100)}%
                </span>
              </div>
            ))}
          </div>
        </div>

        {/* Top-Right: Compact Square Utility Action Buttons */}
        <div className="pointer-events-auto flex items-center gap-1 sm:gap-1.5 shrink-0">
          <button
            type="button"
            tabIndex={-1}
            aria-label="Clean TV View (H)"
            title="Clean TV View [H]"
            onClick={(e) => {
              e.currentTarget.blur();
              onToggleCleanTv();
            }}
            className="hidden sm:flex w-9 h-9 sm:w-10 sm:h-10 rounded-md border border-white/15 text-slate-100 hover:bg-slate-800 items-center justify-center cursor-pointer"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <EyeOff className="w-4 h-4" />
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label="New Procedural Track (N)"
            title="New Track [N]"
            onClick={(e) => {
              e.currentTarget.blur();
              onShuffleTrack();
            }}
            className="w-8 h-8 sm:w-10 sm:h-10 rounded-md border border-white/15 text-sky-300 hover:bg-slate-800 flex items-center justify-center cursor-pointer"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <Shuffle className="w-4 h-4" />
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label={telemetry.autoPilot ? 'Switch to Manual Control' : 'Switch to Watch Autopilot'}
            title={telemetry.autoPilot ? 'Watch Mode (Auto)' : 'Drive Mode (Manual)'}
            onClick={(e) => {
              e.currentTarget.blur();
              onToggleAutoPilot();
            }}
            className={`h-8 w-8 sm:h-10 sm:w-auto sm:px-3 rounded-md border flex items-center justify-center gap-1.5 text-xs font-display font-semibold tracking-wide cursor-pointer whitespace-nowrap ${
              telemetry.autoPilot
                ? 'bg-[#0E72ED] border-sky-400 text-white'
                : 'border-white/15 text-slate-100 hover:bg-slate-800'
            }`}
            style={telemetry.autoPilot ? undefined : { backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <Bot className="w-4 h-4" />
            <span className="hidden sm:inline">{telemetry.autoPilot ? 'Watch Auto' : 'Drive'}</span>
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label="Cycle Camera (C)"
            title="Camera [C]"
            onClick={(e) => {
              e.currentTarget.blur();
              const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
              onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
            }}
            className="w-8 h-8 sm:w-10 sm:h-10 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <Camera className="w-4 h-4" />
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label="Configure Camera Axes (X, Y, Z)"
            title="Camera Position (X / Y / Z)"
            onClick={(e) => {
              e.currentTarget.blur();
              setCameraPopoverOpen((v) => !v);
            }}
            className={`w-8 h-8 sm:w-10 sm:h-10 rounded-md border flex items-center justify-center cursor-pointer ${
              cameraPopoverOpen
                ? 'bg-[#FF5A0A] border-[#FF7A38] text-white'
                : 'border-white/15 text-white hover:bg-slate-800'
            }`}
            style={cameraPopoverOpen ? undefined : { backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <SlidersHorizontal className="w-4 h-4" />
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label={muted ? 'Unmute Audio (M)' : 'Mute Audio (M)'}
            title="Mute [M]"
            onClick={(e) => {
              e.currentTarget.blur();
              onToggleMute();
            }}
            className="hidden sm:flex w-10 h-10 rounded-md border border-white/15 text-white hover:bg-slate-800 items-center justify-center cursor-pointer"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            {muted ? <VolumeX className="w-4 h-4 text-slate-400" /> : <Volume2 className="w-4 h-4" />}
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label="Restart Race (R)"
            title="Restart [R]"
            onClick={(e) => {
              e.currentTarget.blur();
              onRestart();
            }}
            className="w-8 h-8 sm:w-10 sm:h-10 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <RotateCcw className="w-4 h-4" />
          </button>

          <button
            type="button"
            tabIndex={-1}
            aria-label="Pause Race (P)"
            title="Pause [P]"
            onClick={(e) => {
              e.currentTarget.blur();
              onPause();
            }}
            className="w-8 h-8 sm:w-10 sm:h-10 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center justify-center cursor-pointer"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.88)' }}
          >
            <Pause className="w-4 h-4" />
          </button>
        </div>
      </div>

      {/* Live 3-Axis Camera Position Popover (Top-Right) */}
      {cameraPopoverOpen && (
        <div className="flex justify-end -mt-1">{renderCameraAxesPopover()}</div>
      )}

      {/* TRANSIENT START COUNTDOWN OR ENDLESS STAGE BANNER */}
      {showCountdown ? (
        <div className="self-center my-auto text-center">
          <div className="font-display font-bold italic text-7xl sm:text-8xl text-[#FF5A0A] hud-text-stroke">
            {countdownNum > 0 ? countdownNum : 'GO!'}
          </div>
        </div>
      ) : telemetry.stageTransitionBanner ? (
        <div className="self-center my-auto text-center">
          <div
            className="px-5 py-3 rounded-lg border border-[#FACC15]/70 text-white font-display font-bold text-base sm:text-xl tracking-wide shadow-2xl"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.92)' }}
          >
            {telemetry.stageTransitionBanner}
          </div>
        </div>
      ) : null}

      {/* BOTTOM PERIMETER ROW */}
      <div className="flex items-end justify-between gap-2 sm:gap-4">
        {/* Bottom-Left: Subtle pace pill & keyboard cue */}
        <div className="hidden md:flex items-center gap-2 pointer-events-auto">
          <button
            type="button"
            tabIndex={-1}
            onClick={(e) => {
              e.currentTarget.blur();
              cyclePace();
            }}
            className="text-[11px] font-display font-semibold text-sky-300 px-2.5 py-1 rounded border border-white/15 hover:bg-slate-800 cursor-pointer capitalize"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.84)' }}
          >
            Pace: {simPace}
          </button>
          <span
            className="text-[11px] font-medium text-slate-200 px-2.5 py-1 rounded border border-white/10 pointer-events-none"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.78)' }}
          >
            A/D Steer · W Tuck · H TV View · N New Track
          </span>
        </div>

        {/* Bottom-Center: Collapsible Camera Switcher Dock */}
        <div className="pointer-events-auto flex flex-col items-center">
          <button
            type="button"
            tabIndex={-1}
            onClick={(e) => {
              e.currentTarget.blur();
              setDockExpanded((v) => !v);
            }}
            className="flex items-center gap-1 px-2.5 py-1 rounded-t-md border border-b-0 border-white/15 text-[11px] font-medium text-slate-200 hover:text-white cursor-pointer whitespace-nowrap"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.86)' }}
          >
            {dockExpanded ? <ChevronDown className="w-3.5 h-3.5" /> : <ChevronUp className="w-3.5 h-3.5" />}
            <span>{CAMERA_MODES.find((m) => m.id === cameraMode)?.label}</span>
          </button>
          {dockExpanded && (
            <div
              className="flex items-center gap-1 p-1.5 rounded-md border border-white/15"
              style={{ backgroundColor: 'rgba(15, 23, 42, 0.92)' }}
            >
              {CAMERA_MODES.map((m) => {
                const active = m.id === cameraMode;
                return (
                  <button
                    key={m.id}
                    type="button"
                    tabIndex={-1}
                    onClick={(e) => {
                      e.currentTarget.blur();
                      onSelectCamera(m.id);
                    }}
                    className={`px-2.5 py-1.5 rounded text-xs font-display font-semibold cursor-pointer whitespace-nowrap ${
                      active ? 'bg-[#FF5A0A] text-white' : 'text-slate-300 hover:bg-slate-800'
                    }`}
                  >
                    {m.label}
                  </button>
                );
              })}
            </div>
          )}
        </div>

        {/* Bottom-Right: Speedometer + Live Loop G-Force + Kinetic Boost */}
        <div
          className="rounded-lg border border-white/15 px-3 py-2 sm:px-4 sm:py-3 text-white min-w-[150px] sm:min-w-[210px]"
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.9)' }}
        >
          <div className="flex items-center justify-between text-[10px] sm:text-[11px] font-semibold uppercase tracking-wider mb-1">
            <span className="text-slate-400">1:64 SCALE</span>
            <span
              className={
                telemetry.inWater
                  ? 'text-cyan-300'
                  : telemetry.respawning
                    ? 'text-sky-300'
                    : telemetry.inBooster
                      ? 'text-sky-400'
                      : telemetry.inLoop
                        ? 'text-[#FACC15]'
                        : telemetry.airborne
                          ? 'text-amber-300'
                          : telemetry.drafting
                            ? 'text-emerald-400'
                            : 'text-slate-500'
              }
            >
              {telemetry.inWater
                ? 'SPLASHDOWN'
                : telemetry.respawning
                  ? 'RECOVERY'
                  : telemetry.inBooster
                    ? 'BOOSTER'
                    : telemetry.inLoop
                      ? '360° LOOP'
                      : telemetry.airborne
                        ? 'AIRBORNE'
                        : telemetry.drafting
                          ? 'SLIPSTREAM'
                          : 'GRAVITY'}
            </span>
          </div>

          <div className="flex items-baseline justify-between gap-2 sm:gap-3">
            <div className="flex items-baseline gap-1">
              <span
                data-testid="hud-speed"
                className="font-display font-bold text-3xl sm:text-4xl leading-none font-telemetry text-white"
              >
                {telemetry.speedKmh}
              </span>
              <span className="text-[11px] sm:text-xs font-semibold text-slate-400">km/h</span>
            </div>
            <div className="text-right">
              <div
                data-testid="hud-gforce"
                className={`font-telemetry font-bold text-sm sm:text-base leading-none ${
                  telemetry.gForce >= 2.2 ? 'text-[#FACC15]' : 'text-slate-200'
                }`}
              >
                {telemetry.gForce.toFixed(1)} G
              </div>
              <div className="text-[10px] text-slate-400 mt-0.5 font-telemetry">
                {telemetry.speedRealMs.toFixed(1)} m/s
              </div>
            </div>
          </div>

          <div className="mt-2">
            <div className="flex justify-between text-[10px] text-slate-400 uppercase tracking-wider mb-1">
              <span>Aero / Flywheel</span>
              <span className="font-telemetry text-slate-200">
                {Math.round(telemetry.kineticCharge * 100)}%
              </span>
            </div>
            <div className="h-1.5 w-full bg-slate-700 rounded-sm overflow-hidden">
              <div
                className="h-full bg-sky-400"
                style={{ width: `${Math.round(telemetry.kineticCharge * 100)}%` }}
              />
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
