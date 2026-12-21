import type {
  CameraAnchor,
  CameraMode,
  CameraMotion,
  CarFieldModes,
  ChassisId,
  CustomCameraRig,
  CustomFleetSlot,
  FleetPresetId,
  LightbarKind,
  LightingMode,
  LiveryId,
  ShowPreset,
  ShowPresetThumbnailHint,
  SirenKind,
  SirenMode,
  SoundPackId,
  StartMode,
  WheelId,
} from '../types';
import {
  sanitizeCustomTrackConfig,
  sanitizePhysicsConfig,
} from './physicsConfigIo';
import {
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  ENDLESS_FINISH_TYPE_ID,
} from './sceneCatalog';
import {
  cloneShowPreset,
  DEFAULT_CUSTOM_CAMERA_RIG,
  getFactoryShowPreset,
} from './showPresets';

const VALID_CHASSIS: ReadonlySet<string> = new Set<ChassisId>([
  'twin-mill',
  'apex-proto',
  'baja-gt',
  'police-cruiser',
  'fire-truck',
  'ambulance',
  'monster-truck',
  'santa-camper',
]);

const VALID_LIVERIES: ReadonlySet<string> = new Set<LiveryId>([
  'clean',
  'rally-stripes',
  'flames',
  'checkered',
  'police',
  'fire-rescue',
  'ambulance',
]);

const VALID_LIGHTBARS: ReadonlySet<string> = new Set<LightbarKind>([
  'none',
  'police-rb',
  'fire-red',
  'ambulance-rbw',
  'amber-hazard',
]);

const VALID_SIRENS: ReadonlySet<string> = new Set<SirenKind>(['none', 'police', 'fire', 'ambulance']);
const VALID_WHEELS: ReadonlySet<string> = new Set<WheelId>([
  'chrome-5spoke',
  'gold-mesh',
  'aero-disc',
  'redline',
]);
const VALID_BASIC_MODES: ReadonlySet<string> = new Set(['fixed', 'random-all']);
const VALID_CHASSIS_MODES: ReadonlySet<string> = new Set([
  'fixed',
  'random-all',
  'random-racers',
  'random-emergency',
]);
const VALID_LIVERY_MODES: ReadonlySet<string> = new Set(['fixed', 'random-all', 'random-styled']);
const VALID_LIGHTBAR_MODES: ReadonlySet<string> = new Set(['fixed', 'random-all', 'random-active']);
const VALID_SIREN_FIELD_MODES: ReadonlySet<string> = new Set([
  'fixed',
  'random-all',
  'random-active',
  'match-lightbar',
]);
const VALID_SIREN_MODES: ReadonlySet<string> = new Set<SirenMode>(['off', 'smart', 'continuous']);
const VALID_LIGHTING_MODES: ReadonlySet<string> = new Set<LightingMode>(['day', 'sunset', 'night']);
const VALID_SOUND_PACKS: ReadonlySet<string> = new Set<SoundPackId>([
  'plastic-toy',
  'diecast-metal',
  'real-cars',
]);
const VALID_START_MODES: ReadonlySet<string> = new Set<StartMode>(['race', 'show']);
const VALID_FLEETS: ReadonlySet<string> = new Set<FleetPresetId>([
  'rainbow',
  'police-chase',
  'fire-rescue',
  'emergency-mix',
  'muscle-monster',
  'all-police',
  'christmas-campers',
  'custom',
]);
const VALID_CAMERAS: ReadonlySet<string> = new Set<CameraMode>([
  'auto',
  'tv',
  'chase',
  'front',
  'flyby',
  'hood',
  'custom',
]);
const VALID_CAMERA_ANCHORS: ReadonlySet<string> = new Set<CameraAnchor>([
  'pack',
  'lead-car',
  'player-car',
  'track-side',
]);
const VALID_CAMERA_MOTIONS: ReadonlySet<string> = new Set<CameraMotion>([
  'follow',
  'orbit',
  'pass-by',
]);

