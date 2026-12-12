import { DEFAULT_PHYSICS_CONFIG, DEFAULT_PLAYER_CAR } from '../sim/carPhysics';
import type {
  CarCustomization,
  CustomTrackConfig,
  PhysicsConfig,
  PhysicsPreset,
  PhysicsSectionId,
  SectionedSaveFile,
  SectionPreset,
} from '../sim/types';

const CAR_KEY = 'apex-diecast-car-v1';
const BESTS_KEY = 'apex-diecast-bests-v1';
const PHYSICS_DEFAULT_KEY = 'apex-diecast-physics-default-v1';
const PHYSICS_FACTORY_KEY = 'apex-diecast-physics-factory-v1';
const PHYSICS_FACTORY_MIGRATED_KEY = 'apex-diecast-factory-migrated-v1';
const PHYSICS_PRESETS_KEY = 'apex-diecast-physics-presets-v1';
const SECTION_PRESETS_KEY = 'apex-diecast-section-presets-v1';
const CUSTOM_TRACK_KEY = 'apex-diecast-custom-track-v1';

export const DEFAULT_CUSTOM_TRACK_CONFIG: CustomTrackConfig = {
  slopes: 6,
  straights: 5,
  hills: 4,
  jumps: 6,
  loops: 3,
  turns: 5,
  helixes: 2,
  boosters: 4,
  lengthMeters: 340,
  oceanJump: 4,
};

export function sanitizeCustomTrackConfig(
  partial?: Partial<CustomTrackConfig> | null,
): CustomTrackConfig {
  const clampInt = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.round(Math.max(lo, Math.min(hi, n)));
  };
  const d = DEFAULT_CUSTOM_TRACK_CONFIG;
  const p = partial ?? {};
  return {
    slopes: clampInt(p.slopes, d.slopes, 0, 10),
    straights: clampInt(p.straights, d.straights, 0, 10),
    hills: clampInt(p.hills, d.hills, 0, 10),
    jumps: clampInt(p.jumps, d.jumps, 0, 10),
    loops: clampInt(p.loops, d.loops, 0, 10),
    turns: clampInt(p.turns, d.turns, 0, 10),
    helixes: clampInt(p.helixes, d.helixes, 0, 10),
    boosters: clampInt(p.boosters, d.boosters, 0, 10),
    lengthMeters: clampInt(p.lengthMeters, d.lengthMeters, 100, 650),
    oceanJump: clampInt(p.oceanJump, d.oceanJump, 0, 10),
  };
}

export function loadCustomTrackConfig(): CustomTrackConfig {
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return { ...DEFAULT_CUSTOM_TRACK_CONFIG };
    }
    const raw = window.localStorage.getItem(CUSTOM_TRACK_KEY);
    if (!raw) return { ...DEFAULT_CUSTOM_TRACK_CONFIG };
    return sanitizeCustomTrackConfig(JSON.parse(raw) as Partial<CustomTrackConfig>);
  } catch {
    return { ...DEFAULT_CUSTOM_TRACK_CONFIG };
  }
}

export function saveCustomTrackConfig(config: CustomTrackConfig): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(CUSTOM_TRACK_KEY, JSON.stringify(sanitizeCustomTrackConfig(config)));
    }
  } catch {
    // Ignore storage quota errors
  }
}

export const PHYSICS_SECTION_IDS: PhysicsSectionId[] = [
  'speed',
  'physics',
  'grip',
  'track',
  'camera',
];

export const PHYSICS_SECTION_META: Record<
  PhysicsSectionId,
  { label: string; fullLabel: string; keys: Array<keyof PhysicsConfig> }
> = {
  speed: {
    label: 'Speed',
    fullLabel: 'Speed & Pace',
    keys: ['gravity', 'boosterStrength', 'minCarSpeed', 'rubberBanding', 'demoTimeScale'],
  },
  physics: {
    label: 'Physics',
    fullLabel: 'Car Physics',
    keys: ['carWeight', 'rollingResistance', 'airDrag', 'bounceRestitution', 'angularDamping'],
  },
  grip: {
    label: 'Grip',
    fullLabel: 'Grip & Stability',
    keys: [
      'flipPrevention',
      'sideSlideScale',
      'edgeAvoidance',
      'lateralDamping',
      'downforce',
      'crestGrip',
    ],
  },
  track: {
    label: 'Track',
    fullLabel: 'Track & Visibility',
    keys: ['trackLanes', 'railHeight', 'railVaultThreshold', 'transparentLoops', 'transparentRails'],
  },
  camera: {
    label: 'Cam',
    fullLabel: 'Camera (X / Y / Z)',
    keys: ['cameraSide', 'cameraHeight', 'cameraBack'],
  },
};

