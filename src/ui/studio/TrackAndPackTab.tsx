import { COURSE_PRESETS } from '../../storage';
import type { ShowPreset } from '../../types';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { TRACK_SLIDERS, type SliderRowDef } from '../controls/physicsLab/sliderDefs';
import { PackBuilder } from './PackBuilder';
import { SliderGroup } from './SliderGroup';

interface TrackAndPackTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
}

export function TrackAndPackTab({ activeShow, onChangeShow }: TrackAndPackTabProps) {
  const updatePhysicsField = (key: SliderRowDef['key'], value: number) => {
    onChangeShow((prev) => ({
      ...prev,
      physics: { ...prev.physics, [key]: value },
    }));
  };

  const togglePlastic = (key: 'transparentTrack' | 'transparentLoops' | 'transparentRails') => {
    onChangeShow((prev) => ({
      ...prev,
      physics: { ...prev.physics, [key]: !prev.physics[key] },
    }));
  };

  return (
    <div className="space-y-4">
      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Track Style
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {COURSE_PRESETS.map((course) => {
            const active = activeShow.trackStyleId === course.id;
            return (
              <button
                key={course.id}
                type="button"
                onClick={() => onChangeShow((prev) => ({ ...prev, trackStyleId: course.id }))}
                className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate ${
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

        {activeShow.trackStyleId === 'custom' && (
          <CustomTrackSliders
            config={activeShow.customTrack}
            onChange={(customTrack) => onChangeShow((prev) => ({ ...prev, customTrack }))}
          />
        )}
      </div>

      <SliderGroup
        title="Track Geometry"
        sliders={TRACK_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />

      {/* Clear Plastic Toggles */}
      <div className="space-y-2 pt-2.5 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Clear Translucent Plastic
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {(
            [
              ['transparentTrack', 'Track Deck'],
              ['transparentLoops', 'Loops'],
              ['transparentRails', 'Side Rails'],
            ] as const
          ).map(([key, label]) => {
            const active = activeShow.physics[key];
            return (
              <button
                key={key}
                type="button"
                aria-pressed={active}
                onClick={() => togglePlastic(key)}
                className={`min-h-[40px] rounded-lg border text-[11px] font-display font-bold cursor-pointer ${
                  active
                    ? 'bg-sky-600 border-sky-400 text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                }`}
              >
                {label}
              </button>
            );
          })}
        </div>
      </div>

      {/* Custom Pack Builder */}
      <div className="pt-3 border-t border-slate-700/80">
        <PackBuilder
          slots={activeShow.customFleetSlots}
          onChangeSlots={(nextSlots) =>
            onChangeShow((prev) => ({
              ...prev,
              customFleetSlots: nextSlots,
              fleetId: nextSlots.length > 0 ? 'custom' : prev.fleetId,
            }))
          }
        />
      </div>
    </div>
  );
}
