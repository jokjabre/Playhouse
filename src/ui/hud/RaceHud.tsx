import { Volume2 } from 'lucide-react';
import { useEffect, useState } from 'react';
import { APP_NAME } from '../../appMeta';
import type { RecordedSecondsListener } from '../../app/useViewportRecorder';
import type { TouchDriveInput } from '../../rendering/inputController';
import type { RecorderStatus, RecordingFormat } from '../../rendering/recorder/types';
import type {
  CameraMode,
  DriveMode,
  HudTelemetry,
  LightingMode,
  SirenMode,
  ViewportFraming,
} from '../../types';
import { HudLeftCorner } from './HudLeftCorner';
import { HudMobileRibbon } from './HudMobileRibbon';
import { HudRibbon } from './HudRibbon';
import { HudRightCorner } from './HudRightCorner';
import { useIsDesktop } from './useIsDesktop';
import { useTouchSteering } from './useTouchSteering';

export type { TouchDriveInput };

function buildEventCueLabels(telemetry?: HudTelemetry | null): string[] {
  if (!telemetry || !Array.isArray(telemetry.hud) || telemetry.hud.length === 0) {
    return [];
  }
  const labels: string[] = [];
  const tags = telemetry.hud;
  if (
    tags.includes('lap-counter') &&
    typeof telemetry.lapTotal === 'number' &&
    telemetry.lapTotal > 0
  ) {
    const current = Math.max(1, Math.min(telemetry.lapTotal, Math.round(telemetry.lapCurrent ?? 1)));
    labels.push(`LAP ${current}/${Math.round(telemetry.lapTotal)}`);
  }
  if (
    tags.includes('countdown') &&
    typeof telemetry.countdownSec === 'number' &&
    telemetry.countdownSec > 0
  ) {
    labels.push(`${Math.ceil(telemetry.countdownSec)}s`);
  }
  if (
    tags.includes('score-feed') &&
    typeof telemetry.leaderScore === 'number' &&
    telemetry.leaderScore > 0
  ) {
    labels.push(`${Math.round(telemetry.leaderScore)} PTS`);
  }
  if (
    tags.includes('group-status') &&
    typeof telemetry.totalCount === 'number' &&
    telemetry.totalCount > 0 &&
    typeof telemetry.aliveCount === 'number'
  ) {
    labels.push(`${telemetry.aliveCount}/${telemetry.totalCount} LEFT`);
  }
  return labels;
}

function HudEventCues({
  registerHudTelemetryListener,
}: {
  registerHudTelemetryListener?: (listener: (telemetry: HudTelemetry | null) => void) => () => void;
}) {
  const [labels, setLabels] = useState<string[]>([]);

  useEffect(() => {
    if (!registerHudTelemetryListener) {
      setLabels((prev) => (prev.length === 0 ? prev : []));
      return;
    }
    let lastKey = '';
    return registerHudTelemetryListener((telemetry) => {
      const next = buildEventCueLabels(telemetry);
      const nextKey = next.join('|');
      if (nextKey === lastKey) return;
      lastKey = nextKey;
      setLabels(next);
    });
  }, [registerHudTelemetryListener]);

  if (labels.length === 0) return null;

  return (
    <div className="w-full flex justify-center mt-1.5 pointer-events-none">
      <div
        data-testid="hud-event-cues"
        className="px-3 py-1 rounded-md border border-white/15 bg-slate-950/70 backdrop-blur-sm flex items-center gap-2.5 text-[11px] sm:text-xs font-telemetry font-bold tracking-wider text-slate-100 shadow"
      >
        {labels.map((label, idx) => (
          <span
            key={`${label}-${idx}`}
            className={idx === 0 ? 'text-[#FACC15]' : 'text-slate-200'}
          >
            {label}
          </span>
        ))}
      </div>
    </div>
  );
}

export interface RaceHudProps {
  sceneName?: string;
  countdownNum: number;
  registerHudTelemetryListener?: (listener: (telemetry: HudTelemetry | null) => void) => () => void;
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
  recordingFormat?: RecordingFormat;
  registerRecordedSecondsListener?: (listener: RecordedSecondsListener) => () => void;
  remoteRoomCode?: string | null;
  hasSavedTvCode?: boolean;
  perfWarning?: boolean;
  scenesOpen?: boolean;
  workshopOpen?: boolean;
  touchInputRef?: { current: TouchDriveInput };
  onTouchDriveChange?: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onShuffleTrack: () => void;
  onCycleSiren?: () => void;
  onToggleMute: () => void;
  onOpenScenes?: () => void;
  onOpenWorkshop?: () => void;
  onOpenSettings?: () => void;
  onOpenInstallSoftware?: () => void;
  onOpenGarage?: () => void;
  onTogglePause?: () => void;
  onRestart?: () => void;
  onCycleSpeed?: () => void;
  onCycleLighting?: () => void;
  onCycleDriveMode?: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onChangeRecordingFormat?: (format: RecordingFormat) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onUnlockAudio?: () => void;
  onUserInteract: () => void;
}

