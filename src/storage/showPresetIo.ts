import type {
  CameraAnchor,
  CameraMode,
  CameraMotion,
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
} from '../types';
import {
  applyParsedFileSections,
  parseSectionedSaveFile,
  sanitizeCustomTrackConfig,
  sanitizePhysicsConfig,
} from './physicsConfigIo';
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

  return {
    chassis,
    paintHex: sanitizeHex(obj.paintHex, '#0E72ED'),
    accentHex: sanitizeHex(obj.accentHex, '#FFFFFF'),
    livery,
    lightbar,
    sirenKind,
    ...(name ? { name } : {}),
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
  const startMode: StartMode =
    typeof raw.startMode === 'string' && VALID_START_MODES.has(raw.startMode)
      ? (raw.startMode as StartMode)
      : base.startMode;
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
  for (const slot of rawSlots) {
    const clean = sanitizeCustomFleetSlot(slot);
    if (clean) customFleetSlots.push(clean);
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
      : (base.schemaVersion ?? 2);
  const runMode = sanitizeOptionalString(raw.runMode, base.runMode, 32);
  const finishMode = sanitizeOptionalString(raw.finishMode, base.finishMode, 32);
  const locationId = sanitizeOptionalString(raw.locationId, base.locationId, 32);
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
    trackStyleId:
      typeof raw.trackStyleId === 'string' && raw.trackStyleId.trim().length > 0
        ? raw.trackStyleId.trim()
        : base.trackStyleId,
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
    ...(runMode ? { runMode } : {}),
    ...(finishMode ? { finishMode } : {}),
    ...(locationId ? { locationId } : {}),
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
    (obj.physics && typeof obj.physics === 'object')
  ) {
    return sanitizeShowPreset(obj as Partial<ShowPreset>);
  }

  const legacy = parseSectionedSaveFile(obj);
  if (legacy) {
    const base = getFactoryShowPreset();
    const mergedPhysics = applyParsedFileSections(
      base.physics,
      legacy.sections,
      legacy.availableSections,
    );
    return sanitizeShowPreset({
      ...base,
      id: `imported-${Date.now()}`,
      name: 'Imported Physics Show',
      builtIn: false,
      simSpeed: mergedPhysics.simSpeed,
      lightingMode: mergedPhysics.lightingMode,
      physics: mergedPhysics,
    });
  }

  return null;
}
