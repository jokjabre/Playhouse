import {
  Camera,
  MoreHorizontal,
  Pause,
  Play,
  Shuffle,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import type { RecordedSecondsListener } from '../../app/useViewportRecorder';
import type { RecorderStatus, RecordingFormat } from '../../rendering/recorder/types';
import type {
  CameraMode,
  DriveMode,
  LightingMode,
  SirenMode,
  ViewportFraming,
} from '../../types';
import { HudOverflowSheet } from './HudOverflowSheet';
import { CAMERA_MODES } from './hudStyles';

interface HudMobileRibbonProps {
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

const mobilePillBtn =
  'w-9 h-9 rounded-xl flex items-center justify-center shrink-0 cursor-pointer transition-all active:scale-95';

export function HudMobileRibbon({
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
}: HudMobileRibbonProps) {
  const [overflowOpen, setOverflowOpen] = useState(false);

  useEffect(() => {
    if (hideBar && overflowOpen) {
      setOverflowOpen(false);
    }
  }, [hideBar, overflowOpen]);

  const cycleCamera = () => {
    const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
    onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
  };

  const activeCameraShort = CAMERA_MODES.find((m) => m.id === cameraMode)?.shortLabel ?? 'TV';
  const isRecording = recorderStatus === 'recording';

  return (
    <>
      <div
        data-hud-controls="true"
        data-hud-hidden={hideBar ? 'true' : undefined}
        aria-hidden={hideBar ? 'true' : undefined}
        onPointerDown={onUserInteract}
        onFocusCapture={onUserInteract}
        className={`flex md:hidden items-center gap-0.5 px-1 py-0.5 rounded-2xl bg-slate-900/85 backdrop-blur-md border border-white/15 shadow-xl text-white transition-opacity duration-300 ${
          hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
        }`}
      >
        <button
          type="button"
          data-testid="hud-play-pause"
          aria-label={isPaused ? 'Resume Scene' : 'Pause Scene'}
          title={isPaused ? 'Play' : 'Pause'}
          onClick={onTogglePause}
          className={`${mobilePillBtn} ${
            isPaused
              ? 'bg-amber-500/25 text-amber-200 border border-amber-400/50'
              : 'text-slate-100 hover:bg-slate-800/90'
          }`}
        >
          {isPaused ? <Play className="w-4 h-4 fill-current" /> : <Pause className="w-4 h-4" />}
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
          className={`${mobilePillBtn} text-sky-300 hover:bg-slate-800/90`}
        >
          <Shuffle className="w-4 h-4" />
        </button>

        <button
          type="button"
          data-testid="hud-camera-cycle"
          aria-label={`Camera: ${activeCameraShort}. Cycle camera`}
          title={`Cycle Camera (${activeCameraShort})`}
          onClick={() => {
            onUserInteract();
            cycleCamera();
          }}
          className={`${mobilePillBtn} text-slate-100 hover:bg-slate-800/90`}
        >
          <Camera className="w-4 h-4" />
        </button>

        <button
          type="button"
          data-testid="hud-mute-toggle"
          aria-label={muted ? 'Unmute Audio' : 'Mute Audio'}
          title={muted ? 'Unmute' : 'Mute'}
          onClick={() => {
            onUserInteract();
            onToggleMute();
          }}
          className={`${mobilePillBtn} text-slate-100 hover:bg-slate-800/90`}
        >
          {muted ? (
            <VolumeX className="w-4 h-4 text-slate-400" />
          ) : (
            <Volume2 className="w-4 h-4" />
          )}
        </button>

        <button
          type="button"
          data-testid="hud-overflow-button"
          aria-label="More controls"
          aria-expanded={overflowOpen}
          aria-haspopup="dialog"
          title="More controls"
          onClick={() => {
            onUserInteract();
            setOverflowOpen((prev) => !prev);
          }}
          className={`${mobilePillBtn} relative ${
            overflowOpen
              ? 'bg-slate-700 text-white'
              : 'text-slate-200 hover:bg-slate-800/90'
          }`}
        >
          <MoreHorizontal className="w-4 h-4" />
          {isRecording && (
            <span
              aria-hidden="true"
              className="absolute top-1.5 right-1.5 w-2 h-2 rounded-full bg-red-500 animate-pulse ring-2 ring-slate-900"
            />
          )}
        </button>
      </div>

      {overflowOpen && !hideBar && (
        <HudOverflowSheet
          sceneName={sceneName}
          driveMode={driveMode}
          simSpeed={simSpeed}
          lightingMode={lightingMode}
          hasEmergencyVehicles={hasEmergencyVehicles}
          sirenMode={sirenMode}
          cleanRecordingMode={cleanRecordingMode}
          viewportFraming={viewportFraming}
          recorderSupported={recorderSupported}
          recorderStatus={recorderStatus}
          recordingFormat={recordingFormat}
          registerRecordedSecondsListener={registerRecordedSecondsListener}
          onOpenScenes={onOpenScenes}
          onRestart={onRestart}
          onCycleSpeed={onCycleSpeed}
          onCycleLighting={onCycleLighting}
          onCycleDriveMode={onCycleDriveMode}
          onOpenGarage={onOpenGarage}
          onCycleSiren={onCycleSiren}
          onChangeFraming={onChangeFraming}
          onChangeRecordingFormat={onChangeRecordingFormat}
          onToggleCleanMode={onToggleCleanMode}
          onStartRecord={onStartRecord}
          onStopRecord={onStopRecord}
          onUserInteract={onUserInteract}
          onClose={() => setOverflowOpen(false)}
        />
      )}
    </>
  );
}
