import { ArrowRight, Home, RotateCcw, Trophy, Wrench } from 'lucide-react';
import type { RaceSnapshot } from '../../types';

interface ResultsModalProps {
  snapshot: RaceSnapshot;
  hasNextCourse: boolean;
  onRaceAgain: () => void;
  onNextCourse: () => void;
  onOpenGarage: () => void;
  onTitle: () => void;
}

function ordinal(n: number): string {
  if (n === 1) return '1st';
  if (n === 2) return '2nd';
  if (n === 3) return '3rd';
  return `${n}th`;
}

function formatScoringLabel(scoringMode?: string): string | null {
  if (!scoringMode || scoringMode === 'race-order') return null;
  if (scoringMode === 'survival' || scoringMode === 'last-standing') return 'Survival';
  if (scoringMode === 'points' || scoringMode === 'score') return 'Points';
  return scoringMode.replace(/-/g, ' ');
}

function formatStandingValue(row: RaceSnapshot['standings'][number]): string {
  if (row.eliminated) return 'Out';
  if (typeof row.score === 'number' && row.score > 0) return `${Math.round(row.score)} pts`;
  if (row.finished) return `${row.finishTime.toFixed(2)}s`;
  return `${Math.round(row.progress * 100)}%`;
}

export function ResultsModal({
  snapshot,
  hasNextCourse,
  onRaceAgain,
  onNextCourse,
  onOpenGarage,
  onTitle,
}: ResultsModalProps) {
  const podium = snapshot.playerRank <= 3;
  const scoringLabel = formatScoringLabel(snapshot.scoringMode);

  return (
    <div
      className="fixed inset-0 z-30 flex items-center justify-center safe-area-inset"
      style={{ backgroundColor: 'rgba(15, 23, 42, 0.78)' }}
      role="dialog"
      aria-modal="true"
      aria-label="Results"
    >
      <div
        className="w-full max-w-md rounded-xl border border-white/15 p-5 sm:p-6 text-white shadow-2xl max-h-[calc(100dvh-24px)] overflow-y-auto"
        style={{ backgroundColor: '#0F172A' }}
      >
        {/* Clean Celebratory Header */}
        <div className="flex items-center justify-between gap-3 mb-4">
          <div className="flex items-center gap-2.5 min-w-0">
            <h2 className="font-display font-bold text-3xl tracking-wide flex items-center gap-2.5">
              <span className={podium ? 'text-[#FACC15]' : 'text-[#FF5A0A]'}>
                {snapshot.totalRacers === 1
                  ? 'Splashdown!'
                  : `${ordinal(snapshot.playerRank)} Place${snapshot.playerRank === 1 ? '!' : ''}`}
              </span>
              {snapshot.playerRank === 1 && <Trophy className="w-7 h-7 text-[#FACC15] shrink-0" />}
            </h2>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            {scoringLabel && (
              <span className="px-2 py-0.5 rounded bg-sky-500/15 border border-sky-400/40 text-[11px] font-display font-bold uppercase tracking-wider text-sky-300">
                {scoringLabel}
              </span>
            )}
            {snapshot.isNewBest && (
              <span className="px-2 py-0.5 rounded bg-[#FACC15]/20 border border-[#FACC15]/50 text-[11px] font-display font-bold uppercase tracking-wider text-[#FACC15]">
                New Best
              </span>
            )}
            <span className="px-2.5 py-1 rounded-md bg-slate-800 border border-slate-700 font-telemetry font-bold text-sm text-white">
              {snapshot.playerFinishTime.toFixed(2)}s
            </span>
          </div>
        </div>

        {/* Clean Standings List (Only when racing multiple cars) */}
        {snapshot.totalRacers > 1 && (
          <div className="mb-5 border-t border-slate-700/80 pt-3">
            <div className="space-y-1.5 max-h-[210px] overflow-y-auto pr-1">
              {snapshot.standings.map((row, idx) => (
                <div
                  key={row.id}
                  className={`flex items-center justify-between text-xs sm:text-sm px-3 py-2 rounded-lg ${
                    row.isPlayer
                      ? 'bg-[#FF5A0A]/20 border border-[#FF5A0A]/60 text-white font-semibold'
                      : row.eliminated
                        ? 'bg-slate-900/60 text-slate-500'
                        : 'bg-slate-800/60 text-slate-300'
                  }`}
                >
                  <div className="flex items-center gap-2.5 min-w-0">
                    <span className="font-telemetry w-6 text-slate-400">#{idx + 1}</span>
                    <span
                      className="w-3 h-3 rounded-xs shrink-0"
                      style={{ backgroundColor: row.paintHex }}
                      aria-hidden="true"
                    />
                    <span className="truncate">{row.name}</span>
                    {row.teamId && (
                      <span className="text-[11px] uppercase tracking-wider text-slate-400 shrink-0">
                        {row.teamId}
                      </span>
                    )}
                    {row.isPlayer && <span className="text-xs text-[#FF8547]">(You)</span>}
                  </div>
                  <span
                    className={`font-telemetry text-xs shrink-0 ${
                      row.eliminated ? 'text-rose-400' : 'text-slate-300'
                    }`}
                  >
                    {formatStandingValue(row)}
                  </span>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* Responsive 2-Column Action Grid */}
        <div className="grid grid-cols-2 gap-2.5">
          <button
            type="button"
            data-start="true"
            data-tv-autofocus="true"
            onClick={onRaceAgain}
            className="min-h-[48px] flex items-center justify-center gap-2 px-4 py-3 rounded-lg bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm tracking-wide cursor-pointer whitespace-nowrap"
          >
            <RotateCcw className="w-4 h-4 shrink-0" />
            <span>Ride Again</span>
          </button>

          {hasNextCourse && (
            <button
              type="button"
              onClick={onNextCourse}
              className="min-h-[48px] flex items-center justify-center gap-2 px-4 py-3 rounded-lg bg-[#0E72ED] hover:bg-[#0B5EC7] text-white font-display font-bold text-sm tracking-wide cursor-pointer whitespace-nowrap"
            >
              <span>Next Track</span>
              <ArrowRight className="w-4 h-4 shrink-0" />
            </button>
          )}

          <button
            type="button"
            onClick={onOpenGarage}
            className="min-h-[48px] px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-white text-sm font-display font-semibold cursor-pointer whitespace-nowrap flex items-center justify-center gap-2"
          >
            <Wrench className="w-4 h-4 text-sky-300 shrink-0" />
            <span>Garage</span>
          </button>

          <button
            type="button"
            onClick={onTitle}
            className="min-h-[48px] px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 hover:text-white text-sm font-display font-semibold cursor-pointer whitespace-nowrap flex items-center justify-center gap-2"
          >
            <Home className="w-4 h-4 shrink-0" />
            <span>Main Menu</span>
          </button>
        </div>
      </div>
    </div>
  );
}

