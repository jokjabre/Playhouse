import { useEffect, useRef, useState } from 'react';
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

interface ColorRowDef {
  key: 'visualTrackColor' | 'visualOceanColor' | 'visualSkyColor';
  label: string;
  swatches: { hex: string; name: string }[];
}

const COLOR_ROWS: ColorRowDef[] = [
  {
    key: 'visualTrackColor',
    label: 'Track Color',
    swatches: [
      { hex: '#E87A3E', name: 'Tangerine' },
      { hex: '#D67F54', name: 'Reference Coral' },
      { hex: '#FF5A0A', name: 'Hot Flame' },
      { hex: '#22C7E8', name: 'Crystal Cyan' },
      { hex: '#EC4899', name: 'Hot Pink' },
      { hex: '#84CC16', name: 'Neon Lime' },
      { hex: '#FACC15', name: 'Sunny Gold' },
      { hex: '#8B5CF6', name: 'Violet' },
      { hex: '#E2E8F0', name: 'Ice Clear' },
    ],
  },
  {
    key: 'visualOceanColor',
    label: 'Ocean Color',
    swatches: [
      { hex: '#35AEE0', name: 'Coastal Blue' },
      { hex: '#58B2D7', name: 'Reference Surf' },
      { hex: '#14B8A6', name: 'Tropical Teal' },
      { hex: '#2563EB', name: 'Deep Azure' },
      { hex: '#06B6D4', name: 'Lagoon' },
      { hex: '#38BDF8', name: 'Bright Surf' },
      { hex: '#6366F1', name: 'Twilight' },
    ],
  },
  {
    key: 'visualSkyColor',
    label: 'Sky Color',
    swatches: [
      { hex: '#9CD0F5', name: 'Bright Day' },
      { hex: '#D0D6DB', name: 'Reference Mist' },
      { hex: '#BAE6FD', name: 'Crisp Pale' },
      { hex: '#60A5FA', name: 'Clear Blue' },
      { hex: '#F4BA8E', name: 'Golden Sunset' },
      { hex: '#FDE68A', name: 'Warm Dawn' },
      { hex: '#DDD6FE', name: 'Pastel Lavender' },
    ],
  },
];

interface VisualSliderDef {
  key:
    | 'visualExposure'
    | 'visualSunIntensity'
    | 'visualAmbientIntensity'
    | 'visualReflection'
    | 'visualCarMetalness'
    | 'visualCarRoughness'
    | 'visualCarClearcoat'
    | 'visualTrackOpacity'
    | 'visualBloom';
  label: string;
  hint: string;
  min: number;
  max: number;
  step: number;
  compactVisible?: boolean;
  format: (v: number) => string;
}

