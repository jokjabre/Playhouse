import { Dices, Lock, Unlock } from 'lucide-react';
import type { WorkshopPillarId } from '../scenes/surpriseMix';

interface PillarHeaderProps {
  pillarId: WorkshopPillarId;
  title: string;
  subtitle: string;
  locked: boolean;
  onRoll: () => void;
  onToggleLock: () => void;
}

export function PillarHeader({
  pillarId,
  title,
  subtitle,
  locked,
  onRoll,
  onToggleLock,
}: PillarHeaderProps) {
  return (
    <div className="flex items-start justify-between gap-2 pb-3 border-b border-white/10">
      <div className="min-w-0">
        <h3 className="font-display font-bold text-sm text-white leading-tight">{title}</h3>
        <p className="text-[11px] text-slate-400 leading-snug mt-0.5">{subtitle}</p>
      </div>
      <div className="flex items-center gap-1.5 shrink-0">
        <button
          type="button"
          data-testid={`workshop-roll-${pillarId}`}
          title={`Roll ${title}`}
          onClick={onRoll}
          className="min-h-[34px] px-2.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-white/15 text-xs font-display font-bold text-amber-200 inline-flex items-center gap-1 cursor-pointer transition-colors"
        >
          <Dices className="w-3.5 h-3.5 shrink-0" />
          <span>Roll</span>
        </button>
        <button
          type="button"
          data-testid={`workshop-lock-${pillarId}`}
          aria-pressed={locked}
          title={locked ? `Unlock ${title} for Roll Unlocked` : `Lock ${title} during Roll Unlocked`}
          onClick={onToggleLock}
          className={`min-h-[34px] px-2.5 rounded-lg border text-xs font-display font-bold inline-flex items-center gap-1 cursor-pointer transition-colors ${
            locked
              ? 'bg-amber-500/25 border-amber-400 text-amber-100'
              : 'bg-slate-800 hover:bg-slate-700 border-white/15 text-slate-300'
          }`}
        >
          {locked ? <Lock className="w-3.5 h-3.5 shrink-0" /> : <Unlock className="w-3.5 h-3.5 shrink-0" />}
          <span>{locked ? 'Locked' : 'Lock'}</span>
        </button>
      </div>
    </div>
  );
}
