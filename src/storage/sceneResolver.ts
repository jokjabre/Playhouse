import type {
  CameraMode,
  CarSizeBucketId,
  ChassisId,
  CustomCameraRig,
  CustomFleetSlot,
  ElevationProfile,
  FleetAiRoleId,
  FleetPresetId,
  LengthBucketId,
  LightingMode,
  PhysicsConfig,
  ResolvedScene,
  Scene,
  SceneCatalog,
  SirenMode,
  SoundPackId,
  ToyBoxRef,
  ToyBoxSpec,
  TrackConfig,
  TrackRef,
  TrackStyleId,
  VisualsConfig,
  WidthBucketId,
} from '../types';
import { resolveSceneEnvelope } from './envelopeResolver';
import {
  sanitizePhysicsConfig,
  sanitizeTrackConfig,
  sanitizeVisualsConfig,
} from './physicsConfigIo';
import {
  BASE_CAR_WIDTH_M,
  clampSimSpeed,
  getCarSizeBucketMeta,
  getDefaultLookThemeForLighting,
  getEventMeta,
  getFinaleMeta,
  getLengthBucketMeta,
  getLookThemeMeta,
  getPhysicsProfileMeta,
  getStageMeta,
  getToyBoxMeta,
  getTrackTypeMeta,
  getWidthBucketMeta,
  SCENE_CATALOG,
} from './sceneCatalog';

export interface ResolvedToyBoxResult {
  toyBoxId: string | null;
  explicitLookThemeId: boolean;
  fleetId: FleetPresetId;
  carCount: number;
  carSize: CarSizeBucketId;
  fleetChassis: ChassisId | '';
  fleetAiRole: FleetAiRoleId;
  soundPackId: SoundPackId;
  physicsProfileId: string;
  lookThemeId: string;
  cameraMode: CameraMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  customFleetSlots: CustomFleetSlot[];
}

export function resolveToyBoxRef(
  toyBox: ToyBoxRef | undefined | null,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): ResolvedToyBoxResult {
  const defaults = catalog.defaults.scene.toyBox;
  const inlineSpec: ToyBoxSpec =
    typeof toyBox === 'string'
      ? { id: toyBox }
      : toyBox && typeof toyBox === 'object'
        ? toyBox
        : {};

  const baseKit = inlineSpec.id ? getToyBoxMeta(inlineSpec.id, catalog) : undefined;
  const toyBoxId = baseKit ? baseKit.id : null;
  const explicitLookThemeId =
    Boolean(inlineSpec.lookThemeId) || Boolean(baseKit?.lookThemeId);

  const pick = <K extends keyof ToyBoxSpec>(key: K, fallback: NonNullable<ToyBoxSpec[K]>) => {
    const inlineVal = inlineSpec[key];
    if (inlineVal !== undefined) return inlineVal as NonNullable<ToyBoxSpec[K]>;
    if (baseKit && baseKit[key as keyof typeof baseKit] !== undefined) {
      return baseKit[key as keyof typeof baseKit] as NonNullable<ToyBoxSpec[K]>;
    }
    return fallback;
  };

  const customSlotsSource =
    inlineSpec.customFleetSlots ?? baseKit?.customFleetSlots ?? defaults.customFleetSlots;

  return {
    toyBoxId,
    explicitLookThemeId,
    fleetId: pick('fleetId', defaults.fleetId) as FleetPresetId,
    carCount: Math.max(1, Math.min(16, Math.round(Number(pick('carCount', defaults.carCount))))),
    carSize: pick('carSize', defaults.carSize) as CarSizeBucketId,
    fleetChassis: (inlineSpec.fleetChassis ?? '') as ChassisId | '',
    fleetAiRole: (inlineSpec.fleetAiRole ?? 'auto') as FleetAiRoleId,
    soundPackId: pick('soundPackId', defaults.soundPackId) as SoundPackId,
    physicsProfileId: String(pick('physicsProfileId', defaults.physicsProfileId)),
    lookThemeId: String(pick('lookThemeId', defaults.lookThemeId)),
    cameraMode: pick('cameraMode', defaults.cameraMode) as CameraMode,
    sirenMode: pick('sirenMode', defaults.sirenMode) as SirenMode,
    emergencyLightsEnabled: Boolean(
      pick('emergencyLightsEnabled', defaults.emergencyLightsEnabled),
    ),
    simSpeed: clampSimSpeed(pick('simSpeed', defaults.simSpeed), defaults.simSpeed),
    customFleetSlots: customSlotsSource.map((slot) => ({
      ...slot,
      ...(Array.isArray(slot.randomFields) ? { randomFields: [...slot.randomFields] } : {}),
    })),
  };
}

