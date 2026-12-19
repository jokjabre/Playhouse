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
} from '../../storage';
import type { ShowPreset } from '../../types';
import { FinishTypePicker } from '../controls/FinishTypePicker';
import { LocationPicker } from '../controls/LocationPicker';
import { RaceTypePicker } from '../controls/RaceTypePicker';
import {
  resolveCurrentFinishTypeId,
  resolveCurrentLocationId,
  resolveCurrentRaceTypeId,
} from '../controls/scenePickerHelpers';

interface SceneComposerSectionProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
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

      <LocationPicker activeShow={activeShow} onChangeShow={onChangeShow} />
      <RaceTypePicker activeShow={activeShow} onChangeShow={onChangeShow} />
      <FinishTypePicker activeShow={activeShow} onChangeShow={onChangeShow} />
    </section>
  );
}
