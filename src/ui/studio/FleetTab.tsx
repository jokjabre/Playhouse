import { ChevronDown, ChevronUp, Wrench } from 'lucide-react';
import { useRef, useState } from 'react';
import type { DriveMode, FleetPresetId, ShowPreset, StartMode } from '../../types';
import { CarCountStepper, DEFAULT_MAX_CAR_COUNT } from '../controls/CarCountStepper';
import { DriveModePicker } from '../controls/DriveModePicker';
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

export function FleetTab({
  activeShow,
  driveMode,
  onChangeShow,
  onSelectDriveMode,
  onOpenGarage,
}: FleetTabProps) {
  const [packBuilderOpen, setPackBuilderOpen] = useState(true);
  const packBuilderRef = useRef<HTMLDivElement | null>(null);

  const handleChangeCarCount = (carCount: number) => {
    onChangeShow((prev) => ({ ...prev, carCount }));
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
      <section>
        <CarCountStepper
          carCount={activeShow.carCount}
          onChangeCarCount={handleChangeCarCount}
        />
      </section>

      {/* Driving Mode & Garage */}
      <section className="space-y-2.5 pt-3 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Driving Mode &amp; Garage
        </div>
        <DriveModePicker driveMode={driveMode} onSelectDriveMode={onSelectDriveMode} />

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
            Pack Builder ({activeShow.customFleetSlots.length}/{DEFAULT_MAX_CAR_COUNT})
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
