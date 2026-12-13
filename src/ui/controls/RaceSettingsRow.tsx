import { Minus, Plus } from 'lucide-react';
import type { CarCountSetting, SimPace, StartMode } from '../../types';

const MIN_CARS = 1;
const MAX_CARS = 16;
const MIN_LANES = 1;
const MAX_LANES = 10;

const PACE_ORDER: SimPace[] = ['chill', 'gentle', 'smooth'];

const PACE_LABEL: Record<SimPace, string> = {
  chill: 'Slow',
  gentle: 'Normal',
  smooth: 'Fast',
};

interface CounterControlProps {
  label: string;
  ariaLabel: string;
  value: number;
  min: number;
  max: number;
  onChange: (next: number) => void;
}

function CounterControl({ label, ariaLabel, value, min, max, onChange }: CounterControlProps) {
  const clamped = Math.max(min, Math.min(max, Math.round(value)));
  const setClamped = (next: number) => onChange(Math.max(min, Math.min(max, Math.round(next))));

  return (
    <div className="min-w-0">
      <div className="text-[11px] font-semibold tracking-wider text-slate-400 uppercase mb-1 truncate">
        {label}
      </div>
      <div
        className="w-full flex items-center justify-between p-0.5 rounded-lg bg-slate-800/90 border border-slate-700 min-h-[40px]"
        role="group"
        aria-label={ariaLabel}
      >
        <button
          type="button"
          aria-label={`Decrease ${ariaLabel}`}
          disabled={clamped <= min}
          onClick={() => setClamped(clamped - 1)}
          className="w-6 sm:w-7 h-9 rounded-md flex items-center justify-center text-slate-200 hover:bg-slate-700 disabled:opacity-30 disabled:pointer-events-none cursor-pointer transition-colors shrink-0"
        >
          <Minus className="w-3.5 h-3.5" />
        </button>
        <span
          className="text-xs sm:text-sm font-display font-bold text-white tabular-nums px-0.5 select-none"
          aria-live="polite"
        >
          {clamped}
        </span>
        <button
          type="button"
          aria-label={`Increase ${ariaLabel}`}
          disabled={clamped >= max}
          onClick={() => setClamped(clamped + 1)}
          className="w-6 sm:w-7 h-9 rounded-md flex items-center justify-center text-slate-200 hover:bg-slate-700 disabled:opacity-30 disabled:pointer-events-none cursor-pointer transition-colors shrink-0"
        >
          <Plus className="w-3.5 h-3.5" />
        </button>
      </div>
    </div>
  );
}

interface RaceSettingsRowProps {
  simPace: SimPace;
  startMode: StartMode;
  carCount: CarCountSetting;
  trackLanes: number;
  onSelectPace: (pace: SimPace) => void;
  onSelectStartMode: (mode: StartMode) => void;
  onSelectCarCount: (count: CarCountSetting) => void;
  onSelectTrackLanes: (lanes: number) => void;
}

/**
 * Compact single-row settings bar aligned to the 2-column panel grid:
 * Left 50%: Pace toggle (Slow/Normal/Fast) + Start toggle (Race/Show).
 * Right 50%: Cars counter (1..16) + Lanes counter (1..10).
 */
export function RaceSettingsRow({
  simPace,
  startMode,
  carCount,
  trackLanes,
  onSelectPace,
  onSelectStartMode,
  onSelectCarCount,
  onSelectTrackLanes,
}: RaceSettingsRowProps) {
  const paceIdx = PACE_ORDER.indexOf(simPace);
  const nextPace = PACE_ORDER[(paceIdx + 1) % PACE_ORDER.length];

  const cyclePace = () => onSelectPace(nextPace);
  const toggleStartMode = () => onSelectStartMode(startMode === 'race' ? 'show' : 'race');

  return (
    <div className="grid grid-cols-2 gap-2 items-end">
      {/* Left 50%: Pace + Start toggles */}
      <div className="grid grid-cols-2 gap-1.5 min-w-0">
        {/* Pace (cycling toggle: Slow / Normal / Fast) */}
        <div className="min-w-0">
          <div className="text-[11px] font-semibold tracking-wider text-slate-400 uppercase mb-1">
            Pace
          </div>
          <button
            type="button"
            onClick={cyclePace}
            aria-label={`Pace: ${PACE_LABEL[simPace]}. Click to switch to ${PACE_LABEL[nextPace]}`}
            title={`Pace: ${PACE_LABEL[simPace]} (click for ${PACE_LABEL[nextPace]})`}
            className="w-full min-h-[40px] px-2 rounded-lg bg-slate-800/90 hover:bg-slate-700 border border-slate-700 text-slate-100 flex flex-col items-center justify-center gap-0.5 cursor-pointer transition-colors"
          >
            <span className="text-xs font-display font-bold leading-none truncate">
              {PACE_LABEL[simPace]}
            </span>
            <span className="flex items-center gap-1" aria-hidden="true">
              {PACE_ORDER.map((p) => (
                <span
                  key={p}
                  className={`w-1.5 h-1.5 rounded-full transition-colors ${
                    p === simPace ? 'bg-slate-100' : 'bg-slate-600'
                  }`}
                />
              ))}
            </span>
          </button>
        </div>

        {/* Start Mode (toggle: Race / Show) */}
        <div className="min-w-0">
          <div className="text-[11px] font-semibold tracking-wider text-slate-400 uppercase mb-1">
            Start
          </div>
          <button
            type="button"
            role="switch"
            aria-checked={startMode === 'show'}
            aria-label={`Start mode: ${startMode === 'show' ? 'Show (one by one)' : 'Race (all at once)'}`}
            title={startMode === 'show' ? 'One by one (click for Race)' : 'All at once (click for Show)'}
            onClick={toggleStartMode}
            className={`w-full min-h-[40px] px-2 rounded-lg border flex flex-col items-center justify-center gap-0.5 cursor-pointer transition-colors ${
              startMode === 'race'
                ? 'bg-[#FF5A0A] hover:bg-[#EA4C00] border-[#FF8547] text-white'
                : 'bg-[#0E72ED] hover:bg-[#0B5EC7] border-sky-400 text-white'
            }`}
          >
            <span className="text-xs font-display font-bold leading-none truncate">
              {startMode === 'race' ? 'Race' : 'Show'}
            </span>
            <span className="flex items-center gap-1" aria-hidden="true">
              <span
                className={`w-1.5 h-1.5 rounded-full ${
                  startMode === 'race' ? 'bg-white' : 'bg-white/40'
                }`}
              />
              <span
                className={`w-1.5 h-1.5 rounded-full ${
                  startMode === 'show' ? 'bg-white' : 'bg-white/40'
                }`}
              />
            </span>
          </button>
        </div>
      </div>

      {/* Right 50%: Cars + Lanes counters */}
      <div className="grid grid-cols-2 gap-1.5 min-w-0">
        <CounterControl
          label="Cars"
          ariaLabel="Car Count"
          value={carCount}
          min={MIN_CARS}
          max={MAX_CARS}
          onChange={onSelectCarCount}
        />
        <CounterControl
          label="Lanes"
          ariaLabel="Track Lanes"
          value={trackLanes}
          min={MIN_LANES}
          max={MAX_LANES}
          onChange={onSelectTrackLanes}
        />
      </div>
    </div>
  );
}
