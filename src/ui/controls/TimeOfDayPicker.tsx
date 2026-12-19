import { Moon, Sun, Sunset } from 'lucide-react';
import type { LightingMode } from '../../types';

const LIGHTING_OPTIONS: Array<{ id: LightingMode; label: string }> = [
  { id: 'day', label: 'Day' },
  { id: 'sunset', label: 'Sunset' },
  { id: 'night', label: 'Night' },
];

function LightingIcon({ mode }: { mode: LightingMode }) {
  if (mode === 'day') return <Sun className="w-4 h-4 shrink-0" />;
  if (mode === 'sunset') return <Sunset className="w-4 h-4 shrink-0" />;
  return <Moon className="w-4 h-4 shrink-0" />;
}

interface TimeOfDayPickerProps {
  lightingMode: LightingMode;
  onSelectLighting: (mode: LightingMode) => void;
}

export function TimeOfDayPicker({ lightingMode, onSelectLighting }: TimeOfDayPickerProps) {
  return (
    <div className="grid grid-cols-3 gap-1.5">
      {LIGHTING_OPTIONS.map((opt) => {
        const active = lightingMode === opt.id;
        return (
          <button
            key={opt.id}
            type="button"
            aria-pressed={active}
            data-testid={`studio-lighting-${opt.id}`}
            onClick={() => onSelectLighting(opt.id)}
            className={`min-h-[42px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              active
                ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
            }`}
          >
            <LightingIcon mode={opt.id} />
            <span>{opt.label}</span>
          </button>
        );
      })}
    </div>
  );
}
