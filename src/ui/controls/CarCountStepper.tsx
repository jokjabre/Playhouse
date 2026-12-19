import { Minus, Plus } from 'lucide-react';

export const DEFAULT_MIN_CAR_COUNT = 1;
export const DEFAULT_MAX_CAR_COUNT = 16;

interface CarCountStepperProps {
  carCount: number;
  onChangeCarCount: (nextCount: number) => void;
  min?: number;
  max?: number;
}

export function CarCountStepper({
  carCount,
  onChangeCarCount,
  min = DEFAULT_MIN_CAR_COUNT,
  max = DEFAULT_MAX_CAR_COUNT,
}: CarCountStepperProps) {
  const adjustCars = (delta: number) => {
    onChangeCarCount(Math.max(min, Math.min(max, carCount + delta)));
  };

  return (
    <div className="rounded-xl bg-slate-900/75 border border-slate-700/80 px-3 py-2.5 flex items-center justify-between gap-3">
      <div>
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Car Count
        </div>
        <div className="text-[10px] text-slate-500">
          {min} to {max} active vehicles
        </div>
      </div>
      <div className="flex items-center gap-2 shrink-0">
        <button
          type="button"
          aria-label="Decrease car count"
          disabled={carCount <= min}
          onClick={() => adjustCars(-1)}
          className="min-w-[38px] min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600/80 disabled:opacity-35 flex items-center justify-center cursor-pointer"
        >
          <Minus className="w-4 h-4" />
        </button>
        <span
          data-testid="fleet-car-count"
          className="min-w-[34px] text-center font-telemetry font-bold text-sm text-[#FACC15]"
        >
          {carCount}
        </span>
        <button
          type="button"
          aria-label="Increase car count"
          disabled={carCount >= max}
          onClick={() => adjustCars(1)}
          className="min-w-[38px] min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600/80 disabled:opacity-35 flex items-center justify-center cursor-pointer"
        >
          <Plus className="w-4 h-4" />
        </button>
      </div>
    </div>
  );
}