export const BUILTIN_SECTION_PRESETS: Record<PhysicsSectionId, SectionPreset[]> = {
  speed: [
    {
      id: 'sec-speed-factory',
      section: 'speed',
      name: 'Factory Flow',
      builtIn: true,
      values: {
        gravity: DEFAULT_PHYSICS_CONFIG.gravity,
        boosterStrength: DEFAULT_PHYSICS_CONFIG.boosterStrength,
        minCarSpeed: DEFAULT_PHYSICS_CONFIG.minCarSpeed,
        rubberBanding: DEFAULT_PHYSICS_CONFIG.rubberBanding,
        demoTimeScale: DEFAULT_PHYSICS_CONFIG.demoTimeScale,
      },
    },
    {
      id: 'sec-speed-show-jump',
      section: 'speed',
      name: 'Show-Jump Pace',
      builtIn: true,
      values: {
        gravity: 15.5,
        boosterStrength: 1.08,
        minCarSpeed: 10.5,
        rubberBanding: 0.75,
        demoTimeScale: 0.8,
      },
    },
    {
      id: 'sec-speed-tight-pack',
      section: 'speed',
      name: 'Tight Pack',
      builtIn: true,
      values: {
        gravity: 15.5,
        boosterStrength: 1.0,
        minCarSpeed: 10.5,
        rubberBanding: 1.0,
        demoTimeScale: 0.8,
      },
    },
    {
      id: 'sec-speed-hyper',
      section: 'speed',
      name: 'Hyper Boost',
      builtIn: true,
      values: {
        gravity: 19.0,
        boosterStrength: 1.35,
        minCarSpeed: 12.5,
        rubberBanding: 0.9,
        demoTimeScale: 0.95,
      },
    },
    {
      id: 'sec-speed-low-g',
      section: 'speed',
      name: 'Floaty Low-G',
      builtIn: true,
      values: {
        gravity: 10.5,
        boosterStrength: 1.15,
        minCarSpeed: 9.0,
        rubberBanding: 0.55,
        demoTimeScale: 0.8,
      },
    },
    {
      id: 'sec-speed-zen',
      section: 'speed',
      name: 'Zen Slow-Mo',
      builtIn: true,
      values: {
        gravity: 12.5,
        boosterStrength: 1.0,
        minCarSpeed: 7.5,
        rubberBanding: 0.7,
        demoTimeScale: 0.52,
      },
    },
    {
      id: 'sec-speed-pure',
      section: 'speed',
      name: 'Free-Run (0% RB)',
      builtIn: true,
      values: {
        gravity: 17.0,
        boosterStrength: 1.0,
        minCarSpeed: 0.0,
        rubberBanding: 0.0,
        demoTimeScale: 0.8,
      },
    },
  ],
  physics: [
    {
      id: 'sec-physics-factory',
      section: 'physics',
      name: 'Factory Die-Cast',
      builtIn: true,
      values: {
        carWeight: DEFAULT_PHYSICS_CONFIG.carWeight,
        rollingResistance: DEFAULT_PHYSICS_CONFIG.rollingResistance,
        airDrag: DEFAULT_PHYSICS_CONFIG.airDrag,
        bounceRestitution: DEFAULT_PHYSICS_CONFIG.bounceRestitution,
        angularDamping: DEFAULT_PHYSICS_CONFIG.angularDamping,
      },
    },
    {
      id: 'sec-physics-show-jump',
      section: 'physics',
      name: 'Show-Jump Soft',
      builtIn: true,
      values: {
        carWeight: 1.18,
        rollingResistance: 1.0,
        airDrag: 1.0,
        bounceRestitution: 0.16,
        angularDamping: 1.35,
      },
    },
    {
      id: 'sec-physics-heavy',
      section: 'physics',
      name: 'Heavy Planted',
      builtIn: true,
      values: {
        carWeight: 1.35,
        rollingResistance: 0.8,
        airDrag: 0.85,
        bounceRestitution: 0.24,
        angularDamping: 1.1,
      },
    },
    {
      id: 'sec-physics-pinball',
      section: 'physics',
      name: 'Pinball Bounce',
      builtIn: true,
      values: {
        carWeight: 1.0,
        rollingResistance: 1.0,
        airDrag: 1.0,
        bounceRestitution: 0.82,
        angularDamping: 0.28,
      },
    },
    {
      id: 'sec-physics-feather',
      section: 'physics',
      name: 'Featherlight',
      builtIn: true,
      values: {
        carWeight: 0.8,
        rollingResistance: 0.9,
        airDrag: 0.6,
        bounceRestitution: 0.62,
        angularDamping: 0.35,
      },
    },
    {
      id: 'sec-physics-real',
      section: 'physics',
      name: 'Raw Metal Toy',
      builtIn: true,
      values: {
        carWeight: 0.92,
        rollingResistance: 1.0,
        airDrag: 1.0,
        bounceRestitution: 0.56,
        angularDamping: 0.32,
      },
    },
  ],
  grip: [
    {
      id: 'sec-grip-factory',
      section: 'grip',
      name: 'Factory Grip',
      builtIn: true,
      values: {
        flipPrevention: DEFAULT_PHYSICS_CONFIG.flipPrevention,
        sideSlideScale: DEFAULT_PHYSICS_CONFIG.sideSlideScale,
        edgeAvoidance: DEFAULT_PHYSICS_CONFIG.edgeAvoidance,
        lateralDamping: DEFAULT_PHYSICS_CONFIG.lateralDamping,
        downforce: DEFAULT_PHYSICS_CONFIG.downforce,
        crestGrip: DEFAULT_PHYSICS_CONFIG.crestGrip,
      },
    },
    {
      id: 'sec-grip-show-jumping',
      section: 'grip',
      name: 'Show-Jumping',
      recommendedStyle: 'show-jumping',
      builtIn: true,
      values: {
        flipPrevention: 1.0,
        sideSlideScale: 0.0,
        edgeAvoidance: 0.7,
        lateralDamping: 2.0,
        downforce: 1.7,
        crestGrip: 14.0,
      },
    },
    {
      id: 'sec-grip-slot-car',
      section: 'grip',
      name: 'Slot-Car Zero Slide',
      builtIn: true,
      values: {
        flipPrevention: 0.85,
        sideSlideScale: 0.0,
        edgeAvoidance: 0.75,
        lateralDamping: 2.0,
        downforce: 1.5,
        crestGrip: 14.0,
      },
    },
    {
      id: 'sec-grip-planted',
      section: 'grip',
      name: 'Heavy Planted',
      builtIn: true,
      values: {
        flipPrevention: 0.7,
        sideSlideScale: 0.35,
        edgeAvoidance: 0.6,
        lateralDamping: 1.9,
        downforce: 1.75,
        crestGrip: 16.0,
      },
    },
    {
      id: 'sec-grip-drift',
      section: 'grip',
      name: 'Loose Drift',
      builtIn: true,
      values: {
        flipPrevention: 0.2,
        sideSlideScale: 0.9,
        edgeAvoidance: 0.2,
        lateralDamping: 0.55,
        downforce: 0.65,
        crestGrip: 4.0,
      },
    },
    {
      id: 'sec-grip-raw',
      section: 'grip',
      name: 'Pure Real Physics',
      builtIn: true,
      values: {
        flipPrevention: 0.0,
        sideSlideScale: 1.0,
        edgeAvoidance: 0.0,
        lateralDamping: 0.65,
        downforce: 0.35,
        crestGrip: 1.5,
      },
    },
  ],
  track: [
    {
      id: 'sec-track-factory',
      section: 'track',
      name: 'Factory Track',
      builtIn: true,
      values: {
        trackLanes: DEFAULT_PHYSICS_CONFIG.trackLanes,
        railHeight: DEFAULT_PHYSICS_CONFIG.railHeight,
        railVaultThreshold: DEFAULT_PHYSICS_CONFIG.railVaultThreshold,
        transparentLoops: DEFAULT_PHYSICS_CONFIG.transparentLoops,
        transparentRails: DEFAULT_PHYSICS_CONFIG.transparentRails,
      },
    },
    {
      id: 'sec-track-6lane-clear',
      section: 'track',
      name: '6-Lane Clear',
      builtIn: true,
      values: {
        trackLanes: 6,
        railHeight: 0.68,
        railVaultThreshold: 19.0,
        transparentLoops: true,
        transparentRails: true,
      },
    },
    {
      id: 'sec-track-8lane-mega',
      section: 'track',
      name: '8-Lane Highway',
      builtIn: true,
      values: {
        trackLanes: 8,
        railHeight: 0.64,
        railVaultThreshold: 16.0,
        transparentLoops: true,
        transparentRails: true,
      },
    },
    {
      id: 'sec-track-2lane-chute',
      section: 'track',
      name: '2-Lane Chaos',
      builtIn: true,
      values: {
        trackLanes: 2,
        railHeight: 0.52,
        railVaultThreshold: 10.5,
        transparentLoops: true,
        transparentRails: true,
      },
    },
    {
      id: 'sec-track-high-wall',
      section: 'track',
      name: 'High-Wall Arena',
      builtIn: true,
      values: {
        trackLanes: 5,
        railHeight: 0.86,
        railVaultThreshold: 22.0,
        transparentLoops: true,
        transparentRails: true,
      },
    },
    {
      id: 'sec-track-solid-orange',
      section: 'track',
      name: 'Solid Orange',
      builtIn: true,
      values: {
        trackLanes: 6,
        railHeight: 0.62,
        railVaultThreshold: 14.0,
        transparentLoops: false,
        transparentRails: false,
      },
    },
  ],
  camera: [
    {
      id: 'sec-cam-34',
      section: 'camera',
      name: '3/4 TV',
      builtIn: true,
      values: {
        cameraSide: DEFAULT_PHYSICS_CONFIG.cameraSide,
        cameraHeight: DEFAULT_PHYSICS_CONFIG.cameraHeight,
        cameraBack: DEFAULT_PHYSICS_CONFIG.cameraBack,
      },
    },
    {
      id: 'sec-cam-center-high',
      section: 'camera',
      name: 'Center High',
      builtIn: true,
      values: { cameraSide: 0.0, cameraHeight: 9.5, cameraBack: 7.5 },
    },
    {
      id: 'sec-cam-low-close',
      section: 'camera',
      name: 'Low Close',
      builtIn: true,
      values: { cameraSide: 3.0, cameraHeight: 3.5, cameraBack: 4.5 },
    },
    {
      id: 'sec-cam-side-pan',
      section: 'camera',
      name: 'Side Pan',
      builtIn: true,
      values: { cameraSide: 10.5, cameraHeight: 6.0, cameraBack: 0.0 },
    },
    {
      id: 'sec-cam-front-hero',
      section: 'camera',
      name: 'Front Hero',
      builtIn: true,
      values: { cameraSide: 5.5, cameraHeight: 5.5, cameraBack: -8.5 },
    },
    {
      id: 'sec-cam-left-34',
      section: 'camera',
      name: 'Left 3/4',
      builtIn: true,
      values: { cameraSide: -6.5, cameraHeight: 7.0, cameraBack: 4.4 },
    },
  ],
};

