import { Car, Gauge, Tv } from 'lucide-react';
import type { DriveMode } from '../../types';

const DRIVE_MODE_OPTIONS: Array<{
  id: DriveMode;
  label: string;
  activeClass: string;
}> = [
  { id: 'auto', label: 'Auto', activeClass: 'bg-emerald-600 border-emerald-400 text-white' },
  { id: 'simple', label: 'Simple', activeClass: 'bg-[#FF5A0A] border-[#FF8547] text-white' },
  { id: 'expert', label: 'Expert', activeClass: 'bg-amber-600 border-amber-400 text-white' },
];

const DRIVE_MODE_HINTS: Partial<Record<DriveMode, { text: string; className: string }>> = {
  simple: {
    text: 'Steer only (A/D, ←/→, or touch left/right screen half). Speed & landings match the pack.',
    className: 'text-[11px] text-slate-300 leading-snug px-0.5',
  },
  expert: {
    text: 'Auto speed + Shift boost, Space brake. A/D or ←/→ steer & turn mid-air, W/↑ & S/↓ tilt nose mid-air. Pause: P or Esc.',
    className: 'text-[11px] text-amber-200/90 leading-snug px-0.5',
  },
};

function DriveModeIcon({ mode }: { mode: DriveMode }) {
  if (mode === 'auto') return <Tv className="w-3.5 h-3.5 shrink-0" />;
  if (mode === 'simple') return <Car className="w-3.5 h-3.5 shrink-0" />;
  return <Gauge className="w-3.5 h-3.5 shrink-0" />;
}

interface DriveModePickerProps {
  driveMode: DriveMode;
  onSelectDriveMode: (nextMode: DriveMode) => void;
}

export function DriveModePicker({ driveMode, onSelectDriveMode }: DriveModePickerProps) {
  const activeDriveHint = DRIVE_MODE_HINTS[driveMode];

  return (
    <div className="space-y-2">
      <div className="grid grid-cols-3 gap-1.5" role="group" aria-label="Driving Mode">
        {DRIVE_MODE_OPTIONS.map((opt) => {
          const active = driveMode === opt.id;
          return (
            <button
              key={opt.id}
              type="button"
              data-testid={`inspector-drive-mode-${opt.id}`}
              aria-pressed={active}
              onClick={() => onSelectDriveMode(opt.id)}
              className={`min-h-[42px] rounded-xl border px-2 text-xs font-display font-bold flex items-center justify-center gap-1 cursor-pointer transition-colors ${
                active
                  ? opt.activeClass
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              <DriveModeIcon mode={opt.id} />
              <span>{opt.label}</span>
            </button>
          );
        })}
      </div>

      {activeDriveHint && <p className={activeDriveHint.className}>{activeDriveHint.text}</p>}
    </div>
  );
}