const HEX_RE = /^#[0-9a-fA-F]{6}$/;

function sanitizeHex(value: unknown, fallback: string): string {
  if (typeof value !== 'string') return fallback;
  const trimmed = value.trim();
  return HEX_RE.test(trimmed) ? trimmed.toUpperCase() : fallback;
}

function clampNumber(value: unknown, fallback: number, min: number, max: number): number {
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(min, Math.min(max, n));
}

function sanitizeOptionalString(value: unknown, fallback: string | undefined, maxLen: number): string | undefined {
  if (typeof value === 'string') {
    const trimmed = value.trim();
    return trimmed.length > 0 ? trimmed.slice(0, maxLen) : undefined;
  }
  return fallback;
}

function cloneJsonSafe(value: unknown): unknown {
  if (Array.isArray(value)) {
    return value.map((item) => cloneJsonSafe(item));
  }
  if (value && typeof value === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      if (v !== undefined) {
        out[k] = cloneJsonSafe(v);
      }
    }
    return out;
  }
  return value;
}

function sanitizeConfigRecord(
  raw: unknown,
  fallback?: Record<string, unknown>,
): Record<string, unknown> {
  if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
    return cloneJsonSafe(raw) as Record<string, unknown>;
  }
  if (fallback && typeof fallback === 'object' && !Array.isArray(fallback)) {
    return cloneJsonSafe(fallback) as Record<string, unknown>;
  }
  return {};
}

function sanitizeThumbnailHint(
  raw: unknown,
  fallback?: ShowPresetThumbnailHint,
): ShowPresetThumbnailHint | undefined {
  if (raw === undefined) {
    return fallback ? { ...fallback } : undefined;
  }
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return fallback ? { ...fallback } : undefined;
  }
  const obj = raw as Record<string, unknown>;
  const hint: ShowPresetThumbnailHint = {};
  if (typeof obj.accentHex === 'string' && HEX_RE.test(obj.accentHex.trim())) {
    hint.accentHex = obj.accentHex.trim().toUpperCase();
  }
  if (typeof obj.badgeLabel === 'string' && obj.badgeLabel.trim().length > 0) {
    hint.badgeLabel = obj.badgeLabel.trim().slice(0, 32);
  }
  if (typeof obj.icon === 'string' && obj.icon.trim().length > 0) {
    hint.icon = obj.icon.trim().slice(0, 64);
  }
  return Object.keys(hint).length > 0 ? hint : undefined;
}

export function migrateLegacyCameraMode(
  raw: unknown,
): { mode: CameraMode; rigPatch?: Partial<CustomCameraRig> } {
  if (raw === 'action') return { mode: 'auto' };
  if (raw === 'broadcast') return { mode: 'tv' };
  if (raw === 'spin') return { mode: 'custom', rigPatch: { motion: 'orbit', orbitSpeed: 0.45 } };
  if (raw === 'orbit') return { mode: 'custom', rigPatch: { motion: 'orbit', orbitSpeed: 0 } };
  if (typeof raw === 'string' && VALID_CAMERAS.has(raw)) {
    return { mode: raw as CameraMode };
  }
  return { mode: 'auto' };
}