export const BUILTIN_PHYSICS_PRESETS: PhysicsPreset[] = [
  {
    id: 'builtin-balanced',
    name: 'Factory Realistic',
    builtIn: true,
    config: { ...DEFAULT_PHYSICS_CONFIG },
  },
  {
    id: 'builtin-show-jumping',
    name: 'Show-Jumping',
    recommendedStyle: 'show-jumping',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 6,
      gravity: 15.5,
      carWeight: 1.18,
      downforce: 1.7,
      crestGrip: 14.0,
      lateralDamping: 2.0,
      sideSlideScale: 0.0,
      edgeAvoidance: 0.7,
      flipPrevention: 1.0,
      bounceRestitution: 0.16,
      angularDamping: 1.35,
      boosterStrength: 1.08,
      rubberBanding: 0.75,
      minCarSpeed: 10.5,
      railHeight: 0.68,
      railVaultThreshold: 19.0,
    },
  },
  {
    id: 'builtin-slot-car',
    name: 'Slot-Car Zero Slide',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 6,
      sideSlideScale: 0.0,
      edgeAvoidance: 0.75,
      flipPrevention: 0.85,
      lateralDamping: 2.0,
      downforce: 1.5,
      crestGrip: 14.0,
      minCarSpeed: 10.0,
      rubberBanding: 0.65,
      bounceRestitution: 0.25,
    },
  },
  {
    id: 'builtin-raw-diecast',
    name: 'Pure Real-Life Toy',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 2,
      gravity: 17.0,
      carWeight: 0.92,
      downforce: 0.35,
      crestGrip: 1.5,
      lateralDamping: 0.65,
      sideSlideScale: 1.0,
      edgeAvoidance: 0.0,
      flipPrevention: 0.0,
      bounceRestitution: 0.56,
      angularDamping: 0.32,
      railHeight: 0.52,
      railVaultThreshold: 10.5,
      rubberBanding: 0.0,
      minCarSpeed: 0.0,
    },
  },
  {
    id: 'builtin-heavy-trackmania',
    name: 'Heavy Planted Grip',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 6,
      gravity: 18.5,
      carWeight: 1.35,
      rollingResistance: 0.8,
      airDrag: 0.85,
      downforce: 1.75,
      crestGrip: 16.0,
      lateralDamping: 1.9,
      sideSlideScale: 0.35,
      edgeAvoidance: 0.6,
      flipPrevention: 0.7,
      bounceRestitution: 0.24,
      angularDamping: 1.1,
      railHeight: 0.72,
      railVaultThreshold: 18.0,
    },
  },
  {
    id: 'builtin-low-g-moon',
    name: 'Floaty Big-Air',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 5,
      gravity: 10.5,
      carWeight: 0.8,
      airDrag: 0.6,
      downforce: 0.5,
      crestGrip: 3.5,
      sideSlideScale: 0.4,
      edgeAvoidance: 0.5,
      flipPrevention: 0.45,
      bounceRestitution: 0.62,
      angularDamping: 0.35,
      boosterStrength: 1.15,
      minCarSpeed: 9.0,
    },
  },
  {
    id: 'builtin-pinball-chaos',
    name: 'Pinball Bounce Chaos',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 2,
      gravity: 16.5,
      bounceRestitution: 0.82,
      angularDamping: 0.28,
      lateralDamping: 0.55,
      sideSlideScale: 0.9,
      edgeAvoidance: 0.2,
      flipPrevention: 0.0,
      railHeight: 0.84,
      railVaultThreshold: 22.0,
      boosterStrength: 1.2,
      minCarSpeed: 10.5,
    },
  },
  {
    id: 'builtin-mega-highway',
    name: 'Hyper Mega Highway',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 8,
      gravity: 19.0,
      boosterStrength: 1.35,
      minCarSpeed: 12.5,
      rubberBanding: 0.9,
      sideSlideScale: 0.3,
      edgeAvoidance: 0.85,
      flipPrevention: 0.65,
      downforce: 1.4,
      demoTimeScale: 0.95,
    },
  },
  {
    id: 'builtin-tight-pack',
    name: 'Tight Pack Cluster',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 6,
      rubberBanding: 1.0,
      minCarSpeed: 10.5,
      sideSlideScale: 0.3,
      edgeAvoidance: 0.8,
      flipPrevention: 0.85,
      bounceRestitution: 0.24,
      downforce: 1.35,
    },
  },
  {
    id: 'builtin-zen-chill',
    name: 'Zen Slow-Mo Chill',
    builtIn: true,
    config: {
      ...DEFAULT_PHYSICS_CONFIG,
      trackLanes: 5,
      gravity: 12.5,
      demoTimeScale: 0.52,
      sideSlideScale: 0.25,
      edgeAvoidance: 0.65,
      flipPrevention: 0.8,
      bounceRestitution: 0.24,
      angularDamping: 1.25,
      lateralDamping: 1.65,
      rubberBanding: 0.7,
      minCarSpeed: 7.5,
    },
  },
];

