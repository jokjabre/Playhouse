import {
  getEventMeta,
  getStageMeta,
  isFinaleAllowed,
  resolveFinaleBinding,
  SCENE_CATALOG,
} from '../../storage';

interface FinalePickerProps {
  selectedStageId: string;
  selectedEventId: string;
  selectedFinaleId: string;
  onSelectFinale: (finaleId: string) => void;
}

export function FinalePicker({
  selectedStageId,
  selectedEventId,
  selectedFinaleId,
  onSelectFinale,
}: FinalePickerProps) {
  const stageMeta = getStageMeta(selectedStageId);
  const eventMeta = getEventMeta(selectedEventId);

  return (
    <div className="grid grid-cols-2 gap-1.5" role="group" aria-label="Finale">
      {SCENE_CATALOG.finales.map((finale) => {
        const active = selectedFinaleId === finale.id;
        const allowed = isFinaleAllowed(finale, eventMeta);
        const binding = resolveFinaleBinding(selectedStageId, finale.id);
        const subtitle =
          binding === 'native'
            ? stageMeta
              ? `Native to ${stageMeta.name}`
              : 'Seamless match'
            : binding === 'adaptive'
              ? 'Adaptive rig'
              : 'Continuous flow';

        return (
          <button
            key={finale.id}
            type="button"
            data-testid={`studio-finale-${finale.id}`}
            aria-pressed={active}
            disabled={!allowed}
            onClick={() => onSelectFinale(finale.id)}
            className={`min-h-[54px] rounded-xl border px-3 py-2 text-left transition-colors ${
              active
                ? 'bg-[#FF5A0A] border-[#FF8547] text-white cursor-pointer'
                : allowed
                  ? 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700 cursor-pointer'
                  : 'bg-slate-900/50 border-slate-800 text-slate-500 cursor-not-allowed'
            }`}
          >
            <div className="font-display font-bold text-xs truncate">{finale.name}</div>
            <div
              className={`text-[10px] truncate mt-0.5 ${
                active
                  ? 'text-orange-100'
                  : !allowed
                    ? 'text-slate-600'
                    : binding === 'native'
                      ? 'text-emerald-300'
                      : binding === 'adaptive'
                        ? 'text-amber-300'
                        : 'text-slate-400'
              }`}
            >
              {allowed ? subtitle : 'Not compatible with event'}
            </div>
          </button>
        );
      })}
    </div>
  );
}
