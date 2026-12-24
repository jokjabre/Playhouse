import { Check, Copy, Lock, RotateCcw, Unlock } from 'lucide-react';
import { useState } from 'react';
import { parseTrackSeed } from '../../rendering/framingController';

interface SeedLockControlProps {
  currentSeed: number;
  lockedSeed: number | null;
  onToggleLock: () => void;
  onApplySeed: (seed: number) => void;
  onReplaySeed: () => void;
}

export function SeedLockControl({
  currentSeed,
  lockedSeed,
  onToggleLock,
  onApplySeed,
  onReplaySeed,
}: SeedLockControlProps) {
  const [seedInput, setSeedInput] = useState('');
  const [copied, setCopied] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const isLocked = lockedSeed !== null;

  const handleCopy = () => {
    if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
      void navigator.clipboard.writeText(String(currentSeed));
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1600);
    }
  };

  const handleApply = () => {
    const parsed = parseTrackSeed(seedInput);
    if (parsed === null) {
      setError('Enter a positive track seed number');
      return;
    }
    setError(null);
    setSeedInput('');
    onApplySeed(parsed);
  };

  return (
    <div
      data-testid="seed-lock-control"
      className="rounded-xl bg-slate-900/80 border border-slate-700/80 p-3 space-y-2.5"
    >
      <div className="flex items-center justify-between gap-2">
        <div className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-300">
          Track Seed &amp; Replay
        </div>
        <span
          data-testid="current-seed-badge"
          className={`px-2 py-0.5 rounded-md border font-telemetry text-xs font-bold ${
            isLocked
              ? 'bg-amber-500/20 border-amber-400/50 text-amber-200'
              : 'bg-slate-800 border-slate-600 text-sky-200'
          }`}
        >
          #{currentSeed}
        </span>
      </div>

      <div className="grid grid-cols-3 gap-1.5">
        <button
          type="button"
          aria-pressed={isLocked}
          data-testid="seed-lock-toggle"
          onClick={onToggleLock}
          className={`min-h-[38px] px-2 rounded-lg border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
            isLocked
              ? 'bg-amber-500/25 border-amber-400 text-amber-100'
              : 'bg-slate-800 hover:bg-slate-700 border-slate-600 text-slate-200'
          }`}
        >
          {isLocked ? <Lock className="w-3.5 h-3.5" /> : <Unlock className="w-3.5 h-3.5" />}
          <span>{isLocked ? 'Locked' : 'Lock'}</span>
        </button>

        <button
          type="button"
          onClick={handleCopy}
          className="min-h-[38px] px-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-200 flex items-center justify-center gap-1.5 cursor-pointer"
        >
          {copied ? (
            <>
              <Check className="w-3.5 h-3.5 text-emerald-400" />
              <span className="text-emerald-300">Copied</span>
            </>
          ) : (
            <>
              <Copy className="w-3.5 h-3.5 text-sky-300" />
              <span>Copy</span>
            </>
          )}
        </button>

        <button
          type="button"
          data-testid="seed-replay-button"
          onClick={onReplaySeed}
          className="min-h-[38px] px-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
        >
          <RotateCcw className="w-3.5 h-3.5 text-[#FF5A0A]" />
          <span>Replay</span>
        </button>
      </div>

      <div className="flex items-center gap-1.5">
        <input
          id="workshop-track-seed"
          name="trackSeed"
          type="text"
          inputMode="numeric"
          aria-label="Enter track seed"
          placeholder="Paste seed number..."
          value={seedInput}
          onChange={(e) => {
            setSeedInput(e.target.value);
            if (error) setError(null);
          }}
          onKeyDown={(e) => {
            if (e.key === 'Enter') handleApply();
          }}
          className="flex-1 min-h-[38px] rounded-lg bg-slate-950 border border-slate-700 px-2.5 font-telemetry text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
        />
        <button
          type="button"
          data-testid="seed-apply-button"
          onClick={handleApply}
          className="min-h-[38px] px-3 rounded-lg bg-sky-600 hover:bg-sky-500 text-xs font-display font-bold text-white cursor-pointer shrink-0"
        >
          Go
        </button>
      </div>

      {error && (
        <div role="alert" className="text-[11px] text-red-300 font-medium">
          {error}
        </div>
      )}
    </div>
  );
}
