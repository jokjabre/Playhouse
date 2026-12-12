import { RotateCcw } from 'lucide-react';
import { DEFAULT_PHYSICS_CONFIG } from '../sim/carPhysics';

export interface CameraAxesValues {
  cameraSide: number;
  cameraHeight: number;
  cameraBack: number;
}

interface CameraAnglePreset {
  id: string;
  label: string;
  axes: CameraAxesValues;
}

export const CAMERA_ANGLE_PRESETS: CameraAnglePreset[] = [
  {
    id: 'three-quarter',
    label: '3/4 TV',
    axes: {
      cameraSide: DEFAULT_PHYSICS_CONFIG.cameraSide,
      cameraHeight: DEFAULT_PHYSICS_CONFIG.cameraHeight,
      cameraBack: DEFAULT_PHYSICS_CONFIG.cameraBack,
    },
  },
  {
    id: 'center-high',
    label: 'Center High',
    axes: { cameraSide: 0.0, cameraHeight: 9.5, cameraBack: 7.5 },
  },
  {
    id: 'low-close',
    label: 'Low Close',
    axes: { cameraSide: 3.0, cameraHeight: 3.5, cameraBack: 4.5 },
  },
  {
    id: 'side-pan',
    label: 'Side Pan',
    axes: { cameraSide: 10.5, cameraHeight: 6.0, cameraBack: 0.0 },
  },
  {
    id: 'front-hero',
    label: 'Front Hero',
    axes: { cameraSide: 5.5, cameraHeight: 5.5, cameraBack: -8.5 },
  },
];

function formatSide(v: number): string {
  if (Math.abs(v) < 0.05) return 'Center (0m)';
  return v > 0 ? `Right ${v.toFixed(1)}m` : `Left ${Math.abs(v).toFixed(1)}m`;
}

function formatHeight(v: number): string {
  return `${v.toFixed(1)}m`;
}

function formatBack(v: number): string {
  if (Math.abs(v) < 0.05) return 'Side-On (0m)';
  return v > 0 ? `Back ${v.toFixed(1)}m` : `Front ${Math.abs(v).toFixed(1)}m`;
}

interface CameraAxesControlProps {
  values: CameraAxesValues;
  defaultValues?: CameraAxesValues;
  onChange: (next: Partial<CameraAxesValues>) => void;
  compact?: boolean;
  showQuickAngles?: boolean;
}

export function CameraAxesControl({
  values,
  defaultValues = DEFAULT_PHYSICS_CONFIG,
  onChange,
  compact = false,
  showQuickAngles = true,
}: CameraAxesControlProps) {
  const isDefault =
    Math.abs(values.cameraSide - defaultValues.cameraSide) < 0.05 &&
    Math.abs(values.cameraHeight - defaultValues.cameraHeight) < 0.05 &&
    Math.abs(values.cameraBack - defaultValues.cameraBack) < 0.05;

  const sliders = [
    {
      key: 'cameraSide' as const,
      axis: 'X',
      axisClass: 'bg-sky-500/20 text-sky-300 border-sky-400/40',
      label: 'Side (Left / Right)',
      hint: 'Negative = left side, 0 = centered, positive = right side',
      min: -18,
      max: 18,
      step: 0.5,
      value: values.cameraSide,
      readout: formatSide(values.cameraSide),
    },
    {
      key: 'cameraHeight' as const,
      axis: 'Y',
      axisClass: 'bg-emerald-500/20 text-emerald-300 border-emerald-400/40',
      label: 'Height (Down / Up)',
      hint: 'Elevation above the cars and track surface',
      min: 1.5,
      max: 24,
      step: 0.5,
      value: values.cameraHeight,
      readout: formatHeight(values.cameraHeight),
    },
    {
      key: 'cameraBack' as const,
      axis: 'Z',
      axisClass: 'bg-amber-500/20 text-amber-300 border-amber-400/40',
      label: 'Depth (Front / Back)',
      hint: 'Positive = behind cars, 0 = side-on, negative = in front',
      min: -16,
      max: 24,
      step: 0.5,
      value: values.cameraBack,
      readout: formatBack(values.cameraBack),
    },
  ];

  return (
    <div className={compact ? 'space-y-3' : 'space-y-3.5'}>
      {sliders.map((s) => (
        <div key={s.key} className="space-y-1">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-1.5 min-w-0">
              <span
                className={`inline-flex items-center justify-center w-5 h-5 rounded border text-[10px] font-display font-bold shrink-0 ${s.axisClass}`}
              >
                {s.axis}
              </span>
              <span className="text-xs font-semibold text-slate-100 leading-tight truncate">
                {s.label}
              </span>
            </div>
            <span className="text-xs font-telemetry font-bold text-[#FACC15] shrink-0">
              {s.readout}
            </span>
          </div>
          {!compact && <div className="text-[10px] text-slate-400 leading-tight">{s.hint}</div>}
          <input
            type="range"
            aria-label={s.label}
            min={s.min}
            max={s.max}
            step={s.step}
            value={s.value}
            onChange={(e) => onChange({ [s.key]: Number(e.target.value) })}
            className="sim-slider w-full cursor-pointer"
          />
        </div>
      ))}

      {/* Quick One-Click Angle Presets */}
      {showQuickAngles && (
        <div className="pt-2.5 border-t border-slate-700/80 space-y-2">
          <div className="flex items-center justify-between">
            <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
              Quick Angles
            </span>
            <button
              type="button"
              disabled={isDefault}
              onClick={() =>
                onChange({
                  cameraSide: defaultValues.cameraSide,
                  cameraHeight: defaultValues.cameraHeight,
                  cameraBack: defaultValues.cameraBack,
                })
              }
              className={`min-h-[36px] flex items-center gap-1 text-[11px] font-semibold px-2.5 py-1 rounded border transition-colors ${
                isDefault
                  ? 'border-slate-800 text-slate-600 cursor-default'
                  : 'border-slate-600 text-slate-200 hover:bg-slate-800 cursor-pointer'
              }`}
              title="Reset Camera X / Y / Z to Defaults"
            >
              <RotateCcw className="w-2.5 h-2.5" />
              <span>Reset</span>
            </button>
          </div>
          <div className="grid grid-cols-2 sm:grid-cols-3 gap-1.5">
            {CAMERA_ANGLE_PRESETS.map((preset) => {
              const active =
                Math.abs(values.cameraSide - preset.axes.cameraSide) < 0.15 &&
                Math.abs(values.cameraHeight - preset.axes.cameraHeight) < 0.15 &&
                Math.abs(values.cameraBack - preset.axes.cameraBack) < 0.15;
              return (
                <button
                  key={preset.id}
                  type="button"
                  onClick={() => onChange({ ...preset.axes })}
                  className={`min-h-[40px] px-2 py-1.5 rounded-md border text-[11px] font-display font-semibold cursor-pointer transition-colors whitespace-nowrap ${
                    active
                      ? 'bg-[#FF5A0A] border-[#FF7A38] text-white'
                      : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                  }`}
                >
                  {preset.label}
                </button>
              );
            })}
          </div>
        </div>
      )}
    </div>
  );
}
