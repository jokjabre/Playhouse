import type {
  AiRoleId,
  CameraMode,
  CarSizeBucketId,
  CarSlotRandomField,
  ChassisId,
  CustomCameraRig,
  CustomFleetSlot,
  ElevationProfile,
  EmergencyGearId,
  FleetAiRoleId,
  FleetPresetId,
  LengthBucketId,
  LightingMode,
  LiveryId,
  PhysicsConfig,
  Scene,
  SceneCatalog,
  SceneOverrides,
  SirenMode,
  SoundPackId,
  ToyBoxRef,
  ToyBoxSpec,
  TrackConfig,
  TrackRef,
  TrackStyleId,
  VisualsConfig,
  WheelId,
  WidthBucketId,
} from '../types';
import {
  sanitizePhysicsConfig,
  sanitizeTrackConfig,
  sanitizeVisualsConfig,
} from './physicsConfigIo';
import {
  clampCarWidthMeters,
  clampSimSpeed,
  getCarSizeBucketMeta,
  getChassisMeta,
  getEmergencyGearMeta,
  getEventMeta,
  getFinaleMeta,
  getFleetMeta,
  getLengthBucketMeta,
  getLookThemeMeta,
  getPhysicsProfileMeta,
  getSoundPackMeta,
  getStageMeta,
  getToyBoxMeta,
  getTrackStyleMeta,
  getTrackTypeMeta,
  getWidthBucketMeta,
  SCENE_CATALOG,
} from './sceneCatalog';
import { cloneScene, DEFAULT_CUSTOM_CAMERA_RIG, getFactoryScene } from './scenes';

const VALID_CAMERAS: readonly CameraMode[] = [
  'auto',
  'tv',
  'chase',
  'front',
  'flyby',
  'diorama',
  'onboard',
  'custom',
];
const VALID_SIRENS: readonly SirenMode[] = ['off', 'smart', 'continuous'];
const VALID_LIGHTING: readonly LightingMode[] = ['day', 'sunset', 'night'];
const VALID_RANDOM_FIELDS: readonly CarSlotRandomField[] = [
  'chassis',
  'paint',
  'accent',
  'livery',
  'wheels',
  'wheelSize',
  'emergencyGear',
  'preferredRole',
];

function sanitizeRandomFields(raw: unknown): CarSlotRandomField[] {
  if (!Array.isArray(raw)) return [];
  const seen = new Set<CarSlotRandomField>();
  const out: CarSlotRandomField[] = [];
  for (const item of raw) {
    if (typeof item !== 'string') continue;
    const trimmed = item.trim() as CarSlotRandomField;
    if (VALID_RANDOM_FIELDS.includes(trimmed) && !seen.has(trimmed)) {
      seen.add(trimmed);
      out.push(trimmed);
    }
  }
  return out;
}

function sanitizeLocks(raw: unknown): Record<string, boolean> | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const out: Record<string, boolean> = {};
  for (const [key, value] of Object.entries(raw as Record<string, unknown>)) {
    const cleanKey = key.trim().slice(0, 32);
    if (!cleanKey || typeof value !== 'boolean') continue;
    out[cleanKey] = value;
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

function sanitizeHex(value: unknown, fallback: string): string {
  return typeof value === 'string' && /^#[0-9a-fA-F]{6}$/.test(value.trim())
    ? value.trim().toUpperCase()
    : fallback;
}

function sanitizeRecord(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return {};
  return JSON.parse(JSON.stringify(value)) as Record<string, unknown>;
}

function sanitizeRuleConfig(raw: unknown): Record<string, unknown> {
  const out = sanitizeRecord(raw);
  if ('packCatchUp' in out && typeof out.packCatchUp !== 'boolean') {
    delete out.packCatchUp;
  }
  return out;
}

export function sanitizeCustomCameraRig(
  partial?: Partial<CustomCameraRig> | null,
): CustomCameraRig {
  const num = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.max(lo, Math.min(hi, n));
  };
  const d = DEFAULT_CUSTOM_CAMERA_RIG;
  const p = partial ?? {};
  return {
    anchor:
      p.anchor === 'pack' ||
      p.anchor === 'lead-car' ||
      p.anchor === 'player-car' ||
      p.anchor === 'track-side'
        ? p.anchor
        : d.anchor,
    motion:
      p.motion === 'follow' || p.motion === 'orbit' || p.motion === 'pass-by'
        ? p.motion
        : d.motion,
    side: num(p.side, d.side, -18, 18),
    height: num(p.height, d.height, 1.5, 24),
    back: num(p.back, d.back, -16, 24),
    fov: num(p.fov, d.fov, 28, 78),
    orbitSpeed: num(p.orbitSpeed, d.orbitSpeed, -2.0, 2.0),
    lookAhead: num(p.lookAhead, d.lookAhead, 0, 18),
  };
}