export function sanitizePhysicsConfig(partial?: Partial<PhysicsConfig> | null): PhysicsConfig {
  const num = (v: unknown, fallback: number, lo: number, hi: number): number => {
    const n = typeof v === 'number' ? v : Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.max(lo, Math.min(hi, n));
  };
  const bool = (v: unknown, fallback: boolean): boolean => (typeof v === 'boolean' ? v : fallback);
  const d = DEFAULT_PHYSICS_CONFIG;
  const p = partial ?? {};
  return {
    gravity: num(p.gravity, d.gravity, 6, 32),
    carWeight: num(p.carWeight, d.carWeight, 0.5, 2.0),
    rollingResistance: num(p.rollingResistance, d.rollingResistance, 0.1, 2.5),
    airDrag: num(p.airDrag, d.airDrag, 0.1, 2.5),
    downforce: num(p.downforce, d.downforce, 0.0, 2.5),
    crestGrip: num(p.crestGrip, d.crestGrip, 0.0, 25.0),
    lateralDamping: num(p.lateralDamping, d.lateralDamping, 0.2, 3.0),
    sideSlideScale: num(p.sideSlideScale, d.sideSlideScale, 0.0, 1.0),
    edgeAvoidance: num(p.edgeAvoidance, d.edgeAvoidance, 0.0, 1.5),
    bounceRestitution: num(p.bounceRestitution, d.bounceRestitution, 0.05, 0.85),
    angularDamping: num(p.angularDamping, d.angularDamping, 0.1, 2.5),
    flipPrevention: num(p.flipPrevention, d.flipPrevention, 0.0, 1.0),
    railHeight: num(p.railHeight, d.railHeight, 0.25, 1.0),
    railVaultThreshold: num(p.railVaultThreshold, d.railVaultThreshold, 5.0, 25.0),
    boosterStrength: num(p.boosterStrength, d.boosterStrength, 0.5, 1.6),
    rubberBanding: num(p.rubberBanding, d.rubberBanding, 0.0, 1.0),
    minCarSpeed: num(p.minCarSpeed, d.minCarSpeed, 0.0, 18.0),
    trackLanes: Math.round(num(p.trackLanes, d.trackLanes, 1, 10)),
    transparentLoops: bool(p.transparentLoops, d.transparentLoops),
    transparentRails: bool(p.transparentRails, d.transparentRails),
    demoTimeScale: num(p.demoTimeScale, d.demoTimeScale, 0.35, 1.4),
    cameraSide: num(p.cameraSide, d.cameraSide, -18.0, 18.0),
    cameraHeight: num(p.cameraHeight, d.cameraHeight, 1.5, 24.0),
    cameraBack: num(p.cameraBack, d.cameraBack, -16.0, 24.0),
  };
}

