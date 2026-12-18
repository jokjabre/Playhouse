import { Moon, Sun, Sunset, Volume2 } from 'lucide-react';
import { BUILTIN_SECTION_PRESETS } from '../../storage';
import type {
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  LightingMode,
  ShowPreset,
  SoundPackId,
} from '../../types';
import { GraphicsQualityControl } from '../controls/GraphicsQualityControl';
import { VisualsControl } from '../controls/VisualsControl';

const LIGHTING_OPTIONS: Array<{ id: LightingMode; label: string }> = [
  { id: 'day', label: 'Day' },
  { id: 'sunset', label: 'Sunset' },
  { id: 'night', label: 'Night' },
];

const SOUND_PACK_OPTIONS: Array<{ id: SoundPackId; label: string }> = [
  { id: 'plastic-toy', label: 'Plastic Toy' },
  { id: 'diecast-metal', label: 'Die-Cast Metal' },
  { id: 'real-cars', label: 'Real Cars' },
];

function applyLightingTheme(prev: ShowPreset, mode: LightingMode): ShowPreset {
  const presetId =
    mode === 'sunset'
      ? 'sec-visuals-sunset-glow'
      : mode === 'night'
        ? 'sec-visuals-night-lights'
        : 'sec-visuals-reference';
  const themeValues = BUILTIN_SECTION_PRESETS.visuals.find((p) => p.id === presetId)?.values;
  return {
    ...prev,
    lightingMode: mode,
    physics: {
      ...prev.physics,
      ...(themeValues ?? {}),
      lightingMode: mode,
    },
  };
}

interface VisualsTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}

export function VisualsTab({
  activeShow,
  onChangeShow,
  graphicsTier,
  graphicsSource,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: VisualsTabProps) {
  return (
    <div className="space-y-4">
      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Time of Day
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {LIGHTING_OPTIONS.map((opt) => {
            const active = activeShow.lightingMode === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                aria-pressed={active}
                onClick={() => onChangeShow((prev) => applyLightingTheme(prev, opt.id))}
                className={`min-h-[42px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {opt.id === 'day' && <Sun className="w-4 h-4" />}
                {opt.id === 'sunset' && <Sunset className="w-4 h-4" />}
                {opt.id === 'night' && <Moon className="w-4 h-4" />}
                <span>{opt.label}</span>
              </button>
            );
          })}
        </div>
      </div>

      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400 flex items-center gap-1.5">
          <Volume2 className="w-3.5 h-3.5 text-amber-300" />
          <span>Sound Pack</span>
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {SOUND_PACK_OPTIONS.map((opt) => {
            const active = (activeShow.soundPack ?? 'plastic-toy') === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                data-testid={`studio-sound-pack-${opt.id}`}
                aria-pressed={active}
                onClick={() => onChangeShow((prev) => ({ ...prev, soundPack: opt.id }))}
                className={`min-h-[42px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>
      </div>

      <GraphicsQualityControl
        activeTier={graphicsTier}
        source={graphicsSource}
        onSelectQuality={onSelectGraphicsQuality}
        onAutoDetect={onAutoDetectGraphicsQuality}
      />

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
    </div>
  );
}
