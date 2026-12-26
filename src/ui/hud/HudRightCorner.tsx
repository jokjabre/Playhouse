import { Download, Settings, SlidersHorizontal } from 'lucide-react';
import { toolBtnBase } from './hudStyles';

interface HudRightCornerProps {
  isRemotePaired?: boolean;
  remoteRoomCode?: string | null;
  hasSavedTvCode?: boolean;
  perfWarning?: boolean;
  workshopOpen?: boolean;
  hideBar: boolean;
  onOpenWorkshop: () => void;
  onOpenSettings?: () => void;
  onOpenInstallSoftware?: () => void;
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
  isRemotePaired = false,
  remoteRoomCode = null,
  hasSavedTvCode = false,
  perfWarning = false,
  workshopOpen = false,
  hideBar,
  onOpenWorkshop,
  onOpenSettings,
  onOpenInstallSoftware,
  onUserInteract,
}: HudRightCornerProps) {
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

      {/* Install Software Shortcut */}
      {onOpenInstallSoftware && (
        <button
          type="button"
          data-testid="hud-install-software-button"
          aria-label="Install Software"
          title="Install Software (Hosts & Receivers)"
          onClick={() => {
            onUserInteract();
            onOpenInstallSoftware();
          }}
          className={`${toolBtnBase} hidden sm:inline-flex`}
        >
          <Download className="w-4 h-4 shrink-0" />
        </button>
      )}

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
