import { Siren, Wrench } from 'lucide-react';
import { FLEET_PRESETS, resolveFleetBaseRoster } from '../../entities';
import type { FleetPresetId } from '../../types';

interface FleetPickerProps {
  selectedFleetId: FleetPresetId;
  hasCustomSlots: boolean;
  customSlotCount?: number;
  onSelectFleet: (id: FleetPresetId) => void;
  onOpenGarage?: () => void;
}

export function FleetPicker({
  selectedFleetId,
  hasCustomSlots,
  customSlotCount = 0,
  onSelectFleet,
  onOpenGarage,
}: FleetPickerProps) {
  return (
    <div className="grid grid-cols-2 gap-2" data-fleet-picker="true" role="group" aria-label="Car Pack">
      {FLEET_PRESETS.map((fleet) => {
        const active = selectedFleetId === fleet.id;
        const swatches = resolveFleetBaseRoster(fleet.id).slice(0, 4);
        return (
          <button
            key={fleet.id}
            type="button"
            data-testid={`studio-fleet-${fleet.id}`}
            onClick={() => onSelectFleet(fleet.id as FleetPresetId)}
            aria-pressed={active}
            className={`min-h-[48px] rounded-xl border px-3 py-2 text-left transition-all cursor-pointer flex flex-col justify-between gap-1.5 ${
              active
                ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white shadow-md'
                : 'bg-slate-800/80 border-slate-700/90 text-slate-200 hover:bg-slate-800 hover:border-slate-500'
            }`}
          >
            <div className="flex items-start justify-between gap-1.5 w-full">
              <span className="font-display font-bold text-xs leading-tight truncate">
                {fleet.name}
              </span>
              {fleet.hasSirens && (
                <span
                  className="inline-flex items-center justify-center w-5 h-5 rounded-md bg-red-500/20 border border-red-400/40 text-red-200 shrink-0"
                  title="Includes flashing lightbars & sirens"
                  aria-label="Includes flashing lightbars and sirens"
                >
                  <Siren className="w-3 h-3" />
                </span>
              )}
            </div>
            <div className="flex items-center justify-between gap-2 w-full">
              <span className="text-[10px] text-slate-400 leading-tight truncate">
                {fleet.subtitle}
              </span>
              <div className="flex items-center gap-0.5 shrink-0" aria-hidden="true">
                {swatches.map((car, idx) => (
                  <span
                    key={`${fleet.id}-sw-${idx}`}
                    className="w-2.5 h-2.5 rounded-full border border-white/30"
                    style={{ backgroundColor: car.paintHex }}
                  />
                ))}
              </div>
            </div>
          </button>
        );
      })}

      {/* Custom Pack Card */}
      <div
        className={`col-span-2 min-h-[48px] rounded-xl border px-3 py-2 text-left transition-all flex items-center justify-between gap-2 ${
          selectedFleetId === 'custom'
            ? 'bg-sky-500/20 border-sky-400 text-white shadow-md'
            : 'bg-slate-800/70 border-slate-700/90 text-slate-200 hover:bg-slate-800 hover:border-slate-500'
        }`}
      >
        <button
          type="button"
          data-testid="studio-fleet-custom"
          onClick={() => {
            if (hasCustomSlots) {
              onSelectFleet('custom');
            } else if (onOpenGarage) {
              onOpenGarage();
            } else {
              onSelectFleet('custom');
            }
          }}
          aria-pressed={selectedFleetId === 'custom'}
          className="flex-1 flex items-center gap-2 min-w-0 text-left cursor-pointer bg-transparent border-0 p-0 text-inherit"
        >
          <Wrench className="w-4 h-4 text-sky-300 shrink-0" />
          <div className="min-w-0">
            <div className="font-display font-bold text-xs leading-tight">Custom Pack</div>
            <div className="text-[10px] text-slate-400 leading-tight truncate">
              {hasCustomSlots
                ? `${customSlotCount || 'Custom'} hand-picked vehicles ready`
                : 'Pick exact cars, paint, wheels & sirens in 3D Garage'}
            </div>
          </div>
        </button>
        {onOpenGarage && (
          <button
            type="button"
            data-testid="workshop-open-garage"
            onClick={(e) => {
              e.stopPropagation();
              onOpenGarage();
            }}
            className="min-h-[34px] px-2.5 py-1 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] text-[11px] font-display font-bold text-white flex items-center shrink-0 cursor-pointer transition-colors"
          >
            {hasCustomSlots ? 'Edit in 3D Garage' : '3D Garage'}
          </button>
        )}
      </div>
    </div>
  );
}
