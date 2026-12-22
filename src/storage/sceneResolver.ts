import type {
  CameraMode,
  CustomCameraRig,
  CustomFleetSlot,
  CustomTrackConfig,
  ElevationProfile,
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
  TrackStyleId,
  WidthBucketId,
} from '../types';
import { resolveSceneEnvelope } from './envelopeResolver';
import { sanitizeCustomTrackConfig, sanitizePhysicsConfig } from './physicsConfigIo';
import {
  clampSimSpeed,
  getDefaultLookThemeForLighting,
  getEventMeta,
  getFinaleMeta,
  getLengthBucketMeta,
  getLookThemeMeta,
  getPhysicsProfileMeta,
  getStageMeta,
  getToyBoxMeta,
  getWidthBucketMeta,
  SCENE_CATALOG,
} from './sceneCatalog';

const LOOK_THEME_VISUAL_KEYS: ReadonlyArray<keyof PhysicsConfig> = [
  'lightingMode',
  'clearTrack',
  'visualExposure',
  'visualSunIntensity',
  'visualAmbientIntensity',
  'visualReflection',
  'visualCarMetalness',
  'visualCarRoughness',
  'visualCarClearcoat',
  'visualTrackOpacity',
  'visualBloom',
  'visualTrackColor',
  'visualOceanColor',
  'visualSkyColor',
];

export interface ResolvedToyBoxResult {
  toyBoxId: string | null;
  explicitLookThemeId: boolean;
  trackStyleId: TrackStyleId;
  length: LengthBucketId;
  width: WidthBucketId;
  elevation: ElevationProfile;
  fleetId: FleetPresetId;
  carCount: number;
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
  const defaults = catalog.defaults.scene;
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
    trackStyleId: pick('trackStyleId', defaults.trackStyleId) as TrackStyleId,
    length: pick('length', defaults.length) as LengthBucketId,
    width: pick('width', defaults.width) as WidthBucketId,
    elevation: pick('elevation', defaults.elevation) as ElevationProfile,
    fleetId: pick('fleetId', defaults.fleetId) as FleetPresetId,
    carCount: Math.max(1, Math.min(16, Math.round(Number(pick('carCount', defaults.carCount))))),
    soundPackId: pick('soundPackId', defaults.soundPackId) as SoundPackId,
    physicsProfileId: String(pick('physicsProfileId', defaults.physicsProfileId)),
    lookThemeId: String(pick('lookThemeId', defaults.lookThemeId)),
    cameraMode: pick('cameraMode', defaults.cameraMode) as CameraMode,
    sirenMode: pick('sirenMode', defaults.sirenMode) as SirenMode,
    emergencyLightsEnabled: Boolean(
      pick('emergencyLightsEnabled', defaults.emergencyLightsEnabled),
    ),
    simSpeed: clampSimSpeed(pick('simSpeed', defaults.simSpeed), defaults.simSpeed),
    customFleetSlots: customSlotsSource.map((slot) => ({ ...slot })),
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
 * Deterministic v5 Scene resolution pipeline:
 * catalog.defaults -> toyBoxes[id] -> inline toyBox -> physicsProfiles[id] ->
 * lookThemes[id] -> scene.overrides -> resolveSceneEnvelope.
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

  const toyBox = resolveToyBoxRef(scene.toyBox, catalog);
  const physicsProfile =
    getPhysicsProfileMeta(toyBox.physicsProfileId, catalog) ?? catalog.physicsProfiles[0];

  const resolvedLookTheme =
    (toyBox.explicitLookThemeId ? getLookThemeMeta(toyBox.lookThemeId, catalog) : undefined) ??
    getDefaultLookThemeForLighting(requestedLighting, catalog);

  const lengthBucket = getLengthBucketMeta(toyBox.length, catalog);
  const widthBucket = getWidthBucketMeta(toyBox.width, catalog);

  const composedPhysicsInput: Partial<PhysicsConfig> = {
    ...defaults.physics,
    ...(physicsProfile?.values ?? {}),
    ...(resolvedLookTheme?.values ?? {}),
    clearTrack: resolvedLookTheme?.clearTrack ?? defaults.physics.clearTrack,
    trackLanes: widthBucket?.defaultLanes ?? defaults.physics.trackLanes,
    simSpeed: toyBox.simSpeed,
    lightingMode: requestedLighting,
    ...(scene.overrides?.physics ?? {}),
  };
  const basePhysics = sanitizePhysicsConfig(composedPhysicsInput, defaults.physics);

