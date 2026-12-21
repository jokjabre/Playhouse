import {
  COURSE_PRESETS,
  getRaceTypeMeta,
  isTrackStyleAllowed,
  SCENE_CATALOG,
  type TrackStyle,
} from '../../storage';
import type { CustomTrackConfig } from '../../types';

interface TrackStylePickerProps {
  selectedStyleId: string;
  eventId?: string;
  customTrack?: CustomTrackConfig;
  onSelectStyle: (styleId: TrackStyle) => void;
}

export function TrackStylePicker({
  selectedStyleId,
  eventId,
  customTrack,
  onSelectStyle,
}: TrackStylePickerProps) {
  const eventMeta = eventId ? getRaceTypeMeta(eventId) : undefined;

  return (
    <div className="grid grid-cols-2 gap-1.5">
      {COURSE_PRESETS.map((course) => {
        const active = selectedStyleId === course.id;
        const allowed = !eventMeta || isTrackStyleAllowed(course.id, eventMeta, SCENE_CATALOG, customTrack);
        return (
          <button
            key={course.id}
            type="button"
            data-testid={`studio-track-style-${course.id}`}
            aria-pressed={active}
            title={
              allowed
                ? course.subtitle
                : `${course.name} is outside ${eventMeta?.name ?? eventId} envelope — switches to compatible style`
            }
            onClick={() => onSelectStyle(course.id)}
            className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate transition-colors flex items-center justify-between gap-1.5 ${
              active
                ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                : allowed
                  ? 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                  : 'bg-slate-900/60 border-slate-800 text-slate-500 hover:bg-slate-800/70'
            }`}
          >
            <span className="truncate">{course.name}</span>
            {!allowed && (
              <span className="text-[9px] uppercase tracking-wider text-amber-400/80 shrink-0">
                Fit
              </span>
            )}
          </button>
        );
      })}
    </div>
  );
}
