import { Wrench } from 'lucide-react';
import { FLEET_PRESETS } from '../../entities';
import type { CustomFleetSlot, ShowPreset } from '../../types';
import { PackBuilder } from './PackBuilder';

interface FleetTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onOpenGarage: () => void;
}

const MAX_PACK_SLOTS = 16;

function seedCustomSlotsFromFleet(
  fleetId: ShowPreset['fleetId'],
  carCount: number,
): CustomFleetSlot[] {
  const fleet = FLEET_PRESETS.find((item) => item.id === fleetId) ?? FLEET_PRESETS[0];
  if (!fleet || fleet.cars.length === 0) return [];
  const count = Math.max(1, Math.min(MAX_PACK_SLOTS, Math.round(carCount)));
  return Array.from({ length: count }, (_, idx) => {
    const car = fleet.cars[idx % fleet.cars.length];
    return {
      name: car.name,
      chassis: car.chassis,
      paintHex: car.paintHex,
      accentHex: car.accentHex,
      livery: car.livery,
      lightbar: car.lightbar ?? 'none',
      sirenKind: car.sirenKind ?? 'none',
    };
  });
}

export function FleetTab({ activeShow, onChangeShow, onOpenGarage }: FleetTabProps) {
  const isCustomFleet = activeShow.fleetId === 'custom';

  const handleSwitchToCustomPack = () => {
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
      {isCustomFleet ? (
        <PackBuilder
          slots={activeShow.customFleetSlots}
          onChangeSlots={(nextSlots) =>
            onChangeShow((prev) => ({
              ...prev,
              customFleetSlots: nextSlots,
              fleetId: 'custom',
            }))
          }
        />
      ) : (
        <section
          data-testid="workshop-custom-pack-prompt"
          className="rounded-xl bg-slate-800/75 border border-slate-700 p-3 space-y-2.5"
        >
          <p className="text-xs text-slate-300 leading-snug">
            Currently using a preset car pack. Switch to Custom pack to mix and customize
            individual vehicles in the lineup.
          </p>
          <button
            type="button"
            data-testid="workshop-switch-custom-pack"
            onClick={handleSwitchToCustomPack}
            className="w-full min-h-[40px] rounded-xl bg-[#FF5A0A] hover:bg-[#ff6d26] border border-[#FF8547] text-xs font-display font-bold text-white cursor-pointer transition-colors"
          >
            Switch to Custom pack
          </button>
        </section>
      )}

      {/* Garage */}
      <section className="pt-3 border-t border-slate-700/80">
        <button
          type="button"
          data-testid="inspector-open-garage"
          onClick={onOpenGarage}
          className="w-full min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-amber-300 flex items-center justify-center gap-2 cursor-pointer transition-colors"
        >
          <Wrench className="w-4 h-4 shrink-0" />
          <span>Customize my car</span>
        </button>
      </section>
    </div>
  );
}
