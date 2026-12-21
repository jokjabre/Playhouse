import {
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  ENDLESS_FINISH_TYPE_ID,
  SCENE_CATALOG,
  getFinishTypeMeta,
  getRaceTypeMeta,
  resolvePresetEnvelope,
  type TrackStyle,
} from '../../storage';
import type { ShowPreset } from '../../types';

export function resolveCurrentLocationId(show: ShowPreset): string {
  return show.locationId ?? DEFAULT_LOCATION_ID;
}

export function resolveCurrentRaceTypeId(show: ShowPreset): string {
  return show.raceTypeId ?? show.runMode ?? show.startMode ?? DEFAULT_RACE_TYPE_ID;
}

export function resolveCurrentFinishTypeId(show: ShowPreset): string {
  if (show.finishTypeId) return show.finishTypeId;
  if (show.finishMode) return show.finishMode;
  const eventId = resolveCurrentRaceTypeId(show);
  return eventId === 'endless' ? ENDLESS_FINISH_TYPE_ID : DEFAULT_FINISH_TYPE_ID;
}

export function applyRaceTypeSelection(prev: ShowPreset, raceTypeId: string): ShowPreset {
  const meta = getRaceTypeMeta(raceTypeId);
  const draft: ShowPreset = {
    ...prev,
    raceTypeId,
    runMode: raceTypeId,
    startMode: raceTypeId === 'show' ? 'show' : 'race',
    ruleConfig: meta ? { ...meta.defaultRuleConfig } : {},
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

export function applyLocationSelection(prev: ShowPreset, locationId: string): ShowPreset {
  const draft: ShowPreset = {
    ...prev,
    locationId,
  };
  const resolved = resolvePresetEnvelope(draft, SCENE_CATALOG);
  return {
    ...draft,
    finishTypeId: resolved.finishId,
    finishMode: resolved.finishId,
    customTrack: {
      ...draft.customTrack,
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

export function applyFinishTypeSelection(prev: ShowPreset, finishTypeId: string): ShowPreset {
  const draft: ShowPreset = {
    ...prev,
    finishTypeId,
    finishMode: finishTypeId,
  };
  const resolved = resolvePresetEnvelope(draft, SCENE_CATALOG);
  const meta = getFinishTypeMeta(resolved.finishId);
  return {
    ...draft,
    finishTypeId: resolved.finishId,
    finishMode: resolved.finishId,
    finishConfig: meta ? { ...meta.defaultFinishConfig } : {},
  };
}

export function applyTrackStyleSelection(prev: ShowPreset, trackStyleId: TrackStyle): ShowPreset {
  const draft: ShowPreset = { ...prev, trackStyleId };
  const resolved = resolvePresetEnvelope(draft, SCENE_CATALOG);
  return {
    ...draft,
    trackStyleId: resolved.trackStyleId,
  };
}