export function physicsSectionEquals(
  a: PhysicsConfig,
  b: PhysicsConfig,
  section: PhysicsSectionId,
): boolean {
  for (const k of PHYSICS_SECTION_META[section].keys) {
    const va = a[k];
    const vb = b[k];
    if (typeof va === 'boolean' || typeof vb === 'boolean') {
      if (va !== vb) return false;
    } else if (Math.abs(va - vb) > 1e-3) {
      return false;
    }
  }
  return true;
}

export function physicsConfigsEqual(a: PhysicsConfig, b: PhysicsConfig): boolean {
  return PHYSICS_SECTION_IDS.every((sec) => physicsSectionEquals(a, b, sec));
}

export function pickPhysicsSection(
  config: Partial<PhysicsConfig>,
  section: PhysicsSectionId,
): Partial<PhysicsConfig> {
  const safe = sanitizePhysicsConfig(config);
  const out: Partial<PhysicsConfig> = {};
  for (const k of PHYSICS_SECTION_META[section].keys) {
    (out as Record<string, number | boolean>)[k] = safe[k];
  }
  return out;
}

export function mergePhysicsSections(
  base: PhysicsConfig,
  source: Partial<PhysicsConfig>,
  sections: PhysicsSectionId[],
): PhysicsConfig {
  const safeBase = sanitizePhysicsConfig(base);
  const next: Record<string, number | boolean> = { ...safeBase };
  const safeSource = sanitizePhysicsConfig({ ...safeBase, ...source });
  for (const sec of sections) {
    for (const k of PHYSICS_SECTION_META[sec].keys) {
      if (Object.prototype.hasOwnProperty.call(source, k)) {
        next[k] = safeSource[k];
      }
    }
  }
  return sanitizePhysicsConfig(next as Partial<PhysicsConfig>);
}

