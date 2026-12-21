import {
  cloneShowPreset,
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  ENDLESS_FINISH_TYPE_ID,
  SCENE_CATALOG,
} from '../storage';
import type { FleetPresetId, LightingMode, ShowPreset } from '../types';

const FALLBACK_TRACK_STYLES: readonly string[] = [
  'mixed',
  'hill-jumps',
  'stunts',
  'flow',
  'twisty',
  'highway',
];

const FALLBACK_FLEETS: readonly FleetPresetId[] = [
  'rainbow',
  'police-chase',
  'fire-rescue',
  'emergency-mix',
  'muscle-monster',
  'christmas-campers',
];

export function pickNextVarietyShow(
  current: ShowPreset,
  pool: readonly ShowPreset[],
  roundIndex: number,
  rng: () => number = Math.random,
): ShowPreset {
  const candidates = pool.filter((p) => p.id !== current.id);

  if (candidates.length >= 1) {
    const clampedRoll = Math.max(0, Math.min(0.999999, rng()));
    const chosen = candidates[Math.floor(clampedRoll * candidates.length)];
    const cloned = cloneShowPreset(chosen);
    return {
      ...cloned,
      autoVariety: true,
      sirenMode: current.sirenMode === 'off' ? 'off' : cloned.sirenMode,
      emergencyLightsEnabled: current.emergencyLightsEnabled,
    };
  }

  const base = cloneShowPreset(current);
  const idx = Math.abs(Math.floor(roundIndex));
  const styleIdx = idx % FALLBACK_TRACK_STYLES.length;
  const fleetIdx = idx % FALLBACK_FLEETS.length;
  const lightingMode: LightingMode = roundIndex % 3 === 0 ? 'sunset' : 'day';

  const locations = SCENE_CATALOG.stages;
  const raceTypes = SCENE_CATALOG.events.filter((e) => e.topology !== 'endless');
  const finishPool = SCENE_CATALOG.finishes.filter((f) => f.id !== ENDLESS_FINISH_TYPE_ID);
  const nextLocation = locations[idx % Math.max(1, locations.length)];
  const nextRace = raceTypes[idx % Math.max(1, raceTypes.length)];
  const nextFinish = finishPool[idx % Math.max(1, finishPool.length)];
  const nextRaceId = nextRace?.id ?? DEFAULT_RACE_TYPE_ID;
  const nextFinishId = nextFinish?.id ?? DEFAULT_FINISH_TYPE_ID;

  return {
    ...base,
    trackStyleId: FALLBACK_TRACK_STYLES[styleIdx],
    fleetId: FALLBACK_FLEETS[fleetIdx],
    lightingMode,
    locationId: nextLocation?.id ?? DEFAULT_LOCATION_ID,
    raceTypeId: nextRaceId,
    runMode: nextRaceId,
    startMode: nextRaceId === 'show' ? 'show' : 'race',
    finishTypeId: nextFinishId,
    finishMode: nextFinishId,
    ruleConfig: nextRace ? { ...nextRace.defaultRuleConfig } : {},
    finishConfig: nextFinish ? { ...nextFinish.defaultFinishConfig } : {},
    autoVariety: true,
    physics: {
      ...base.physics,
      lightingMode,
    },
  };
}