export function sanitizeCustomCameraRig(
  raw?: Partial<CustomCameraRig> | null,
): CustomCameraRig {
  const src = raw && typeof raw === 'object' ? raw : {};
  const anchor: CameraAnchor =
    typeof src.anchor === 'string' && VALID_CAMERA_ANCHORS.has(src.anchor)
      ? (src.anchor as CameraAnchor)
      : DEFAULT_CUSTOM_CAMERA_RIG.anchor;
  const motion: CameraMotion =
    typeof src.motion === 'string' && VALID_CAMERA_MOTIONS.has(src.motion)
      ? (src.motion as CameraMotion)
      : DEFAULT_CUSTOM_CAMERA_RIG.motion;
  return {
    anchor,
    motion,
    side: clampNumber(src.side, DEFAULT_CUSTOM_CAMERA_RIG.side, -18, 18),
    height: clampNumber(src.height, DEFAULT_CUSTOM_CAMERA_RIG.height, 1.5, 24),
    back: clampNumber(src.back, DEFAULT_CUSTOM_CAMERA_RIG.back, -16, 24),
    fov: clampNumber(src.fov, DEFAULT_CUSTOM_CAMERA_RIG.fov, 28, 78),
    orbitSpeed: clampNumber(src.orbitSpeed, DEFAULT_CUSTOM_CAMERA_RIG.orbitSpeed, -2.0, 2.0),
    lookAhead: clampNumber(src.lookAhead, DEFAULT_CUSTOM_CAMERA_RIG.lookAhead, 0, 18),
  };
}

function sanitizeCarFieldModes(raw: unknown): CarFieldModes | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const src = raw as Record<string, unknown>;
  const out: CarFieldModes = {};

  if (typeof src.chassis === 'string' && VALID_CHASSIS_MODES.has(src.chassis) && src.chassis !== 'fixed') {
    out.chassis = src.chassis as CarFieldModes['chassis'];
  }
  if (typeof src.paintHex === 'string' && VALID_BASIC_MODES.has(src.paintHex) && src.paintHex !== 'fixed') {
    out.paintHex = 'random-all';
  }
  if (typeof src.accentHex === 'string' && VALID_BASIC_MODES.has(src.accentHex) && src.accentHex !== 'fixed') {
    out.accentHex = 'random-all';
  }
  if (
    typeof src.windowTintHex === 'string' &&
    VALID_BASIC_MODES.has(src.windowTintHex) &&
    src.windowTintHex !== 'fixed'
  ) {
    out.windowTintHex = 'random-all';
  }
  if (typeof src.livery === 'string' && VALID_LIVERY_MODES.has(src.livery) && src.livery !== 'fixed') {
    out.livery = src.livery as CarFieldModes['livery'];
  }
  if (typeof src.wheels === 'string' && VALID_BASIC_MODES.has(src.wheels) && src.wheels !== 'fixed') {
    out.wheels = 'random-all';
  }
  if (typeof src.hasSunroof === 'string' && VALID_BASIC_MODES.has(src.hasSunroof) && src.hasSunroof !== 'fixed') {
    out.hasSunroof = 'random-all';
  }
  if (typeof src.lightbar === 'string' && VALID_LIGHTBAR_MODES.has(src.lightbar) && src.lightbar !== 'fixed') {
    out.lightbar = src.lightbar as CarFieldModes['lightbar'];
  }
  if (
    typeof src.sirenKind === 'string' &&
    VALID_SIREN_FIELD_MODES.has(src.sirenKind) &&
    src.sirenKind !== 'fixed'
  ) {
    out.sirenKind = src.sirenKind as CarFieldModes['sirenKind'];
  }
  if (typeof src.weightBias === 'string' && VALID_BASIC_MODES.has(src.weightBias) && src.weightBias !== 'fixed') {
    out.weightBias = 'random-all';
  }
  if (typeof src.gripBias === 'string' && VALID_BASIC_MODES.has(src.gripBias) && src.gripBias !== 'fixed') {
    out.gripBias = 'random-all';
  }
  if (
    typeof src.downforceBias === 'string' &&
    VALID_BASIC_MODES.has(src.downforceBias) &&
    src.downforceBias !== 'fixed'
  ) {
    out.downforceBias = 'random-all';
  }

  return Object.keys(out).length > 0 ? out : undefined;
}