export function RaceHud(props: RaceHudProps) {
  const {
    sceneName = APP_NAME,
    countdownNum,
    registerHudTelemetryListener,
    driveMode,
    autoPilot,
    cleanTvView,
    cleanRecordingMode = false,
    controlsVisible,
    muted,
    audioNeedsUnlock = false,
    onUserInteract,
  } = props;

  const isDesktop = useIsDesktop();
  const activeTouchSteer = useTouchSteering({
    cleanRecordingMode,
    driveMode,
    touchInputRef: props.touchInputRef,
    onTouchDriveChange: props.onTouchDriveChange,
    onUnlockAudio: props.onUnlockAudio,
    onUserInteract,
  });

  const hideBar = cleanTvView && !controlsVisible;

  useEffect(() => {
    if (!hideBar) return;
    const active = document.activeElement;
    if (active instanceof HTMLElement && active.closest('[data-hud-controls="true"]')) {
      active.blur();
    }
  }, [hideBar]);

  if (cleanRecordingMode) {
    return null;
  }

  const handleOpenWorkshop = () => {
    onUserInteract();
    props.onOpenWorkshop?.();
  };

  const handleOpenScenes = () => {
    onUserInteract();
    if (props.onOpenScenes) {
      props.onOpenScenes();
    } else {
      handleOpenWorkshop();
    }
  };

  const handleTogglePause = () => {
    onUserInteract();
    props.onTogglePause?.();
  };

  const showCountdown = !autoPilot && countdownNum > 0;
  const isDrivingManual = driveMode !== 'auto';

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
      <div className="relative z-20 w-full flex flex-col items-stretch">
        <div className="w-full flex items-center justify-between gap-1.5 lg:gap-2">
          <HudLeftCorner
            scenesOpen={props.scenesOpen ?? false}
            hideBar={hideBar}
            onOpenScenes={handleOpenScenes}
            onUserInteract={onUserInteract}
          />

          {isDesktop ? (
            <HudRibbon
              sceneName={sceneName}
              cameraMode={props.cameraMode}
              driveMode={driveMode}
              isPaused={props.isPaused}
              simSpeed={props.simSpeed}
              lightingMode={props.lightingMode}
              hasEmergencyVehicles={props.hasEmergencyVehicles}
              sirenMode={props.sirenMode}
              muted={muted}
              cleanRecordingMode={cleanRecordingMode}
              viewportFraming={props.viewportFraming}
              recorderSupported={props.recorderSupported}
              recorderStatus={props.recorderStatus}
              recordingFormat={props.recordingFormat}
              registerRecordedSecondsListener={props.registerRecordedSecondsListener}
              hideBar={hideBar}
              onOpenScenes={handleOpenScenes}
              onTogglePause={handleTogglePause}
              onRestart={props.onRestart}
              onShuffleTrack={props.onShuffleTrack}
              onCycleSpeed={props.onCycleSpeed}
              onSelectCamera={props.onSelectCamera}
              onCycleLighting={props.onCycleLighting}
              onCycleDriveMode={props.onCycleDriveMode}
              onOpenGarage={props.onOpenGarage}
              onCycleSiren={props.onCycleSiren}
              onToggleMute={props.onToggleMute}
              onChangeFraming={props.onChangeFraming}
              onChangeRecordingFormat={props.onChangeRecordingFormat}
              onToggleCleanMode={props.onToggleCleanMode}
              onStartRecord={props.onStartRecord}
              onStopRecord={props.onStopRecord}
              onUserInteract={onUserInteract}
            />
          ) : (
            <HudMobileRibbon
              sceneName={sceneName}
              cameraMode={props.cameraMode}
              driveMode={driveMode}
              isPaused={props.isPaused}
              simSpeed={props.simSpeed}
              lightingMode={props.lightingMode}
              hasEmergencyVehicles={props.hasEmergencyVehicles}
              sirenMode={props.sirenMode}
              muted={muted}
              cleanRecordingMode={cleanRecordingMode}
              viewportFraming={props.viewportFraming}
              recorderSupported={props.recorderSupported}
              recorderStatus={props.recorderStatus}
              recordingFormat={props.recordingFormat}
              registerRecordedSecondsListener={props.registerRecordedSecondsListener}
              hideBar={hideBar}
              onOpenScenes={handleOpenScenes}
              onTogglePause={handleTogglePause}
              onRestart={props.onRestart}
              onShuffleTrack={props.onShuffleTrack}
              onCycleSpeed={props.onCycleSpeed}
              onSelectCamera={props.onSelectCamera}
              onCycleLighting={props.onCycleLighting}
              onCycleDriveMode={props.onCycleDriveMode}
              onOpenGarage={props.onOpenGarage}
              onCycleSiren={props.onCycleSiren}
              onToggleMute={props.onToggleMute}
              onChangeFraming={props.onChangeFraming}
              onChangeRecordingFormat={props.onChangeRecordingFormat}
              onToggleCleanMode={props.onToggleCleanMode}
              onStartRecord={props.onStartRecord}
              onStopRecord={props.onStopRecord}
              onUserInteract={onUserInteract}
            />
          )}

          <HudRightCorner
            isRemotePaired={props.isRemotePaired}
            remoteRoomCode={props.remoteRoomCode}
            hasSavedTvCode={props.hasSavedTvCode}
            perfWarning={props.perfWarning}
            workshopOpen={props.workshopOpen}
            hideBar={hideBar}
            onOpenWorkshop={handleOpenWorkshop}
            onOpenSettings={props.onOpenSettings}
            onOpenInstallSoftware={props.onOpenInstallSoftware}
            onUserInteract={onUserInteract}
          />
        </div>

        {/* Compact Gameplay Event HUD Cues (laps, countdown, score, survival count) */}
        <HudEventCues registerHudTelemetryListener={registerHudTelemetryListener} />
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
              props.onUnlockAudio?.();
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
