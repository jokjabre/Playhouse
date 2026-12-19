import { applyLightingModeTheme } from '../../storage';
import type { ShowPreset } from '../../types';
import { AudioSirensControl } from '../controls/AudioSirensControl';
import { TimeOfDayPicker } from '../controls/TimeOfDayPicker';
import { VisualsControl } from '../controls/VisualsControl';

interface LookAndSoundTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
}

export function LookAndSoundTab({
  activeShow,
  onChangeShow,
}: LookAndSoundTabProps) {
  return (
    <div className="space-y-4">
      {/* Time of Day */}
      <section className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Time of Day
        </div>
        <TimeOfDayPicker
          lightingMode={activeShow.lightingMode}
          onSelectLighting={(mode) =>
            onChangeShow((prev) => applyLightingModeTheme(prev, mode))
          }
        />
      </section>

      {/* Visual Themes, Scene Colors & Lighting/Material Sliders */}
      <VisualsControl
        values={activeShow.physics}
        showQuickPresets
        onChange={(patch) =>
          onChangeShow((prev) => {
            const nextPhysics = { ...prev.physics, ...patch };
            return {
              ...prev,
              lightingMode: nextPhysics.lightingMode,
              physics: nextPhysics,
            };
          })
        }
      />

      {/* Audio & Sirens */}
      <section className="pt-3 border-t border-slate-700/80">
        <AudioSirensControl activeShow={activeShow} onChangeShow={onChangeShow} />
      </section>
    </div>
  );
}
