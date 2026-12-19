import { BUILTIN_PHYSICS_PRESETS, physicsSectionEquals } from '../../storage';
import type { PhysicsConfig, PhysicsPreset, ShowPreset } from '../../types';

function matchesPhysicsPreset(physics: PhysicsConfig, preset: PhysicsPreset): boolean {
  return (
    physicsSectionEquals(physics, preset.config, 'speed') &&
    physicsSectionEquals(physics, preset.config, 'physics') &&
    physicsSectionEquals(physics, preset.config, 'grip')
  );
}

export function findActivePhysicsPreset(physics: PhysicsConfig): PhysicsPreset | undefined {
  return BUILTIN_PHYSICS_PRESETS.find((preset) => matchesPhysicsPreset(physics, preset));
}

interface PhysicsStylePickerProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  showHeader?: boolean;
}

export function PhysicsStylePicker({
  activeShow,
  onChangeShow,
  showHeader = true,
}: PhysicsStylePickerProps) {
  return (
    <div className="space-y-2">
      {showHeader && (
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Quick Physics Styles
        </div>
      )}
      <div className="grid grid-cols-2 gap-1.5">
        {BUILTIN_PHYSICS_PRESETS.map((preset) => {
          const active = matchesPhysicsPreset(activeShow.physics, preset);
          return (
            <button
              key={preset.id}
              type="button"
              aria-pressed={active}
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
              className={`min-h-[38px] rounded-lg border px-2.5 py-1.5 text-left text-[11px] font-display font-bold truncate cursor-pointer transition-colors ${
                active
                  ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                  : 'bg-slate-800/80 hover:bg-slate-700 border-slate-700 text-slate-200'
              }`}
            >
              {preset.name}
            </button>
          );
        })}
      </div>
    </div>
  );
}
