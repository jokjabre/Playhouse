import { Plus, Siren, Wrench } from 'lucide-react';
import { FLEET_PRESETS, resolveFleetBaseRoster } from '../../entities';
import type { FleetPresetId, SavedCarPack } from '../../types';

interface FleetPickerProps {
  selectedFleetId: FleetPresetId;
  hasCustomSlots: boolean;
  customSlotCount?: number;
  savedPacks?: readonly SavedCarPack[];
  activeCustomPackId?: string | null;
  onSelectFleet: (id: FleetPresetId) => void;
  onSelectSavedPack?: (pack: SavedCarPack) => void;
  onOpenGarage?: () => void;
}

interface PackCardProps {
  id: string;
  testId: string;
  name: string;
  subtitle: string;
  hasSirens: boolean;
  swatchHexes: readonly string[];
  active: boolean;
  onClick: () => void;
}

function PackCardButton({
  id,
  testId,
  name,
  subtitle,
  hasSirens,
  swatchHexes,
  active,
  onClick,
}: PackCardProps) {
  return (
    <button
      type="button"
      data-testid={testId}
      onClick={onClick}
      aria-pressed={active}
      className={`min-h-[48px] rounded-xl border px-3 py-2 text-left transition-all cursor-pointer flex flex-col justify-between gap-1.5 ${
        active
          ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white shadow-md'
          : 'bg-slate-800/80 border-slate-700/90 text-slate-200 hover:bg-slate-800 hover:border-slate-500'
      }`}
    >
      <div className="flex items-start justify-between gap-1.5 w-full">
        <span className="font-display font-bold text-xs leading-tight truncate">{name}</span>
        {hasSirens && (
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
        <span className="text-[10px] text-slate-400 leading-tight truncate">{subtitle}</span>
        <div className="flex items-center gap-0.5 shrink-0" aria-hidden="true">
          {swatchHexes.map((paintHex, idx) => (
            <span
              key={`${id}-sw-${idx}`}
              className="w-2.5 h-2.5 rounded-full border border-white/30"
              style={{ backgroundColor: paintHex }}
            />
          ))}
        </div>
      </div>
    </button>
  );
}

export function FleetPicker({
  selectedFleetId,
  hasCustomSlots,
  customSlotCount = 0,
  savedPacks = [],
  activeCustomPackId = null,
  onSelectFleet,
  onSelectSavedPack,
  onOpenGarage,
}: FleetPickerProps) {
  const activeSavedPack =
    selectedFleetId === 'custom' && activeCustomPackId
      ? savedPacks.find((pack) => pack.id === activeCustomPackId) ?? null
      : null;
  const inlineCustomActive = selectedFleetId === 'custom' && !activeSavedPack;

  const customCardSubtitle = activeSavedPack
    ? `Editing "${activeSavedPack.name}" or start a new pack`
    : hasCustomSlots
      ? `${customSlotCount || 'Custom'} hand-picked vehicles ready`
      : 'Pick exact cars, paint, wheels & sirens in 3D Garage';

  const garageActionLabel = activeSavedPack || hasCustomSlots
    ? 'Edit in 3D Garage'
    : 'New in 3D Garage';

  return (
    <div className="grid grid-cols-2 gap-2" data-fleet-picker="true" role="group" aria-label="Car Pack">
      {FLEET_PRESETS.map((fleet) => {
        const swatches = resolveFleetBaseRoster(fleet.id)
          .slice(0, 4)
          .map((car) => car.paintHex);
        return (
          <PackCardButton
            key={fleet.id}
            id={fleet.id}
            testId={`studio-fleet-${fleet.id}`}
            name={fleet.name}
            subtitle={fleet.subtitle}
            hasSirens={fleet.hasSirens}
            swatchHexes={swatches}
            active={selectedFleetId === fleet.id}
            onClick={() => onSelectFleet(fleet.id as FleetPresetId)}
          />
        );
      })}

      {savedPacks.map((pack) => {
        const carCount = pack.slots.length;
        const subtitle = `${carCount} ${carCount === 1 ? 'car' : 'cars'}`;
        const hasSirens = pack.slots.some((slot) => slot.emergencyGear !== 'none');
        const swatches = pack.slots.slice(0, 4).map((slot) => slot.paintHex);
        const active = selectedFleetId === 'custom' && activeCustomPackId === pack.id;
        return (
          <PackCardButton
            key={pack.id}
            id={pack.id}
            testId={`studio-fleet-saved-${pack.id}`}
            name={pack.name}
            subtitle={subtitle}
            hasSirens={hasSirens}
            swatchHexes={swatches}
            active={active}
            onClick={() => {
              if (onSelectSavedPack) {
                onSelectSavedPack(pack);
              } else {
                onSelectFleet('custom');
              }
            }}
          />
        );
      })}

      {/* Custom Pack / 3D Garage Card */}
      <div
        className={`col-span-2 min-h-[48px] rounded-xl border px-3 py-2 text-left transition-all flex items-center justify-between gap-2 ${
          inlineCustomActive
            ? 'bg-sky-500/20 border-sky-400 text-white shadow-md'
            : 'bg-slate-800/70 border-slate-700/90 text-slate-200 hover:bg-slate-800 hover:border-slate-500'
        }`}
      >
        <button
          type="button"
          data-testid="studio-fleet-custom"
          onClick={() => {
            if (hasCustomSlots && !activeSavedPack) {
              onSelectFleet('custom');
            } else if (onOpenGarage) {
              onOpenGarage();
            } else {
              onSelectFleet('custom');
            }
          }}
          aria-pressed={inlineCustomActive}
          className="flex-1 flex items-center gap-2 min-w-0 text-left cursor-pointer bg-transparent border-0 p-0 text-inherit"
        >
          <Wrench className="w-4 h-4 text-sky-300 shrink-0" />
          <div className="min-w-0">
            <div className="font-display font-bold text-xs leading-tight">
              {activeSavedPack ? '3D Garage' : 'Custom Pack'}
            </div>
            <div className="text-[10px] text-slate-400 leading-tight truncate">
              {customCardSubtitle}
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
            className="min-h-[34px] px-2.5 py-1 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] text-[11px] font-display font-bold text-white inline-flex items-center gap-1 shrink-0 cursor-pointer transition-colors"
          >
            {!(activeSavedPack || hasCustomSlots) && <Plus className="w-3.5 h-3.5 shrink-0" />}
            <span>{garageActionLabel}</span>
          </button>
        )}
      </div>
    </div>
  );
}