export function sanitizeCustomFleetSlot(raw: unknown): CustomFleetSlot | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const chassis: ChassisId =
    typeof obj.chassis === 'string' && VALID_CHASSIS.has(obj.chassis)
      ? (obj.chassis as ChassisId)
      : 'apex-proto';
  const livery: LiveryId =
    typeof obj.livery === 'string' && VALID_LIVERIES.has(obj.livery)
      ? (obj.livery as LiveryId)
      : 'clean';
  const wheels: WheelId =
    typeof obj.wheels === 'string' && VALID_WHEELS.has(obj.wheels)
      ? (obj.wheels as WheelId)
      : 'chrome-5spoke';
  const lightbar: LightbarKind =
    typeof obj.lightbar === 'string' && VALID_LIGHTBARS.has(obj.lightbar)
      ? (obj.lightbar as LightbarKind)
      : 'none';
  const sirenKind: SirenKind =
    typeof obj.sirenKind === 'string' && VALID_SIRENS.has(obj.sirenKind)
      ? (obj.sirenKind as SirenKind)
      : 'none';
  const name =
    typeof obj.name === 'string' && obj.name.trim().length > 0
      ? obj.name.trim().slice(0, 32)
      : undefined;
  const fieldModes = sanitizeCarFieldModes(obj.fieldModes);
  const isDriver = obj.isDriver === true;

  return {
    chassis,
    paintHex: sanitizeHex(obj.paintHex, '#0E72ED'),
    accentHex: sanitizeHex(obj.accentHex, '#FFFFFF'),
    livery,
    wheels,
    windowTintHex: sanitizeHex(obj.windowTintHex, '#0F1B2E'),
    hasSunroof: typeof obj.hasSunroof === 'boolean' ? obj.hasSunroof : false,
    weightBias: clampNumber(obj.weightBias, 0.5, 0, 1),
    gripBias: clampNumber(obj.gripBias, 0.5, 0, 1),
    downforceBias: clampNumber(obj.downforceBias, 0.5, 0, 1),
    lightbar,
    sirenKind,
    ...(name ? { name } : {}),
    ...(isDriver ? { isDriver: true } : {}),
    ...(fieldModes ? { fieldModes } : {}),
  };
}

