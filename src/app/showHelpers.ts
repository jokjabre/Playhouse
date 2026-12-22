import {
  applyLightingModeTheme,
  clampSimSpeed,
  clampTrackLanes,
  cloneScene,
  getEventMeta,
  getFinaleMeta,
  getFleetMeta,
  getTrackStyleMeta,
  loadActiveSession,
  resolveScene,
  updateSceneToyBox,
} from '../storage';
import type {
  CameraMode,
  FleetPresetId,
  LightingMode,
  QualityMode,
  RemoteRoomState,
  Scene,
  SirenMode,
  TrackStyleId,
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

const VALID_LIGHTING: readonly LightingMode[] = ['day', 'sunset', 'night'];

export { applyLightingModeTheme } from '../storage';

export function buildRemoteRoomState(
  roomCode: string,
  scene: Scene,
  isPaused: boolean,
  graphicsQuality: QualityMode = 'auto',
): RemoteRoomState {
  const resolved = resolveScene(scene);
  return {
    roomCode,
    activeSceneName: resolved.name,
    activeSceneId: resolved.id,
    stageId: resolved.stage.id,
    eventId: resolved.event.id,
    finaleId: resolved.finale.id,
    fleetId: resolved.fleetId,
    cameraMode: resolved.cameraMode,
    sirenMode: resolved.sirenMode,
    emergencyLightsEnabled: resolved.emergencyLightsEnabled,
    lightingMode: resolved.lightingMode,
    soundPack: resolved.soundPackId,
    graphicsQuality,
    simSpeed: resolved.simSpeed,
    autoVariety: resolved.autoVariety,
    isPaused,
    updatedAt: Date.now(),
  };
}

export function loadInitialScene(params: URLSearchParams): Scene {
  const loaded = loadActiveSession();
  let next = cloneScene(loaded);

  const paramStyle = params.get('style');
  if (paramStyle && (paramStyle === 'custom' || Boolean(getTrackStyleMeta(paramStyle)))) {
    next = updateSceneToyBox(next, { trackStyleId: paramStyle as TrackStyleId });
  }

  const paramCars = Number(params.get('cars'));
  if (Number.isFinite(paramCars) && paramCars >= 1) {
    next = updateSceneToyBox(next, { carCount: Math.max(1, Math.min(16, Math.round(paramCars))) });
  }

  const paramLanesRaw = params.get('lanes');
  if (paramLanesRaw !== null && Number.isFinite(Number(paramLanesRaw))) {
    const safeLanes = clampTrackLanes(Number(paramLanesRaw));
    next = {
      ...next,
      overrides: {
        ...(next.overrides ?? {}),
        physics: {
          ...(next.overrides?.physics ?? {}),
          trackLanes: safeLanes,
        },
      },
    };
  }

  const paramEvent = params.get('event');
  if (paramEvent && getEventMeta(paramEvent)) {
    const eventMeta = getEventMeta(paramEvent)!;
    next = {
      ...next,
      event: {
        id: eventMeta.id,
        ruleConfig: { ...eventMeta.defaultRuleConfig },
      },
    };
  }

  const paramFinale = params.get('finale');
  if (paramFinale && getFinaleMeta(paramFinale)) {
    const finaleMeta = getFinaleMeta(paramFinale)!;
    next = {
      ...next,
      finale: {
        id: finaleMeta.id,
        finaleConfig: { ...finaleMeta.defaultFinaleConfig },
      },
    };
  }

  const paramFleet = params.get('fleet');
  if (paramFleet && (paramFleet === 'custom' || Boolean(getFleetMeta(paramFleet)))) {
    next = updateSceneToyBox(next, { fleetId: paramFleet as FleetPresetId });
  }

  const paramLighting = params.get('lighting');
  if (paramLighting && VALID_LIGHTING.includes(paramLighting as LightingMode)) {
    next = applyLightingModeTheme(next, paramLighting as LightingMode);
  }

  const paramSpeedRaw = params.get('speed');
  if (paramSpeedRaw !== null && Number.isFinite(Number(paramSpeedRaw))) {
    const safeSpeed = clampSimSpeed(Number(paramSpeedRaw));
    next = updateSceneToyBox(next, { simSpeed: safeSpeed });
  }

  return next;
}
