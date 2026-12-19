import { Dices } from 'lucide-react';
import {
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  ENDLESS_FINISH_TYPE_ID,
  SCENE_CATALOG,
  getFinishTypeMeta,
  getLocationMeta,
  getRaceTypeMeta,
  resolveFinishBinding,
} from '../../storage';
import type { FinishTier, FinishTypeMeta, ShowPreset } from '../../types';

interface SceneComposerSectionProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
}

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

function formatTopologyLabel(topology: string): string {
  if (topology === 'closed-circuit') return 'Closed circuit';
  if (topology === 'either') return 'Open or circuit';
  return 'Open-ended';
}

function resolveCurrentLocationId(show: ShowPreset): string {
  return show.locationId ?? DEFAULT_LOCATION_ID;
}

function resolveCurrentRaceTypeId(show: ShowPreset): string {
  return show.raceTypeId ?? show.runMode ?? show.startMode ?? DEFAULT_RACE_TYPE_ID;
}

function resolveCurrentFinishTypeId(show: ShowPreset): string {
  if (show.finishTypeId) return show.finishTypeId;
  if (show.finishMode) return show.finishMode;
  return show.trackStyleId === 'endless-no-finish'
    ? ENDLESS_FINISH_TYPE_ID
    : DEFAULT_FINISH_TYPE_ID;
}

function rollDistinctIndex(length: number, currentIndex: number): number {
  if (length <= 1) return 0;
  const candidate = Math.floor(Math.random() * length);
  if (candidate !== currentIndex) return candidate;
  return (candidate + 1) % length;
}