function resolveCameraRig(
  partial: Partial<CustomCameraRig> | undefined,
  base: CustomCameraRig,
): CustomCameraRig {
  const num = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.max(lo, Math.min(hi, n));
  };
  const p = partial ?? {};
  return {
    anchor:
      p.anchor === 'pack' ||
      p.anchor === 'lead-car' ||
      p.anchor === 'player-car' ||
      p.anchor === 'track-side'
        ? p.anchor
        : base.anchor,
    motion:
      p.motion === 'follow' || p.motion === 'orbit' || p.motion === 'pass-by'
        ? p.motion
        : base.motion,
    side: num(p.side, base.side, -18, 18),
    height: num(p.height, base.height, 1.5, 24),
    back: num(p.back, base.back, -16, 24),
    fov: num(p.fov, base.fov, 28, 78),
    orbitSpeed: num(p.orbitSpeed, base.orbitSpeed, -2.0, 2.0),
    lookAhead: num(p.lookAhead, base.lookAhead, 0, 18),
  };
}

/**
 * Deterministic v6 5-Pillar Scene resolution pipeline:
 * defaults -> trackType -> toyBox -> physicsProfile ->
 * lookTheme (gated by trackType tint/clear capabilities) -> overrides -> resolveSceneEnvelope.
 */