export function buildSectionedSaveFile(
  config: PhysicsConfig,
  sections: PhysicsSectionId[] = PHYSICS_SECTION_IDS,
): SectionedSaveFile {
  const safe = sanitizePhysicsConfig(config);
  const outSections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>> = {};
  for (const sec of sections) {
    outSections[sec] = pickPhysicsSection(safe, sec);
  }
  return {
    app: 'apex-diecast-physics',
    version: 2,
    exportedAt: new Date().toISOString(),
    sections: outSections,
  };
}

export function parseSectionedSaveFile(raw: unknown): {
  sections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>>;
  availableSections: PhysicsSectionId[];
} | null {
  if (!raw || typeof raw !== 'object') return null;
  const obj = raw as Record<string, unknown>;
  const sections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>> = {};
  const availableSections: PhysicsSectionId[] = [];

  // Format v2: explicit { sections: { speed: {...}, physics: {...}, ... } }
  if (obj.sections && typeof obj.sections === 'object' && !Array.isArray(obj.sections)) {
    const rawSections = obj.sections as Record<string, unknown>;
    for (const sec of PHYSICS_SECTION_IDS) {
      const secData = rawSections[sec];
      if (!secData || typeof secData !== 'object' || Array.isArray(secData)) continue;
      const rec = secData as Record<string, unknown>;
      const validKeys = PHYSICS_SECTION_META[sec].keys.filter((k) =>
        Object.prototype.hasOwnProperty.call(rec, k),
      );
      if (validKeys.length === 0) continue;
      const safeFull = sanitizePhysicsConfig(rec as Partial<PhysicsConfig>);
      const cleanSec: Partial<PhysicsConfig> = {};
      for (const k of validKeys) {
        (cleanSec as Record<string, number | boolean>)[k] = safeFull[k];
      }
      sections[sec] = cleanSec;
      availableSections.push(sec);
    }
    return availableSections.length > 0 ? { sections, availableSections } : null;
  }

  // Legacy v1 fallback: { config: {...} } or flat PhysicsConfig object -> split cleanly into sections!
  const flatSource =
    obj.config && typeof obj.config === 'object' && !Array.isArray(obj.config)
      ? (obj.config as Record<string, unknown>)
      : obj;

  for (const sec of PHYSICS_SECTION_IDS) {
    const validKeys = PHYSICS_SECTION_META[sec].keys.filter((k) =>
      Object.prototype.hasOwnProperty.call(flatSource, k),
    );
    if (validKeys.length === 0) continue;
    const safeFull = sanitizePhysicsConfig(flatSource as Partial<PhysicsConfig>);
    const cleanSec: Partial<PhysicsConfig> = {};
    for (const k of validKeys) {
      (cleanSec as Record<string, number | boolean>)[k] = safeFull[k];
    }
    sections[sec] = cleanSec;
    availableSections.push(sec);
  }

  return availableSections.length > 0 ? { sections, availableSections } : null;
}

