import { RotateCcw } from 'lucide-react';
import type { CustomTrackConfig } from '../sim/types';
import { DEFAULT_CUSTOM_TRACK_CONFIG } from '../utils/storage';

interface CustomTrackSlidersProps {
  config: CustomTrackConfig;
  onChange: (next: CustomTrackConfig) => void;
  hideFinishControls?: boolean;
  compact?: boolean;
}

const ELEMENT_SLIDERS: Array<{
  key: keyof Pick<
    CustomTrackConfig,
    'slopes' | 'straights' | 'hills' | 'jumps' | 'loops' | 'turns' | 'helixes' | 'boosters'
  >;
  label: string;
}> = [
  { key: 'slopes', label: 'Slopes' },
  { key: 'straights', label: 'Straights' },
  { key: 'hills', label: 'Hills' },
  { key: 'jumps', label: 'Jumps' },
  { key: 'loops', label: 'Loops' },
  { key: 'turns', label: 'Curves' },
  { key: 'helixes', label: 'Helixes' },
  { key: 'boosters', label: 'Boosters' },
];

export function CustomTrackSliders({
  config,
  onChange,
  hideFinishControls = false,
  compact = false,
}: CustomTrackSlidersProps) {
  const updateField = <K extends keyof CustomTrackConfig>(key: K, value: CustomTrackConfig[K]) => {
    onChange({ ...config, [key]: value });
  };

  const handleZeroElements = () => {
    onChange({
      ...config,
      slopes: 0,
      straights: 0,
      hills: 0,
      jumps: 0,
      loops: 0,
      turns: 0,
      helixes: 0,
      boosters: 0,
    });
  };

  const handleResetDefaults = () => {
    onChange({ ...DEFAULT_CUSTOM_TRACK_CONFIG });
  };

  return (
    <div
      className={`rounded-md border border-sky-500/35 bg-slate-900/85 ${
        compact ? 'p-2 mt-1.5' : 'p-2.5 mt-2'
      }`}
      data-custom-track-sliders="true"
    >
      <div className="flex items-center justify-between gap-2 mb-2">
        <span className="text-[10px] font-display font-bold uppercase tracking-wider text-sky-300">
          Custom Track Elements
        </span>
        <div className="flex items-center gap-1">
          <button
            type="button"
            onClick={handleZeroElements}
            className="min-h-[36px] px-2.5 py-1 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-semibold text-slate-300 cursor-pointer"
          >
            All 0
          </button>
          <button
            type="button"
            onClick={handleResetDefaults}
            className="min-h-[36px] flex items-center gap-1 px-2.5 py-1 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-semibold text-slate-300 cursor-pointer"
            title="Reset custom sliders to balanced defaults"
          >
            <RotateCcw className="w-2.5 h-2.5" />
            <span>Reset</span>
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-x-3 gap-y-2">
        {ELEMENT_SLIDERS.map(({ key, label }) => {
          const val = config[key];
          return (
            <div key={key} className="flex flex-col">
              <div className="flex items-center justify-between text-[10px] mb-0.5">
                <label
                  htmlFor={`custom-track-${key}`}
                  className={val === 0 ? 'text-slate-500 font-medium' : 'text-slate-200 font-semibold'}
                >
                  {label}
                </label>
                <span
                  className={`font-telemetry font-bold ${
                    val === 0 ? 'text-slate-500' : 'text-[#FACC15]'
                  }`}
                >
                  {val === 0 ? 'Off' : val}
                </span>
              </div>
              <input
                id={`custom-track-${key}`}
                type="range"
                min={0}
                max={10}
                step={1}
                value={val}
                onChange={(e) => updateField(key, Number(e.target.value))}
                className="sim-slider w-full cursor-pointer"
              />
            </div>
          );
        })}
      </div>

      {!hideFinishControls && (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-x-3 gap-y-2 mt-2.5 pt-2.5 border-t border-slate-700/80">
          <div className="flex flex-col">
            <div className="flex items-center justify-between text-[10px] mb-0.5">
              <label htmlFor="custom-track-length" className="text-slate-200 font-semibold">
                Length
              </label>
              <span className="font-telemetry font-bold text-sky-300">{config.lengthMeters}m</span>
            </div>
            <input
              id="custom-track-length"
              type="range"
              min={100}
              max={650}
              step={25}
              value={config.lengthMeters}
              onChange={(e) => updateField('lengthMeters', Number(e.target.value))}
              className="sim-slider w-full cursor-pointer"
            />
          </div>

          <div className="flex flex-col">
            <div className="flex items-center justify-between text-[10px] mb-0.5">
              <label htmlFor="custom-track-ocean-jump" className="text-slate-200 font-semibold">
                Ocean Jump
              </label>
              <span
                className={`font-telemetry font-bold ${
                  config.oceanJump === 0 ? 'text-slate-400' : 'text-sky-300'
                }`}
              >
                {config.oceanJump === 0 ? 'Chute' : `Ramp ${config.oceanJump}`}
              </span>
            </div>
            <input
              id="custom-track-ocean-jump"
              type="range"
              min={0}
              max={10}
              step={1}
              value={config.oceanJump}
              onChange={(e) => updateField('oceanJump', Number(e.target.value))}
              className="sim-slider w-full cursor-pointer"
            />
          </div>
        </div>
      )}
    </div>
  );
}