export function resolveScene(
  scene: Scene,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): ResolvedScene {
  const defaults = catalog.defaults;
  const stageMeta = getStageMeta(scene.stage?.id, catalog) ?? catalog.stages[0];
  const requestedLighting: LightingMode =
    scene.stage?.lighting === 'day' ||
    scene.stage?.lighting === 'sunset' ||
    scene.stage?.lighting === 'night'
      ? scene.stage.lighting
      : stageMeta.defaultLighting;

  const trackDefaults = defaults.scene.track;
  const rawTrack = scene.track ?? trackDefaults;
  const trackTypeMeta = getTrackTypeMeta(rawTrack.id, catalog) ?? catalog.trackTypes[0];
  const requestedStyle = (rawTrack.style ?? trackDefaults.style) as TrackStyleId;
  const requestedLength = (rawTrack.length ?? trackDefaults.length) as LengthBucketId;
  const requestedWidth = (rawTrack.width ?? trackDefaults.width) as WidthBucketId;
  const requestedElevation = (rawTrack.elevation ?? trackDefaults.elevation) as ElevationProfile;

  const toyBox = resolveToyBoxRef(scene.toyBox, catalog);
  const physicsProfile =
    getPhysicsProfileMeta(toyBox.physicsProfileId, catalog) ?? catalog.physicsProfiles[0];

  const resolvedLookTheme =
    (toyBox.explicitLookThemeId ? getLookThemeMeta(toyBox.lookThemeId, catalog) : undefined) ??
    getDefaultLookThemeForLighting(requestedLighting, catalog);

  const lengthBucket = getLengthBucketMeta(requestedLength, catalog);
  const widthBucket = getWidthBucketMeta(requestedWidth, catalog);
  const carSizeBucket = getCarSizeBucketMeta(toyBox.carSize, catalog);

  const composedPhysicsInput: Partial<PhysicsConfig> = {
    ...defaults.physics,
    ...(physicsProfile?.values ?? {}),
    ...(scene.overrides?.physics ?? {}),
  };
  const basePhysics = sanitizePhysicsConfig(composedPhysicsInput, defaults.physics);

  const composedVisualsInput: Partial<VisualsConfig> = {
    ...defaults.visuals,
    ...(resolvedLookTheme?.values ?? {}),
    ...(scene.overrides?.visuals ?? {}),
  };
  const baseVisuals = sanitizeVisualsConfig(composedVisualsInput, defaults.visuals);

  const supportsTint = trackTypeMeta.traits.includes('supports-tinting');
  const supportsClear = trackTypeMeta.traits.includes('supports-clear');
  const themeTrackHints = resolvedLookTheme?.trackVisualHints ?? {};
  const resolvedTrackConfig: Record<string, unknown> = {
    ...trackTypeMeta.defaultTrackConfig,
  };
  if (supportsClear && themeTrackHints.clearTrack !== undefined) {
    resolvedTrackConfig.clearTrack = themeTrackHints.clearTrack;
  }
  if (supportsClear && themeTrackHints.trackOpacity !== undefined) {
    resolvedTrackConfig.trackOpacity = themeTrackHints.trackOpacity;
  }
  if (supportsTint && themeTrackHints.trackColor !== undefined) {
    resolvedTrackConfig.trackColor = themeTrackHints.trackColor;
  }
  if (rawTrack.trackConfig && typeof rawTrack.trackConfig === 'object') {
    Object.assign(resolvedTrackConfig, rawTrack.trackConfig);
  }

  const composedTrackInput: Partial<TrackConfig> = {
    ...defaults.track,
    lengthMeters: lengthBucket?.defaultMeters ?? defaults.track.lengthMeters,
    widthMeters: widthBucket?.defaultMeters ?? defaults.track.widthMeters,
    railHeightMeters: trackTypeMeta.defaultRailHeightMeters ?? defaults.track.railHeightMeters,
    elevationProfile: requestedElevation,
    ...(scene.overrides?.track ?? {}),
  };
  const baseTrack = sanitizeTrackConfig(composedTrackInput, defaults.track);

  const requestedCarWidth =
    scene.overrides?.carWidthMeters ??
    carSizeBucket?.widthMeters ??
    defaults.carWidthMeters ??
    BASE_CAR_WIDTH_M;

  const envelope = resolveSceneEnvelope(
    {
      stageId: stageMeta.id,
      trackTypeId: trackTypeMeta.id,
      eventId: scene.event?.id ?? defaults.scene.event.id,
      finaleId: scene.finale?.id ?? defaults.scene.finale.id,
      trackStyleId: requestedStyle,
      carCount: toyBox.carCount,
      carWidthMeters: requestedCarWidth,
      trackOverrides: baseTrack,
      widthMeters: baseTrack.widthMeters,
    },
    catalog,
  );

  const finalTrackTypeMeta = getTrackTypeMeta(envelope.trackTypeId, catalog) ?? trackTypeMeta;
  const finalEventMeta = getEventMeta(envelope.eventId, catalog) ?? catalog.events[0];
  const finalFinaleMeta = getFinaleMeta(envelope.finaleId, catalog) ?? catalog.finales[0];

  const finalTrackOverrides: TrackConfig = {
    ...baseTrack,
    lengthMeters: envelope.lengthMeters,
    widthMeters: envelope.widthMeters,
    elevationProfile:
      baseTrack.elevationProfile === 'any' ? 'any' : envelope.elevation,
  };

  const customCamera = resolveCameraRig(scene.overrides?.customCamera, defaults.customCamera);
  const customFleetSlots = (
    scene.overrides?.customFleetSlots ?? toyBox.customFleetSlots
  ).map((slot) => ({
    ...slot,
    ...(Array.isArray(slot.randomFields) ? { randomFields: [...slot.randomFields] } : {}),
  }));

  const lockedSeed =
    scene.overrides?.lockedSeed !== undefined
      ? scene.overrides.lockedSeed
      : scene.lockedSeed !== undefined
        ? scene.lockedSeed
        : defaults.scene.lockedSeed;
  const autoVariety =
    scene.overrides?.autoVariety !== undefined
      ? Boolean(scene.overrides.autoVariety)
      : scene.autoVariety !== undefined
        ? Boolean(scene.autoVariety)
        : defaults.scene.autoVariety;

  const rawRuleConfig =
    scene.event?.ruleConfig &&
    typeof scene.event.ruleConfig === 'object' &&
    !Array.isArray(scene.event.ruleConfig)
      ? scene.event.ruleConfig
      : {};
  const mergedRuleConfig: Record<string, unknown> = {
    ...finalEventMeta.defaultRuleConfig,
    ...rawRuleConfig,
  };
  mergedRuleConfig.packCatchUp =
    typeof mergedRuleConfig.packCatchUp === 'boolean'
      ? mergedRuleConfig.packCatchUp
      : Boolean(finalEventMeta.defaultRuleConfig?.packCatchUp);

  return {
    schemaVersion: 6,
    id: scene.id,
    name: scene.name,
    description: scene.description ?? '',
    builtIn: Boolean(scene.builtIn),
    ...(scene.createdAt !== undefined ? { createdAt: scene.createdAt } : {}),
    stage: {
      id: envelope.stageId,
      lighting: requestedLighting,
    },
    track: {
      id: finalTrackTypeMeta.id,
      style: envelope.trackStyleId,
      length: envelope.lengthBucketId,
      width: envelope.widthBucketId,
      elevation: envelope.elevation,
      widthMeters: envelope.widthMeters,
      lengthMeters: envelope.lengthMeters,
      railHeightMeters: finalTrackOverrides.railHeightMeters,
      ceilingHeightMeters: finalTrackTypeMeta.ceilingHeightMeters,
      trackConfig: resolvedTrackConfig,
    },
    event: {
      id: envelope.eventId,
      ruleConfig: mergedRuleConfig,
    },
    finale: {
      id: envelope.finaleId,
      finaleConfig: {
        ...finalFinaleMeta.defaultFinaleConfig,
        ...(scene.finale?.finaleConfig ?? {}),
      },
    },
    toyBoxId: toyBox.toyBoxId,
    topology: envelope.topology,
    fleetId: toyBox.fleetId,
    carCount: envelope.carCount,
    carSize: envelope.carSizeBucketId as CarSizeBucketId,
    carWidthMeters: envelope.carWidthMeters,
    ...(toyBox.fleetChassis ? { fleetChassis: toyBox.fleetChassis } : {}),
    ...(toyBox.fleetAiRole && toyBox.fleetAiRole !== 'auto'
      ? { fleetAiRole: toyBox.fleetAiRole }
      : {}),
    soundPackId: toyBox.soundPackId,
    physicsProfileId: physicsProfile?.id ?? defaults.scene.toyBox.physicsProfileId,
    lookThemeId: resolvedLookTheme?.id ?? defaults.scene.toyBox.lookThemeId,
    cameraMode: toyBox.cameraMode,
    sirenMode: toyBox.sirenMode,
    emergencyLightsEnabled: toyBox.emergencyLightsEnabled,
    simSpeed: toyBox.simSpeed,
    lightingMode: requestedLighting,
    physics: basePhysics,
    visuals: baseVisuals,
    trackOverrides: finalTrackOverrides,
    customCamera,
    customFleetSlots,
    lockedSeed,
    autoVariety,
    tags: Array.isArray(scene.tags) ? [...scene.tags] : [],
    ...(scene.thumbnailHint ? { thumbnailHint: { ...scene.thumbnailHint } } : {}),
    ...(scene.locks && Object.keys(scene.locks).length > 0 ? { locks: { ...scene.locks } } : {}),
    coercions: envelope.coercions,
  };
}