function resolveRoleFromCatalog(
  value: unknown,
  catalog: Readonly<SceneCatalog>,
): AiRoleId {
  if (typeof value !== 'string') return 'auto';
  const clean = value.trim().toLowerCase();
  if (!clean) return 'auto';
  for (const role of catalog.aiRoles) {
    if (role.id === clean) return role.id;
    if (role.aliases?.some((alias) => alias.toLowerCase() === clean)) return role.id;
  }
  return 'auto';
}

export function sanitizeCustomFleetSlot(
  raw: unknown,
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): CustomFleetSlot | null {
  if (!raw || typeof raw !== 'object') return null;
  const obj = raw as Record<string, unknown>;

  const chassisMeta =
    getChassisMeta(typeof obj.chassis === 'string' ? obj.chassis : undefined, catalog) ??
    catalog.chassis[0];
  const fallbackSlot = chassisMeta.defaultSlot;

  const liveryIds = catalog.carOptions.liveries.map((l) => l.id);
  const wheelIds = catalog.carOptions.wheels.map((w) => w.id);
  const wheelSizeIds = (catalog.carOptions.wheelSizes ?? []).map((ws) => ws.id);

  const livery =
    typeof obj.livery === 'string' && liveryIds.includes(obj.livery as LiveryId)
      ? (obj.livery as LiveryId)
      : fallbackSlot.livery;

  const wheels =
    typeof obj.wheels === 'string' && wheelIds.includes(obj.wheels as WheelId)
      ? (obj.wheels as WheelId)
      : (fallbackSlot.wheels ?? catalog.carOptions.wheels[0]?.id ?? 'chrome-5spoke');

  const rawWheelSize = typeof obj.wheelSize === 'string' ? obj.wheelSize.trim().toLowerCase() : '';
  const wheelSize =
    rawWheelSize && wheelSizeIds.includes(rawWheelSize as NonNullable<CustomFleetSlot['wheelSize']>)
      ? (rawWheelSize as NonNullable<CustomFleetSlot['wheelSize']>)
      : 'stock';

  const gearMeta =
    typeof obj.emergencyGear === 'string'
      ? getEmergencyGearMeta(obj.emergencyGear, catalog)
      : undefined;
  const emergencyGear: EmergencyGearId = gearMeta ? gearMeta.id : fallbackSlot.emergencyGear;

  const preferredRole = resolveRoleFromCatalog(obj.preferredRole, catalog);
  const randomFields = sanitizeRandomFields(obj.randomFields);

  return {
    ...(typeof obj.name === 'string' && obj.name.trim().length > 0
      ? { name: obj.name.trim().slice(0, 32) }
      : {}),
    chassis: chassisMeta.id as ChassisId,
    paintHex: sanitizeHex(obj.paintHex, fallbackSlot.paintHex),
    accentHex: sanitizeHex(obj.accentHex, fallbackSlot.accentHex),
    livery,
    wheels,
    ...(wheelSize !== 'stock' ? { wheelSize } : {}),
    emergencyGear,
    ...(preferredRole !== 'auto' ? { preferredRole } : {}),
    ...(obj.isDriver === true ? { isDriver: true } : {}),
    ...(randomFields.length > 0 ? { randomFields } : {}),
  };
}

