import {
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  ENDLESS_FINISH_TYPE_ID,
  getFinishTypeMeta,
  getRaceTypeMeta,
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
  return show.trackStyleId === 'endless-no-finish'
    ? ENDLESS_FINISH_TYPE_ID
    : DEFAULT_FINISH_TYPE_ID;
}

export function applyRaceTypeSelection(prev: ShowPreset, raceTypeId: string): ShowPreset {
  const meta = getRaceTypeMeta(raceTypeId);
  return {
    ...prev,
    raceTypeId,
    runMode: raceTypeId,
    startMode: raceTypeId === 'show' ? 'show' : 'race',
    ruleConfig: meta ? { ...meta.defaultRuleConfig } : {},
  };
}

export function applyFinishTypeSelection(prev: ShowPreset, finishTypeId: string): ShowPreset {
  const meta = getFinishTypeMeta(finishTypeId);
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
}

export function applyTrackStyleSelection(prev: ShowPreset, trackStyleId: TrackStyle): ShowPreset {
  const nextFinish =
    trackStyleId === 'endless-no-finish'
      ? { finishTypeId: ENDLESS_FINISH_TYPE_ID, finishMode: ENDLESS_FINISH_TYPE_ID }
      : prev.finishTypeId === ENDLESS_FINISH_TYPE_ID || prev.finishMode === ENDLESS_FINISH_TYPE_ID
        ? { finishTypeId: DEFAULT_FINISH_TYPE_ID, finishMode: DEFAULT_FINISH_TYPE_ID }
        : {};
  return { ...prev, trackStyleId, ...nextFinish };
}
