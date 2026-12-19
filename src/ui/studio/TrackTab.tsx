import { COURSE_PRESETS } from '../../storage';
import type { ShowPreset } from '../../types';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { TRACK_SLIDERS, type SliderRowDef } from '../controls/physicsLab/sliderDefs';
import { SeedLockControl } from './SeedLockControl';
import { SliderGroup } from './SliderGroup';

interface TrackTabProps {
  activeShow: ShowPreset;
  currentSeed: number;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onToggleSeedLock: () => void;
  onApplySeed: (seed: number) => void;
  onReplaySeed: () => void;
}

const CLEAR_PLASTIC_TOGGLES: Array<{
  key: 'transparentTrack' | 'transparentLoops' | 'transparentRails';
  label: string;
}> = [
  { key: 'transparentTrack', label: 'Track Deck' },
  { key: 'transparentLoops', label: 'Loops' },
  { key: 'transparentRails', label: 'Side Rails' },
];

export function TrackTab({
  activeShow,
  currentSeed,
  onChangeShow,
  onToggleSeedLock,
  onApplySeed,
  onReplaySeed,
}: TrackTabProps) {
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
      {/* Track Seed & Replay */}
      <SeedLockControl
        currentSeed={currentSeed}
        lockedSeed={activeShow.lockedSeed}
        onToggleLock={onToggleSeedLock}
        onApplySeed={onApplySeed}
        onReplaySeed={onReplaySeed}
      />

      {/* Track Style */}
      <section className="space-y-2">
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
                aria-pressed={active}
                onClick={() => onChangeShow((prev) => ({ ...prev, trackStyleId: course.id }))}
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

        {activeShow.trackStyleId === 'custom' && (
          <CustomTrackSliders
            config={activeShow.customTrack}
            onChange={(customTrack) => onChangeShow((prev) => ({ ...prev, customTrack }))}
          />
        )}
      </section>

      {/* Track Geometry */}
      <SliderGroup
        title="Track Geometry"
        sliders={TRACK_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />

      {/* Clear Translucent Plastic */}
      <section className="space-y-2 pt-2.5 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Clear Translucent Plastic
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {CLEAR_PLASTIC_TOGGLES.map(({ key, label }) => {
            const active = activeShow.physics[key];
            return (
              <button
                key={key}
                type="button"
                aria-pressed={active}
                onClick={() => togglePlastic(key)}
                className={`min-h-[40px] rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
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
      </section>
    </div>
  );
}
