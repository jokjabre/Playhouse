import { COURSE_PRESETS, type TrackStyle } from '../../storage';

interface TrackStylePickerProps {
  selectedStyleId: string;
  onSelectStyle: (styleId: TrackStyle) => void;
}

export function TrackStylePicker({
  selectedStyleId,
  onSelectStyle,
}: TrackStylePickerProps) {
  return (
    <div className="grid grid-cols-2 gap-1.5">
      {COURSE_PRESETS.map((course) => {
        const active = selectedStyleId === course.id;
        return (
          <button
            key={course.id}
            type="button"
            aria-pressed={active}
            onClick={() => onSelectStyle(course.id)}
            className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate transition-colors ${
              active
                ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
            }`}
          >
            {course.name}
          </button>
        );
      })}
    </div>
  );
}
