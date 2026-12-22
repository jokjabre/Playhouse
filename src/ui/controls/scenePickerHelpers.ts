import {
  applyLightingModeTheme,
  clampSimSpeed,
  clampTrackLanes,
  getEventMeta,
  getFinaleMeta,
  getLengthBucketForMeters,
  getLookThemeMeta,
  getPhysicsProfileMeta,
  getStageMeta,
  getToyBoxMeta,
  getWidthBucketForLanes,
  resolveScene,
  resolveSceneEnvelope,
  SCENE_CATALOG,
  updateSceneToyBox,
} from '../../storage';
import type {
  CustomTrackConfig,
  ElevationProfile,
  LightingMode,
  PhysicsConfig,
  Scene,
  TrackStyleId,
} from '../../types';

export function applyStageSelection(prev: Scene, stageId: string): Scene {
  const stageMeta = getStageMeta(stageId);
  const resolvedBefore = resolveScene(prev);
  const envelope = resolveSceneEnvelope(
    {
      stageId: stageMeta?.id ?? stageId,
      eventId: resolvedBefore.event.id,
      finaleId: resolvedBefore.finale.id,
      trackStyleId: resolvedBefore.trackStyleId,
      carCount: resolvedBefore.carCount,
      customTrack: resolvedBefore.customTrack,
      trackLanes: resolvedBefore.physics.trackLanes,
    },
    SCENE_CATALOG,
  );
  const nextFinale = getFinaleMeta(envelope.finaleId);

  return updateSceneToyBox(
    {
      ...prev,
      stage: {
        ...prev.stage,
        id: envelope.stageId,
      },
      finale: {
        id: envelope.finaleId,
        finaleConfig: nextFinale ? { ...nextFinale.defaultFinaleConfig } : {},
      },
      overrides: {
        ...(prev.overrides ?? {}),
        physics: {
          ...(prev.overrides?.physics ?? {}),
          trackLanes: envelope.trackLanes,
        },
      },
    },
    {
      trackStyleId: envelope.trackStyleId,
      width: envelope.widthBucketId,
      elevation:
        resolvedBefore.customTrack.elevationProfile &&
        resolvedBefore.customTrack.elevationProfile !== 'any'
          ? envelope.elevation
          : 'any',
      carCount: envelope.carCount,
    },
  );
}

export function applyEventSelection(prev: Scene, eventId: string): Scene {
  const eventMeta = getEventMeta(eventId);
  const resolvedBefore = resolveScene(prev);
  const envelope = resolveSceneEnvelope(
    {
      stageId: resolvedBefore.stage.id,
      eventId: eventMeta?.id ?? eventId,
      finaleId: resolvedBefore.finale.id,
      trackStyleId: resolvedBefore.trackStyleId,
      carCount: resolvedBefore.carCount,
      customTrack: resolvedBefore.customTrack,
      trackLanes: resolvedBefore.physics.trackLanes,
    },
    SCENE_CATALOG,
  );
  const nextFinale = getFinaleMeta(envelope.finaleId);

  return updateSceneToyBox(
    {
      ...prev,
      stage: {
        ...prev.stage,
        id: envelope.stageId,
      },
      event: {
        id: envelope.eventId,
        ruleConfig: eventMeta ? { ...eventMeta.defaultRuleConfig } : {},
      },
      finale: {
        id: envelope.finaleId,
        finaleConfig: nextFinale ? { ...nextFinale.defaultFinaleConfig } : {},
      },
      overrides: {
        ...(prev.overrides ?? {}),
        customTrack: {
          ...(prev.overrides?.customTrack ?? {}),
          lengthMeters: envelope.lengthMeters,
        },
        physics: {
          ...(prev.overrides?.physics ?? {}),
          trackLanes: envelope.trackLanes,
        },
      },
    },
    {
      trackStyleId: envelope.trackStyleId,
      length: envelope.lengthBucketId,
      width: envelope.widthBucketId,
      carCount: envelope.carCount,
    },
  );
}

export function applyEventTunableChange(
  prev: Scene,
  key: string,
  value: unknown,
): Scene {
  return {
    ...prev,
    event: {
      ...prev.event,
      ruleConfig: {
        ...(prev.event.ruleConfig ?? {}),
        [key]: value,
      },
    },
  };
}

export function applyFinaleSelection(prev: Scene, finaleId: string): Scene {
  const resolvedBefore = resolveScene(prev);
  const envelope = resolveSceneEnvelope(
    {
      stageId: resolvedBefore.stage.id,
      eventId: resolvedBefore.event.id,
      finaleId,
      trackStyleId: resolvedBefore.trackStyleId,
      carCount: resolvedBefore.carCount,
      customTrack: resolvedBefore.customTrack,
      trackLanes: resolvedBefore.physics.trackLanes,
    },
    SCENE_CATALOG,
  );
  const finaleMeta = getFinaleMeta(envelope.finaleId);
  return {
    ...prev,
    finale: {
      id: envelope.finaleId,
      finaleConfig: finaleMeta ? { ...finaleMeta.defaultFinaleConfig } : {},
    },
  };
}