export function sanitizeShowPreset(
  raw: Partial<ShowPreset> | null | undefined,
  fallback?: ShowPreset,
): ShowPreset {
  const base = fallback ? cloneShowPreset(fallback) : getFactoryShowPreset();
  if (!raw || typeof raw !== 'object') return base;

  const simSpeed = clampNumber(
    raw.simSpeed ?? raw.physics?.simSpeed,
    base.simSpeed,
    0.35,
    1.4,
  );
  const lightingMode: LightingMode =
    typeof raw.lightingMode === 'string' && VALID_LIGHTING_MODES.has(raw.lightingMode)
      ? (raw.lightingMode as LightingMode)
      : typeof raw.physics?.lightingMode === 'string' && VALID_LIGHTING_MODES.has(raw.physics.lightingMode)
        ? (raw.physics.lightingMode as LightingMode)
        : base.lightingMode;

  const carCount = Math.round(clampNumber(raw.carCount, base.carCount, 1, 16));
  const rawValidStartMode: StartMode | undefined =
    typeof raw.startMode === 'string' && VALID_START_MODES.has(raw.startMode)
      ? (raw.startMode as StartMode)
      : undefined;
  const fleetId: FleetPresetId =
    typeof raw.fleetId === 'string' && VALID_FLEETS.has(raw.fleetId)
      ? (raw.fleetId as FleetPresetId)
      : base.fleetId;
  const sirenMode: SirenMode =
    typeof raw.sirenMode === 'string' && VALID_SIREN_MODES.has(raw.sirenMode)
      ? (raw.sirenMode as SirenMode)
      : base.sirenMode;
  const soundPack: SoundPackId | undefined =
    typeof raw.soundPack === 'string' && VALID_SOUND_PACKS.has(raw.soundPack)
      ? (raw.soundPack as SoundPackId)
      : base.soundPack;
  const migratedCamera =
    raw.cameraMode !== undefined ? migrateLegacyCameraMode(raw.cameraMode) : null;
  const cameraMode: CameraMode = migratedCamera ? migratedCamera.mode : base.cameraMode;
  const customCamera: CustomCameraRig = sanitizeCustomCameraRig({
    ...base.customCamera,
    ...(migratedCamera?.rigPatch ?? {}),
    ...(raw.customCamera ?? {}),
  });

  const rawSlots = Array.isArray(raw.customFleetSlots) ? raw.customFleetSlots : base.customFleetSlots;
  const customFleetSlots: CustomFleetSlot[] = [];
  let hasDriverPin = false;
  for (const slot of rawSlots) {
    const clean = sanitizeCustomFleetSlot(slot);
    if (clean) {
      if (clean.isDriver) {
        if (hasDriverPin) {
          delete clean.isDriver;
        } else {
          hasDriverPin = true;
        }
      }
      customFleetSlots.push(clean);
    }
    if (customFleetSlots.length >= 16) break;
  }

  let lockedSeed: number | null = base.lockedSeed;
  if (raw.lockedSeed === null) {
    lockedSeed = null;
  } else if (typeof raw.lockedSeed === 'number' && Number.isFinite(raw.lockedSeed) && raw.lockedSeed > 0) {
    lockedSeed = Math.floor(raw.lockedSeed);
  }

  const sanitizedPhysics = sanitizePhysicsConfig({
    ...base.physics,
    ...(raw.physics ?? {}),
    simSpeed,
    lightingMode,
  });

  const cleanTags = Array.isArray(raw.tags)
    ? raw.tags
        .filter((t): t is string => typeof t === 'string' && t.trim().length > 0)
        .map((t) => t.trim().slice(0, 24))
        .slice(0, 8)
    : base.tags;

  const schemaVersion =
    typeof raw.schemaVersion === 'number' &&
    Number.isFinite(raw.schemaVersion) &&
    raw.schemaVersion >= 1
      ? Math.floor(raw.schemaVersion)
      : (base.schemaVersion ?? 4);

  const rawTrackStyle =
    typeof raw.trackStyleId === 'string' && raw.trackStyleId.trim().length > 0
      ? raw.trackStyleId.trim()
      : base.trackStyleId;
  const legacyStyleMap: Record<string, string> = {
    anything: 'mixed',
    'show-jumping': 'hill-jumps',
    'jumps-slopes': 'hill-jumps',
    'grand-flow': 'flow',
    'stunt-park': 'stunts',
    'base-jump': 'hill-jumps',
    'endless-no-finish': 'mixed',
  };
  const trackStyleId = legacyStyleMap[rawTrackStyle] ?? rawTrackStyle;
  const wasLegacyEndlessStyle = rawTrackStyle === 'endless-no-finish';

  // Deterministic v1/v2/v3 -> v4 scene composition migration
  const rawLocationId = sanitizeOptionalString(raw.locationId, undefined, 32);
  const locationId =
    rawLocationId ??
    sanitizeOptionalString(base.locationId, undefined, 32) ??
    DEFAULT_LOCATION_ID;

  const rawRaceTypeId = sanitizeOptionalString(raw.raceTypeId, undefined, 32);
  const rawRunMode = sanitizeOptionalString(raw.runMode, undefined, 32);
  let raceTypeId =
    rawRaceTypeId ??
    rawRunMode ??
    rawValidStartMode ??
    (wasLegacyEndlessStyle ? 'endless' : undefined) ??
    sanitizeOptionalString(base.raceTypeId, undefined, 32) ??
    (VALID_START_MODES.has(base.startMode) ? base.startMode : undefined) ??
    DEFAULT_RACE_TYPE_ID;

  const rawFinishTypeId = sanitizeOptionalString(raw.finishTypeId, undefined, 32);
  const rawFinishMode = sanitizeOptionalString(raw.finishMode, undefined, 32);
  let finishTypeId =
    rawFinishTypeId ??
    rawFinishMode ??
    (wasLegacyEndlessStyle ? ENDLESS_FINISH_TYPE_ID : undefined) ??
    sanitizeOptionalString(base.finishTypeId, undefined, 32) ??
    DEFAULT_FINISH_TYPE_ID;

  if (finishTypeId === 'ocean-splash') {
    finishTypeId = 'water-splash';
  } else if (finishTypeId === 'endless') {
    finishTypeId = ENDLESS_FINISH_TYPE_ID;
    if (!rawRaceTypeId && !rawRunMode) {
      raceTypeId = 'endless';
    }
  }
  const startMode: StartMode = raceTypeId === 'show' ? 'show' : 'race';

  const ruleConfig = sanitizeConfigRecord(raw.ruleConfig, base.ruleConfig);
  const finishConfig = sanitizeConfigRecord(raw.finishConfig, base.finishConfig);
  const thumbnailHint = sanitizeThumbnailHint(raw.thumbnailHint, base.thumbnailHint);

  return {
    schemaVersion,
    id:
      typeof raw.id === 'string' && raw.id.trim().length > 0
        ? raw.id.trim().slice(0, 64)
        : base.id,
    name:
      typeof raw.name === 'string' && raw.name.trim().length > 0
        ? raw.name.trim().slice(0, 48)
        : base.name,
    description:
      typeof raw.description === 'string' ? raw.description.trim().slice(0, 140) : base.description,
    builtIn: typeof raw.builtIn === 'boolean' ? raw.builtIn : base.builtIn,
    ...(typeof raw.createdAt === 'number' && Number.isFinite(raw.createdAt)
      ? { createdAt: raw.createdAt }
      : base.createdAt !== undefined
        ? { createdAt: base.createdAt }
        : {}),
    trackStyleId,
    customTrack: sanitizeCustomTrackConfig(raw.customTrack ?? base.customTrack),
    carCount,
    startMode,
    fleetId,
    customFleetSlots,
    simSpeed,
    sirenMode,
    emergencyLightsEnabled:
      typeof raw.emergencyLightsEnabled === 'boolean'
        ? raw.emergencyLightsEnabled
        : base.emergencyLightsEnabled,
    cameraMode,
    customCamera,
    lightingMode,
    ...(soundPack ? { soundPack } : {}),
    physics: sanitizedPhysics,
    lockedSeed,
    autoVariety: typeof raw.autoVariety === 'boolean' ? raw.autoVariety : base.autoVariety,
    ...(cleanTags ? { tags: cleanTags } : {}),
    locationId,
    raceTypeId,
    finishTypeId,
    ruleConfig,
    finishConfig,
    runMode: raceTypeId,
    finishMode: finishTypeId,
    ...(thumbnailHint ? { thumbnailHint } : {}),
  };
}