function sanitizeCustomFleetSlots(
  rawSlots: unknown,
  catalog: Readonly<SceneCatalog>,
): CustomFleetSlot[] {
  if (!Array.isArray(rawSlots)) return [];
  const slots = rawSlots
    .map((entry) => sanitizeCustomFleetSlot(entry, catalog))
    .filter((entry): entry is CustomFleetSlot => entry !== null)
    .slice(0, 16);

  let foundDriver = false;
  return slots.map((slot) => {
    if (!slot.isDriver) return slot;
    if (foundDriver) {
      const { isDriver: _drop, ...rest } = slot;
      return rest;
    }
    foundDriver = true;
    return slot;
  });
}

function sanitizeTrackRef(
  rawTrack: unknown,
  fallback: TrackRef,
  catalog: Readonly<SceneCatalog>,
): TrackRef {
  const defaults = catalog.defaults.scene.track;
  const obj =
    rawTrack && typeof rawTrack === 'object' && !Array.isArray(rawTrack)
      ? (rawTrack as Record<string, unknown>)
      : {};

  const trackTypeMeta =
    getTrackTypeMeta(typeof obj.id === 'string' ? obj.id : fallback.id, catalog) ??
    getTrackTypeMeta(defaults.id, catalog);

  const style: TrackStyleId =
    typeof obj.style === 'string' &&
    (obj.style === 'custom' || Boolean(getTrackStyleMeta(obj.style, catalog)))
      ? (obj.style as TrackStyleId)
      : ((fallback.style ?? defaults.style) as TrackStyleId);

  const length: LengthBucketId =
    typeof obj.length === 'string' && getLengthBucketMeta(obj.length, catalog)
      ? (obj.length as LengthBucketId)
      : ((fallback.length ?? defaults.length) as LengthBucketId);

  const width: WidthBucketId =
    typeof obj.width === 'string' && getWidthBucketMeta(obj.width, catalog)
      ? (obj.width as WidthBucketId)
      : ((fallback.width ?? defaults.width) as WidthBucketId);

  const elevation: ElevationProfile =
    obj.elevation === 'any' ||
    obj.elevation === 'downhill' ||
    obj.elevation === 'rolling' ||
    obj.elevation === 'flat'
      ? (obj.elevation as ElevationProfile)
      : (fallback.elevation ?? defaults.elevation);

  return {
    id: trackTypeMeta?.id ?? defaults.id,
    style,
    length,
    width,
    elevation,
    trackConfig: sanitizeRecord(obj.trackConfig ?? fallback.trackConfig),
  };
}