export function applyTrackStyleSelection(prev: Scene, trackStyleId: TrackStyleId): Scene {
  const resolvedBefore = resolveScene(prev);
  const envelope = resolveSceneEnvelope(
    {
      stageId: resolvedBefore.stage.id,
      eventId: resolvedBefore.event.id,
      finaleId: resolvedBefore.finale.id,
      trackStyleId,
      carCount: resolvedBefore.carCount,
      customTrack: resolvedBefore.customTrack,
      trackLanes: resolvedBefore.physics.trackLanes,
    },
    SCENE_CATALOG,
  );
  return updateSceneToyBox(prev, { trackStyleId: envelope.trackStyleId });
}

export function applyToyBoxKitSelection(prev: Scene, toyBoxId: string): Scene {
  const kit = getToyBoxMeta(toyBoxId);
  if (!kit) return prev;
  const lookMeta = getLookThemeMeta(kit.lookThemeId);
  const nextLighting: LightingMode = lookMeta?.lightingMode ?? prev.stage.lighting;
  return {
    ...prev,
    stage: {
      ...prev.stage,
      lighting: nextLighting,
    },
    toyBox: kit.id,
    overrides: prev.overrides
      ? {
          lockedSeed: prev.overrides.lockedSeed,
          autoVariety: prev.overrides.autoVariety,
          customCamera: prev.overrides.customCamera,
        }
      : undefined,
  };
}

export function applyLookThemeSelection(prev: Scene, lookThemeId: string): Scene {
  const theme = getLookThemeMeta(lookThemeId);
  if (!theme) return prev;
  const cleanedPhysics: Partial<PhysicsConfig> = { ...(prev.overrides?.physics ?? {}) };
  delete cleanedPhysics.clearTrack;
  delete cleanedPhysics.lightingMode;
  delete cleanedPhysics.visualExposure;
  delete cleanedPhysics.visualSunIntensity;
  delete cleanedPhysics.visualAmbientIntensity;
  delete cleanedPhysics.visualReflection;
  delete cleanedPhysics.visualCarMetalness;
  delete cleanedPhysics.visualCarRoughness;
  delete cleanedPhysics.visualCarClearcoat;
  delete cleanedPhysics.visualTrackOpacity;
  delete cleanedPhysics.visualBloom;
  delete cleanedPhysics.visualTrackColor;
  delete cleanedPhysics.visualOceanColor;
  delete cleanedPhysics.visualSkyColor;

  return updateSceneToyBox(
    {
      ...prev,
      stage: {
        ...prev.stage,
        lighting: theme.lightingMode,
      },
      overrides: {
        ...(prev.overrides ?? {}),
        physics: Object.keys(cleanedPhysics).length > 0 ? cleanedPhysics : undefined,
      },
    },
    { lookThemeId: theme.id },
  );
}

export function applyTimeOfDaySelection(prev: Scene, lighting: LightingMode): Scene {
  return applyLightingModeTheme(prev, lighting);
}

export function applyPhysicsProfileSelection(prev: Scene, profileId: string): Scene {
  const profile = getPhysicsProfileMeta(profileId);
  if (!profile) return prev;
  const cleanedPhysics: Partial<PhysicsConfig> = { ...(prev.overrides?.physics ?? {}) };
  for (const key of Object.keys(profile.values) as Array<keyof PhysicsConfig>) {
    delete cleanedPhysics[key];
  }
  return updateSceneToyBox(
    {
      ...prev,
      overrides: {
        ...(prev.overrides ?? {}),
        physics: Object.keys(cleanedPhysics).length > 0 ? cleanedPhysics : undefined,
      },
    },
    { physicsProfileId: profile.id },
  );
}

export function applySimSpeedChange(prev: Scene, rawSpeed: number): Scene {
  const safeSpeed = clampSimSpeed(rawSpeed);
  const next = updateSceneToyBox(prev, { simSpeed: safeSpeed });
  if (!next.overrides?.physics?.simSpeed) return next;
  return {
    ...next,
    overrides: {
      ...next.overrides,
      physics: {
        ...next.overrides.physics,
        simSpeed: safeSpeed,
      },
    },
  };
}

export function applyPhysicsOverride(prev: Scene, patch: Partial<PhysicsConfig>): Scene {
  let next = prev;
  if (typeof patch.trackLanes === 'number') {
    const safeLanes = clampTrackLanes(patch.trackLanes);
    const widthBucket = getWidthBucketForLanes(safeLanes);
    if (widthBucket) {
      next = updateSceneToyBox(next, { width: widthBucket.id });
    }
    patch = { ...patch, trackLanes: safeLanes };
  }
  return {
    ...next,
    overrides: {
      ...(next.overrides ?? {}),
      physics: {
        ...(next.overrides?.physics ?? {}),
        ...patch,
      },
    },
  };
}

export function applyCustomTrackPatch(
  prev: Scene,
  patch: Partial<CustomTrackConfig>,
  forceCustomStyle = false,
): Scene {
  let next = prev;
  if (typeof patch.lengthMeters === 'number') {
    const bucket = getLengthBucketForMeters(patch.lengthMeters);
    if (bucket) {
      next = updateSceneToyBox(next, { length: bucket.id });
    }
  }
  if (patch.elevationProfile !== undefined) {
    next = updateSceneToyBox(next, { elevation: patch.elevationProfile as ElevationProfile });
  }
  if (forceCustomStyle) {
    next = updateSceneToyBox(next, { trackStyleId: 'custom' });
  }
  return {
    ...next,
    overrides: {
      ...(next.overrides ?? {}),
      customTrack: {
        ...(next.overrides?.customTrack ?? {}),
        ...patch,
      },
    },
  };
}
