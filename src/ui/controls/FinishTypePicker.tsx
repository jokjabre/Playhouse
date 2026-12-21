import {
  getFinishTypeMeta,
  getLocationMeta,
  getRaceTypeMeta,
  isFinishAllowed,
  resolveFinishBinding,
  SCENE_CATALOG,
} from '../../storage';
import type { ShowPreset } from '../../types';
import {
  applyFinishTypeSelection,
  resolveCurrentFinishTypeId,
  resolveCurrentLocationId,
  resolveCurrentRaceTypeId,
} from './scenePickerHelpers';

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
  const currentRaceTypeId = resolveCurrentRaceTypeId(activeShow);
  const currentFinishTypeId = resolveCurrentFinishTypeId(activeShow);

  const locationMeta = getLocationMeta(currentLocationId);
  const eventMeta = getRaceTypeMeta(currentRaceTypeId);
  const finishMeta = getFinishTypeMeta(currentFinishTypeId);
  const binding = resolveFinishBinding(currentLocationId, currentFinishTypeId);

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
    <div className="space-y-1.5">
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

      <div className="grid grid-cols-2 gap-1.5">
        {SCENE_CATALOG.finishes.map((ft) => {
          const active = currentFinishTypeId === ft.id;
          const allowed = isFinishAllowed(ft, eventMeta);
          return (
            <button
              key={ft.id}
              type="button"
              data-testid={`studio-finish-type-${ft.id}`}
              aria-pressed={active}
              title={
                allowed
                  ? ft.name
                  : `Not used by ${eventMeta?.name ?? currentRaceTypeId} — resets to default`
              }
              onClick={() => onChangeShow((prev) => applyFinishTypeSelection(prev, ft.id))}
              className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate transition-colors flex items-center justify-between gap-1.5 ${
                active
                  ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                  : allowed
                    ? 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                    : 'bg-slate-900/60 border-slate-800 text-slate-500 hover:bg-slate-800/70'
              }`}
            >
              <span className="truncate">{ft.name}</span>
              {!allowed && (
                <span className="text-[9px] uppercase tracking-wider text-amber-400/80 shrink-0">
                  Fallback
                </span>
              )}
            </button>
          );
        })}
      </div>
    </div>
  );
}