const VISUAL_SLIDERS: VisualSliderDef[] = [
  {
    key: 'visualExposure',
    label: 'Brightness',
    hint: 'Overall scene brightness & tone exposure',
    min: 0.7,
    max: 1.8,
    step: 0.02,
    compactVisible: true,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'visualSunIntensity',
    label: 'Sunlight',
    hint: 'Direct key sun strength across cars and track',
    min: 0.6,
    max: 3.2,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'visualAmbientIntensity',
    label: 'Sky & Shadow Fill',
    hint: 'Lifts shadows and brightens shaded sides of cars',
    min: 0.5,
    max: 2.2,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'visualReflection',
    label: 'Reflections',
    hint: 'Environment sheen on car paint, track, and ocean',
    min: 0.0,
    max: 1.5,
    step: 0.05,
    compactVisible: true,
    format: (v) => (v <= 0.01 ? 'Off' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'visualCarMetalness',
    label: 'Car Paint Metallic',
    hint: 'Low = bright enamel toy colors, high = chrome/spectraflame',
    min: 0.0,
    max: 0.85,
    step: 0.02,
    compactVisible: true,
    format: (v) => (v <= 0.02 ? 'Enamel (0%)' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'visualCarRoughness',
    label: 'Car Matte / Gloss',
    hint: 'Lower = sharper highlights, higher = soft satin/matte',
    min: 0.12,
    max: 0.85,
    step: 0.02,
    format: (v) =>
      v < 0.28
        ? `Gloss (${Math.round(v * 100)}%)`
        : v > 0.52
          ? `Matte (${Math.round(v * 100)}%)`
          : `Satin (${Math.round(v * 100)}%)`,
  },
  {
    key: 'visualCarClearcoat',
    label: 'Clearcoat Sheen',
    hint: 'Top lacquer reflection layer on die-cast bodies',
    min: 0.0,
    max: 1.0,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'visualTrackOpacity',
    label: 'Clear Track Opacity',
    hint: 'See-through tint density when Clear Plastic Track is on',
    min: 0.15,
    max: 0.85,
    step: 0.02,
    compactVisible: true,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'visualBloom',
    label: 'Glow / Bloom',
    hint: 'Soft highlight halo around bright sunlit accents',
    min: 0.0,
    max: 0.6,
    step: 0.02,
    compactVisible: true,
    format: (v) => (v <= 0.005 ? 'Off' : `${Math.round(v * 100)}%`),
  },
];

const COLOR_PICKER_DEBOUNCE_MS = 120;

type ColorKey = ColorRowDef['key'];

interface VisualsControlProps {
  values: PhysicsConfig;
  defaultValues?: PhysicsConfig;
  onChange: (patch: VisualsPatch) => void;
  compact?: boolean;
  showQuickPresets?: boolean;
}

export function VisualsControl({
  values,
  defaultValues = DEFAULT_PHYSICS_CONFIG,
  onChange,
  compact = false,
  showQuickPresets = false,
}: VisualsControlProps) {
  const sliders = compact ? VISUAL_SLIDERS.filter((s) => s.compactVisible) : VISUAL_SLIDERS;
  const isDefault = physicsSectionEquals(values, defaultValues, 'visuals');

  const [previewColors, setPreviewColors] = useState<Partial<Record<ColorKey, string>>>({});
  const colorTimersRef = useRef<Partial<Record<ColorKey, ReturnType<typeof setTimeout>>>>({});
  const pendingColorsRef = useRef<Partial<Record<ColorKey, string>>>({});
  const onChangeRef = useRef(onChange);
  onChangeRef.current = onChange;

  const clearPendingColors = () => {
    for (const timer of Object.values(colorTimersRef.current)) {
      if (timer !== undefined) {
        clearTimeout(timer);
      }
    }
    colorTimersRef.current = {};
    pendingColorsRef.current = {};
  };

  useEffect(() => clearPendingColors, []);

  const clearPreviewKey = (key: ColorKey) => {
    setPreviewColors((prev) => {
      if (!(key in prev)) return prev;
      const next = { ...prev };
      delete next[key];
      return next;
    });
  };

  const flushColor = (key: ColorKey) => {
    const timer = colorTimersRef.current[key];
    if (timer !== undefined) {
      clearTimeout(timer);
      delete colorTimersRef.current[key];
    }
    const pendingHex = pendingColorsRef.current[key];
    if (pendingHex !== undefined) {
      delete pendingColorsRef.current[key];
      clearPreviewKey(key);
      onChangeRef.current({ [key]: pendingHex });
    }
  };

  const scheduleColorChange = (key: ColorKey, rawHex: string) => {
    const hex = rawHex.toUpperCase();
    pendingColorsRef.current[key] = hex;
    setPreviewColors((prev) => (prev[key] === hex ? prev : { ...prev, [key]: hex }));
    const existing = colorTimersRef.current[key];
    if (existing !== undefined) {
      clearTimeout(existing);
    }
    colorTimersRef.current[key] = setTimeout(() => {
      flushColor(key);
    }, COLOR_PICKER_DEBOUNCE_MS);
  };

  const applyColorImmediate = (key: ColorKey, rawHex: string) => {
    const hex = rawHex.toUpperCase();
    const existing = colorTimersRef.current[key];
    if (existing !== undefined) {
      clearTimeout(existing);
      delete colorTimersRef.current[key];
    }
    delete pendingColorsRef.current[key];
    clearPreviewKey(key);
    onChangeRef.current({ [key]: hex });
  };

  const handleReset = () => {
    clearPendingColors();
    setPreviewColors({});
    onChange({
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
    });
  };

  return (
    <div className={compact ? 'space-y-3' : 'space-y-3.5'}>
      {showQuickPresets && (
        <div className="space-y-2 pb-2.5 border-b border-slate-700/80">
          <div className="flex items-center justify-between">
            <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
              Visual Themes
            </span>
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
          <div className="grid grid-cols-2 gap-1.5">
            {BUILTIN_SECTION_PRESETS.visuals.map((preset) => {
              const merged = mergePhysicsSections(values, preset.values, ['visuals']);
              const active = physicsSectionEquals(values, merged, 'visuals');
              return (
                <button
                  key={preset.id}
                  type="button"
                  onClick={() => {
                    clearPendingColors();
                    setPreviewColors({});
                    onChange(preset.values as VisualsPatch);
                  }}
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
      )}

      {/* Scene Colors */}
      <div className="space-y-2.5">
        <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
          Scene Colors
        </div>
        {COLOR_ROWS.map((row) => {
          const currentHex = (previewColors[row.key] ?? values[row.key]).toUpperCase();
          return (
            <div key={row.key} className="space-y-1.5">
              <div className="flex items-center justify-between gap-2">
                <span className="text-xs font-semibold text-slate-100">{row.label}</span>
                <label className="flex items-center gap-1.5 cursor-pointer">
                  <span className="text-[10px] font-telemetry font-semibold text-slate-300 uppercase">
                    {currentHex}
                  </span>
                  <input
                    type="color"
                    aria-label={`${row.label} custom picker`}
                    value={currentHex}
                    onChange={(e) => scheduleColorChange(row.key, e.target.value)}
                    onBlur={() => flushColor(row.key)}
                    className="w-6 h-5 rounded border border-slate-600 bg-transparent cursor-pointer p-0"
                  />
                </label>
              </div>
              <div className="flex flex-wrap items-center gap-1.5">
                {row.swatches.map((sw) => {
                  const selected = currentHex === sw.hex.toUpperCase();
                  return (
                    <button
                      key={sw.hex}
                      type="button"
                      title={`${sw.name} (${sw.hex})`}
                      aria-label={`${row.label}: ${sw.name}`}
                      onClick={() => applyColorImmediate(row.key, sw.hex)}
                      className={`w-6 h-6 rounded-md border-2 transition-transform cursor-pointer ${
                        selected
                          ? 'border-white scale-110 shadow-md'
                          : 'border-slate-700 hover:border-slate-400'
                      }`}
                      style={{ backgroundColor: sw.hex }}
                    />
                  );
                })}
              </div>
            </div>
          );
        })}
      </div>

      {/* Lighting, Reflections & Materials */}
      <div className="pt-2.5 border-t border-slate-700/80 space-y-3">
        <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
          Lighting, Reflections & Finish
        </div>
        {sliders.map((s) => {
          const val = values[s.key];
          return (
            <div key={s.key}>
              <div className="flex items-baseline justify-between gap-2 mb-0.5">
                <label
                  htmlFor={`vis-${s.key}-${compact ? 'c' : 'f'}`}
                  className="text-xs font-semibold text-slate-100 tracking-wide"
                >
                  {s.label}
                </label>
                <span className="text-xs font-telemetry font-bold text-[#FACC15]">
                  {s.format(val)}
                </span>
              </div>
              <input
                id={`vis-${s.key}-${compact ? 'c' : 'f'}`}
                type="range"
                min={s.min}
                max={s.max}
                step={s.step}
                value={val}
                onChange={(e) => onChange({ [s.key]: Number(e.target.value) })}
                className="sim-slider w-full cursor-pointer"
              />
              {!compact && <div className="text-[10px] text-slate-400 leading-tight mt-0.5">{s.hint}</div>}
            </div>
          );
        })}
      </div>
    </div>
  );
}
