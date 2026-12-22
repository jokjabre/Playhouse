import { getEventMeta, isTrackStyleAllowed, SCENE_CATALOG } from '../../storage';
import type { TrackStyleId } from '../../types';

interface TrackStylePickerProps {
  selectedStyleId: TrackStyleId;
  selectedEventId: string;
  onSelectStyle: (styleId: TrackStyleId) => void;
}

export function TrackStylePicker({
  selectedStyleId,
  selectedEventId,
  onSelectStyle,
}: TrackStylePickerProps) {
  const eventMeta = getEventMeta(selectedEventId);

  return (
    <div className="grid grid-cols-2 gap-1.5" role="group" aria-label="Track Style">
      {SCENE_CATALOG.trackStyles.map((style) => {
        const active = selectedStyleId === style.id;
        const allowed = isTrackStyleAllowed(style.id, eventMeta, SCENE_CATALOG);
        return (
          <button
            key={style.id}
            type="button"
            data-testid={`studio-track-style-${style.id}`}
            aria-pressed={active}
            disabled={!allowed}
            onClick={() => onSelectStyle(style.id as TrackStyleId)}
            className={`min-h-[54px] rounded-xl border px-3 py-2 text-left transition-colors ${
              active
                ? 'bg-[#FF5A0A] border-[#FF8547] text-white cursor-pointer'
                : allowed
                  ? 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700 cursor-pointer'
                  : 'bg-slate-900/50 border-slate-800 text-slate-500 cursor-not-allowed'
            }`}
          >
            <div className="font-display font-bold text-xs truncate">{style.name}</div>
            <div
              className={`text-[10px] truncate mt-0.5 ${
                active ? 'text-orange-100' : 'text-slate-400'
              }`}
            >
              {style.subtitle}
            </div>
          </button>
        );
      })}
      <button
        type="button"
        data-testid="studio-track-style-custom"
        aria-pressed={selectedStyleId === 'custom'}
        onClick={() => onSelectStyle('custom')}
        className={`min-h-[54px] rounded-xl border px-3 py-2 text-left cursor-pointer transition-colors ${
          selectedStyleId === 'custom'
            ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
            : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
        }`}
      >
        <div className="font-display font-bold text-xs truncate">Custom Mix</div>
        <div
          className={`text-[10px] truncate mt-0.5 ${
            selectedStyleId === 'custom' ? 'text-orange-100' : 'text-slate-400'
          }`}
        >
          Pick your own pieces
        </div>
      </button>
    </div>
  );
}
