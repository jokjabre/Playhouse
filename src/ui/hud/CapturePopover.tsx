import { ChevronDown, Circle, EyeOff, Loader2, Square } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import type { RecordedSecondsListener } from '../../app/useViewportRecorder';
import { isRecordingFormatSupported } from '../../rendering/recorder';
import type { RecorderStatus, RecordingFormat } from '../../rendering/recorder/types';
import type { ViewportFraming } from '../../types';
import { FRAMING_OPTIONS, formatDuration } from './hudStyles';

const FORMAT_OPTIONS: readonly { id: RecordingFormat; label: string }[] = [
  { id: 'mp4', label: 'MP4' },
  { id: 'webm', label: 'WebM' },
];

interface CapturePopoverProps {
  embedded?: boolean;
  hideBar: boolean;
  cleanRecordingMode: boolean;
  viewportFraming: ViewportFraming;
  recorderSupported: boolean;
  recorderStatus: RecorderStatus;
  recordingFormat?: RecordingFormat;
  registerRecordedSecondsListener?: (listener: RecordedSecondsListener) => () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onChangeRecordingFormat?: (format: RecordingFormat) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onUserInteract: () => void;
}

export function CapturePopover({
  embedded = false,
  hideBar,
  cleanRecordingMode,
  viewportFraming,
  recorderSupported,
  recorderStatus,
  recordingFormat = 'mp4',
  registerRecordedSecondsListener,
  onChangeFraming,
  onChangeRecordingFormat,
  onToggleCleanMode,
  onStartRecord,
  onStopRecord,
  onUserInteract,
}: CapturePopoverProps) {
  const [captureMenuOpen, setCaptureMenuOpen] = useState(false);
  const [recordedSeconds, setRecordedSeconds] = useState(0);
  const captureContainerRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (recorderStatus !== 'recording' || !registerRecordedSecondsListener) {
      setRecordedSeconds((prev) => (prev === 0 ? prev : 0));
      return;
    }
    return registerRecordedSecondsListener(setRecordedSeconds);
  }, [recorderStatus, registerRecordedSecondsListener]);

  useEffect(() => {
    if (!captureMenuOpen) return;

    const handlePointerDown = (e: PointerEvent) => {
      const container = captureContainerRef.current;
      if (container && e.target instanceof Node && !container.contains(e.target)) {
        setCaptureMenuOpen(false);
      }
    };
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setCaptureMenuOpen(false);
      }
    };

    document.addEventListener('pointerdown', handlePointerDown);
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('pointerdown', handlePointerDown);
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [captureMenuOpen]);

  const isRecording = recorderStatus === 'recording';
  const isFinalizing = recorderStatus === 'finalizing';

  const btnHeightClass = embedded ? 'h-9' : 'min-h-[40px]';

  return (
    <div
      ref={captureContainerRef}
      className={embedded ? 'relative flex items-center shrink-0' : 'relative hidden md:flex items-center'}
    >
      <div
        className={
          embedded
            ? 'flex items-center rounded-xl border border-white/10 bg-slate-800/75 overflow-hidden'
            : 'flex items-center rounded-xl border border-white/15 bg-slate-900/85 backdrop-blur-md shadow-xl overflow-hidden'
        }
      >
        <button
          type="button"
          data-testid="hud-record-button"
          disabled={!recorderSupported || isFinalizing}
          aria-label={
            isRecording
              ? `Stop recording (${formatDuration(recordedSeconds)})`
              : 'Start recording'
          }
          title={
            !recorderSupported
              ? 'In-app recording requires MediaRecorder and canvas.captureStream support'
              : isRecording
                ? 'Stop recording and save video (J)'
                : 'Start recording viewport video (J)'
          }
          onClick={() => {
            onUserInteract();
            if (isRecording) {
              onStopRecord?.();
            } else {
              onStartRecord?.();
            }
          }}
          className={`${btnHeightClass} ${embedded ? 'px-2 lg:px-2.5' : 'px-2.5'} flex items-center justify-center gap-1.5 text-xs font-display font-bold transition-colors whitespace-nowrap ${
            !recorderSupported || isFinalizing
              ? 'text-slate-500 cursor-not-allowed'
              : isRecording
                ? 'bg-red-600/90 hover:bg-red-500 text-white cursor-pointer'
                : 'text-slate-100 hover:bg-slate-800/95 cursor-pointer'
          }`}
        >
          {isFinalizing ? (
            <Loader2 className="w-3.5 h-3.5 animate-spin shrink-0" />
          ) : isRecording ? (
            <>
              <span
                className="w-2 h-2 rounded-full bg-white animate-pulse shrink-0"
                aria-hidden="true"
              />
              <Square className="w-3 h-3 fill-current shrink-0" />
              <span className="font-telemetry">{formatDuration(recordedSeconds)}</span>
            </>
          ) : (
            <>
              <Circle className="w-3.5 h-3.5 fill-red-500 text-red-500 shrink-0" />
              <span className="hidden xl:inline">Rec</span>
            </>
          )}
        </button>

        <div className={embedded ? 'w-px h-5 bg-white/10' : 'w-px h-5 bg-white/15'} aria-hidden="true" />

        <button
          type="button"
          data-testid="hud-capture-popover-trigger"
          aria-expanded={captureMenuOpen}
          aria-haspopup="dialog"
          aria-label="Capture and framing options"
          title="Framing & Clean Mode"
          onClick={() => {
            onUserInteract();
            setCaptureMenuOpen((open) => !open);
          }}
          className={`${btnHeightClass} ${embedded ? 'px-1 lg:px-1.5' : 'px-1.5'} flex items-center justify-center cursor-pointer transition-colors ${
            captureMenuOpen
              ? 'bg-slate-700 text-white'
              : 'text-slate-300 hover:bg-slate-800/95 hover:text-white'
          }`}
        >
          <ChevronDown
            className={`w-3.5 h-3.5 transition-transform ${captureMenuOpen ? 'rotate-180' : ''}`}
          />
        </button>
      </div>

      {captureMenuOpen && !hideBar && (
        <div
          role="dialog"
          aria-label="Capture and framing options"
          data-testid="hud-capture-popover"
          data-hud-controls="true"
          className="absolute right-0 top-full mt-2 w-60 rounded-2xl bg-slate-900/95 backdrop-blur-md border border-white/15 p-3 shadow-2xl z-30 space-y-2.5 text-slate-100"
        >
          <div className="space-y-1.5">
            <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
              Viewport Framing
            </div>
            <div
              role="group"
              aria-label="Viewport Framing"
              className="grid grid-cols-3 gap-1"
            >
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
                    className={`min-h-[32px] rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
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
          </div>

          <div className="space-y-1.5">
            <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
              File Type
            </div>
            <div
              role="group"
              aria-label="Recording File Type"
              className="grid grid-cols-2 gap-1"
            >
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
                    title={
                      !supported
                        ? `${opt.label} recording is not supported in this browser`
                        : isRecording || isFinalizing
                          ? 'Stop recording to change file type'
                          : `Record as ${opt.label}`
                    }
                    onClick={() => {
                      onUserInteract();
                      onChangeRecordingFormat?.(opt.id);
                    }}
                    className={`min-h-[32px] rounded-lg border text-[11px] font-display font-bold transition-colors ${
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
          </div>

          <button
            type="button"
            aria-pressed={cleanRecordingMode}
            data-testid="hud-toggle-clean-mode"
            onClick={() => {
              onUserInteract();
              setCaptureMenuOpen(false);
              onToggleCleanMode?.();
            }}
            className="w-full min-h-[36px] px-2.5 rounded-xl border border-slate-700 bg-slate-800/90 hover:bg-slate-700 text-[11px] font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer transition-colors"
          >
            <EyeOff className="w-3.5 h-3.5 shrink-0 text-amber-300" />
            <span>Clean Mode (H)</span>
          </button>
        </div>
      )}
    </div>
  );
}
