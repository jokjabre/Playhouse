import {
  COURSE_PRESETS,
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  ENDLESS_FINISH_TYPE_ID,
  clampTrackLanes,
  cloneShowPreset,
  loadActiveSession,
} from '../storage';
import type {
  CameraMode,
  FleetPresetId,
  LightingMode,
  QualityMode,
  RemoteRoomState,
  ShowPreset,
  SirenMode,
  StartMode,
} from '../types';

export const CAMERA_ORDER: CameraMode[] = [
  'auto',
  'tv',
  'chase',
  'front',
  'flyby',
  'hood',
  'custom',
];

export const SIREN_ORDER: SirenMode[] = ['off', 'smart', 'continuous'];

const VALID_FLEETS: readonly FleetPresetId[] = [
  'rainbow',
  'police-chase',
  'fire-rescue',
  'emergency-mix',
  'muscle-monster',
  'all-police',
  'christmas-campers',
  'custom',
];

const VALID_LIGHTING: readonly LightingMode[] = ['day', 'sunset', 'night'];

export { applyLightingModeTheme } from '../storage';

export function buildRemoteRoomState(
  roomCode: string,
  show: ShowPreset,
  isPaused: boolean,
  graphicsQuality: QualityMode = 'auto',
): RemoteRoomState {
  const resolvedRaceTypeId =
    show.raceTypeId ?? show.runMode ?? show.startMode ?? DEFAULT_RACE_TYPE_ID;
  const resolvedFinishTypeId =
    show.finishTypeId ??
    show.finishMode ??
    (show.trackStyleId === 'endless-no-finish' ? ENDLESS_FINISH_TYPE_ID : DEFAULT_FINISH_TYPE_ID);
  return {
    roomCode,
    activePresetName: show.name,
    activePresetId: show.id,
    locationId: show.locationId ?? DEFAULT_LOCATION_ID,
    raceTypeId: resolvedRaceTypeId,
    finishTypeId: resolvedFinishTypeId,
    fleetId: show.fleetId,
    cameraMode: show.cameraMode,
    sirenMode: show.sirenMode,
    emergencyLightsEnabled: show.emergencyLightsEnabled,
    lightingMode: show.lightingMode,
    soundPack: show.soundPack ?? 'plastic-toy',
    graphicsQuality,
    simSpeed: show.simSpeed,
    autoVariety: Boolean(show.autoVariety),
    isPaused,
    updatedAt: Date.now(),
  };
}

export function loadInitialShow(params: URLSearchParams): ShowPreset {
  const loaded = loadActiveSession();
  let next = cloneShowPreset(loaded);

  const paramStyle = params.get('style');
  if (paramStyle && COURSE_PRESETS.some((p) => p.id === paramStyle)) {
    const finishUpdate =
      paramStyle === 'endless-no-finish'
        ? { finishTypeId: ENDLESS_FINISH_TYPE_ID, finishMode: ENDLESS_FINISH_TYPE_ID }
        : next.finishTypeId === ENDLESS_FINISH_TYPE_ID
          ? { finishTypeId: DEFAULT_FINISH_TYPE_ID, finishMode: DEFAULT_FINISH_TYPE_ID }
          : {};
    next = { ...next, trackStyleId: paramStyle, ...finishUpdate };
  }

  const paramCars = Number(params.get('cars'));
  if (Number.isFinite(paramCars) && paramCars >= 1) {
    next = { ...next, carCount: Math.max(1, Math.min(16, Math.round(paramCars))) };
  }

  const paramLanesRaw = params.get('lanes');
  if (paramLanesRaw !== null && Number.isFinite(Number(paramLanesRaw))) {
    const safeLanes = clampTrackLanes(Number(paramLanesRaw));
    next = { ...next, physics: { ...next.physics, trackLanes: safeLanes } };
  }

  const paramStart = params.get('start');
  if (paramStart === 'show' || paramStart === 'race') {
    next = {
      ...next,
      startMode: paramStart as StartMode,
      raceTypeId: paramStart,
      runMode: paramStart,
    };
  }

  const paramFleet = params.get('fleet');
  if (paramFleet && VALID_FLEETS.includes(paramFleet as FleetPresetId)) {
    next = { ...next, fleetId: paramFleet as FleetPresetId };
  }

  const paramLighting = params.get('lighting');
  if (paramLighting && VALID_LIGHTING.includes(paramLighting as LightingMode)) {
    const mode = paramLighting as LightingMode;
    next = {
      ...next,
      lightingMode: mode,
      physics: { ...next.physics, lightingMode: mode },
    };
  }

  return next;
}
