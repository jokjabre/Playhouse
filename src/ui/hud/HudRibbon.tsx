import {
  ChevronDown,
  Gauge,
  Pause,
  Play,
  RotateCcw,
  Shuffle,
  Siren,
  Volume2,
  VolumeX,
  Wrench,
} from 'lucide-react';
import type { RecordedSecondsListener } from '../../app/useViewportRecorder';
import type { RecorderStatus, RecordingFormat } from '../../rendering/recorder/types';
import type {
  CameraMode,
  DriveMode,
  LightingMode,
  SirenMode,
  ViewportFraming,
} from '../../types';
import { CameraSplitButton } from './CameraSplitButton';
import { CapturePopover } from './CapturePopover';
import { DRIVE_META, LIGHTING_META, SIREN_LABELS, pillBtnBase } from './hudStyles';

interface HudRibbonProps {
  sceneName: string;
  cameraMode: CameraMode;
  driveMode: DriveMode;
  isPaused?: boolean;
  simSpeed?: number;
  lightingMode?: LightingMode;
  hasEmergencyVehicles?: boolean;
  sirenMode?: SirenMode;
  muted: boolean;
  cleanRecordingMode: boolean;
  viewportFraming?: ViewportFraming;
  recorderSupported?: boolean;
  recorderStatus?: RecorderStatus;
  recordingFormat?: RecordingFormat;
  registerRecordedSecondsListener?: (listener: RecordedSecondsListener) => () => void;
  hideBar: boolean;
  onOpenScenes: () => void;
  onTogglePause: () => void;
  onRestart?: () => void;
  onShuffleTrack: () => void;
  onCycleSpeed?: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onCycleLighting?: () => void;
  onCycleDriveMode?: () => void;
  onOpenGarage?: () => void;
  onCycleSiren?: () => void;
  onToggleMute: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onChangeRecordingFormat?: (format: RecordingFormat) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onUserInteract: () => void;
}

function RibbonDivider() {
  return <div className="w-px h-5 bg-white/10 lg:mx-0.5 shrink-0" aria-hidden="true" />;
}

