import { FLEET_PRESETS } from '../../entities';
import {
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  getAllowedFinishIds,
  getAllowedTrackStyleIds,
  resolvePresetEnvelope,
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

  const locations = SCENE_CATALOG.stages;
  const raceTypes = SCENE_CATALOG.events;

  const locIdx = locations.findIndex((loc) => loc.id === currentLocationId);
  const raceIdx = raceTypes.findIndex((rt) => rt.id === currentRaceTypeId);
  const fleetIdx = FLEET_PRESETS.findIndex((fleet) => fleet.id === prev.fleetId);

  const nextLoc = locations[rollDistinctIndex(locations.length, locIdx, rng)] ?? locations[0];
  const nextRace = raceTypes[rollDistinctIndex(raceTypes.length, raceIdx, rng)] ?? raceTypes[0];

  const allowedFinishIds = getAllowedFinishIds(nextRace, SCENE_CATALOG);
  const finishPool = SCENE_CATALOG.finishes.filter((ft) => allowedFinishIds.includes(ft.id));
  const finIdx = finishPool.findIndex((ft) => ft.id === currentFinishTypeId);
  const nextFin =
    finishPool[rollDistinctIndex(finishPool.length, finIdx, rng)] ??
    finishPool[0] ??
    SCENE_CATALOG.finishes[0];

  const allowedStyleIds = getAllowedTrackStyleIds(nextRace, SCENE_CATALOG);
  const styleIdx = allowedStyleIds.indexOf(prev.trackStyleId);
  const nextStyleId =
    allowedStyleIds.length > 0
      ? allowedStyleIds[rollDistinctIndex(allowedStyleIds.length, styleIdx, rng)]
      : 'mixed';

  const nextFleet =
    FLEET_PRESETS[rollDistinctIndex(FLEET_PRESETS.length, fleetIdx, rng)] ?? FLEET_PRESETS[0];

  const nextRaceId = nextRace?.id ?? DEFAULT_RACE_TYPE_ID;
  const draft: ShowPreset = {
    ...prev,
    locationId: nextLoc?.id ?? DEFAULT_LOCATION_ID,
    raceTypeId: nextRaceId,
    runMode: nextRaceId,
    startMode: nextRaceId === 'show' ? 'show' : 'race',
    finishTypeId: nextFin?.id ?? nextRace?.envelope.defaultFinish ?? 'water-splash',
    finishMode: nextFin?.id ?? nextRace?.envelope.defaultFinish ?? 'water-splash',
    trackStyleId: nextStyleId,
    fleetId: nextFleet?.id ?? prev.fleetId,
    ruleConfig: nextRace ? { ...nextRace.defaultRuleConfig } : {},
    finishConfig: nextFin ? { ...nextFin.defaultFinishConfig } : {},
  };

  const resolved = resolvePresetEnvelope(draft, SCENE_CATALOG);
  return {
    ...draft,
    finishTypeId: resolved.finishId,
    finishMode: resolved.finishId,
    trackStyleId: resolved.trackStyleId,
    carCount: resolved.carCount,
    customTrack: {
      ...draft.customTrack,
      lengthMeters: resolved.lengthMeters,
      elevationProfile:
        draft.customTrack.elevationProfile && draft.customTrack.elevationProfile !== 'any'
          ? resolved.elevation
          : 'any',
    },
    physics: {
      ...draft.physics,
      trackLanes: resolved.trackLanes,
    },
  };
}