export function applyParsedFileSections(
  base: PhysicsConfig,
  parsedSections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>>,
  selectedSections: PhysicsSectionId[],
): PhysicsConfig {
  let result = sanitizePhysicsConfig(base);
  for (const sec of selectedSections) {
    const secPatch = parsedSections[sec];
    if (secPatch) {
      result = mergePhysicsSections(result, secPatch, [sec]);
    }
  }
  return result;
}

/**
 * Loads the active Factory Settings baseline.
 * On first load after upgrading, if the user already has saved default race physics in localStorage,
 * those saved defaults are automatically promoted to become the persistent Factory Settings!
 */
export function loadFactoryPhysics(): PhysicsConfig {
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return { ...DEFAULT_PHYSICS_CONFIG };
    }
    const factoryRaw = window.localStorage.getItem(PHYSICS_FACTORY_KEY);
    if (factoryRaw) {
      return sanitizePhysicsConfig(JSON.parse(factoryRaw) as Partial<PhysicsConfig>);
    }
    const alreadyMigrated = window.localStorage.getItem(PHYSICS_FACTORY_MIGRATED_KEY);
    if (!alreadyMigrated) {
      const savedDefaultRaw = window.localStorage.getItem(PHYSICS_DEFAULT_KEY);
      if (savedDefaultRaw) {
        const promoted = sanitizePhysicsConfig(JSON.parse(savedDefaultRaw) as Partial<PhysicsConfig>);
        window.localStorage.setItem(PHYSICS_FACTORY_KEY, JSON.stringify(promoted));
        window.localStorage.setItem(PHYSICS_FACTORY_MIGRATED_KEY, '1');
        return promoted;
      }
      window.localStorage.setItem(PHYSICS_FACTORY_MIGRATED_KEY, '1');
    }
    return { ...DEFAULT_PHYSICS_CONFIG };
  } catch {
    return { ...DEFAULT_PHYSICS_CONFIG };
  }
}

export function saveFactoryPhysics(config: PhysicsConfig): PhysicsConfig {
  const safe = sanitizePhysicsConfig(config);
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(PHYSICS_FACTORY_KEY, JSON.stringify(safe));
      window.localStorage.setItem(PHYSICS_FACTORY_MIGRATED_KEY, '1');
    }
  } catch {
    // Ignore storage quota errors
  }
  return safe;
}

export function loadDefaultRacePhysics(): PhysicsConfig {
  try {
    if (typeof window === 'undefined' || !window.localStorage) {
      return { ...DEFAULT_PHYSICS_CONFIG };
    }
    const factory = loadFactoryPhysics();
    const raw = window.localStorage.getItem(PHYSICS_DEFAULT_KEY);
    if (!raw) return factory;
    return sanitizePhysicsConfig(JSON.parse(raw) as Partial<PhysicsConfig>);
  } catch {
    return { ...DEFAULT_PHYSICS_CONFIG };
  }
}

export function saveDefaultRacePhysics(config: PhysicsConfig): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(PHYSICS_DEFAULT_KEY, JSON.stringify(sanitizePhysicsConfig(config)));
    }
  } catch {
    // Ignore storage quota errors
  }
}