/**
 * Helper for updating one or more fields on a Scene's `track` pillar.
 */
export function updateSceneTrack(scene: Scene, patch: Partial<TrackRef>): Scene {
  return {
    ...scene,
    track: {
      ...scene.track,
      ...patch,
      ...(patch.trackConfig !== undefined
        ? {
            trackConfig: {
              ...(scene.track?.trackConfig ?? {}),
              ...patch.trackConfig,
            },
          }
        : {}),
    },
  };
}

/**
 * Helper for updating one or more fields on a Scene's interchangeable `toyBox`
 * while preserving its kit `id` if it referenced a curated Toy Box kit.
 */
export function updateSceneToyBox(scene: Scene, patch: Partial<ToyBoxSpec>): Scene {
  const nextToyBox: ToyBoxSpec =
    typeof scene.toyBox === 'string'
      ? { id: scene.toyBox, ...patch }
      : { ...scene.toyBox, ...patch };
  return {
    ...scene,
    toyBox: nextToyBox,
  };
}

/**
 * Switches a Scene's lighting mode and selects the matching catalog Look Theme,
 * stripping stale `overrides.visuals` so the new Look Theme takes clean effect.
 */
export function applyLightingModeTheme(
  scene: Scene,
  lighting: LightingMode,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): Scene {
  const theme = getDefaultLookThemeForLighting(lighting, catalog);
  const nextScene = updateSceneToyBox(
    {
      ...scene,
      stage: {
        ...scene.stage,
        lighting,
      },
    },
    { lookThemeId: theme.id },
  );

  if (!nextScene.overrides?.visuals) {
    return nextScene;
  }

  const nextOverrides = { ...nextScene.overrides };
  delete nextOverrides.visuals;

  return {
    ...nextScene,
    overrides: Object.keys(nextOverrides).length > 0 ? nextOverrides : undefined,
  };
}
