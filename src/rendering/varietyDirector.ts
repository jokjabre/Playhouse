import {
  cloneScene,
  DEFAULT_EVENT_ID,
  DEFAULT_FINALE_ID,
  DEFAULT_STAGE_ID,
  ENDLESS_FINALE_ID,
  getAllowedFinaleIds,
  getAllowedTrackStyleIds,
  resolveScene,
  resolveSceneEnvelope,
  SCENE_CATALOG,
  updateSceneToyBox,
} from '../storage';
import type { FleetPresetId, LightingMode, Scene, TrackStyleId } from '../types';

export function pickNextVarietyScene(
  current: Scene,
  pool: readonly Scene[],
  roundIndex: number,
  rng: () => number = Math.random,
): Scene {
  const currentResolved = resolveScene(current);
  const candidates = pool.filter((scene) => scene.id !== current.id);

  if (candidates.length >= 1) {
    const clampedRoll = Math.max(0, Math.min(0.999999, Number.isFinite(rng()) ? rng() : 0));
    const chosen = candidates[Math.floor(clampedRoll * candidates.length)];
    const cloned = cloneScene(chosen);
    const chosenResolved = resolveScene(cloned);
    const withToyBox = updateSceneToyBox(cloned, {
      sirenMode: currentResolved.sirenMode === 'off' ? 'off' : chosenResolved.sirenMode,
      emergencyLightsEnabled: currentResolved.emergencyLightsEnabled,
    });
    return {
      ...withToyBox,
      overrides: {
        ...(withToyBox.overrides ?? {}),
        autoVariety: true,
      },
    };
  }

  const base = cloneScene(current);
  const idx = Math.abs(Math.floor(roundIndex));

  const stages = SCENE_CATALOG.stages;
  const events = SCENE_CATALOG.events.filter((e) => e.topology !== 'endless');
  const nextStage = stages[idx % Math.max(1, stages.length)];
  const nextEvent = events[idx % Math.max(1, events.length)];

  const allowedFinaleIds = getAllowedFinaleIds(nextEvent, SCENE_CATALOG).filter(
    (id) => id !== ENDLESS_FINALE_ID,
  );
  const nextFinaleId =
    allowedFinaleIds.length > 0
      ? allowedFinaleIds[idx % allowedFinaleIds.length]
      : (nextEvent?.envelope.defaultFinale ?? DEFAULT_FINALE_ID);
  const nextFinaleMeta = SCENE_CATALOG.finales.find((f) => f.id === nextFinaleId);

  const allowedStyleIds = getAllowedTrackStyleIds(nextEvent, SCENE_CATALOG);
  const nextStyleId = (
    allowedStyleIds.length > 0
      ? allowedStyleIds[idx % allowedStyleIds.length]
      : SCENE_CATALOG.defaults.scene.trackStyleId
  ) as TrackStyleId;

  const fleets = SCENE_CATALOG.fleets;
  const nextFleetId = (
    fleets.length > 0 ? fleets[idx % fleets.length].id : SCENE_CATALOG.defaults.scene.fleetId
  ) as FleetPresetId;

  const lookThemes = SCENE_CATALOG.lookThemes;
  const nextLookTheme = lookThemes[idx % Math.max(1, lookThemes.length)];
  const nextLighting: LightingMode = nextLookTheme?.lightingMode ?? 'day';

  const physicsProfiles = SCENE_CATALOG.physicsProfiles;
  const nextPhysicsProfile = physicsProfiles[idx % Math.max(1, physicsProfiles.length)];

  const envelope = resolveSceneEnvelope(
    {
      stageId: nextStage?.id ?? DEFAULT_STAGE_ID,
      eventId: nextEvent?.id ?? DEFAULT_EVENT_ID,
      finaleId: nextFinaleId,
      trackStyleId: nextStyleId,
      carCount: currentResolved.carCount,
      customTrack: currentResolved.customTrack,
      trackLanes: currentResolved.physics.trackLanes,
    },
    SCENE_CATALOG,
  );

  return {
    ...base,
    stage: {
      id: envelope.stageId,
      lighting: nextLighting,
    },
    event: {
      id: envelope.eventId,
      ruleConfig: nextEvent ? { ...nextEvent.defaultRuleConfig } : {},
    },
    finale: {
      id: envelope.finaleId,
      finaleConfig: nextFinaleMeta ? { ...nextFinaleMeta.defaultFinaleConfig } : {},
    },
    toyBox: {
      trackStyleId: envelope.trackStyleId,
      length: envelope.lengthBucketId,
      width: envelope.widthBucketId,
      elevation: envelope.elevation,
      fleetId: nextFleetId,
      carCount: envelope.carCount,
      soundPackId: currentResolved.soundPackId,
      physicsProfileId: nextPhysicsProfile?.id ?? SCENE_CATALOG.defaults.scene.physicsProfileId,
      lookThemeId: nextLookTheme?.id ?? SCENE_CATALOG.defaults.scene.lookThemeId,
      cameraMode: currentResolved.cameraMode,
      sirenMode: currentResolved.sirenMode,
      emergencyLightsEnabled: currentResolved.emergencyLightsEnabled,
      simSpeed: currentResolved.simSpeed,
    },
    overrides: {
      ...(base.overrides ?? {}),
      autoVariety: true,
    },
  };
}
