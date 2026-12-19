import { Gauge, Pause, Play, RotateCcw, Shuffle, Wrench } from 'lucide-react';
import type { DriveMode, LightingMode } from '../../types';
import { DRIVE_META, LIGHTING_META, pillBtnBase } from './hudStyles';

interface HudRibbonProps {
  showName: string;
  driveMode: DriveMode;
  isPaused?: boolean;
  simSpeed?: number;
  lightingMode?: LightingMode;
  hideBar: boolean;
  isDesktop: boolean;
  onOpenShows: () => void;
  onTogglePause: () => void;
  onRestart?: () => void;
  onShuffleTrack: () => void;
  onCycleSpeed?: () => void;
  onCycleLighting?: () => void;
  onCycleDriveMode?: () => void;
  onOpenGarage?: () => void;
  onUserInteract: () => void;
}

export function HudRibbon({
  showName,
  driveMode,
  isPaused = false,
  simSpeed = 0.8,
  lightingMode = 'day',
  hideBar,
  isDesktop,
  onOpenShows,
  onTogglePause,
  onRestart,
  onShuffleTrack,
  onCycleSpeed,
  onCycleLighting,
  onCycleDriveMode,
  onOpenGarage,
  onUserInteract,
}: HudRibbonProps) {
  const lightingMeta = LIGHTING_META[lightingMode] ?? LIGHTING_META.day;
  const LightingIcon = lightingMeta.icon;
  const driveMeta = DRIVE_META[driveMode] ?? DRIVE_META.auto;
  const DriveIcon = driveMeta.icon;
  const isDrivingManual = driveMode !== 'auto';

  return (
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
        onClick={onOpenShows}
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
        onClick={onTogglePause}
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
  );
}
