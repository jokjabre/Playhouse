import {
  ChevronRight,
  Circle,
  EyeOff,
  Gauge,
  Loader2,
  RotateCcw,
  Siren,
  Square,
  Wrench,
  X,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import type { RecordedSecondsListener } from '../../app/useViewportRecorder';
import { isRecordingFormatSupported } from '../../rendering/recorder';
import type { RecorderStatus, RecordingFormat } from '../../rendering/recorder/types';
import type { DriveMode, LightingMode, SirenMode, ViewportFraming } from '../../types';
import { isBackKey } from '../navigation/tvNavigation';
import {
  DRIVE_META,
  FRAMING_OPTIONS,
  LIGHTING_META,
  SIREN_LABELS,
  formatDuration,
} from './hudStyles';

const FORMAT_OPTIONS: readonly { id: RecordingFormat; label: string }[] = [
  { id: 'mp4', label: 'MP4' },
  { id: 'webm', label: 'WebM' },
];

export interface HudOverflowSheetProps {
  sceneName: string;
  driveMode: DriveMode;
  simSpeed: number;
  lightingMode: LightingMode;
  hasEmergencyVehicles: boolean;
  sirenMode: SirenMode;
  cleanRecordingMode: boolean;
  viewportFraming: ViewportFraming;
  recorderSupported: boolean;
  recorderStatus: RecorderStatus;
  recordingFormat?: RecordingFormat;
  registerRecordedSecondsListener?: (listener: RecordedSecondsListener) => () => void;
  onOpenScenes: () => void;
  onRestart?: () => void;
  onCycleSpeed?: () => void;
  onCycleLighting?: () => void;
  onCycleDriveMode?: () => void;
  onOpenGarage?: () => void;
  onCycleSiren?: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onChangeRecordingFormat?: (format: RecordingFormat) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onUserInteract: () => void;
  onClose: () => void;
}

export function HudOverflowSheet({
  sceneName,
  driveMode,
  simSpeed,
  lightingMode,
  hasEmergencyVehicles,
  sirenMode,
  cleanRecordingMode,
  viewportFraming,
  recorderSupported,
  recorderStatus,
  recordingFormat = 'mp4',
  registerRecordedSecondsListener,
  onOpenScenes,
  onRestart,
  onCycleSpeed,
  onCycleLighting,
  onCycleDriveMode,
  onOpenGarage,
  onCycleSiren,
  onChangeFraming,
  onChangeRecordingFormat,
  onToggleCleanMode,
  onStartRecord,
  onStopRecord,
  onUserInteract,
  onClose,
}: HudOverflowSheetProps) {
  const [recordedSeconds, setRecordedSeconds] = useState(0);

  useEffect(() => {
    if (recorderStatus !== 'recording' || !registerRecordedSecondsListener) {
      setRecordedSeconds((prev) => (prev === 0 ? prev : 0));
      return;
    }
    return registerRecordedSecondsListener(setRecordedSeconds);
  }, [recorderStatus, registerRecordedSecondsListener]);
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' || isBackKey(e)) {
        e.preventDefault();
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [onClose]);

  const lightingMeta = LIGHTING_META[lightingMode] ?? LIGHTING_META.day;
  const LightingIcon = lightingMeta.icon;
  const driveMeta = DRIVE_META[driveMode] ?? DRIVE_META.auto;
  const DriveIcon = driveMeta.icon;
  const isDrivingManual = driveMode !== 'auto';
  const isRecording = recorderStatus === 'recording';
  const isFinalizing = recorderStatus === 'finalizing';

  const sheetBtnBase =
    'min-h-[44px] px-3 rounded-xl border text-xs font-display font-bold flex items-center justify-between gap-2 cursor-pointer transition-colors active:scale-[0.99]';

  return (
    <div className="fixed inset-0 z-40 md:hidden pointer-events-auto">
      <div
        className="fixed inset-0 bg-slate-950/60 backdrop-blur-[2px]"
        aria-hidden="true"
        onClick={() => {
          onUserInteract();
          onClose();
        }}
      />

      <div
        role="dialog"
        aria-modal="true"
        aria-label="More Controls"
        data-testid="hud-overflow-sheet"
        data-hud-controls="true"
        onPointerDown={onUserInteract}
        onFocusCapture={onUserInteract}
        className="fixed inset-x-0 bottom-0 z-40 rounded-t-2xl border-t border-white/15 bg-slate-900/95 backdrop-blur-md text-slate-100 shadow-2xl flex flex-col max-h-[82vh] touch-pan-y"
        style={{ paddingBottom: 'max(16px, env(safe-area-inset-bottom))' }}
      >
        {/* Sheet Header */}
        <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-3 shrink-0">
          <span className="font-display font-bold text-sm tracking-wide text-white">
            Quick Controls
          </span>
          <button
            type="button"
            data-testid="hud-overflow-close"
            data-tv-autofocus="true"
            aria-label="Close Quick Controls"
            onClick={() => {
              onUserInteract();
              onClose();
            }}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Scrollable Sheet Body */}
        <div className="flex-1 min-h-0 overflow-y-auto px-4 pt-3 pb-1 space-y-3">
          {/* Active Scene Badge -> Scenes */}
          <button
            type="button"
            data-testid="hud-show-badge"
            aria-label={`Active Scene: ${sceneName}. Open Scenes`}
            onClick={() => {
              onUserInteract();
              onClose();
              onOpenScenes();
            }}
            className={`${sheetBtnBase} w-full bg-slate-800/85 hover:bg-slate-800 border-white/15 text-white`}
          >
            <span className="flex items-center gap-2 min-w-0">
              <span className="w-2.5 h-2.5 rounded-full bg-[#FF5A0A] shrink-0" aria-hidden="true" />
              <span className="truncate">{sceneName}</span>
            </span>
            <span className="flex items-center gap-1 text-[11px] text-slate-400 shrink-0">
              <span>Scenes</span>
              <ChevronRight className="w-4 h-4" />
            </span>
          </button>

          {/* Scene & Drive Controls Grid */}
          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              data-testid="hud-restart"
              aria-label="Restart Scene"
              onClick={() => {
                onUserInteract();
                onClose();
                onRestart?.();
              }}
              className={`${sheetBtnBase} bg-slate-800/80 hover:bg-slate-800 border-slate-700/80 text-slate-100`}
            >
              <span className="flex items-center gap-2">
                <RotateCcw className="w-4 h-4 text-slate-300 shrink-0" />
                <span>Restart</span>
              </span>
            </button>

            <button
              type="button"
              data-testid="hud-speed-cycle"
              aria-label={`Simulation speed: ${simSpeed.toFixed(2)}x. Cycle speed`}
              onClick={() => {
                onUserInteract();
                onCycleSpeed?.();
              }}
              className={`${sheetBtnBase} bg-slate-800/80 hover:bg-slate-800 border-slate-700/80 text-slate-100`}
            >
              <span className="flex items-center gap-2">
                <Gauge className="w-4 h-4 text-amber-300 shrink-0" />
                <span>Speed</span>
              </span>
              <span className="font-telemetry text-amber-200">{simSpeed.toFixed(2)}×</span>
            </button>

            <button
              type="button"
              data-testid="hud-lighting-cycle"
              aria-label={`Lighting: ${lightingMeta.label}. Cycle lighting`}
              onClick={() => {
                onUserInteract();
                onCycleLighting?.();
              }}
              className={`${sheetBtnBase} bg-slate-800/80 hover:bg-slate-800 border-slate-700/80 text-slate-100`}
            >
              <span className="flex items-center gap-2">
                <LightingIcon className={`w-4 h-4 shrink-0 ${lightingMeta.toneClass}`} />
                <span>Lighting</span>
              </span>
              <span className="text-slate-300">{lightingMeta.label}</span>
            </button>

            <button
              type="button"
              data-testid="hud-drive-mode-cycle"
              aria-label={`Drive Mode: ${driveMeta.label}. Cycle drive mode`}
              onClick={() => {
                onUserInteract();
                onCycleDriveMode?.();
              }}
              className={`${sheetBtnBase} ${
                isDrivingManual
                  ? 'bg-[#FF5A0A]/25 border-[#FF5A0A]/60 text-white'
                  : 'bg-slate-800/80 hover:bg-slate-800 border-slate-700/80 text-slate-100'
              }`}
            >
              <span className="flex items-center gap-2">
                <DriveIcon className={`w-4 h-4 shrink-0 ${driveMeta.toneClass}`} />
                <span>Drive</span>
              </span>
              <span className="text-slate-200">{driveMeta.label}</span>
            </button>

            {onOpenGarage && (
              <button
                type="button"
                data-testid="hud-garage-button"
                aria-label="Open 3D Garage"
                onClick={() => {
                  onUserInteract();
                  onClose();
                  onOpenGarage();
                }}
                className={`${sheetBtnBase} bg-[#FF5A0A]/20 hover:bg-[#FF5A0A]/30 border-[#FF5A0A]/50 text-amber-200`}
              >
                <span className="flex items-center gap-2">
                  <Wrench className="w-4 h-4 shrink-0" />
                  <span>Garage</span>
                </span>
                <ChevronRight className="w-4 h-4 shrink-0" />
              </button>
            )}

            {hasEmergencyVehicles && onCycleSiren && (
              <button
                type="button"
                data-testid="hud-siren-cycle"
                aria-label={`Sirens: ${SIREN_LABELS[sirenMode]}`}
                onClick={() => {
                  onUserInteract();
                  onCycleSiren();
                }}
                className={`${sheetBtnBase} ${
                  sirenMode === 'off'
                    ? 'bg-slate-800/80 border-slate-700/80 text-slate-300'
                    : sirenMode === 'continuous'
                      ? 'bg-red-500/20 border-red-400/60 text-red-200'
                      : 'bg-amber-500/20 border-amber-400/50 text-amber-200'
                }`}
              >
                <span className="flex items-center gap-2">
                  <Siren className="w-4 h-4 shrink-0" />
                  <span>Sirens</span>
                </span>
                <span>{SIREN_LABELS[sirenMode]}</span>
              </button>
            )}
          </div>

          {/* Capture, Viewport Framing & Clean Mode */}
          <div className="rounded-xl border border-white/10 bg-slate-800/55 p-3 space-y-2.5">
            <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
              Capture &amp; Framing
            </div>

            <button
              type="button"
              data-testid="hud-record-button"
              disabled={!recorderSupported || isFinalizing}
              aria-label={
                isRecording
                  ? `Stop recording (${formatDuration(recordedSeconds)})`
                  : 'Start recording'
              }
              onClick={() => {
                onUserInteract();
                if (isRecording) {
                  onStopRecord?.();
                } else {
                  onStartRecord?.();
                }
              }}
              className={`w-full min-h-[42px] px-3 rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-2 transition-colors ${
                !recorderSupported || isFinalizing
                  ? 'bg-slate-800/60 border-slate-700/60 text-slate-500 cursor-not-allowed'
                  : isRecording
                    ? 'bg-red-600/90 hover:bg-red-500 border-red-400 text-white cursor-pointer'
                    : 'bg-slate-800 hover:bg-slate-700 border-slate-700 text-slate-100 cursor-pointer'
              }`}
            >
              {isFinalizing ? (
                <>
                  <Loader2 className="w-4 h-4 animate-spin shrink-0" />
                  <span>Saving Video…</span>
                </>
              ) : isRecording ? (
                <>
                  <span className="w-2 h-2 rounded-full bg-white animate-pulse shrink-0" aria-hidden="true" />
                  <Square className="w-3.5 h-3.5 fill-current shrink-0" />
                  <span>Stop Recording</span>
                  <span className="font-telemetry">{formatDuration(recordedSeconds)}</span>
                </>
              ) : (
                <>
                  <Circle className="w-3.5 h-3.5 fill-red-500 text-red-500 shrink-0" />
                  <span>{recorderSupported ? 'Record Video' : 'Recording Unsupported'}</span>
                </>
              )}
            </button>

            <div role="group" aria-label="Viewport Framing" className="grid grid-cols-3 gap-1.5">
              {FRAMING_OPTIONS.map((opt) => {
                const active = viewportFraming === opt.id;
                return (
                  <button
                    key={opt.id}
                    type="button"
                    aria-pressed={active}
                    data-testid={`hud-framing-${opt.id}`}
                    onClick={() => {
                      onUserInteract();
                      onChangeFraming?.(opt.id);
                    }}
                    className={`min-h-[38px] rounded-xl border text-xs font-display font-bold cursor-pointer transition-colors ${
                      active
                        ? 'bg-sky-600 border-sky-400 text-white'
                        : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    {opt.label}
                  </button>
                );
              })}
            </div>

            <div role="group" aria-label="Recording File Type" className="grid grid-cols-2 gap-1.5">
              {FORMAT_OPTIONS.map((opt) => {
                const active = recordingFormat === opt.id;
                const supported = !recorderSupported || isRecordingFormatSupported(opt.id);
                const disabled = isRecording || isFinalizing || !supported;
                return (
                  <button
                    key={opt.id}
                    type="button"
                    disabled={disabled}
                    aria-pressed={active}
                    data-testid={`hud-record-format-${opt.id}`}
                    onClick={() => {
                      onUserInteract();
                      onChangeRecordingFormat?.(opt.id);
                    }}
                    className={`min-h-[38px] rounded-xl border text-xs font-display font-bold transition-colors ${
                      disabled
                        ? 'bg-slate-800/50 border-slate-700/60 text-slate-500 cursor-not-allowed'
                        : active
                          ? 'bg-sky-600 border-sky-400 text-white cursor-pointer'
                          : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700 cursor-pointer'
                    }`}
                  >
                    {opt.label}
                  </button>
                );
              })}
            </div>

            <button
              type="button"
              aria-pressed={cleanRecordingMode}
              data-testid="hud-toggle-clean-mode"
              onClick={() => {
                onUserInteract();
                onClose();
                onToggleCleanMode?.();
              }}
              className="w-full min-h-[42px] px-3 rounded-xl border border-slate-700 bg-slate-800/90 hover:bg-slate-700 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-2 cursor-pointer transition-colors"
            >
              <EyeOff className="w-4 h-4 shrink-0 text-amber-300" />
              <span>Clean Mode (Hide HUD)</span>
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
