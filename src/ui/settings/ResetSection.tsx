import { RotateCcw, X } from 'lucide-react';
import { useState } from 'react';

export interface ResetSectionProps {
  onResetFactory: () => void;
}

export function ResetSection({ onResetFactory }: ResetSectionProps) {
  const [confirmFactory, setConfirmFactory] = useState(false);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);

  const handleConfirmReset = () => {
    onResetFactory();
    setConfirmFactory(false);
    setStatusMessage('Restored Factory Defaults');
  };

  return (
    <div className="space-y-4">
      <div className="space-y-0.5">
        <h3 className="text-sm font-display font-bold text-white">Reset</h3>
        <p className="text-[11px] text-slate-400">
          Restore the default Factory Show Preset if settings get out of tune.
        </p>
      </div>

      {statusMessage && (
        <div
          role="status"
          className="rounded-xl bg-sky-950/60 border border-sky-400/40 px-3 py-2 flex items-center justify-between gap-2 text-xs text-sky-100"
        >
          <span>{statusMessage}</span>
          <button
            type="button"
            aria-label="Dismiss status message"
            onClick={() => setStatusMessage(null)}
            className="text-sky-300 hover:text-white p-0.5 cursor-pointer"
          >
            <X className="w-3.5 h-3.5" />
          </button>
        </div>
      )}

      <div className="rounded-xl border border-slate-700/80 bg-slate-800/60 p-3 space-y-3">
        <p className="text-xs text-slate-300 leading-snug">
          Loads the built-in default show and generates a fresh track seed. Your saved custom shows stay in your library.
        </p>

        {!confirmFactory ? (
          <button
            type="button"
            data-testid="factory-reset-button"
            onClick={() => setConfirmFactory(true)}
            className="w-full min-h-[44px] rounded-xl bg-slate-800 hover:bg-red-950/60 border border-red-500/40 text-xs font-display font-bold text-red-200 flex items-center justify-center gap-2 cursor-pointer transition-colors"
          >
            <RotateCcw className="w-4 h-4" />
            <span>Reset All to Factory</span>
          </button>
        ) : (
          <div className="rounded-xl bg-red-950/60 border border-red-500/60 p-3 space-y-2">
            <div className="text-xs font-semibold text-red-100">
              Restore the default Factory Show Preset?
            </div>
            <div className="grid grid-cols-2 gap-2">
              <button
                type="button"
                onClick={() => setConfirmFactory(false)}
                className="min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-slate-200 cursor-pointer"
              >
                Cancel
              </button>
              <button
                type="button"
                data-testid="factory-reset-confirm"
                onClick={handleConfirmReset}
                className="min-h-[38px] rounded-lg bg-red-600 hover:bg-red-500 text-xs font-display font-bold text-white cursor-pointer"
              >
                Confirm Reset
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
