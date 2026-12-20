import { Dices } from 'lucide-react';
import type { CarFieldKey, CarFieldMode } from '../../types';
import { FIELD_MODE_OPTIONS } from './garageOptions';

export interface FieldModeToggleProps {
  field: CarFieldKey;
  mode: CarFieldMode;
  onChange: (next: CarFieldMode) => void;
}

export function FieldModeToggle({ field, mode, onChange }: FieldModeToggleProps) {
  const options = FIELD_MODE_OPTIONS[field];

  return (
    <div
      role="group"
      aria-label={`${field} randomization mode`}
      className="inline-flex items-center gap-0.5 rounded-lg bg-slate-950/75 p-0.5 border border-white/10"
    >
      {options.map((opt) => {
        const active = mode === opt.mode;
        const isRandom = opt.mode !== 'fixed';
        return (
          <button
            key={opt.mode}
            type="button"
            data-testid={`garage-mode-${field}-${opt.mode}`}
            aria-pressed={active}
            onClick={() => onChange(opt.mode)}
            className={`inline-flex items-center gap-1 rounded-md px-1.5 py-0.5 text-[10px] font-semibold tracking-wide transition-colors cursor-pointer whitespace-nowrap ${
              active
                ? isRandom
                  ? 'bg-amber-500/25 text-amber-200 border border-amber-400/50 shadow-sm'
                  : 'bg-slate-700 text-white border border-white/15'
                : 'text-slate-400 hover:text-slate-200 border border-transparent'
            }`}
          >
            {isRandom && <Dices className="w-2.5 h-2.5 shrink-0" />}
            <span>{opt.label}</span>
          </button>
        );
      })}
    </div>
  );
}
