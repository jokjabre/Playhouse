import { Siren, Wrench } from 'lucide-react';
import { FLEET_PRESETS } from '../../entities';
import type { FleetPresetId } from '../../types';

interface FleetPickerProps {
  selectedFleet: FleetPresetId;
  hasCustomSlots: boolean;
  customSlotCount?: number;
  onSelectFleet: (id: FleetPresetId) => void;
  onOpenPackBuilder?: () => void;
}

export function FleetPicker({
  selectedFleet,
  hasCustomSlots,
  customSlotCount = 0,
  onSelectFleet,
  onOpenPackBuilder,
}: FleetPickerProps) {
  return (
    <div className="grid grid-cols-2 gap-2" data-fleet-picker="true">
      {FLEET_PRESETS.map((fleet) => {
        const active = selectedFleet === fleet.id;
        const swatches = fleet.cars.slice(0, 4);
        return (
          <button
            key={fleet.id}
            type="button"
            onClick={() => onSelectFleet(fleet.id)}
            aria-pressed={active}
            className={`min-h-[44px] rounded-xl border px-3 py-2.5 text-left transition-all cursor-pointer flex flex-col justify-between gap-1.5 ${
              active
                ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white shadow-md'
                : 'bg-slate-800/80 border-slate-700/90 text-slate-200 hover:bg-slate-800 hover:border-slate-500'
            }`}
          >
            <div className="flex items-start justify-between gap-1.5 w-full">
              <span className="font-display font-bold text-xs leading-tight">{fleet.name}</span>
              {fleet.hasSirens && (
                <span
                  className="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded bg-red-500/20 border border-red-400/40 text-[9px] font-bold uppercase tracking-wider text-red-200 shrink-0"
                  title="Includes flashing lightbars & sirens"
                >
                  <Siren className="w-2.5 h-2.5" />
                  <span>Lights</span>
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
      <button
        type="button"
        onClick={() => {
          if (hasCustomSlots) {
            onSelectFleet('custom');
          } else if (onOpenPackBuilder) {
            onOpenPackBuilder();
          } else {
            onSelectFleet('custom');
          }
        }}
        aria-pressed={selectedFleet === 'custom'}
        className={`col-span-2 min-h-[44px] rounded-xl border px-3 py-2.5 text-left transition-all cursor-pointer flex items-center justify-between gap-2 ${
          selectedFleet === 'custom'
            ? 'bg-sky-500/20 border-sky-400 text-white shadow-md'
            : 'bg-slate-800/70 border-slate-700/90 text-slate-200 hover:bg-slate-800 hover:border-slate-500'
        }`}
      >
        <div className="flex items-center gap-2 min-w-0">
          <Wrench className="w-4 h-4 text-sky-300 shrink-0" />
          <div className="min-w-0">
            <div className="font-display font-bold text-xs leading-tight">Custom Pack</div>
            <div className="text-[10px] text-slate-400 leading-tight truncate">
              {hasCustomSlots
                ? `${customSlotCount || 'Custom'} hand-picked vehicles ready`
                : 'Build your own squad in Director Studio'}
            </div>
          </div>
        </div>
        {onOpenPackBuilder && (
          <span
            onClick={(e) => {
              e.stopPropagation();
              onOpenPackBuilder();
            }}
            role="button"
            tabIndex={0}
            onKeyDown={(e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                e.stopPropagation();
                onOpenPackBuilder();
              }
            }}
            className="min-h-[32px] px-2.5 py-1 rounded-lg bg-slate-900/90 border border-slate-600 text-[11px] font-semibold text-sky-300 hover:bg-slate-700 flex items-center shrink-0"
          >
            {hasCustomSlots ? 'Edit Pack' : 'Build in Studio'}
          </span>
        )}
      </button>
    </div>
  );
}
