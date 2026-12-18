import type { PhysicsConfig } from '../../types';
import type { SliderRowDef } from '../controls/physicsLab/sliderDefs';

interface SliderGroupProps {
  title: string;
  sliders: SliderRowDef[];
  physics: PhysicsConfig;
  onChangeField: (key: SliderRowDef['key'], value: number) => void;
}

export function SliderGroup({ title, sliders, physics, onChangeField }: SliderGroupProps) {
  return (
    <div className="space-y-2.5 pt-2.5 border-t border-slate-700/80">
      <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
        {title}
      </div>
      {sliders.map((s) => {
        const val = physics[s.key];
        return (
          <div key={s.key}>
            <div className="flex items-baseline justify-between gap-2 mb-0.5">
              <label
                htmlFor={`studio-slider-${s.key}`}
                className="text-xs font-semibold text-slate-100"
              >
                {s.label}
              </label>
              <span className="text-xs font-telemetry font-bold text-[#FACC15]">
                {s.format(val)}
              </span>
            </div>
            <input
              id={`studio-slider-${s.key}`}
              type="range"
              min={s.min}
              max={s.max}
              step={s.step}
              value={val}
              onChange={(e) => onChangeField(s.key, Number(e.target.value))}
              className="sim-slider w-full cursor-pointer"
            />
            <div className="text-[10px] text-slate-400 leading-tight mt-0.5">{s.hint}</div>
          </div>
        );
      })}
    </div>
  );
}