export function HudRibbon({
  sceneName,
  cameraMode,
  driveMode,
  isPaused = false,
  simSpeed = 1.0,
  lightingMode = 'day',
  hasEmergencyVehicles = false,
  sirenMode = 'smart',
  muted,
  cleanRecordingMode,
  viewportFraming = 'fill',
  recorderSupported = false,
  recorderStatus = 'idle',
  recordingFormat = 'mp4',
  registerRecordedSecondsListener,
  hideBar,
  onOpenScenes,
  onTogglePause,
  onRestart,
  onShuffleTrack,
  onCycleSpeed,
  onSelectCamera,
  onCycleLighting,
  onCycleDriveMode,
  onOpenGarage,
  onCycleSiren,
  onToggleMute,
  onChangeFraming,
  onChangeRecordingFormat,
  onToggleCleanMode,
  onStartRecord,
  onStopRecord,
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
      className={`hidden md:flex items-center gap-0.5 xl:gap-1 px-1 lg:px-1.5 py-1 min-w-0 rounded-2xl bg-slate-900/85 backdrop-blur-md border border-white/15 shadow-xl text-white transition-opacity duration-300 ${
        hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
      }`}
    >
      {/* Group 1: Active Scene Badge */}
      <button
        type="button"
        data-testid="hud-show-badge"
        aria-label={`Active Scene: ${sceneName}. Open Scenes`}
        title={`Scenes: ${sceneName}`}
        onClick={onOpenScenes}
        className={`${pillBtnBase} min-w-0 max-w-[140px] lg:max-w-[165px] xl:max-w-[190px] px-2 lg:px-2.5 bg-slate-800/75 hover:bg-slate-700/90 border border-white/10 text-white`}
      >
        <span className="w-2 h-2 rounded-full bg-[#FF5A0A] shrink-0" aria-hidden="true" />
        <span className="truncate">{sceneName}</span>
        <ChevronDown className="w-3 h-3 text-slate-400 shrink-0" aria-hidden="true" />
      </button>

      <RibbonDivider />

      {/* Group 2: Playback Transport */}
      <button
        type="button"
        data-testid="hud-play-pause"
        aria-label={isPaused ? 'Resume Scene' : 'Pause Scene'}
        title={isPaused ? 'Play (P)' : 'Pause (P)'}
        onClick={onTogglePause}
        className={`${pillBtnBase} w-8 lg:w-9 px-0 shrink-0 ${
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
        aria-label="Restart Scene"
        title="Restart (R)"
        onClick={() => {
          onUserInteract();
          onRestart?.();
        }}
        className={`${pillBtnBase} w-8 lg:w-9 px-0 shrink-0 text-slate-100 hover:bg-slate-800/90`}
      >
        <RotateCcw className="w-4 h-4" />
      </button>

      <button
        type="button"
        data-testid="hud-new-track"
        aria-label="New Track"
        title="New Track (N)"
        onClick={() => {
          onUserInteract();
          onShuffleTrack();
        }}
        className={`${pillBtnBase} w-8 lg:w-9 px-0 shrink-0 text-sky-300 hover:bg-slate-800/90`}
      >
        <Shuffle className="w-4 h-4" />
      </button>

      <RibbonDivider />

      {/* Group 3: Speed, Camera Split, Lighting */}
      <button
        type="button"
        data-testid="hud-speed-cycle"
        aria-label={`Simulation speed: ${simSpeed.toFixed(2)}x. Cycle speed`}
        title="Cycle Speed (Slow / Normal / Fast)"
        onClick={() => {
          onUserInteract();
          onCycleSpeed?.();
        }}
        className={`${pillBtnBase} px-1.5 lg:px-2.5 shrink-0 text-slate-100 hover:bg-slate-800/90 font-telemetry whitespace-nowrap`}
      >
        <Gauge className="w-3.5 h-3.5 text-amber-300 shrink-0 hidden lg:block" />
        <span>{simSpeed.toFixed(2)}×</span>
      </button>

      <CameraSplitButton
        cameraMode={cameraMode}
        hideBar={hideBar}
        onSelectCamera={onSelectCamera}
        onUserInteract={onUserInteract}
      />

      <button
        type="button"
        data-testid="hud-lighting-cycle"
        aria-label={`Lighting: ${lightingMeta.label}. Cycle lighting`}
        title={`Lighting: ${lightingMeta.label} (Click to cycle)`}
        onClick={() => {
          onUserInteract();
          onCycleLighting?.();
        }}
        className={`${pillBtnBase} w-8 lg:w-9 xl:w-auto px-0 xl:px-2.5 shrink-0 text-slate-100 hover:bg-slate-800/90 whitespace-nowrap`}
      >
        <LightingIcon className={`w-3.5 h-3.5 shrink-0 ${lightingMeta.toneClass}`} />
        <span className="hidden xl:inline">{lightingMeta.label}</span>
      </button>

      <RibbonDivider />

      {/* Group 4: Drive Mode + Contextual Garage & Siren Chips */}
      <button
        type="button"
        data-testid="hud-drive-mode-cycle"
        aria-label={`Drive Mode: ${driveMeta.label}. Cycle drive mode`}
        title={`Drive Mode: ${driveMeta.label} (Click to cycle)`}
        onClick={() => {
          onUserInteract();
          onCycleDriveMode?.();
        }}
        className={`${pillBtnBase} w-8 lg:w-auto px-0 lg:px-2.5 shrink-0 whitespace-nowrap ${
          isDrivingManual
            ? 'bg-[#FF5A0A]/25 border border-[#FF5A0A]/50 text-white'
            : 'text-slate-100 hover:bg-slate-800/90'
        }`}
      >
        <DriveIcon className={`w-3.5 h-3.5 shrink-0 ${driveMeta.toneClass}`} />
        <span className="hidden lg:inline">{driveMeta.label}</span>
      </button>

      {onOpenGarage && (
        <button
          type="button"
          data-testid="hud-garage-button"
          aria-label="Open 3D Garage"
          title="Open 3D Garage"
          onClick={() => {
            onUserInteract();
            onOpenGarage();
          }}
          className={`${pillBtnBase} w-8 lg:w-9 px-0 shrink-0 bg-[#FF5A0A]/20 border border-[#FF5A0A]/45 text-amber-200 hover:bg-[#FF5A0A]/35`}
        >
          <Wrench className="w-4 h-4" />
        </button>
      )}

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
          className={`${pillBtnBase} w-8 lg:w-9 xl:w-auto px-0 xl:px-2.5 shrink-0 whitespace-nowrap ${
            sirenMode === 'off'
              ? 'text-slate-400 hover:bg-slate-800/90'
              : sirenMode === 'continuous'
                ? 'border border-red-400/60 bg-red-500/15 text-red-200 hover:bg-red-500/25'
                : 'border border-amber-400/50 bg-amber-500/15 text-amber-200 hover:bg-amber-500/25'
          }`}
        >
          <Siren className="w-3.5 h-3.5 shrink-0" />
          <span className="hidden xl:inline">{SIREN_LABELS[sirenMode]}</span>
        </button>
      )}

      <RibbonDivider />

      {/* Group 5: Mute + Record Split */}
      <button
        type="button"
        data-testid="hud-mute-toggle"
        aria-label={muted ? 'Unmute Audio' : 'Mute Audio'}
        title={muted ? 'Unmute (M)' : 'Mute (M)'}
        onClick={() => {
          onUserInteract();
          onToggleMute();
        }}
        className={`${pillBtnBase} w-8 lg:w-9 px-0 shrink-0 text-slate-100 hover:bg-slate-800/90`}
      >
        {muted ? (
          <VolumeX className="w-4 h-4 text-slate-400" />
        ) : (
          <Volume2 className="w-4 h-4" />
        )}
      </button>

      <CapturePopover
        embedded
        hideBar={hideBar}
        cleanRecordingMode={cleanRecordingMode}
        viewportFraming={viewportFraming}
        recorderSupported={recorderSupported}
        recorderStatus={recorderStatus}
        recordingFormat={recordingFormat}
        registerRecordedSecondsListener={registerRecordedSecondsListener}
        onChangeFraming={onChangeFraming}
        onChangeRecordingFormat={onChangeRecordingFormat}
        onToggleCleanMode={onToggleCleanMode}
        onStartRecord={onStartRecord}
        onStopRecord={onStopRecord}
        onUserInteract={onUserInteract}
      />
    </div>
  );
}
