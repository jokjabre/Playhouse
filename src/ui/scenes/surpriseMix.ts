import { FLEET_PRESETS } from '../../entities/fleetPresets';
import {
  applyLightingModeTheme,
  getAllowedFinaleIds,
  getAllowedTrackStyleIds,
  getEventMeta,
  getFinaleMeta,
  resolveScene,
  resolveSceneEnvelope,
  SCENE_CATALOG,
  updateSceneToyBox,
} from '../../storage';
import type { CameraMode, FleetPresetId, LightingMode, Scene, TrackStyleId } from '../../types';

export type WorkshopPillarId = 'stage' | 'event' | 'toybox' | 'camera';

const ROLLABLE_CAMERAS: readonly CameraMode[] = ['auto', 'tv', 'chase', 'front', 'flyby', 'hood'];
const ROLLABLE_LIGHTINGS: readonly LightingMode[] = ['day', 'sunset', 'night'];

function rollDistinctIndex(length: number, currentIndex: number, rng: () => number): number {
  if (length <= 1) return 0;
  const candidate = Math.floor(Math.max(0, Math.min(0.999999, rng())) * length);
  if (candidate !== currentIndex) return candidate;
  return (candidate + 1) % length;
}

export function rollStagePillar(prev: Scene, rng: () => number = Math.random): Scene {
  const resolved = resolveScene(prev);
  const stages = SCENE_CATALOG.stages;
  const stageIdx = stages.findIndex((s) => s.id === resolved.stage.id);
  const nextStage = stages[rollDistinctIndex(stages.length, stageIdx, rng)] ?? stages[0];

  const lookThemes = SCENE_CATALOG.lookThemes;
  const lookIdx = lookThemes.findIndex((t) => t.id === resolved.lookThemeId);
  const nextLook = lookThemes[rollDistinctIndex(lookThemes.length, lookIdx, rng)] ?? lookThemes[0];

  const nextLighting =
    nextLook?.lightingMode ??
    ROLLABLE_LIGHTINGS[rollDistinctIndex(ROLLABLE_LIGHTINGS.length, ROLLABLE_LIGHTINGS.indexOf(resolved.lightingMode), rng)];

  let next = updateSceneToyBox(
    {
      ...prev,
      stage: {
        id: nextStage?.id ?? resolved.stage.id,
        lighting: nextLighting,
      },
    },
    { lookThemeId: nextLook?.id ?? resolved.lookThemeId },
  );
  next = applyLightingModeTheme(next, nextLighting);
  if (nextLook) {
    next = updateSceneToyBox(next, { lookThemeId: nextLook.id });
    if (next.overrides?.physics) {
      const cleanedPhysics = { ...next.overrides.physics };
      delete cleanedPhysics.visualTrackColor;
      delete cleanedPhysics.visualOceanColor;
      delete cleanedPhysics.visualSkyColor;
      delete cleanedPhysics.clearTrack;
      next = {
        ...next,
        overrides: {
          ...next.overrides,
          physics: Object.keys(cleanedPhysics).length > 0 ? cleanedPhysics : undefined,
        },
      };
    }
  }
  return next;
}

export function rollEventPillar(prev: Scene, rng: () => number = Math.random): Scene {
  const resolved = resolveScene(prev);
  const events = SCENE_CATALOG.events;
  const eventIdx = events.findIndex((e) => e.id === resolved.event.id);
  const nextEvent = events[rollDistinctIndex(events.length, eventIdx, rng)] ?? events[0];

  const allowedFinaleIds = getAllowedFinaleIds(nextEvent, SCENE_CATALOG);
  const finalePool = SCENE_CATALOG.finales.filter((f) => allowedFinaleIds.includes(f.id));
  const finIdx = finalePool.findIndex((f) => f.id === resolved.finale.id);
  const nextFinale =
    finalePool[rollDistinctIndex(finalePool.length, finIdx, rng)] ??
    finalePool[0] ??
    SCENE_CATALOG.finales[0];

  const envelope = resolveSceneEnvelope(
    {
      stageId: resolved.stage.id,
      eventId: nextEvent.id,
      finaleId: nextFinale.id,
      trackStyleId: resolved.trackStyleId,
      carCount: resolved.carCount,
      customTrack: resolved.customTrack,
      trackLanes: resolved.physics.trackLanes,
    },
    SCENE_CATALOG,
  );

  const finalEvent = getEventMeta(envelope.eventId) ?? nextEvent;
  const finalFinale = getFinaleMeta(envelope.finaleId) ?? nextFinale;

  return updateSceneToyBox(
    {
      ...prev,
      event: {
        id: finalEvent.id,
        ruleConfig: { ...finalEvent.defaultRuleConfig },
      },
      finale: {
        id: finalFinale.id,
        finaleConfig: { ...finalFinale.defaultFinaleConfig },
      },
    },
    {
      trackStyleId: envelope.trackStyleId,
      carCount: envelope.carCount,
    },
  );
}

