import { Circle, EyeOff, Loader2, Square } from 'lucide-react';
import type { RecorderStatus } from '../../rendering/recorder/types';
import type { ViewportFraming } from '../../types';

interface RecorderBarProps {
  framing: ViewportFraming;
  cleanRecordingMode: boolean;
  recorderSupported: boolean;
  recorderStatus: RecorderStatus;
  recordedSeconds: number;
  embedded?: boolean;
  onChangeFraming: (framing: ViewportFraming) => void;
  onToggleCleanMode: () => void;
  onStartRecord: () => void;
  onStopRecord: () => void;
}

const FRAMING_OPTIONS: Array<{ id: ViewportFraming; label: string }> = [
  { id: 'fill', label: 'Fill' },
  { id: '16:9', label: '16:9' },
  { id: '9:16', label: '9:16' },
];

function formatDuration(totalSec: number): string {
  const clamped = Math.max(0, Math.floor(totalSec));
  const mins = Math.floor(clamped / 60);
  const secs = clamped % 60;
  return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}

export function RecorderBar({
  framing,
  cleanRecordingMode,
  recorderSupported,
  recorderStatus,
  recordedSeconds,
  embedded = false,
  onChangeFraming,
  onToggleCleanMode,
  onStartRecord,
  onStopRecord,
}: RecorderBarProps) {
  const isRecording = recorderStatus === 'recording';
  const isFinalizing = recorderStatus === 'finalizing';

  return (
    <div
      data-testid="recorder-bar"
      className={
        embedded
          ? 'space-y-2'
          : 'px-3 py-2 border-b border-white/10 bg-slate-950/60 space-y-2 shrink-0'
      }
    >
      {/* Viewport Framing Selector */}
      <div className="flex items-center justify-between gap-2">
        <span className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Frame
        </span>
        <div role="group" aria-label="Viewport Framing" className="grid grid-cols-3 gap-1 flex-1 max-w-[230px]">
          {FRAMING_OPTIONS.map((opt) => {
            const active = framing === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                aria-pressed={active}
                data-testid={`framing-${opt.id}`}
                onClick={() => onChangeFraming(opt.id)}
                className={`min-h-[32px] px-2 rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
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

      {/* Clean Mode + Record Controls */}
      <div className="grid grid-cols-2 gap-1.5">
        <button
          type="button"
          aria-pressed={cleanRecordingMode}
          data-testid="toggle-clean-mode"
          onClick={onToggleCleanMode}
          className={`min-h-[36px] px-2.5 rounded-lg border text-[11px] font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
            cleanRecordingMode
              ? 'bg-amber-500/25 border-amber-400 text-amber-100'
              : 'bg-slate-800 hover:bg-slate-700 border-slate-700 text-slate-200'
          }`}
        >
          <EyeOff className="w-3.5 h-3.5 shrink-0" />
          <span>Clean Mode (H)</span>
        </button>

        <button
          type="button"
          data-testid="record-toggle-button"
          disabled={!recorderSupported || isFinalizing}
          title={
            !recorderSupported
              ? 'In-app recording requires MediaRecorder and canvas.captureStream support'
              : isRecording
                ? 'Stop recording and save video (J)'
                : 'Start recording viewport video (J)'
          }
          onClick={isRecording ? onStopRecord : onStartRecord}
          className={`min-h-[36px] px-2.5 rounded-lg border text-[11px] font-display font-bold flex items-center justify-center gap-1.5 transition-colors ${
            !recorderSupported || isFinalizing
              ? 'bg-slate-800/50 border-slate-700 text-slate-500 cursor-not-allowed'
              : isRecording
                ? 'bg-red-600 hover:bg-red-500 border-red-400 text-white cursor-pointer'
                : 'bg-slate-800 hover:bg-red-950/70 border-red-500/50 text-red-200 cursor-pointer'
          }`}
        >
          {isFinalizing ? (
            <>
              <Loader2 className="w-3.5 h-3.5 animate-spin shrink-0" />
              <span>Saving...</span>
            </>
          ) : isRecording ? (
            <>
              <Square className="w-3 h-3 fill-current shrink-0" />
              <span className="font-telemetry">Stop ({formatDuration(recordedSeconds)})</span>
            </>
          ) : (
            <>
              <Circle className="w-3 h-3 fill-red-500 text-red-500 shrink-0" />
              <span>Record (J)</span>
            </>
          )}
        </button>
      </div>
    </div>
  );
}
