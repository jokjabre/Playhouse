import {
  Car,
  ChevronDown,
  ChevronUp,
  Gauge,
  Minus,
  Plus,
  Tv,
  Wrench,
} from 'lucide-react';
import { useRef, useState } from 'react';
import type { DriveMode, FleetPresetId, ShowPreset, StartMode } from '../../types';
import { FleetPicker } from '../controls/FleetPicker';
import { PackBuilder } from './PackBuilder';

interface FleetTabProps {
  activeShow: ShowPreset;
  driveMode: DriveMode;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onSelectDriveMode: (nextMode: DriveMode) => void;
  onOpenGarage: () => void;
}

const START_MODE_OPTIONS: Array<{ id: StartMode; label: string }> = [
  { id: 'race', label: 'Pack Race' },
  { id: 'show', label: 'One-by-One' },
];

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

const MIN_CAR_COUNT = 1;
const MAX_CAR_COUNT = 16;

function DriveModeIcon({ mode }: { mode: DriveMode }) {
  if (mode === 'auto') return <Tv className="w-3.5 h-3.5 shrink-0" />;
  if (mode === 'simple') return <Car className="w-3.5 h-3.5 shrink-0" />;
  return <Gauge className="w-3.5 h-3.5 shrink-0" />;
}

export function FleetTab({
  activeShow,
  driveMode,
  onChangeShow,
  onSelectDriveMode,
  onOpenGarage,
}: FleetTabProps) {
  const [packBuilderOpen, setPackBuilderOpen] = useState(true);
  const packBuilderRef = useRef<HTMLDivElement | null>(null);

  const adjustCars = (delta: number) => {
    onChangeShow((prev) => ({
      ...prev,
      carCount: Math.max(MIN_CAR_COUNT, Math.min(MAX_CAR_COUNT, prev.carCount + delta)),
    }));
  };

  const setStartMode = (startMode: StartMode) => {
    onChangeShow((prev) => ({
      ...prev,
      startMode,
      raceTypeId: startMode,
      runMode: startMode,
    }));
  };

  const handleSelectFleet = (fleetId: FleetPresetId) => {
    onChangeShow((prev) => ({ ...prev, fleetId }));
  };

  const handleOpenPackBuilder = () => {
    setPackBuilderOpen(true);
    window.requestAnimationFrame(() => {
      packBuilderRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' });
    });
  };

  const activeDriveHint = DRIVE_MODE_HINTS[driveMode];

  return (
    <div className="space-y-4">
      {/* Start Mode */}
      <section className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Start Mode
        </div>
        <div className="grid grid-cols-2 gap-1.5" role="group" aria-label="Start Mode">
          {START_MODE_OPTIONS.map((opt) => {
            const active = activeShow.startMode === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                aria-pressed={active}
                data-testid={`start-mode-${opt.id}`}
                onClick={() => setStartMode(opt.id)}
                className={`min-h-[42px] rounded-xl border text-xs font-display font-bold cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white shadow'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>
      </section>

      {/* Car Count Stepper */}
      <section className="rounded-xl bg-slate-900/75 border border-slate-700/80 px-3 py-2.5 flex items-center justify-between gap-3">
        <div>
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Car Count
          </div>
          <div className="text-[10px] text-slate-500">1 to {MAX_CAR_COUNT} active vehicles</div>
        </div>
        <div className="flex items-center gap-2 shrink-0">
          <button
            type="button"
            aria-label="Decrease car count"
            disabled={activeShow.carCount <= MIN_CAR_COUNT}
            onClick={() => adjustCars(-1)}
            className="min-w-[38px] min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600/80 disabled:opacity-35 flex items-center justify-center cursor-pointer"
          >
            <Minus className="w-4 h-4" />
          </button>
          <span
            data-testid="fleet-car-count"
            className="min-w-[34px] text-center font-telemetry font-bold text-sm text-[#FACC15]"
          >
            {activeShow.carCount}
          </span>
          <button
            type="button"
            aria-label="Increase car count"
            disabled={activeShow.carCount >= MAX_CAR_COUNT}
            onClick={() => adjustCars(1)}
            className="min-w-[38px] min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600/80 disabled:opacity-35 flex items-center justify-center cursor-pointer"
          >
            <Plus className="w-4 h-4" />
          </button>
        </div>
      </section>

      {/* Driving Mode & Garage */}
      <section className="space-y-2.5 pt-3 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Driving Mode &amp; Garage
        </div>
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

        <button
          type="button"
          data-testid="inspector-open-garage"
          onClick={onOpenGarage}
          className="w-full min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-amber-300 flex items-center justify-center gap-2 cursor-pointer transition-colors"
        >
          <Wrench className="w-4 h-4 shrink-0" />
          <span>Open Garage (Customize My Car)</span>
        </button>
      </section>

      {/* Car Pack / Fleet Presets */}
      <section className="space-y-2.5 pt-3 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Car Pack / Fleet
        </div>
        <FleetPicker
          selectedFleet={activeShow.fleetId}
          hasCustomSlots={activeShow.customFleetSlots.length > 0}
          customSlotCount={activeShow.customFleetSlots.length}
          onSelectFleet={handleSelectFleet}
          onOpenPackBuilder={handleOpenPackBuilder}
        />
      </section>

      {/* Custom Pack Builder */}
      <section
        ref={packBuilderRef}
        className="pt-3 border-t border-slate-700/80 space-y-2.5 scroll-mt-3"
      >
        <button
          type="button"
          aria-expanded={packBuilderOpen}
          data-testid="toggle-pack-builder"
          onClick={() => setPackBuilderOpen((prev) => !prev)}
          className="w-full flex items-center justify-between gap-2 text-left cursor-pointer"
        >
          <span className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Pack Builder ({activeShow.customFleetSlots.length}/{MAX_CAR_COUNT})
          </span>
          {packBuilderOpen ? (
            <ChevronUp className="w-3.5 h-3.5 text-slate-400" />
          ) : (
            <ChevronDown className="w-3.5 h-3.5 text-slate-400" />
          )}
        </button>

        {packBuilderOpen && (
          <PackBuilder
            slots={activeShow.customFleetSlots}
            onChangeSlots={(nextSlots) =>
              onChangeShow((prev) => ({
                ...prev,
                customFleetSlots: nextSlots,
                fleetId: nextSlots.length > 0 ? 'custom' : prev.fleetId,
              }))
            }
          />
        )}
      </section>
    </div>
  );
}
