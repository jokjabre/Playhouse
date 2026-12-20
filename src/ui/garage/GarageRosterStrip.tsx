import { Copy, Dices, Plus, Star, Trash2 } from 'lucide-react';
import { useState } from 'react';
import { countRandomizedFields } from '../../entities';
import type { CustomFleetSlot } from '../../types';
import { getChassisShortLabel, QUICK_ADD_VEHICLES } from './garageOptions';

const MAX_PACK_SLOTS = 16;

export interface GarageRosterStripProps {
  slots: CustomFleetSlot[];
  selectedSlotIndex: number;
  onSelectSlot: (index: number) => void;
  onAddSlot: (template: CustomFleetSlot) => void;
  onDuplicateActiveSlot: () => void;
  onDeleteActiveSlot: () => void;
}

export function GarageRosterStrip({
  slots,
  selectedSlotIndex,
  onSelectSlot,
  onAddSlot,
  onDuplicateActiveSlot,
  onDeleteActiveSlot,
}: GarageRosterStripProps) {
  const [addMenuOpen, setAddMenuOpen] = useState(false);
  const canAdd = slots.length < MAX_PACK_SLOTS;
  const canDelete = slots.length > 1;

  return (
    <div
      data-testid="garage-roster-strip"
      className="pointer-events-auto relative px-3 pt-2 flex items-center gap-2"
    >
      <div className="flex items-center gap-1.5 overflow-x-auto pb-1 max-w-full rounded-xl bg-slate-900/88 backdrop-blur-md border border-white/15 px-2 py-1.5 shadow-lg">
        {slots.map((slot, idx) => {
          const active = idx === selectedSlotIndex;
          const randomCount = countRandomizedFields(slot);
          const paintIsRandom = slot.fieldModes?.paintHex === 'random-all';
          const chassisIsRandom =
            slot.fieldModes?.chassis !== undefined && slot.fieldModes.chassis !== 'fixed';
          const label =
            slot.name?.trim() ||
            (chassisIsRandom ? 'Random' : getChassisShortLabel(slot.chassis));

          return (
            <button
              key={`${idx}-${slot.chassis}-${slot.name ?? ''}`}
              type="button"
              data-testid={`garage-slot-${idx}`}
              aria-pressed={active}
              onClick={() => onSelectSlot(idx)}
              className={`shrink-0 inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1.5 text-xs font-medium transition-colors cursor-pointer whitespace-nowrap ${
                active
                  ? 'bg-slate-800 border-[#FF5A0A] text-white shadow-sm'
                  : 'bg-slate-950/65 border-white/10 text-slate-300 hover:bg-slate-800/80 hover:text-white'
              }`}
            >
              <span className="font-telemetry text-[10px] text-slate-400">#{idx + 1}</span>
              <span
                className="w-3 h-3 rounded-full border border-white/35 shrink-0 inline-flex items-center justify-center"
                style={
                  paintIsRandom
                    ? {
                        background:
                          'conic-gradient(#EF4444, #F59E0B, #10B981, #3B82F6, #A855F7, #EF4444)',
                      }
                    : { backgroundColor: slot.paintHex }
                }
              />
              <span className="max-w-[92px] truncate">{label}</span>
              {slot.isDriver && (
                <Star
                  className="w-3 h-3 text-amber-400 fill-amber-400 shrink-0"
                  aria-label="Pinned Driver"
                />
              )}
              {randomCount > 0 && (
                <span
                  title={`${randomCount} randomized setting${randomCount === 1 ? '' : 's'}`}
                  className="inline-flex items-center gap-0.5 rounded bg-amber-500/20 px-1 py-0.2 text-[10px] font-telemetry text-amber-200 shrink-0"
                >
                  <Dices className="w-2.5 h-2.5" />
                  {randomCount}
                </span>
              )}
            </button>
          );
        })}

        <div className="h-5 w-px bg-white/15 mx-0.5 shrink-0" aria-hidden="true" />

        {/* Add slot button */}
        <button
          type="button"
          data-testid="garage-add-slot"
          disabled={!canAdd}
          onClick={() => setAddMenuOpen((open) => !open)}
          title={canAdd ? 'Add a new car to the pack' : 'Pack limit reached (16 cars)'}
          className={`shrink-0 inline-flex items-center gap-1 rounded-lg border px-2.5 py-1.5 text-xs font-semibold transition-colors whitespace-nowrap ${
            canAdd
              ? 'bg-[#FF5A0A]/20 border-[#FF5A0A]/50 text-orange-100 hover:bg-[#FF5A0A]/30 cursor-pointer'
              : 'bg-slate-900/50 border-white/10 text-slate-500 cursor-not-allowed'
          }`}
        >
          <Plus className="w-3.5 h-3.5" />
          <span>Add</span>
        </button>

        {/* Duplicate active slot */}
        <button
          type="button"
          data-testid="garage-duplicate-slot"
          disabled={!canAdd}
          onClick={() => {
            setAddMenuOpen(false);
            onDuplicateActiveSlot();
          }}
          title={canAdd ? 'Duplicate selected car' : 'Pack limit reached (16 cars)'}
          className={`shrink-0 inline-flex items-center gap-1 rounded-lg border px-2 py-1.5 text-xs font-semibold transition-colors whitespace-nowrap ${
            canAdd
              ? 'bg-slate-800/80 border-white/10 text-slate-200 hover:bg-slate-700 cursor-pointer'
              : 'bg-slate-900/50 border-white/10 text-slate-500 cursor-not-allowed'
          }`}
        >
          <Copy className="w-3.5 h-3.5" />
          <span className="hidden sm:inline">Duplicate</span>
        </button>

        {/* Delete active slot */}
        <button
          type="button"
          data-testid="garage-delete-slot"
          disabled={!canDelete}
          onClick={() => {
            setAddMenuOpen(false);
            onDeleteActiveSlot();
          }}
          title={canDelete ? 'Remove selected car from pack' : 'Pack must have at least 1 car'}
          className={`shrink-0 inline-flex items-center gap-1 rounded-lg border px-2 py-1.5 text-xs font-semibold transition-colors whitespace-nowrap ${
            canDelete
              ? 'bg-slate-800/80 border-white/10 text-rose-300 hover:bg-rose-950/80 hover:border-rose-400/40 cursor-pointer'
              : 'bg-slate-900/50 border-white/10 text-slate-500 cursor-not-allowed'
          }`}
        >
          <Trash2 className="w-3.5 h-3.5" />
          <span className="hidden sm:inline">Delete</span>
        </button>
      </div>

      {/* Inline Quick-Add Popover */}
      {addMenuOpen && canAdd && (
        <div
          role="menu"
          aria-label="Quick add vehicle"
          className="absolute left-3 top-full mt-1.5 z-30 rounded-xl bg-slate-900/95 backdrop-blur-md border border-white/15 p-2 shadow-2xl flex flex-wrap gap-1.5 max-w-[360px]"
        >
          {QUICK_ADD_VEHICLES.map((tpl) => (
            <button
              key={tpl.id}
              type="button"
              role="menuitem"
              onClick={() => {
                setAddMenuOpen(false);
                onAddSlot({ ...tpl.slot });
              }}
              className="inline-flex items-center gap-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-white/10 px-2.5 py-1.5 text-xs font-semibold text-slate-100 cursor-pointer transition-colors whitespace-nowrap"
            >
              <span
                className="w-2.5 h-2.5 rounded-full border border-white/40 shrink-0"
                style={{ backgroundColor: tpl.swatchHex }}
              />
              <span>{tpl.label}</span>
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