function sanitizeToyBoxRef(
  rawToyBox: unknown,
  fallback: ToyBoxRef,
  catalog: Readonly<SceneCatalog>,
): ToyBoxRef {
  if (typeof rawToyBox === 'string') {
    const trimmed = rawToyBox.trim();
    if (getToyBoxMeta(trimmed, catalog)) {
      return trimmed;
    }
    return typeof fallback === 'string' ? fallback : { ...fallback };
  }

  if (!rawToyBox || typeof rawToyBox !== 'object' || Array.isArray(rawToyBox)) {
    return typeof fallback === 'string' ? fallback : { ...fallback };
  }

  const obj = rawToyBox as Record<string, unknown>;
  const spec: ToyBoxSpec = {};

  if (typeof obj.id === 'string' && getToyBoxMeta(obj.id.trim(), catalog)) {
    spec.id = obj.id.trim();
  }
  if (
    typeof obj.fleetId === 'string' &&
    (obj.fleetId === 'custom' || Boolean(getFleetMeta(obj.fleetId, catalog)))
  ) {
    spec.fleetId = obj.fleetId as FleetPresetId;
  }
  if (typeof obj.carCount === 'number' && Number.isFinite(obj.carCount)) {
    spec.carCount = Math.max(1, Math.min(16, Math.round(obj.carCount)));
  }
  if (typeof obj.carSize === 'string' && getCarSizeBucketMeta(obj.carSize, catalog)) {
    spec.carSize = obj.carSize as CarSizeBucketId;
  }
  if (typeof obj.fleetChassis === 'string' && obj.fleetChassis.trim().length > 0) {
    const chassisMeta = getChassisMeta(obj.fleetChassis.trim(), catalog);
    if (chassisMeta) {
      spec.fleetChassis = chassisMeta.id as ChassisId;
    }
  }
  if (typeof obj.fleetAiRole === 'string') {
    const cleanRole = obj.fleetAiRole.trim().toLowerCase();
    if (cleanRole === 'random') {
      spec.fleetAiRole = 'random' as FleetAiRoleId;
    } else {
      const resolvedRole = resolveRoleFromCatalog(cleanRole, catalog);
      if (resolvedRole !== 'auto') {
        spec.fleetAiRole = resolvedRole;
      }
    }
  }
  if (typeof obj.soundPackId === 'string' && getSoundPackMeta(obj.soundPackId, catalog)) {
    spec.soundPackId = obj.soundPackId as SoundPackId;
  }
  if (
    typeof obj.physicsProfileId === 'string' &&
    getPhysicsProfileMeta(obj.physicsProfileId, catalog)
  ) {
    spec.physicsProfileId = obj.physicsProfileId;
  }
  if (typeof obj.lookThemeId === 'string' && getLookThemeMeta(obj.lookThemeId, catalog)) {
    spec.lookThemeId = obj.lookThemeId;
  }
  if (
    typeof obj.cameraMode === 'string' &&
    VALID_CAMERAS.includes(obj.cameraMode as CameraMode)
  ) {
    spec.cameraMode = obj.cameraMode as CameraMode;
  }
  if (typeof obj.sirenMode === 'string' && VALID_SIRENS.includes(obj.sirenMode as SirenMode)) {
    spec.sirenMode = obj.sirenMode as SirenMode;
  }
  if (typeof obj.emergencyLightsEnabled === 'boolean') {
    spec.emergencyLightsEnabled = obj.emergencyLightsEnabled;
  }
  if (obj.simSpeed !== undefined && Number.isFinite(Number(obj.simSpeed))) {
    spec.simSpeed = clampSimSpeed(obj.simSpeed);
  }
  if (Array.isArray(obj.customFleetSlots)) {
    spec.customFleetSlots = sanitizeCustomFleetSlots(obj.customFleetSlots, catalog);
  }

  if (Object.keys(spec).length === 0) {
    return typeof fallback === 'string' ? fallback : { ...fallback };
  }
  return spec;
}

