import { BUILTIN_PHYSICS_PRESETS } from '../../storage';
import type { ShowPreset } from '../../types';
import {
  GRIP_SLIDERS,
  PHYSICS_SLIDERS,
  SPEED_SLIDERS,
  type SliderRowDef,
} from '../controls/physicsLab/sliderDefs';
import { SliderGroup } from './SliderGroup';

interface PhysicsTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
}

export function PhysicsTab({ activeShow, onChangeShow }: PhysicsTabProps) {
  const updatePhysicsField = (key: SliderRowDef['key'], value: number) => {
    onChangeShow((prev) => ({
      ...prev,
      simSpeed: key === 'simSpeed' ? value : prev.simSpeed,
      physics: { ...prev.physics, [key]: value },
    }));
  };

  return (
    <div className="space-y-4">
      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Quick Physics Styles
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {BUILTIN_PHYSICS_PRESETS.map((preset) => (
            <button
              key={preset.id}
              type="button"
              onClick={() =>
                onChangeShow((prev) => ({
                  ...prev,
                  simSpeed: preset.config.simSpeed,
                  physics: {
                    ...prev.physics,
                    ...preset.config,
                    lightingMode: prev.lightingMode,
                  },
                }))
              }
              className="min-h-[38px] rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-slate-700 px-2.5 py-1.5 text-left text-[11px] font-display font-bold text-slate-200 truncate cursor-pointer"
            >
              {preset.name}
            </button>
          ))}
        </div>
      </div>

      <SliderGroup
        title="Speed & Playback"
        sliders={SPEED_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />
      <SliderGroup
        title="Mass & Bounce"
        sliders={PHYSICS_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />
      <SliderGroup
        title="Grip & Stability"
        sliders={GRIP_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />
    </div>
  );
}
