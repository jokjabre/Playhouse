import { FLEET_PRESETS } from '../../entities';
import {
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  ENDLESS_FINISH_TYPE_ID,
  SCENE_CATALOG,
} from '../../storage';
import type { ShowPreset } from '../../types';
import {
  resolveCurrentFinishTypeId,
  resolveCurrentLocationId,
  resolveCurrentRaceTypeId,
} from '../controls/scenePickerHelpers';

function rollDistinctIndex(length: number, currentIndex: number, rng: () => number): number {
  if (length <= 1) return 0;
  const candidate = Math.floor(rng() * length);
  if (candidate !== currentIndex) return candidate;
  return (candidate + 1) % length;
}

export function applySurpriseMix(
  prev: ShowPreset,
  rng: () => number = Math.random,
): ShowPreset {
  const currentLocationId = resolveCurrentLocationId(prev);
  const currentRaceTypeId = resolveCurrentRaceTypeId(prev);
  const currentFinishTypeId = resolveCurrentFinishTypeId(prev);

  const locations = SCENE_CATALOG.locations;
  const raceTypes = SCENE_CATALOG.raceTypes;
  const nonEndlessFinishes = SCENE_CATALOG.finishTypes.filter(
    (ft) => ft.id !== ENDLESS_FINISH_TYPE_ID,
  );
  const finishPool =
    nonEndlessFinishes.length > 0 ? nonEndlessFinishes : SCENE_CATALOG.finishTypes;

  const locIdx = locations.findIndex((loc) => loc.id === currentLocationId);
  const raceIdx = raceTypes.findIndex((rt) => rt.id === currentRaceTypeId);
  const finIdx = finishPool.findIndex((ft) => ft.id === currentFinishTypeId);
  const fleetIdx = FLEET_PRESETS.findIndex((fleet) => fleet.id === prev.fleetId);

  const nextLoc = locations[rollDistinctIndex(locations.length, locIdx, rng)] ?? locations[0];
  const nextRace = raceTypes[Math.floor(rng() * raceTypes.length)] ?? raceTypes[0];
  const nextFin =
    finishPool[rollDistinctIndex(finishPool.length, finIdx, rng)] ?? finishPool[0];
  const nextFleet =
    FLEET_PRESETS[rollDistinctIndex(FLEET_PRESETS.length, fleetIdx, rng)] ?? FLEET_PRESETS[0];

  const unchanged =
    nextLoc?.id === currentLocationId &&
    nextRace?.id === currentRaceTypeId &&
    nextFin?.id === currentFinishTypeId &&
    nextFleet?.id === prev.fleetId;

  const finalRace =
    unchanged && raceTypes.length > 1
      ? raceTypes[rollDistinctIndex(raceTypes.length, raceIdx, rng)]
      : nextRace;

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
    fleetId: nextFleet?.id ?? prev.fleetId,
    ruleConfig: finalRace ? { ...finalRace.defaultRuleConfig } : {},
    finishConfig: nextFin ? { ...nextFin.defaultFinishConfig } : {},
  };
}
