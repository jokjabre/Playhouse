import { Copy, Plus, Trash2 } from 'lucide-react';
import {
  AMBULANCE_PRESETS,
  CHASSIS_IDS,
  FIRE_TRUCK_PRESETS,
  LIVERY_IDS,
  MONSTER_MUSCLE_PRESETS,
  POLICE_CRUISER_PRESETS,
  RIVAL_PRESETS,
  SANTA_CAMPER_PRESETS,
} from '../../entities';
import type {
  CarCustomization,
  ChassisId,
  CustomFleetSlot,
  LightbarKind,
  LiveryId,
  SirenKind,
} from '../../types';

interface PackBuilderProps {
  slots: CustomFleetSlot[];
  onChangeSlots: (next: CustomFleetSlot[]) => void;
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

const LIVERY_LABELS: Record<LiveryId, string> = {
  clean: 'Clean',
  'rally-stripes': 'Rally Stripes',
  flames: 'Flames',
  checkered: 'Checkered',
  police: 'Police',
  'fire-rescue': 'Fire Rescue',
  ambulance: 'Ambulance',
};

const LIGHTBAR_OPTIONS: Array<{ id: LightbarKind; label: string }> = [
  { id: 'none', label: 'No Lightbar' },
  { id: 'police-rb', label: 'Police R/B' },
  { id: 'fire-red', label: 'Fire Red' },
  { id: 'ambulance-rbw', label: 'EMS R/B/W' },
  { id: 'amber-hazard', label: 'Amber Hazard' },
];

const SIREN_OPTIONS: Array<{ id: SirenKind; label: string }> = [
  { id: 'none', label: 'No Siren' },
  { id: 'police', label: 'Police Siren' },
  { id: 'fire', label: 'Fire Horn' },
  { id: 'ambulance', label: 'EMS Yelp' },
];

function presetToSlot(car: CarCustomization): CustomFleetSlot {
  return {
    name: car.name,
    chassis: car.chassis,
    paintHex: car.paintHex,
    accentHex: car.accentHex,
    livery: car.livery,
    lightbar: car.lightbar ?? 'none',
    sirenKind: car.sirenKind ?? 'none',
  };
}

export function PackBuilder({ slots, onChangeSlots }: PackBuilderProps) {
  const canAdd = slots.length < MAX_SLOTS;

  const addFromPool = (pool: readonly CarCustomization[]) => {
    if (!canAdd) return;
    const pick = pool[slots.length % pool.length];
    onChangeSlots([...slots, presetToSlot(pick)]);
  };

  const updateSlot = (index: number, patch: Partial<CustomFleetSlot>) => {
    const next = slots.map((slot, i) => (i === index ? { ...slot, ...patch } : slot));
    onChangeSlots(next);
  };

  const duplicateSlot = (index: number) => {
    if (!canAdd) return;
    const clone = { ...slots[index] };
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
          Custom Pack Builder ({slots.length}/{MAX_SLOTS})
        </span>
      </div>

      {/* Quick-Add Buttons */}
      <div className="flex flex-wrap gap-1.5">
        <button
          type="button"
          data-testid="pack-add-police"
          disabled={!canAdd}
          onClick={() => addFromPool(POLICE_CRUISER_PRESETS)}
          className="min-h-[36px] px-2.5 py-1 rounded-lg bg-blue-950/80 hover:bg-blue-900/90 border border-blue-500/40 text-[11px] font-semibold text-blue-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Police</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-fire"
          disabled={!canAdd}
          onClick={() => addFromPool(FIRE_TRUCK_PRESETS)}
          className="min-h-[36px] px-2.5 py-1 rounded-lg bg-red-950/80 hover:bg-red-900/90 border border-red-500/40 text-[11px] font-semibold text-red-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Fire Truck</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-ambulance"
          disabled={!canAdd}
          onClick={() => addFromPool(AMBULANCE_PRESETS)}
          className="min-h-[36px] px-2.5 py-1 rounded-lg bg-slate-800 hover:bg-slate-700 border border-rose-400/40 text-[11px] font-semibold text-rose-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Ambulance</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-monster"
          disabled={!canAdd}
          onClick={() => addFromPool(MONSTER_MUSCLE_PRESETS)}
          className="min-h-[36px] px-2.5 py-1 rounded-lg bg-purple-950/80 hover:bg-purple-900/90 border border-purple-400/40 text-[11px] font-semibold text-purple-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Monster</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-racer"
          disabled={!canAdd}
          onClick={() => addFromPool(RIVAL_PRESETS)}
          className="min-h-[36px] px-2.5 py-1 rounded-lg bg-amber-950/80 hover:bg-amber-900/90 border border-amber-400/40 text-[11px] font-semibold text-amber-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Racer</span>
        </button>
        <button
          type="button"
          data-testid="pack-add-santa-camper"
          disabled={!canAdd}
          onClick={() => addFromPool(SANTA_CAMPER_PRESETS)}
          className="min-h-[36px] px-2.5 py-1 rounded-lg bg-emerald-950/80 hover:bg-emerald-900/90 border border-emerald-400/40 text-[11px] font-semibold text-emerald-200 disabled:opacity-40 flex items-center gap-1 cursor-pointer"
        >
          <Plus className="w-3 h-3" />
          <span>Santa Camper</span>
        </button>
      </div>

      {/* Slot List */}
      {slots.length === 0 ? (
        <div className="rounded-xl border border-dashed border-slate-700 bg-slate-900/60 p-4 text-center text-xs text-slate-400">
          Tap any button above to build a custom vehicle lineup. Editing automatically selects{' '}
          <span className="text-sky-300 font-semibold">Custom Pack</span>.
        </div>
      ) : (
        <div className="space-y-2">
          {slots.map((slot, idx) => (
            <div
              key={`slot-${idx}`}
              className="rounded-xl border border-slate-700/90 bg-slate-900/80 p-2.5 space-y-2"
            >
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2 min-w-0">
                  <span className="font-telemetry font-bold text-xs text-[#FACC15] shrink-0">
                    #{idx + 1}
                  </span>
                  <input
                    type="color"
                    aria-label={`Slot ${idx + 1} paint color`}
                    title="Body paint color"
                    value={slot.paintHex}
                    onChange={(e) => updateSlot(idx, { paintHex: e.target.value.toUpperCase() })}
                    className="w-7 h-6 rounded border border-slate-600 bg-transparent cursor-pointer p-0 shrink-0"
                  />
                  <input
                    type="color"
                    aria-label={`Slot ${idx + 1} accent color`}
                    title="Accent color"
                    value={slot.accentHex}
                    onChange={(e) => updateSlot(idx, { accentHex: e.target.value.toUpperCase() })}
                    className="w-7 h-6 rounded border border-slate-600 bg-transparent cursor-pointer p-0 shrink-0"
                  />
                  <span className="text-xs font-semibold text-slate-200 truncate">
                    {CHASSIS_LABELS[slot.chassis]}
                  </span>
                </div>

                <div className="flex items-center gap-1 shrink-0">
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

              <div className="grid grid-cols-2 gap-1.5">
                <select
                  aria-label={`Slot ${idx + 1} chassis`}
                  value={slot.chassis}
                  onChange={(e) => updateSlot(idx, { chassis: e.target.value as ChassisId })}
                  className="min-h-[34px] rounded-lg bg-slate-950 border border-slate-700 px-2 text-[11px] text-slate-100 cursor-pointer"
                >
                  {CHASSIS_IDS.map((id) => (
                    <option key={id} value={id}>
                      {CHASSIS_LABELS[id]}
                    </option>
                  ))}
                </select>

                <select
                  aria-label={`Slot ${idx + 1} livery`}
                  value={slot.livery}
                  onChange={(e) => updateSlot(idx, { livery: e.target.value as LiveryId })}
                  className="min-h-[34px] rounded-lg bg-slate-950 border border-slate-700 px-2 text-[11px] text-slate-100 cursor-pointer"
                >
                  {LIVERY_IDS.map((id) => (
                    <option key={id} value={id}>
                      {LIVERY_LABELS[id]}
                    </option>
                  ))}
                </select>

                <select
                  aria-label={`Slot ${idx + 1} lightbar`}
                  value={slot.lightbar}
                  onChange={(e) => updateSlot(idx, { lightbar: e.target.value as LightbarKind })}
                  className="min-h-[34px] rounded-lg bg-slate-950 border border-slate-700 px-2 text-[11px] text-slate-100 cursor-pointer"
                >
                  {LIGHTBAR_OPTIONS.map((opt) => (
                    <option key={opt.id} value={opt.id}>
                      {opt.label}
                    </option>
                  ))}
                </select>

                <select
                  aria-label={`Slot ${idx + 1} siren`}
                  value={slot.sirenKind}
                  onChange={(e) => updateSlot(idx, { sirenKind: e.target.value as SirenKind })}
                  className="min-h-[34px] rounded-lg bg-slate-950 border border-slate-700 px-2 text-[11px] text-slate-100 cursor-pointer"
                >
                  {SIREN_OPTIONS.map((opt) => (
                    <option key={opt.id} value={opt.id}>
                      {opt.label}
                    </option>
                  ))}
                </select>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
