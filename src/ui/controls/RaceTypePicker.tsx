import { Minus, Plus } from 'lucide-react';
import { getEventMeta, SCENE_CATALOG } from '../../storage';

interface RaceTypePickerProps {
  selectedEventId: string;
  ruleConfig: Record<string, unknown>;
  onSelectEvent: (eventId: string) => void;
  onChangeTunable?: (key: string, value: unknown) => void;
}

export function RaceTypePicker({
  selectedEventId,
  ruleConfig,
  onSelectEvent,
  onChangeTunable,
}: RaceTypePickerProps) {
  const activeEvent = getEventMeta(selectedEventId);
  const tunables = activeEvent?.tunables ?? [];

  return (
    <div className="space-y-3">
      <div className="grid grid-cols-2 gap-1.5" role="group" aria-label="Event">
        {SCENE_CATALOG.events.map((ev) => {
          const active = selectedEventId === ev.id;
          return (
            <button
              key={ev.id}
              type="button"
              data-testid={`studio-event-${ev.id}`}
              aria-pressed={active}
              onClick={() => onSelectEvent(ev.id)}
              className={`min-h-[54px] rounded-xl border px-3 py-2 text-left cursor-pointer transition-colors ${
                active
                  ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              <div className="font-display font-bold text-xs truncate">{ev.name}</div>
              <div
                className={`text-[10px] truncate mt-0.5 capitalize ${
                  active ? 'text-orange-100' : 'text-slate-400'
                }`}
              >
                {ev.topology}
              </div>
            </button>
          );
        })}
      </div>

      {tunables.length > 0 && onChangeTunable && (
        <div className="space-y-2 pt-1">
          {tunables.map((tunable) => {
            const currentVal = ruleConfig[tunable.key] ?? tunable.default;
            if (tunable.type === 'int') {
              const num = typeof currentVal === 'number' ? Math.round(currentVal) : Number(tunable.default ?? 1);
              const min = tunable.min ?? 1;
              const max = tunable.max ?? 10;
              return (
                <div
                  key={tunable.key}
                  className="rounded-xl bg-slate-900/75 border border-slate-700/80 px-3 py-2 flex items-center justify-between gap-3"
                >
                  <span className="text-xs font-semibold text-slate-200">{tunable.label}</span>
                  <div className="flex items-center gap-2 shrink-0">
                    <button
                      type="button"
                      aria-label={`Decrease ${tunable.label}`}
                      disabled={num <= min}
                      onClick={() => onChangeTunable(tunable.key, Math.max(min, num - 1))}
                      className="min-w-[34px] min-h-[34px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600/80 disabled:opacity-35 flex items-center justify-center cursor-pointer"
                    >
                      <Minus className="w-3.5 h-3.5" />
                    </button>
                    <span
                      data-testid={`event-tunable-${tunable.key}`}
                      className="min-w-[28px] text-center font-telemetry font-bold text-sm text-[#FACC15]"
                    >
                      {num}
                    </span>
                    <button
                      type="button"
                      aria-label={`Increase ${tunable.label}`}
                      disabled={num >= max}
                      onClick={() => onChangeTunable(tunable.key, Math.min(max, num + 1))}
                      className="min-w-[34px] min-h-[34px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600/80 disabled:opacity-35 flex items-center justify-center cursor-pointer"
                    >
                      <Plus className="w-3.5 h-3.5" />
                    </button>
                  </div>
                </div>
              );
            }
            return null;
          })}
        </div>
      )}
    </div>
  );
}