export function SceneComposerSection({
  activeShow,
  onChangeShow,
}: SceneComposerSectionProps) {
  const currentLocationId = resolveCurrentLocationId(activeShow);
  const currentRaceTypeId = resolveCurrentRaceTypeId(activeShow);
  const currentFinishTypeId = resolveCurrentFinishTypeId(activeShow);

  const locationMeta = getLocationMeta(currentLocationId);
  const raceMeta = getRaceTypeMeta(currentRaceTypeId);
  const finishMeta = getFinishTypeMeta(currentFinishTypeId);
  const binding = resolveFinishBinding(currentLocationId, currentFinishTypeId);

  const selectLocation = (locationId: string) => {
    onChangeShow((prev) => ({
      ...prev,
      locationId,
    }));
  };

  const selectRaceType = (raceTypeId: string) => {
    const meta = getRaceTypeMeta(raceTypeId);
    onChangeShow((prev) => ({
      ...prev,
      raceTypeId,
      runMode: raceTypeId,
      startMode: raceTypeId === 'show' ? 'show' : 'race',
      ruleConfig: meta ? { ...meta.defaultRuleConfig } : {},
    }));
  };

  const selectFinishType = (finishTypeId: string) => {
    const meta = getFinishTypeMeta(finishTypeId);
    onChangeShow((prev) => {
      const nextTrackStyle =
        finishTypeId === ENDLESS_FINISH_TYPE_ID
          ? 'endless-no-finish'
          : prev.trackStyleId === 'endless-no-finish'
            ? 'anything'
            : prev.trackStyleId;
      return {
        ...prev,
        finishTypeId,
        finishMode: finishTypeId,
        trackStyleId: nextTrackStyle,
        finishConfig: meta ? { ...meta.defaultFinishConfig } : {},
      };
    });
  };

  const handleMixScene = () => {
    const locations = SCENE_CATALOG.locations;
    const raceTypes = SCENE_CATALOG.raceTypes;
    const nonEndlessFinishes = SCENE_CATALOG.finishTypes.filter(
      (ft) => ft.id !== ENDLESS_FINISH_TYPE_ID,
    );
    const finishPool =
      nonEndlessFinishes.length > 0 ? nonEndlessFinishes : SCENE_CATALOG.finishTypes;

    const locIdx = locations.findIndex((l) => l.id === currentLocationId);
    const raceIdx = raceTypes.findIndex((r) => r.id === currentRaceTypeId);
    const finIdx = finishPool.findIndex((f) => f.id === currentFinishTypeId);

    const nextLoc = locations[rollDistinctIndex(locations.length, locIdx)] ?? locations[0];
    const nextRace = raceTypes[Math.floor(Math.random() * raceTypes.length)] ?? raceTypes[0];
    const nextFin =
      finishPool[rollDistinctIndex(finishPool.length, finIdx)] ?? finishPool[0];

    // If the random pick landed on the exact same tuple, advance finish or race type
    const finalRace =
      nextLoc?.id === currentLocationId &&
      nextRace?.id === currentRaceTypeId &&
      nextFin?.id === currentFinishTypeId &&
      raceTypes.length > 1
        ? raceTypes[rollDistinctIndex(raceTypes.length, raceIdx)]
        : nextRace;

    onChangeShow((prev) => {
      const nextFinishId = nextFin?.id ?? DEFAULT_FINISH_TYPE_ID;
      const nextRaceId = finalRace?.id ?? DEFAULT_RACE_TYPE_ID;
      const nextTrackStyle =
        nextFinishId === ENDLESS_FINISH_TYPE_ID
          ? 'endless-no-finish'
          : prev.trackStyleId === 'endless-no-finish'
            ? 'anything'
            : prev.trackStyleId;
      return {
        ...prev,
        locationId: nextLoc?.id ?? DEFAULT_LOCATION_ID,
        raceTypeId: nextRaceId,
        runMode: nextRaceId,
        startMode: nextRaceId === 'show' ? 'show' : 'race',
        finishTypeId: nextFinishId,
        finishMode: nextFinishId,
        trackStyleId: nextTrackStyle,
        ruleConfig: finalRace ? { ...finalRace.defaultRuleConfig } : {},
        finishConfig: nextFin ? { ...nextFin.defaultFinishConfig } : {},
      };
    });
  };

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

  const staggeredSoloEnabled = Boolean(
    activeShow.ruleConfig?.staggeredSolo ??
      raceMeta?.defaultRuleConfig?.staggeredSolo ??
      true,
  );

  return (
    <section
      data-testid="studio-scene-composer"
      className="space-y-3 pb-3.5 border-b border-slate-700/80"
    >
      <div className="flex items-center justify-between gap-2">
        <div className="min-w-0">
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Scene Composer
          </div>
          <div
            data-testid="studio-scene-summary"
            className="text-[11px] text-slate-300 truncate mt-0.5"
          >
            {locationMeta?.name ?? currentLocationId} · {raceMeta?.name ?? currentRaceTypeId} ·{' '}
            {finishMeta?.name ?? currentFinishTypeId}
          </div>
        </div>
        <button
          type="button"
          data-testid="studio-mix-scene"
          onClick={handleMixScene}
          className="min-h-[36px] px-2.5 rounded-lg bg-[#FF5A0A]/20 hover:bg-[#FF5A0A]/30 border border-[#FF5A0A]/70 text-[11px] font-display font-bold text-[#FF9B6A] hover:text-white inline-flex items-center gap-1.5 whitespace-nowrap shrink-0 cursor-pointer transition-colors"
        >
          <Dices className="w-3.5 h-3.5 shrink-0" />
          <span>Mix Scene</span>
        </button>
      </div>

      {/* Location Picker */}
      <div className="space-y-1.5">
        <div className="flex items-baseline justify-between gap-2 text-[11px]">
          <span className="font-semibold text-slate-300">Location</span>
          {locationMeta && (
            <span className="text-[10px] text-slate-400 capitalize">
              {locationMeta.category} world
            </span>
          )}
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {SCENE_CATALOG.locations.map((loc) => {
            const active = currentLocationId === loc.id;
            return (
              <button
                key={loc.id}
                type="button"
                data-testid={`studio-location-${loc.id}`}
                aria-pressed={active}
                onClick={() => selectLocation(loc.id)}
                className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate transition-colors ${
                  active
                    ? 'bg-sky-600/30 border-sky-400 text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {loc.name}
              </button>
            );
          })}
        </div>
      </div>

      {/* Race Type Picker */}
      <div className="space-y-1.5">
        <div className="flex items-baseline justify-between gap-2 text-[11px]">
          <span className="font-semibold text-slate-300">Race Type</span>
          {raceMeta && (
            <span className="text-[10px] text-slate-400">
              {formatTopologyLabel(raceMeta.topology)}
              {raceMeta.supportsManualDrive ? ' · Drive ready' : ''}
            </span>
          )}
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {SCENE_CATALOG.raceTypes.map((rt) => {
            const active = currentRaceTypeId === rt.id;
            return (
              <button
                key={rt.id}
                type="button"
                data-testid={`studio-race-type-${rt.id}`}
                aria-pressed={active}
                onClick={() => selectRaceType(rt.id)}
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

      {/* Finish Type Picker (grouped by Natural / Assisted / Scripted) */}
      <div className="space-y-2">
        <div className="flex items-baseline justify-between gap-2 text-[11px]">
          <span className="font-semibold text-slate-300">Finish Type</span>
          <span
            data-testid="studio-finish-binding"
            className={`text-[10px] font-medium truncate ${
              binding === 'native'
                ? 'text-emerald-300'
                : binding === 'adaptive'
                  ? 'text-amber-300'
                  : 'text-slate-400'
            }`}
          >
            {bindingReadout}
          </span>
        </div>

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
                      onClick={() => selectFinishType(ft.id)}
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
    </section>
  );
}
