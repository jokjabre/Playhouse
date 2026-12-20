import { Copy, Dices, Plus, Star, Trash2, Wrench } from 'lucide-react';
import {
  AMBULANCE_PRESETS,
  carToFleetSlot,
  countRandomizedFields,
  FIRE_TRUCK_PRESETS,
  MONSTER_MUSCLE_PRESETS,
  POLICE_CRUISER_PRESETS,
  RIVAL_PRESETS,
  SANTA_CAMPER_PRESETS,
} from '../../entities';
import type { CarCustomization, ChassisId, CustomFleetSlot } from '../../types';

interface PackBuilderProps {
  slots: CustomFleetSlot[];
  onChangeSlots: (next: CustomFleetSlot[]) => void;
  onEditSlot?: (index: number) => void;
}

const MAX_SLOTS = 16;

const CHASSIS_LABELS: Record<ChassisId, string> = {
  'twin-mill': 'Twin-Mill',
  'apex-proto': 'Apex Proto',
  'baja-gt': 'Baja GT',
  'police-cruiser': 'Police Cruiser',
  'fire-truck': 'Fire Truck',
  ambulance: 'Ambulance',
  'monster-truck': 'Monster Truck',
  'santa-camper': 'Santa Camper',
};

export function PackBuilder({ slots, onChangeSlots, onEditSlot }: PackBuilderProps) {
  const canAdd = slots.length < MAX_SLOTS;

  const addFromPool = (pool: readonly CarCustomization[]) => {
    if (!canAdd) return;
    const pick = pool[slots.length % pool.length];
    onChangeSlots([...slots, carToFleetSlot(pick)]);
  };

  const duplicateSlot = (index: number) => {
    if (!canAdd) return;
    const source = slots[index];
    const clone: CustomFleetSlot = {
      ...source,
      isDriver: false,
      fieldModes: source.fieldModes ? { ...source.fieldModes } : undefined,
    };
    const next = [...slots.slice(0, index + 1), clone, ...slots.slice(index + 1)];
    onChangeSlots(next);
  };

  const removeSlot = (index: number) => {
    onChangeSlots(slots.filter((_, i) => i !== index));
  };

  return (
    <div className="space-y-3" data-testid="pack-builder">
      <div className="flex items-center justify-between">
        <span className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-300">
          Custom Pack Lineup ({slots.length}/{MAX_SLOTS})
        </span>
      </div>

      {/* Quick-Add Buttons */}
      <div className="flex flex-wrap gap-1.5">
        <button
          type="button"
          data-testid="pack-add-police"
          disabled={!canAdd}
          onClick={() => addFromPool(POLICE_CRUISER_PRESETS)}
          className="min-h-[34px] px-2.5 py-1 rounded-lg bg-blue-950/80 hover:bg-blue-900/90 border border-blue-500/40 text-[11px] font-semibold text-blue-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Police</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-fire"
          disabled={!canAdd}
          onClick={() => addFromPool(FIRE_TRUCK_PRESETS)}
          className="min-h-[34px] px-2.5 py-1 rounded-lg bg-red-950/80 hover:bg-red-900/90 border border-red-500/40 text-[11px] font-semibold text-red-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Fire Truck</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-ambulance"
          disabled={!canAdd}
          onClick={() => addFromPool(AMBULANCE_PRESETS)}
          className="min-h-[34px] px-2.5 py-1 rounded-lg bg-slate-800 hover:bg-slate-700 border border-rose-400/40 text-[11px] font-semibold text-rose-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Ambulance</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-monster"
          disabled={!canAdd}
          onClick={() => addFromPool(MONSTER_MUSCLE_PRESETS)}
          className="min-h-[34px] px-2.5 py-1 rounded-lg bg-purple-950/80 hover:bg-purple-900/90 border border-purple-400/40 text-[11px] font-semibold text-purple-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Monster</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-racer"
          disabled={!canAdd}
          onClick={() => addFromPool(RIVAL_PRESETS)}
          className="min-h-[34px] px-2.5 py-1 rounded-lg bg-amber-950/80 hover:bg-amber-900/90 border border-amber-400/40 text-[11px] font-semibold text-amber-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Racer</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-santa-camper"
          disabled={!canAdd}
          onClick={() => addFromPool(SANTA_CAMPER_PRESETS)}
          className="min-h-[34px] px-2.5 py-1 rounded-lg bg-emerald-950/80 hover:bg-emerald-900/90 border border-emerald-400/40 text-[11px] font-semibold text-emerald-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Santa Camper</span>
        </button>
      </div>

      {/* Scannable Slot Cards */}
      {slots.length === 0 ? (
        <div className="rounded-xl border border-dashed border-slate-700 bg-slate-900/60 p-4 text-center text-xs text-slate-400">
          Tap any button above to build a custom vehicle lineup, then customize each slot in the{' '}
          <span className="text-amber-300 font-semibold">3D Garage</span>.
        </div>
      ) : (
        <div className="space-y-2">
          {slots.map((slot, idx) => {
            const randomCount = countRandomizedFields(slot);
            const paintIsRandom = slot.fieldModes?.paintHex === 'random-all';
            const chassisLabel =
              slot.fieldModes?.chassis && slot.fieldModes.chassis !== 'fixed'
                ? 'Random Chassis'
                : CHASSIS_LABELS[slot.chassis];
            const displayName = slot.name?.trim() || chassisLabel;

            return (
              <div
                key={`slot-${idx}`}
                className="rounded-xl border border-slate-700/90 bg-slate-900/80 px-2.5 py-2 flex items-center justify-between gap-2"
              >
                <div className="flex items-center gap-2.5 min-w-0">
                  <span className="font-telemetry font-bold text-xs text-[#FACC15] shrink-0 w-5">
                    #{idx + 1}
                  </span>

                  {/* Paint + Accent Swatch Badge */}
                  <div className="relative w-7 h-7 rounded-lg border border-white/25 overflow-hidden shrink-0 flex items-center justify-center">
                    {paintIsRandom ? (
                      <div
                        className="w-full h-full flex items-center justify-center"
                        style={{
                          background:
                            'conic-gradient(#EF4444, #F59E0B, #10B981, #3B82F6, #A855F7, #EF4444)',
                        }}
                      >
                        <Dices className="w-3.5 h-3.5 text-white drop-shadow" />
                      </div>
                    ) : (
                      <>
                        <div
                          className="w-full h-full"
                          style={{ backgroundColor: slot.paintHex }}
                        />
                        <div
                          className="absolute bottom-0 right-0 w-3 h-3 rounded-tl-md border-t border-l border-white/40"
                          style={{ backgroundColor: slot.accentHex }}
                        />
                      </>
                    )}
                  </div>

                  {/* Car Name + Chassis + Badges */}
                  <div className="min-w-0">
                    <div className="flex items-center gap-1.5 min-w-0">
                      <span className="text-xs font-semibold text-white truncate">
                        {displayName}
                      </span>
                      {slot.isDriver && (
                        <span className="inline-flex items-center gap-0.5 rounded bg-amber-500/20 border border-amber-400/50 px-1.5 py-0.2 text-[10px] font-semibold text-amber-200 shrink-0">
                          <Star className="w-2.5 h-2.5 fill-amber-400 text-amber-400" />
                          <span>Driver</span>
                        </span>
                      )}
                      {randomCount > 0 && (
                        <span className="inline-flex items-center gap-0.5 rounded bg-sky-500/15 border border-sky-400/40 px-1.5 py-0.2 text-[10px] font-telemetry text-sky-200 shrink-0">
                          <Dices className="w-2.5 h-2.5" />
                          <span>{randomCount} random</span>
                        </span>
                      )}
                    </div>
                    <div className="text-[10px] text-slate-400 truncate">
                      {chassisLabel}
                      {slot.lightbar !== 'none' ? ` · ${slot.lightbar}` : ''}
                    </div>
                  </div>
                </div>

                {/* Slot Actions */}
                <div className="flex items-center gap-1 shrink-0">
                  {onEditSlot && (
                    <button
                      type="button"
                      data-testid={`pack-edit-slot-${idx}`}
                      aria-label={`Edit slot ${idx + 1} in 3D Garage`}
                      title="Edit in 3D Garage"
                      onClick={() => onEditSlot(idx)}
                      className="min-h-[34px] px-2 rounded-lg bg-[#FF5A0A]/20 hover:bg-[#FF5A0A]/35 border border-[#FF5A0A]/50 text-amber-200 text-[11px] font-semibold inline-flex items-center gap-1 cursor-pointer transition-colors"
                    >
                      <Wrench className="w-3.5 h-3.5" />
                      <span className="hidden sm:inline">Garage</span>
                    </button>
                  )}
                  <button
                    type="button"
                    aria-label={`Duplicate slot ${idx + 1}`}
                    title="Duplicate"
                    disabled={!canAdd}
                    onClick={() => duplicateSlot(idx)}
                    className="min-w-[34px] min-h-[34px] rounded-lg bg-slate-800 hover:bg-slate-700 disabled:opacity-35 flex items-center justify-center text-slate-300 cursor-pointer"
                  >
                    <Copy className="w-3.5 h-3.5" />
                  </button>
                  <button
                    type="button"
                    aria-label={`Remove slot ${idx + 1}`}
                    title="Remove"
                    onClick={() => removeSlot(idx)}
                    className="min-w-[34px] min-h-[34px] rounded-lg bg-slate-800 hover:bg-red-950/70 flex items-center justify-center text-slate-400 hover:text-red-300 cursor-pointer"
                  >
                    <Trash2 className="w-3.5 h-3.5" />
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