export function serializeShowPreset(preset: ShowPreset): string {
  return JSON.stringify(
    {
      app: 'playhouse-show',
      version: 1,
      exportedAt: new Date().toISOString(),
      preset: sanitizeShowPreset(preset),
    },
    null,
    2,
  );
}

export function parseShowPresetJson(rawTextOrObj: unknown): ShowPreset | null {
  let parsed: unknown = rawTextOrObj;
  if (typeof rawTextOrObj === 'string') {
    try {
      parsed = JSON.parse(rawTextOrObj);
    } catch {
      return null;
    }
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return null;
  const obj = parsed as Record<string, unknown>;

  if (obj.app === 'playhouse-show' && obj.preset && typeof obj.preset === 'object') {
    return sanitizeShowPreset(obj.preset as Partial<ShowPreset>);
  }

  if (
    typeof obj.trackStyleId === 'string' ||
    typeof obj.fleetId === 'string' ||
    typeof obj.carCount === 'number' ||
    typeof obj.locationId === 'string' ||
    typeof obj.raceTypeId === 'string' ||
    typeof obj.finishTypeId === 'string' ||
    (obj.physics && typeof obj.physics === 'object')
  ) {
    return sanitizeShowPreset(obj as Partial<ShowPreset>);
  }

  return null;
}
