import { Shield } from 'lucide-react';
import { COURSE_PRESETS } from '../../storage';
import type { ShowPreset } from '../../types';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { TRACK_SLIDERS, type SliderRowDef } from '../controls/physicsLab/sliderDefs';
import { SceneComposerSection } from './SceneComposerSection';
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

      {/* Scene Composer (Location × Race Type × Finish Type) */}
      <SceneComposerSection activeShow={activeShow} onChangeShow={onChangeShow} />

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
                onClick={() =>
                  onChangeShow((prev) => {
                    const nextFinish =
                      course.id === 'endless-no-finish'
                        ? { finishTypeId: 'endless', finishMode: 'endless' }
                        : prev.finishTypeId === 'endless' || prev.finishMode === 'endless'
                          ? { finishTypeId: 'ocean-splash', finishMode: 'ocean-splash' }
                          : {};
                    return { ...prev, trackStyleId: course.id, ...nextFinish };
                  })
                }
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

      {/* Prevent Fall Off Track */}
      <div className="flex items-center justify-between gap-2 rounded-xl bg-slate-800/75 border border-slate-700 px-3 py-2">
        <div className="flex items-start gap-2 min-w-0">
          <Shield className="w-4 h-4 text-sky-400 shrink-0 mt-0.5" />
          <div className="min-w-0">
            <div className="text-xs font-semibold text-slate-100">Prevent Fall Off Track</div>
            <div className="text-[10px] text-slate-400 leading-snug">
              Side safety barriers everywhere except jump gaps
            </div>
          </div>
        </div>
        <button
          type="button"
          role="switch"
          data-testid="studio-prevent-fall-off-toggle"
          aria-checked={activeShow.physics.preventFallOffTrack}
          onClick={() =>
            onChangeShow((prev) => ({
              ...prev,
              physics: {
                ...prev.physics,
                preventFallOffTrack: !prev.physics.preventFallOffTrack,
              },
            }))
          }
          className={`min-w-[64px] min-h-[34px] rounded-lg px-3 text-xs font-display font-bold cursor-pointer border transition-colors shrink-0 ${
            activeShow.physics.preventFallOffTrack
              ? 'bg-emerald-600 border-emerald-400 text-white'
              : 'bg-slate-900 border-slate-600 text-slate-400'
          }`}
        >
          {activeShow.physics.preventFallOffTrack ? 'ON' : 'OFF'}
        </button>
      </div>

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
