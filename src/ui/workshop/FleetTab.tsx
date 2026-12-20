import { Copy, Sparkles, Wrench } from 'lucide-react';
import { carToFleetSlot, FLEET_PRESETS } from '../../entities';
import type { CustomFleetSlot, ShowPreset } from '../../types';
import { PackBuilder } from './PackBuilder';

interface FleetTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onOpenGarage: (slotIndex?: number) => void;
}

const MAX_PACK_SLOTS = 16;

function seedCustomSlotsFromFleet(
  fleetId: ShowPreset['fleetId'],
  carCount: number,
): CustomFleetSlot[] {
  const fleet = FLEET_PRESETS.find((item) => item.id === fleetId) ?? FLEET_PRESETS[0];
  if (!fleet || fleet.cars.length === 0) return [];
  const count = Math.max(1, Math.min(MAX_PACK_SLOTS, Math.round(carCount)));
  return Array.from({ length: count }, (_, idx) =>
    carToFleetSlot(fleet.cars[idx % fleet.cars.length]),
  );
}

export function FleetTab({ activeShow, onChangeShow, onOpenGarage }: FleetTabProps) {
  const isCustomFleet = activeShow.fleetId === 'custom';
  const activeBuiltInFleet = FLEET_PRESETS.find((item) => item.id === activeShow.fleetId);

  const handleCloneToCustomPack = () => {
    onChangeShow((prev) => ({
      ...prev,
      fleetId: 'custom',
      customFleetSlots:
        prev.customFleetSlots.length > 0
          ? prev.customFleetSlots
          : seedCustomSlotsFromFleet(prev.fleetId, prev.carCount),
    }));
  };

  return (
    <div className="space-y-4">
      {/* Primary 3D Garage Entry */}
      <button
        type="button"
        data-testid="inspector-open-garage"
        onClick={() => onOpenGarage(0)}
        className="w-full min-h-[44px] rounded-xl bg-[#FF5A0A] hover:bg-[#EA4C00] border border-[#FF8547] text-xs font-display font-bold text-white flex items-center justify-center gap-2 shadow-lg cursor-pointer transition-colors"
      >
        <Wrench className="w-4 h-4 shrink-0" />
        <span>Open 3D Garage</span>
      </button>

      {isCustomFleet ? (
        <PackBuilder
          slots={activeShow.customFleetSlots}
          onChangeSlots={(nextSlots) =>
            onChangeShow((prev) => ({
              ...prev,
              customFleetSlots: nextSlots,
              carCount: Math.max(1, Math.min(MAX_PACK_SLOTS, nextSlots.length || prev.carCount)),
              fleetId: 'custom',
            }))
          }
          onEditSlot={(idx) => onOpenGarage(idx)}
        />
      ) : (
        <section
          data-testid="workshop-custom-pack-prompt"
          className="rounded-xl bg-slate-800/75 border border-slate-700 p-3.5 space-y-3"
        >
          <div className="flex items-start gap-2.5">
            <div className="w-8 h-8 rounded-lg bg-[#FF5A0A]/15 border border-[#FF5A0A]/35 flex items-center justify-center text-[#FF5A0A] shrink-0">
              <Sparkles className="w-4 h-4" />
            </div>
            <div className="min-w-0">
              <div className="text-xs font-display font-bold text-white truncate">
                {activeBuiltInFleet?.name ?? activeShow.fleetId} · {activeShow.carCount} cars
              </div>
              <p className="text-[11px] text-slate-400 leading-snug mt-0.5">
                Inspect every car on the 3D turntable, customize paint &amp; parts, or set per-race randomization rules in Garage.
              </p>
            </div>
          </div>

          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={() => onOpenGarage(0)}
              className="min-h-[38px] rounded-xl bg-slate-700/90 hover:bg-slate-600 border border-white/15 px-2.5 text-xs font-display font-bold text-white inline-flex items-center justify-center gap-1.5 cursor-pointer transition-colors"
            >
              <Wrench className="w-3.5 h-3.5 text-amber-300 shrink-0" />
              <span>Open in 3D Garage</span>
            </button>
            <button
              type="button"
              data-testid="workshop-switch-custom-pack"
              onClick={handleCloneToCustomPack}
              className="min-h-[38px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 px-2.5 text-xs font-display font-bold text-slate-200 inline-flex items-center justify-center gap-1.5 cursor-pointer transition-colors"
            >
              <Copy className="w-3.5 h-3.5 text-sky-300 shrink-0" />
              <span>Clone to Custom Pack</span>
            </button>
          </div>
        </section>
      )}
    </div>
  );
}
