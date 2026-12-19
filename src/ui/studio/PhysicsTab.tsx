import { ArrowUp, Flame, Zap } from 'lucide-react';
import { BUILTIN_PHYSICS_PRESETS } from '../../storage';
import type { ShowPreset } from '../../types';
import {
  GRIP_SLIDERS,
  PHYSICS_SLIDERS,
  SPEED_SLIDERS,
  type SliderRowDef,
} from '../controls/physicsLab/sliderDefs';
import { SliderGroup } from './SliderGroup';

export type PackNudgeKind = 'drop' | 'rail-kick' | 'speed-pulse';

interface PhysicsTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onNudgePack?: (kind: PackNudgeKind) => void;
}

const NUDGE_ACTIONS: Array<{
  kind: PackNudgeKind;
  label: string;
  title: string;
  iconClass: string;
}> = [
  { kind: 'drop', label: 'Hop', title: 'Hop Test', iconClass: 'w-3.5 h-3.5 text-sky-300 shrink-0' },
  {
    kind: 'rail-kick',
    label: 'Bump',
    title: 'Rail Bump',
    iconClass: 'w-3.5 h-3.5 text-amber-300 shrink-0',
  },
  {
    kind: 'speed-pulse',
    label: 'Boost',
    title: 'Boost Pulse',
    iconClass: 'w-3.5 h-3.5 text-orange-400 shrink-0',
  },
];

function NudgeIcon({ kind, className }: { kind: PackNudgeKind; className: string }) {
  if (kind === 'drop') return <ArrowUp className={className} />;
  if (kind === 'rail-kick') return <Zap className={className} />;
  return <Flame className={className} />;
}

export function PhysicsTab({ activeShow, onChangeShow, onNudgePack }: PhysicsTabProps) {
  const updatePhysicsField = (key: SliderRowDef['key'], value: number) => {
    onChangeShow((prev) => ({
      ...prev,
      simSpeed: key === 'simSpeed' ? value : prev.simSpeed,
      physics: { ...prev.physics, [key]: value },
    }));
  };

  return (
    <div className="space-y-4">
      {onNudgePack && (
        <section
          data-testid="physics-nudge-bar"
          className="rounded-xl bg-slate-900/75 border border-slate-700/80 p-2.5 space-y-2"
        >
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Pack Nudge Test
          </div>
          <div className="grid grid-cols-3 gap-1.5">
            {NUDGE_ACTIONS.map((action) => (
              <button
                key={action.kind}
                type="button"
                title={action.title}
                data-testid={`nudge-${action.kind}`}
                onClick={() => onNudgePack(action.kind)}
                className="min-h-[38px] px-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer transition-colors"
              >
                <NudgeIcon kind={action.kind} className={action.iconClass} />
                <span>{action.label}</span>
              </button>
            ))}
          </div>
        </section>
      )}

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