export function rollToyBoxPillar(prev: Scene, rng: () => number = Math.random): Scene {
  const resolved = resolveScene(prev);
  const eventMeta = getEventMeta(resolved.event.id);

  const allowedStyleIds = getAllowedTrackStyleIds(eventMeta, SCENE_CATALOG);
  const styleIdx = allowedStyleIds.indexOf(resolved.trackStyleId);
  const nextStyleId = (
    allowedStyleIds.length > 0
      ? allowedStyleIds[rollDistinctIndex(allowedStyleIds.length, styleIdx, rng)]
      : 'mixed'
  ) as TrackStyleId;

  const fleetIdx = FLEET_PRESETS.findIndex((f) => f.id === resolved.fleetId);
  const nextFleet = FLEET_PRESETS[rollDistinctIndex(FLEET_PRESETS.length, fleetIdx, rng)] ?? FLEET_PRESETS[0];

  const profiles = SCENE_CATALOG.physicsProfiles;
  const profIdx = profiles.findIndex((p) => p.id === resolved.physicsProfileId);
  const nextProfile = profiles[rollDistinctIndex(profiles.length, profIdx, rng)] ?? profiles[0];

  const soundPacks = SCENE_CATALOG.soundPacks;
  const soundIdx = soundPacks.findIndex((sp) => sp.id === resolved.soundPackId);
  const nextSound = soundPacks[rollDistinctIndex(soundPacks.length, soundIdx, rng)] ?? soundPacks[0];

  return updateSceneToyBox(prev, {
    trackStyleId: nextStyleId,
    fleetId: (nextFleet?.id ?? resolved.fleetId) as FleetPresetId,
    physicsProfileId: nextProfile?.id ?? resolved.physicsProfileId,
    soundPackId: nextSound?.id ?? resolved.soundPackId,
    sirenMode: nextFleet?.hasSirens ? 'smart' : 'off',
  });
}

export function rollCameraPillar(prev: Scene, rng: () => number = Math.random): Scene {
  const resolved = resolveScene(prev);
  const idx = ROLLABLE_CAMERAS.indexOf(resolved.cameraMode);
  const nextCamera = ROLLABLE_CAMERAS[rollDistinctIndex(ROLLABLE_CAMERAS.length, idx, rng)] ?? 'auto';
  return updateSceneToyBox(prev, { cameraMode: nextCamera });
}

export function rollPillar(
  prev: Scene,
  pillar: WorkshopPillarId,
  rng: () => number = Math.random,
): Scene {
  if (pillar === 'stage') return rollStagePillar(prev, rng);
  if (pillar === 'event') return rollEventPillar(prev, rng);
  if (pillar === 'toybox') return rollToyBoxPillar(prev, rng);
  return rollCameraPillar(prev, rng);
}

export function applySurpriseMix(
  prev: Scene,
  lockedPillars?: ReadonlySet<WorkshopPillarId>,
  rng: () => number = Math.random,
): Scene {
  let next = prev;
  const order: readonly WorkshopPillarId[] = ['stage', 'event', 'toybox', 'camera'];
  for (const pillar of order) {
    if (!lockedPillars?.has(pillar)) {
      next = rollPillar(next, pillar, rng);
    }
  }
  return next;
}
