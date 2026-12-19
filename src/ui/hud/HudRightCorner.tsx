import { Camera, Settings, Shuffle, Siren, SlidersHorizontal, Volume2, VolumeX } from 'lucide-react';
import type { CameraMode, SirenMode } from '../../types';
import { CAMERA_MODES, SIREN_LABELS, toolBtnBase } from './hudStyles';

interface HudRightCornerProps {
  showName: string;
  cameraMode: CameraMode;
  muted: boolean;
  hasEmergencyVehicles?: boolean;
  sirenMode?: SirenMode;
  isRemotePaired?: boolean;
  remoteRoomCode?: string | null;
  hasSavedTvCode?: boolean;
  perfWarning?: boolean;
  workshopOpen?: boolean;
  hideBar: boolean;
  isDesktop: boolean;
  onSelectCamera: (mode: CameraMode) => void;
  onShuffleTrack: () => void;
  onCycleSiren?: () => void;
  onToggleMute: () => void;
  onOpenLineup: () => void;
  onOpenWorkshop: () => void;
  onOpenSettings?: () => void;
  onUserInteract: () => void;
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

export function HudRightCorner({
  showName,
  cameraMode,
  muted,
  hasEmergencyVehicles = false,
  sirenMode = 'smart',
  isRemotePaired = false,
  remoteRoomCode = null,
  hasSavedTvCode = false,
  perfWarning = false,
  workshopOpen = false,
  hideBar,
  isDesktop,
  onSelectCamera,
  onShuffleTrack,
  onCycleSiren,
  onToggleMute,
  onOpenLineup,
  onOpenWorkshop,
  onOpenSettings,
  onUserInteract,
}: HudRightCornerProps) {
  const cycleCamera = () => {
    const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
    onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
  };

  const activeCameraShort = CAMERA_MODES.find((m) => m.id === cameraMode)?.shortLabel ?? 'TV';
  const hasTvOrRemoteActive = Boolean(remoteRoomCode || isRemotePaired || hasSavedTvCode);

  return (
    <div
      data-hud-controls="true"
      data-hud-hidden={hideBar ? 'true' : undefined}
      aria-hidden={hideBar ? 'true' : undefined}
      onPointerDown={onUserInteract}
      onFocusCapture={onUserInteract}
      className={`flex items-center justify-end gap-1 sm:gap-1.5 shrink-0 min-w-0 transition-opacity duration-300 ${
        hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
      }`}
    >
      {/* Mobile Fallback (< md): Show Badge, Shuffle, Camera, Siren, Mute */}
      <button
        type="button"
        data-testid={!isDesktop ? 'hud-show-badge' : undefined}
        aria-label={`Active Show: ${showName}. Open Lineup`}
        title={`Lineup: ${showName}`}
        onClick={onOpenLineup}
        className={`${toolBtnBase} md:hidden px-2 sm:px-2.5 gap-1 sm:gap-1.5 max-w-[76px] sm:max-w-[116px]`}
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

      <button
        type="button"
        data-testid={!isDesktop ? 'hud-camera-cycle' : undefined}
        aria-label={`Camera: ${activeCameraShort}`}
        title={`Cycle Camera (${activeCameraShort})`}
        onClick={() => {
          onUserInteract();
          cycleCamera();
        }}
        className={`${toolBtnBase} md:hidden`}
      >
        <Camera className="w-4 h-4 shrink-0" />
      </button>

      {hasEmergencyVehicles && onCycleSiren && (
        <button
          type="button"
          data-testid={!isDesktop ? 'hud-siren-cycle' : undefined}
          aria-label={`Sirens: ${SIREN_LABELS[sirenMode]}`}
          title={`Cycle Sirens (${SIREN_LABELS[sirenMode]})`}
          onClick={() => {
            onUserInteract();
            onCycleSiren();
          }}
          className={`${toolBtnBase} md:hidden ${
            sirenMode === 'off'
              ? 'text-slate-400'
              : sirenMode === 'continuous'
                ? 'border-red-400/60 text-red-200'
                : 'border-amber-400/50 text-amber-200'
          }`}
        >
          <Siren className="w-4 h-4 shrink-0" />
        </button>
      )}

      <button
        type="button"
        data-testid={!isDesktop ? 'hud-mute-toggle' : undefined}
        aria-label={muted ? 'Unmute Audio' : 'Mute Audio'}
        title={muted ? 'Unmute (M)' : 'Mute (M)'}
        onClick={() => {
          onUserInteract();
          onToggleMute();
        }}
        className={`${toolBtnBase} md:hidden`}
      >
        {muted ? (
          <VolumeX className="w-4 h-4 text-slate-400" />
        ) : (
          <Volume2 className="w-4 h-4" />
        )}
      </button>

      {/* Workshop Toggle Button */}
      <button
        type="button"
        data-testid="hud-workshop-button"
        data-tv-autofocus="true"
        aria-label={workshopOpen ? 'Close Workshop' : 'Open Workshop'}
        aria-expanded={workshopOpen}
        title="Workshop"
        onClick={onOpenWorkshop}
        className={`${toolBtnBase} lg:px-3 lg:gap-1.5 bg-[#FF5A0A]/90 border-[#FF8547]/70 hover:bg-[#FF5A0A] ${
          workshopOpen ? 'ring-2 ring-amber-300/70' : ''
        }`}
      >
        <SlidersHorizontal className="w-4 h-4 shrink-0" />
        <span className="hidden lg:inline font-display font-bold text-xs tracking-wide whitespace-nowrap">
          Workshop
        </span>
      </button>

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
            onOpenWorkshop();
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
    </div>
  );
}