  const composedCustomTrackInput: Partial<CustomTrackConfig> = {
    ...defaults.customTrack,
    lengthMeters: lengthBucket?.defaultMeters ?? defaults.customTrack.lengthMeters,
    elevationProfile: toyBox.elevation,
    ...(scene.overrides?.customTrack ?? {}),
  };
  const baseCustomTrack = sanitizeCustomTrackConfig(composedCustomTrackInput, defaults.customTrack);

  const envelope = resolveSceneEnvelope(
    {
      stageId: stageMeta.id,
      eventId: scene.event?.id ?? defaults.scene.event.id,
      finaleId: scene.finale?.id ?? defaults.scene.finale.id,
      trackStyleId: toyBox.trackStyleId,
      carCount: toyBox.carCount,
      customTrack: baseCustomTrack,
      trackLanes: basePhysics.trackLanes,
    },
    catalog,
  );

  const finalEventMeta = getEventMeta(envelope.eventId, catalog) ?? catalog.events[0];
  const finalFinaleMeta = getFinaleMeta(envelope.finaleId, catalog) ?? catalog.finales[0];

  const finalLighting: LightingMode = basePhysics.lightingMode;
  const finalSimSpeed = clampSimSpeed(basePhysics.simSpeed, toyBox.simSpeed);

  const finalPhysics: PhysicsConfig = {
    ...basePhysics,
    trackLanes: envelope.trackLanes,
    simSpeed: finalSimSpeed,
    lightingMode: finalLighting,
  };

  const finalCustomTrack: CustomTrackConfig = {
    ...baseCustomTrack,
    lengthMeters: envelope.lengthMeters,
    elevationProfile:
      baseCustomTrack.elevationProfile === 'any' ? 'any' : envelope.elevation,
  };

  const customCamera = resolveCameraRig(scene.overrides?.customCamera, defaults.customCamera);
  const customFleetSlots = (
    scene.overrides?.customFleetSlots ?? toyBox.customFleetSlots
  ).map((slot) => ({ ...slot }));

  const lockedSeed =
    scene.overrides?.lockedSeed !== undefined
      ? scene.overrides.lockedSeed
      : defaults.scene.lockedSeed;
  const autoVariety =
    scene.overrides?.autoVariety !== undefined
      ? Boolean(scene.overrides.autoVariety)
      : defaults.scene.autoVariety;

  return {
    schemaVersion: 5,
    id: scene.id,
    name: scene.name,
    description: scene.description ?? '',
    builtIn: Boolean(scene.builtIn),
    ...(scene.createdAt !== undefined ? { createdAt: scene.createdAt } : {}),
    stage: {
      id: envelope.stageId,
      lighting: finalLighting,
    },
    event: {
      id: envelope.eventId,
      ruleConfig: {
        ...finalEventMeta.defaultRuleConfig,
        ...(scene.event?.ruleConfig ?? {}),
      },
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
    trackStyleId: envelope.trackStyleId,
    length: envelope.lengthBucketId,
    width: envelope.widthBucketId,
    elevation: envelope.elevation,
    fleetId: toyBox.fleetId,
    carCount: envelope.carCount,
    soundPackId: toyBox.soundPackId,
    physicsProfileId: physicsProfile?.id ?? defaults.scene.physicsProfileId,
    lookThemeId: resolvedLookTheme?.id ?? defaults.scene.lookThemeId,
    cameraMode: toyBox.cameraMode,
    sirenMode: toyBox.sirenMode,
    emergencyLightsEnabled: toyBox.emergencyLightsEnabled,
    simSpeed: finalSimSpeed,
    lightingMode: finalLighting,
    physics: finalPhysics,
    customTrack: finalCustomTrack,
    customCamera,
    customFleetSlots,
    lockedSeed,
    autoVariety,
    tags: Array.isArray(scene.tags) ? [...scene.tags] : [],
    ...(scene.thumbnailHint ? { thumbnailHint: { ...scene.thumbnailHint } } : {}),
    coercions: envelope.coercions,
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
 * stripping stale visual physics overrides so the new Look Theme takes clean effect.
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

  if (!nextScene.overrides?.physics) {
    return nextScene;
  }

  const nextPhysicsOverrides: Partial<PhysicsConfig> = { ...nextScene.overrides.physics };
  for (const key of LOOK_THEME_VISUAL_KEYS) {
    delete nextPhysicsOverrides[key];
  }

  const hasPhysicsOverrides = Object.keys(nextPhysicsOverrides).length > 0;
  const nextOverrides = { ...nextScene.overrides };
  if (hasPhysicsOverrides) {
    nextOverrides.physics = nextPhysicsOverrides;
  } else {
    delete nextOverrides.physics;
  }

  return {
    ...nextScene,
    overrides: Object.keys(nextOverrides).length > 0 ? nextOverrides : undefined,
  };
}
