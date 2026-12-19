import {
  getFinishTypeMeta,
  getLocationMeta,
  resolveFinishBinding,
  SCENE_CATALOG,
} from '../../storage';
import type { FinishTier, FinishTypeMeta, ShowPreset } from '../../types';
import {
  applyFinishTypeSelection,
  resolveCurrentFinishTypeId,
  resolveCurrentLocationId,
} from './scenePickerHelpers';

const FINISH_TIER_ORDER: ReadonlyArray<{ tier: FinishTier; label: string }> = [
  { tier: 'natural', label: 'Natural' },
  { tier: 'assisted', label: 'Assisted' },
  { tier: 'scripted', label: 'Scripted' },
];

const ADAPTIVE_RIG_LABELS: Record<string, string> = {
  'water-canister': 'Water Canister',
  'photoshoot-pad': 'Photoshoot Pad',
  'shelf-slot': 'Collector Shelf',
};

function formatAdaptiveRigLabel(rigId: string | null | undefined): string {
  if (!rigId) return 'Adaptive Rig';
  return ADAPTIVE_RIG_LABELS[rigId] ?? rigId;
}

interface FinishTypePickerProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  showHeader?: boolean;
}

export function FinishTypePicker({
  activeShow,
  onChangeShow,
  showHeader = true,
}: FinishTypePickerProps) {
  const currentLocationId = resolveCurrentLocationId(activeShow);
  const currentFinishTypeId = resolveCurrentFinishTypeId(activeShow);

  const locationMeta = getLocationMeta(currentLocationId);
  const finishMeta = getFinishTypeMeta(currentFinishTypeId);
  const binding = resolveFinishBinding(currentLocationId, currentFinishTypeId);

  const finishesByTier: Array<{ tier: FinishTier; label: string; items: FinishTypeMeta[] }> =
    FINISH_TIER_ORDER.map(({ tier, label }) => ({
      tier,
      label,
      items: SCENE_CATALOG.finishTypes.filter((ft) => ft.tier === tier),
    })).filter((group) => group.items.length > 0);

  const bindingReadout =
    binding === 'native'
      ? `Seamless match · Native ${locationMeta?.name ?? currentLocationId}`
      : binding === 'adaptive'
        ? `Adaptive rig · ${formatAdaptiveRigLabel(finishMeta?.adaptiveRigId)}`
        : 'Open run · Continuous loop';

  const bindingColorClass =
    binding === 'native'
      ? 'text-emerald-300'
      : binding === 'adaptive'
        ? 'text-amber-300'
        : 'text-slate-400';

  return (
    <div className="space-y-2">
      {showHeader ? (
        <div className="flex items-baseline justify-between gap-2 text-[11px]">
          <span className="font-semibold text-slate-300">Finish Type</span>
          <span
            data-testid="studio-finish-binding"
            className={`text-[10px] font-medium truncate ${bindingColorClass}`}
          >
            {bindingReadout}
          </span>
        </div>
      ) : (
        <div
          data-testid="studio-finish-binding"
          className={`text-[10px] font-medium truncate ${bindingColorClass}`}
        >
          {bindingReadout}
        </div>
      )}

      <div className="space-y-2">
        {finishesByTier.map((group) => (
          <div key={group.tier} className="space-y-1">
            <div className="text-[10px] font-display font-semibold uppercase tracking-wider text-slate-500">
              {group.label}
            </div>
            <div className="grid grid-cols-2 gap-1.5">
              {group.items.map((ft) => {
                const active = currentFinishTypeId === ft.id;
                return (
                  <button
                    key={ft.id}
                    type="button"
                    data-testid={`studio-finish-type-${ft.id}`}
                    aria-pressed={active}
                    onClick={() => onChangeShow((prev) => applyFinishTypeSelection(prev, ft.id))}
                    className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate transition-colors ${
                      active
                        ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                        : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                    }`}
                  >
                    {ft.name}
                  </button>
                );
              })}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