export function loadSavedPhysicsPresets(): PhysicsPreset[] {
  try {
    const raw = window.localStorage.getItem(PHYSICS_PRESETS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed
      .filter((item): item is PhysicsPreset => Boolean(item && typeof item.name === 'string'))
      .map((item) => ({
        id: String(item.id || `preset-${Date.now()}`),
        name: item.name.trim().slice(0, 40) || 'Custom Setup',
        config: sanitizePhysicsConfig(item.config),
        builtIn: false,
        savedAt: typeof item.savedAt === 'number' ? item.savedAt : Date.now(),
      }));
  } catch {
    return [];
  }
}

export function saveCustomPhysicsPreset(name: string, config: PhysicsConfig): PhysicsPreset[] {
  const cleanName = name.trim().slice(0, 40) || 'My Physics Setup';
  const existing = loadSavedPhysicsPresets();
  const safeCfg = sanitizePhysicsConfig(config);
  const idx = existing.findIndex((p) => p.name.toLowerCase() === cleanName.toLowerCase());
  const nextEntry: PhysicsPreset = {
    id: idx >= 0 ? existing[idx].id : `user-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
    name: cleanName,
    config: safeCfg,
    builtIn: false,
    savedAt: Date.now(),
  };
  const updated =
    idx >= 0
      ? existing.map((p, i) => (i === idx ? nextEntry : p))
      : [nextEntry, ...existing].slice(0, 24);
  try {
    window.localStorage.setItem(PHYSICS_PRESETS_KEY, JSON.stringify(updated));
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

export function deleteCustomPhysicsPreset(id: string): PhysicsPreset[] {
  const updated = loadSavedPhysicsPresets().filter((p) => p.id !== id);
  try {
    window.localStorage.setItem(PHYSICS_PRESETS_KEY, JSON.stringify(updated));
  } catch {
    // Ignore storage quota errors
  }
  return updated;
}

function emptySectionPresetMap(): Record<PhysicsSectionId, SectionPreset[]> {
  return {
    speed: [],
    physics: [],
    grip: [],
    track: [],
    camera: [],
  };
}

export function loadSavedSectionPresets(): Record<PhysicsSectionId, SectionPreset[]> {
  const empty = emptySectionPresetMap();
  try {
    if (typeof window === 'undefined' || !window.localStorage) return empty;
    const raw = window.localStorage.getItem(SECTION_PRESETS_KEY);
    if (!raw) return empty;
    const parsed = JSON.parse(raw) as Partial<Record<PhysicsSectionId, unknown>>;
    if (!parsed || typeof parsed !== 'object') return empty;
    const result = emptySectionPresetMap();
    for (const sec of PHYSICS_SECTION_IDS) {
      const list = parsed[sec];
      if (!Array.isArray(list)) continue;
      result[sec] = list
        .filter((item): item is SectionPreset => Boolean(item && typeof item.name === 'string'))
        .map((item) => ({
          id: String(item.id || `sec-${sec}-${Date.now()}`),
          section: sec,
          name: item.name.trim().slice(0, 40) || 'Custom Preset',
          values: pickPhysicsSection(item.values ?? {}, sec),
          builtIn: false,
          savedAt: typeof item.savedAt === 'number' ? item.savedAt : Date.now(),
        }));
    }
    return result;
  } catch {
    return empty;
  }
}

export function saveCustomSectionPreset(
  section: PhysicsSectionId,
  name: string,
  config: PhysicsConfig,
): Record<PhysicsSectionId, SectionPreset[]> {
  const cleanName = name.trim().slice(0, 40) || `My ${PHYSICS_SECTION_META[section].label}`;
  const all = loadSavedSectionPresets();
  const existing = all[section];
  const values = pickPhysicsSection(config, section);
  const idx = existing.findIndex((p) => p.name.toLowerCase() === cleanName.toLowerCase());
  const nextEntry: SectionPreset = {
    id: idx >= 0 ? existing[idx].id : `user-${section}-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
    section,
    name: cleanName,
    values,
    builtIn: false,
    savedAt: Date.now(),
  };
  const updatedList =
    idx >= 0
      ? existing.map((p, i) => (i === idx ? nextEntry : p))
      : [nextEntry, ...existing].slice(0, 24);
  const updatedAll = { ...all, [section]: updatedList };
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(SECTION_PRESETS_KEY, JSON.stringify(updatedAll));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updatedAll;
}

export function deleteCustomSectionPreset(
  section: PhysicsSectionId,
  id: string,
): Record<PhysicsSectionId, SectionPreset[]> {
  const all = loadSavedSectionPresets();
  const updatedAll = {
    ...all,
    [section]: all[section].filter((p) => p.id !== id),
  };
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(SECTION_PRESETS_KEY, JSON.stringify(updatedAll));
    }
  } catch {
    // Ignore storage quota errors
  }
  return updatedAll;
}

export function loadSavedCar(): CarCustomization {
  try {
    const raw = window.localStorage.getItem(CAR_KEY);
    if (!raw) return { ...DEFAULT_PLAYER_CAR };
    const parsed = JSON.parse(raw) as Partial<CarCustomization>;
    return {
      ...DEFAULT_PLAYER_CAR,
      ...parsed,
    };
  } catch {
    return { ...DEFAULT_PLAYER_CAR };
  }
}

export function saveCarCustomization(custom: CarCustomization): void {
  try {
    window.localStorage.setItem(CAR_KEY, JSON.stringify(custom));
  } catch {
    // Ignore storage quota errors
  }
}

export function loadPersonalBests(): Record<string, number> {
  try {
    const raw = window.localStorage.getItem(BESTS_KEY);
    if (!raw) return {};
    return JSON.parse(raw) as Record<string, number>;
  } catch {
    return {};
  }
}

export function recordPersonalBest(courseId: string, timeSec: number): {
  best: number;
  isNewBest: boolean;
} {
  const bests = loadPersonalBests();
  const prev = bests[courseId];
  if (prev === undefined || timeSec < prev) {
    bests[courseId] = timeSec;
    try {
      window.localStorage.setItem(BESTS_KEY, JSON.stringify(bests));
    } catch {
      // ignore
    }
    return { best: timeSec, isNewBest: true };
  }
  return { best: prev, isNewBest: false };
}
