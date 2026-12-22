import { getEventMeta, isStageAllowedForEvent, SCENE_CATALOG } from '../../storage';

interface LocationPickerProps {
  selectedStageId: string;
  selectedEventId: string;
  onSelectStage: (stageId: string) => void;
}

export function LocationPicker({
  selectedStageId,
  selectedEventId,
  onSelectStage,
}: LocationPickerProps) {
  const eventMeta = getEventMeta(selectedEventId);

  return (
    <div className="grid grid-cols-1 sm:grid-cols-2 gap-1.5" role="group" aria-label="Stage">
      {SCENE_CATALOG.stages.map((stage) => {
        const active = selectedStageId === stage.id;
        const allowed = isStageAllowedForEvent(stage, eventMeta, SCENE_CATALOG);
        return (
          <button
            key={stage.id}
            type="button"
            data-testid={`studio-stage-${stage.id}`}
            aria-pressed={active}
            disabled={!allowed}
            onClick={() => onSelectStage(stage.id)}
            className={`min-h-[52px] rounded-xl border px-3 py-2 text-left transition-colors ${
              active
                ? 'bg-sky-600 border-sky-400 text-white cursor-pointer'
                : allowed
                  ? 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700 cursor-pointer'
                  : 'bg-slate-900/50 border-slate-800 text-slate-500 cursor-not-allowed'
            }`}
          >
            <div className="font-display font-bold text-xs truncate">{stage.name}</div>
            <div
              className={`text-[10px] truncate mt-0.5 capitalize ${
                active ? 'text-sky-100' : 'text-slate-400'
              }`}
            >
              {stage.category} · {stage.defaultLighting}
            </div>
          </button>
        );
      })}
    </div>
  );
}
