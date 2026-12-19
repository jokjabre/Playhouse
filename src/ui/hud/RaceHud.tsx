import { Volume2 } from 'lucide-react';
import { APP_NAME } from '../../appMeta';
import type { TouchDriveInput } from '../../rendering/inputController';
import type { RecorderStatus } from '../../rendering/recorder/types';
import type { CameraMode, DriveMode, LightingMode, SirenMode, ViewportFraming } from '../../types';
import { HudLeftCorner } from './HudLeftCorner';
import { HudMobileRibbon } from './HudMobileRibbon';
import { HudRibbon } from './HudRibbon';
import { HudRightCorner } from './HudRightCorner';
import { useIsDesktop } from './useIsDesktop';
import { useTouchSteering } from './useTouchSteering';

export type { TouchDriveInput };

export interface RaceHudProps {
  showName?: string;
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
  lineupOpen?: boolean;
  workshopOpen?: boolean;
  touchInputRef?: { current: TouchDriveInput };
  onTouchDriveChange?: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onShuffleTrack: () => void;
  onCycleSiren?: () => void;
  onToggleMute: () => void;
  onOpenLineup?: () => void;
  onOpenWorkshop?: () => void;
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
  onUnlockAudio?: () => void;
  onUserInteract: () => void;
}

export function RaceHud(props: RaceHudProps) {
  const {
    showName = APP_NAME,
    countdownNum,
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

  if (cleanRecordingMode) {
    return null;
  }

  const handleOpenWorkshop = () => {
    onUserInteract();
    props.onOpenWorkshop?.();
  };

  const handleOpenLineup = () => {
    onUserInteract();
    if (props.onOpenLineup) {
      props.onOpenLineup();
    } else {
      handleOpenWorkshop();
    }
  };

  const handleTogglePause = () => {
    onUserInteract();
    props.onTogglePause?.();
  };

  const showCountdown = !autoPilot && countdownNum > 0;
  const hideBar = cleanTvView && !controlsVisible;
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
      <div className="relative z-20 w-full flex items-center justify-between gap-1.5 lg:gap-2">
        <HudLeftCorner
          lineupOpen={props.lineupOpen ?? false}
          hideBar={hideBar}
          onOpenLineup={handleOpenLineup}
          onUserInteract={onUserInteract}
        />

        {isDesktop ? (
          <HudRibbon
            showName={showName}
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
            recordedSeconds={props.recordedSeconds}
            hideBar={hideBar}
            onOpenLineup={handleOpenLineup}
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
            onToggleCleanMode={props.onToggleCleanMode}
            onStartRecord={props.onStartRecord}
            onStopRecord={props.onStopRecord}
            onUserInteract={onUserInteract}
          />
        ) : (
          <HudMobileRibbon
            showName={showName}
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
            recordedSeconds={props.recordedSeconds}
            hideBar={hideBar}
            onOpenLineup={handleOpenLineup}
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
          onUserInteract={onUserInteract}
        />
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
