import { getRaceTypeMeta, SCENE_CATALOG } from '../../storage';
import type { ShowPreset } from '../../types';
import { applyRaceTypeSelection, resolveCurrentRaceTypeId } from './scenePickerHelpers';

function formatTopologyLabel(topology: string): string {
  if (topology === 'closed-circuit') return 'Closed circuit';
  if (topology === 'either') return 'Open or circuit';
  return 'Open-ended';
}

interface RaceTypePickerProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  showHeader?: boolean;
}

export function RaceTypePicker({
  activeShow,
  onChangeShow,
  showHeader = true,
}: RaceTypePickerProps) {
  const currentRaceTypeId = resolveCurrentRaceTypeId(activeShow);
  const raceMeta = getRaceTypeMeta(currentRaceTypeId);

  const toggleStaggeredSolo = () => {
    onChangeShow((prev) => {
      const currentVal = Boolean(prev.ruleConfig?.staggeredSolo ?? true);
      return {
        ...prev,
        ruleConfig: {
          ...(prev.ruleConfig ?? {}),
          staggeredSolo: !currentVal,
        },
      };
    });
  };

  const staggeredSoloEnabled = Boolean(
    activeShow.ruleConfig?.staggeredSolo ??
      raceMeta?.defaultRuleConfig?.staggeredSolo ??
      true,
  );

  const metaReadout = raceMeta
    ? `${formatTopologyLabel(raceMeta.topology)}${raceMeta.supportsManualDrive ? ' · Drive ready' : ''}`
    : null;

  return (
    <div className="space-y-1.5">
      {showHeader ? (
        <div className="flex items-baseline justify-between gap-2 text-[11px]">
          <span className="font-semibold text-slate-300">Event Type</span>
          {metaReadout && <span className="text-[10px] text-slate-400">{metaReadout}</span>}
        </div>
      ) : (
        metaReadout && <div className="text-[10px] text-slate-400">{metaReadout}</div>
      )}

      <div className="grid grid-cols-2 gap-1.5">
        {SCENE_CATALOG.raceTypes.map((rt) => {
          const active = currentRaceTypeId === rt.id;
          return (
            <button
              key={rt.id}
              type="button"
              data-testid={`studio-race-type-${rt.id}`}
              aria-pressed={active}
              onClick={() => onChangeShow((prev) => applyRaceTypeSelection(prev, rt.id))}
              className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate transition-colors ${
                active
                  ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              {rt.name}
            </button>
          );
        })}
      </div>

      {/* Dynamic ruleConfig option when Show mode is selected */}
      {currentRaceTypeId === 'show' && (
        <div className="flex items-center justify-between gap-2 rounded-lg bg-slate-800/60 border border-slate-700/80 px-2.5 py-1.5">
          <span className="text-[11px] text-slate-300">Staggered Solo Launches</span>
          <button
            type="button"
            role="switch"
            data-testid="studio-rule-staggered-solo"
            aria-checked={staggeredSoloEnabled}
            onClick={toggleStaggeredSolo}
            className={`min-w-[54px] min-h-[28px] rounded-md px-2 text-[11px] font-display font-bold border cursor-pointer transition-colors ${
              staggeredSoloEnabled
                ? 'bg-emerald-600 border-emerald-400 text-white'
                : 'bg-slate-900 border-slate-600 text-slate-400'
            }`}
          >
            {staggeredSoloEnabled ? 'ON' : 'OFF'}
          </button>
        </div>
      )}
    </div>
  );
}
