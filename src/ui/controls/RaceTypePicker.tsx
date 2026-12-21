import { getRaceTypeMeta, SCENE_CATALOG } from '../../storage';
import type { ShowPreset } from '../../types';
import { applyRaceTypeSelection, resolveCurrentRaceTypeId } from './scenePickerHelpers';

function formatTopologyLabel(topology: string): string {
  if (topology === 'circuit' || topology === 'closed-circuit') return 'Closed circuit';
  if (topology === 'endless') return 'Infinite stream';
  if (topology === 'either') return 'Open or circuit';
  return 'Point-to-point';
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
        {SCENE_CATALOG.events.map((rt) => {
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

      {/* Dynamic ruleConfig tunables from v4 catalog (e.g., Laps stepper for circuit) */}
      {raceMeta?.tunables && raceMeta.tunables.length > 0 && (
        <div className="space-y-1.5">
          {raceMeta.tunables.map((tunable) => {
            if (tunable.type !== 'int') return null;
            const rawVal = Number(
              activeShow.ruleConfig?.[tunable.key] ??
                raceMeta.defaultRuleConfig?.[tunable.key] ??
                tunable.default,
            );
            const minV = tunable.min ?? 1;
            const maxV = tunable.max ?? 10;
            const fallback = Number.isFinite(Number(tunable.default)) ? Number(tunable.default) : minV;
            const val = Math.max(minV, Math.min(maxV, Math.round(Number.isFinite(rawVal) ? rawVal : fallback)));
            const setVal = (next: number) => {
              const clamped = Math.max(minV, Math.min(maxV, Math.round(next)));
              onChangeShow((prev) => ({
                ...prev,
                ruleConfig: {
                  ...(prev.ruleConfig ?? {}),
                  [tunable.key]: clamped,
                },
              }));
            };
            return (
              <div
                key={tunable.key}
                className="flex items-center justify-between gap-2 rounded-lg bg-slate-800/60 border border-slate-700/80 px-2.5 py-1.5"
              >
                <span className="text-[11px] text-slate-300">{tunable.label}</span>
                <div className="flex items-center gap-1.5">
                  <button
                    type="button"
                    aria-label={`Decrease ${tunable.label}`}
                    data-testid={`studio-rule-${tunable.key}-dec`}
                    disabled={val <= minV}
                    onClick={() => setVal(val - 1)}
                    className="min-w-[30px] min-h-[30px] rounded-md bg-slate-900 border border-slate-600 text-slate-100 text-sm font-bold disabled:opacity-40 cursor-pointer"
                  >
                    −
                  </button>
                  <span
                    data-testid={`studio-rule-${tunable.key}-value`}
                    className="min-w-[24px] text-center font-telemetry font-bold text-xs text-white"
                  >
                    {val}
                  </span>
                  <button
                    type="button"
                    aria-label={`Increase ${tunable.label}`}
                    data-testid={`studio-rule-${tunable.key}-inc`}
                    disabled={val >= maxV}
                    onClick={() => setVal(val + 1)}
                    className="min-w-[30px] min-h-[30px] rounded-md bg-slate-900 border border-slate-600 text-slate-100 text-sm font-bold disabled:opacity-40 cursor-pointer"
                  >
                    +
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}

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
