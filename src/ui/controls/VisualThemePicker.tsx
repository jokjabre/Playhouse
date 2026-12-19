import { RotateCcw } from 'lucide-react';
import {
  BUILTIN_SECTION_PRESETS,
  DEFAULT_PHYSICS_CONFIG,
  mergePhysicsSections,
  physicsSectionEquals,
} from '../../storage';
import type { PhysicsConfig } from '../../types';

export type VisualsPatch = Partial<
  Pick<
    PhysicsConfig,
    | 'visualExposure'
    | 'visualSunIntensity'
    | 'visualAmbientIntensity'
    | 'visualReflection'
    | 'visualCarMetalness'
    | 'visualCarRoughness'
    | 'visualCarClearcoat'
    | 'visualTrackOpacity'
    | 'visualBloom'
    | 'visualTrackColor'
    | 'visualOceanColor'
    | 'visualSkyColor'
  >
>;

export function buildDefaultVisualsPatch(
  defaultValues: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
): VisualsPatch {
  return {
    visualExposure: defaultValues.visualExposure,
    visualSunIntensity: defaultValues.visualSunIntensity,
    visualAmbientIntensity: defaultValues.visualAmbientIntensity,
    visualReflection: defaultValues.visualReflection,
    visualCarMetalness: defaultValues.visualCarMetalness,
    visualCarRoughness: defaultValues.visualCarRoughness,
    visualCarClearcoat: defaultValues.visualCarClearcoat,
    visualTrackOpacity: defaultValues.visualTrackOpacity,
    visualBloom: defaultValues.visualBloom,
    visualTrackColor: defaultValues.visualTrackColor,
    visualOceanColor: defaultValues.visualOceanColor,
    visualSkyColor: defaultValues.visualSkyColor,
  };
}

interface VisualThemePickerProps {
  values: PhysicsConfig;
  defaultValues?: PhysicsConfig;
  onSelectTheme: (patch: VisualsPatch) => void;
  onReset?: () => void;
  showHeader?: boolean;
}

export function VisualThemePicker({
  values,
  defaultValues = DEFAULT_PHYSICS_CONFIG,
  onSelectTheme,
  onReset,
  showHeader = true,
}: VisualThemePickerProps) {
  const isDefault = physicsSectionEquals(values, defaultValues, 'visuals');

  const handleReset = () => {
    if (onReset) {
      onReset();
      return;
    }
    onSelectTheme(buildDefaultVisualsPatch(defaultValues));
  };

  return (
    <div className="space-y-2">
      {(showHeader || onReset) && (
        <div className="flex items-center justify-between gap-2">
          {showHeader ? (
            <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
              Visual Themes
            </span>
          ) : (
            <span className="text-[10px] text-slate-400">Pick a curated scene palette</span>
          )}
          <button
            type="button"
            disabled={isDefault}
            onClick={handleReset}
            className={`min-h-[32px] flex items-center gap-1 text-[11px] font-semibold px-2 py-0.5 rounded border transition-colors ${
              isDefault
                ? 'border-slate-800 text-slate-600 cursor-default'
                : 'border-slate-600 text-slate-200 hover:bg-slate-800 cursor-pointer'
            }`}
            title="Reset Colors & Visuals to Defaults"
          >
            <RotateCcw className="w-2.5 h-2.5" />
            <span>Reset</span>
          </button>
        </div>
      )}

      <div className="grid grid-cols-2 gap-1.5">
        {BUILTIN_SECTION_PRESETS.visuals.map((preset) => {
          const merged = mergePhysicsSections(values, preset.values, ['visuals']);
          const active = physicsSectionEquals(values, merged, 'visuals');
          return (
            <button
              key={preset.id}
              type="button"
              aria-pressed={active}
              onClick={() => onSelectTheme(preset.values as VisualsPatch)}
              className={`min-h-[36px] px-2 py-1 rounded-md border text-[11px] font-display font-semibold cursor-pointer transition-colors truncate ${
                active
                  ? 'bg-[#FF5A0A] border-[#FF7A38] text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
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