function sanitizeSparsePhysics(raw: unknown): Partial<PhysicsConfig> | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const obj = raw as Record<string, unknown>;
  const full = sanitizePhysicsConfig(obj as Partial<PhysicsConfig>);
  const out: Partial<PhysicsConfig> = {};
  for (const key of Object.keys(full) as Array<keyof PhysicsConfig>) {
    if (Object.prototype.hasOwnProperty.call(obj, key) && obj[key] !== undefined) {
      (out as Record<string, unknown>)[key] = full[key];
    }
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

function sanitizeSparseVisuals(raw: unknown): Partial<VisualsConfig> | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const obj = raw as Record<string, unknown>;
  const full = sanitizeVisualsConfig(obj as Partial<VisualsConfig>);
  const out: Partial<VisualsConfig> = {};
  for (const key of Object.keys(full) as Array<keyof VisualsConfig>) {
    if (Object.prototype.hasOwnProperty.call(obj, key) && obj[key] !== undefined) {
      (out as Record<string, unknown>)[key] = full[key];
    }
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

function sanitizeSparseTrack(raw: unknown): Partial<TrackConfig> | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const obj = raw as Record<string, unknown>;
  const full = sanitizeTrackConfig(obj as Partial<TrackConfig>);
  const out: Partial<TrackConfig> = {};
  for (const key of Object.keys(full) as Array<keyof TrackConfig>) {
    if (Object.prototype.hasOwnProperty.call(obj, key) && obj[key] !== undefined) {
      (out as Record<string, unknown>)[key] = full[key];
    }
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

function sanitizeSparseCustomCamera(raw: unknown): Partial<CustomCameraRig> | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const obj = raw as Record<string, unknown>;
  const full = sanitizeCustomCameraRig(obj as Partial<CustomCameraRig>);
  const out: Partial<CustomCameraRig> = {};
  for (const key of Object.keys(full) as Array<keyof CustomCameraRig>) {
    if (Object.prototype.hasOwnProperty.call(obj, key) && obj[key] !== undefined) {
      (out as Record<string, unknown>)[key] = full[key];
    }
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

function sanitizeOverrides(
  raw: unknown,
  catalog: Readonly<SceneCatalog>,
): SceneOverrides | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const obj = raw as Record<string, unknown>;
  const out: SceneOverrides = {};

  const physics = sanitizeSparsePhysics(obj.physics);
  if (physics) out.physics = physics;

  const visuals = sanitizeSparseVisuals(obj.visuals);
  if (visuals) out.visuals = visuals;

  const track = sanitizeSparseTrack(obj.track);
  if (track) out.track = track;

  if (typeof obj.carWidthMeters === 'number' && Number.isFinite(obj.carWidthMeters)) {
    out.carWidthMeters = clampCarWidthMeters(obj.carWidthMeters, catalog);
  }

  const customCamera = sanitizeSparseCustomCamera(obj.customCamera);
  if (customCamera) out.customCamera = customCamera;

  if (Array.isArray(obj.customFleetSlots)) {
    out.customFleetSlots = sanitizeCustomFleetSlots(obj.customFleetSlots, catalog);
  }
  if (obj.lockedSeed === null) {
    out.lockedSeed = null;
  } else if (typeof obj.lockedSeed === 'number' && Number.isFinite(obj.lockedSeed)) {
    out.lockedSeed = Math.floor(Math.abs(obj.lockedSeed));
  }
  if (typeof obj.autoVariety === 'boolean') {
    out.autoVariety = obj.autoVariety;
  }

  return Object.keys(out).length > 0 ? out : undefined;
}

export function sanitizeScene(
  partial?: Partial<Scene> | null,
  fallback: Scene = getFactoryScene(),
  catalog: Readonly<SceneCatalog> = SCENE_CATALOG,
): Scene {
  const base = cloneScene(fallback);
  if (!partial || typeof partial !== 'object') return base;

  const stageObj =
    partial.stage && typeof partial.stage === 'object' ? partial.stage : base.stage;
  const stageMeta = getStageMeta(stageObj.id, catalog) ?? getStageMeta(base.stage.id, catalog);
  const lighting: LightingMode =
    typeof stageObj.lighting === 'string' &&
    VALID_LIGHTING.includes(stageObj.lighting as LightingMode)
      ? (stageObj.lighting as LightingMode)
      : base.stage.lighting;

  const track = sanitizeTrackRef(partial.track, base.track, catalog);

  const eventObj =
    partial.event && typeof partial.event === 'object' ? partial.event : base.event;
  const eventMeta = getEventMeta(eventObj.id, catalog) ?? getEventMeta(base.event.id, catalog);

  const finaleObj =
    partial.finale && typeof partial.finale === 'object' ? partial.finale : base.finale;
  const finaleMeta =
    getFinaleMeta(finaleObj.id, catalog) ?? getFinaleMeta(base.finale.id, catalog);

  const toyBox = sanitizeToyBoxRef(partial.toyBox, base.toyBox, catalog);
  const overrides = sanitizeOverrides(partial.overrides, catalog);

  const tags = Array.isArray(partial.tags)
    ? partial.tags
        .filter((t): t is string => typeof t === 'string' && t.trim().length > 0)
        .map((t) => t.trim().toLowerCase().slice(0, 24))
        .slice(0, 8)
    : base.tags;

  const rawImageData =
    partial.thumbnailHint && typeof partial.thumbnailHint === 'object'
      ? (partial.thumbnailHint as { imageData?: unknown }).imageData
      : undefined;
  const sanitizedImageData =
    typeof rawImageData === 'string' &&
    rawImageData.length > 0 &&
    rawImageData.length <= 120000 &&
    /^data:image\/(?:jpeg|webp|png);base64,[A-Za-z0-9+/=]+$/.test(rawImageData.trim())
      ? rawImageData.trim()
      : undefined;

  const thumbnailHint =
    partial.thumbnailHint && typeof partial.thumbnailHint === 'object'
      ? {
          ...(typeof partial.thumbnailHint.accentHex === 'string'
            ? { accentHex: sanitizeHex(partial.thumbnailHint.accentHex, '#E87A3E') }
            : {}),
          ...(typeof partial.thumbnailHint.badgeLabel === 'string' &&
          partial.thumbnailHint.badgeLabel.trim().length > 0
            ? { badgeLabel: partial.thumbnailHint.badgeLabel.trim().slice(0, 16) }
            : {}),
          ...(typeof partial.thumbnailHint.icon === 'string' &&
          partial.thumbnailHint.icon.trim().length > 0
            ? { icon: partial.thumbnailHint.icon.trim().slice(0, 32) }
            : {}),
          ...(sanitizedImageData ? { imageData: sanitizedImageData } : {}),
        }
      : base.thumbnailHint;

  const locks =
    partial.locks !== undefined
      ? sanitizeLocks(partial.locks)
      : base.locks
        ? sanitizeLocks(base.locks)
        : undefined;

  return {
    schemaVersion: 6,
    id:
      typeof partial.id === 'string' && partial.id.trim().length > 0
        ? partial.id.trim().slice(0, 64)
        : base.id,
    name:
      typeof partial.name === 'string' && partial.name.trim().length > 0
        ? partial.name.trim().slice(0, 48)
        : base.name,
    ...(typeof partial.description === 'string'
      ? { description: partial.description.trim().slice(0, 140) }
      : base.description !== undefined
        ? { description: base.description }
        : {}),
    builtIn: Boolean(partial.builtIn),
    ...(typeof partial.createdAt === 'number' && Number.isFinite(partial.createdAt)
      ? { createdAt: partial.createdAt }
      : base.createdAt !== undefined
        ? { createdAt: base.createdAt }
        : {}),
    stage: {
      id: stageMeta?.id ?? catalog.defaults.scene.stage.id,
      lighting,
    },
    track,
    event: {
      id: eventMeta?.id ?? catalog.defaults.scene.event.id,
      ruleConfig: sanitizeRuleConfig(eventObj.ruleConfig),
    },
    finale: {
      id: finaleMeta?.id ?? catalog.defaults.scene.finale.id,
      finaleConfig: sanitizeRecord(finaleObj.finaleConfig),
    },
    toyBox,
    ...(overrides ? { overrides } : {}),
    ...(tags && tags.length > 0 ? { tags } : {}),
    ...(thumbnailHint && Object.keys(thumbnailHint).length > 0 ? { thumbnailHint } : {}),
    ...(locks ? { locks } : {}),
  };
}

export function serializeScene(scene: Scene): string {
  const clean = sanitizeScene(scene);
  return JSON.stringify(
    {
      app: 'playhouse-scene',
      version: 6,
      exportedAt: new Date().toISOString(),
      scene: clean,
    },
    null,
    2,
  );
}

export function parseSceneJson(rawText: string): { scene: Scene } | { error: string } {
  try {
    const parsed = JSON.parse(rawText);
    if (!parsed || typeof parsed !== 'object') {
      return { error: 'Invalid JSON: expected an object.' };
    }
    const candidate = (parsed as Record<string, unknown>).scene ?? parsed;
    if (!candidate || typeof candidate !== 'object' || Array.isArray(candidate)) {
      return { error: 'Missing scene object in JSON file.' };
    }
    const obj = candidate as Record<string, unknown>;
    if (
      typeof obj.stage !== 'object' &&
      typeof obj.track !== 'object' &&
      typeof obj.event !== 'object' &&
      typeof obj.finale !== 'object' &&
      obj.toyBox === undefined
    ) {
      return { error: 'JSON does not look like a v6 Playhouse Scene.' };
    }
    const sanitized = sanitizeScene({
      ...(obj as Partial<Scene>),
      id: `imported-scene-${Date.now()}`,
      builtIn: false,
      createdAt: Date.now(),
    });
    return { scene: sanitized };
  } catch {
    return { error: 'Could not parse JSON. Check file syntax.' };
  }
}
