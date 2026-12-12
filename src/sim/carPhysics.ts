import {
  add,
  computeTrackRailGeometry,
  cross,
  dot,
  length,
  lerp,
  lerpV3,
  normalize,
  sampleTrackAt,
  scale,
  sub,
  v3,
} from './tracks';
import type {
  CarCustomization,
  CarPhysicsSpec,
  ChassisId,
  ControlInput,
  PhysicsConfig,
  RacerState,
  SimPace,
  TrackCourse,
  Vec3,
  WheelId,
} from './types';

/**
 * Calibrated simulation gravity in track-world units/s^2.
 * Tuned for physically honest, smooth, readable die-cast momentum across open-sky coasters.
 */
export const SIM_GRAVITY = 19.0;

export const DEFAULT_PHYSICS_CONFIG: PhysicsConfig = {
  gravity: SIM_GRAVITY,
  carWeight: 1.35,
  rollingResistance: 0.8,
  airDrag: 0.85,
  downforce: 0.5,
  crestGrip: 24.0,
  lateralDamping: 2.0,
  sideSlideScale: 0.0,
  edgeAvoidance: 0.75,
  bounceRestitution: 0.09,
  angularDamping: 1.6,
  flipPrevention: 0.5,
  railHeight: 0.87,
  railVaultThreshold: 12.5,
  boosterStrength: 1.35,
  rubberBanding: 0.9,
  minCarSpeed: 12.5,
  trackLanes: 7,
  transparentLoops: true,
  transparentRails: true,
  demoTimeScale: 0.95,
  cameraSide: 17.5,
  cameraHeight: 15.0,
  cameraBack: 12.0,
};

/**
 * Calm, easy-on-the-eyes simulation pace multipliers:
 * - chill: 0.50x (ultra-calm slow-mo beauty)
 * - gentle: 0.72x (natural smooth cartoon flow — default!)
 * - smooth: 0.98x (full real-time pace — former Smooth, now the fastest setting!)
 */
export function paceTimeScale(pace: SimPace): number {
  if (pace === 'chill') return 0.5;
  if (pace === 'gentle') return 0.72;
  return 0.98;
}

export function speedToScaleKmh(speedUnitsPerSec: number): number {
  return Math.max(0, speedUnitsPerSec * 13.5);
}

export const PAINT_PALETTE = [
  { id: 'blaze-orange', name: 'Blaze Orange', hex: '#F95316', accent: '#FFF1D0' },
  { id: 'spectra-blue', name: 'Spectra Blue', hex: '#0E72ED', accent: '#E0F2FE' },
  { id: 'candy-crimson', name: 'Candy Crimson', hex: '#D91E36', accent: '#FFE4E6' },
  { id: 'acid-lime', name: 'Acid Lime', hex: '#52B814', accent: '#F0FDF4' },
  { id: 'sunny-yellow', name: 'Sunny Yellow', hex: '#FACC15', accent: '#1E293B' },
  { id: 'pearl-silver', name: 'Pearl Silver', hex: '#CBD5E1', accent: '#E11D48' },
] as const;

export const DEFAULT_PLAYER_CAR: CarCustomization = {
  name: 'Spectra GT-1',
  chassis: 'apex-proto',
  paintHex: '#0E72ED',
  accentHex: '#FACC15',
  livery: 'rally-stripes',
  wheels: 'chrome-5spoke',
  weightBias: 0.55,
  gripBias: 0.5,
  downforceBias: 0.5,
};

// 11 distinct vibrant toy cars so up to 12 cars look like a joyful rainbow HotWheels parade!
export const RIVAL_PRESETS: CarCustomization[] = [
  {
    name: 'Blaze Twin',
    chassis: 'twin-mill',
    paintHex: '#D91E36',
    accentHex: '#FFFFFF',
    livery: 'flames',
    wheels: 'redline',
    weightBias: 0.62,
    gripBias: 0.48,
    downforceBias: 0.45,
  },
  {
    name: 'Volt Wedge',
    chassis: 'apex-proto',
    paintHex: '#52B814',
    accentHex: '#111827',
    livery: 'rally-stripes',
    wheels: 'aero-disc',
    weightBias: 0.46,
    gripBias: 0.62,
    downforceBias: 0.6,
  },
  {
    name: 'Sunny Bolt',
    chassis: 'baja-gt',
    paintHex: '#FACC15',
    accentHex: '#1E293B',
    livery: 'checkered',
    wheels: 'gold-mesh',
    weightBias: 0.58,
    gripBias: 0.55,
    downforceBias: 0.5,
  },
  {
    name: 'Silver Bullet',
    chassis: 'twin-mill',
    paintHex: '#CBD5E1',
    accentHex: '#E11D48',
    livery: 'rally-stripes',
    wheels: 'chrome-5spoke',
    weightBias: 0.42,
    gripBias: 0.45,
    downforceBias: 0.4,
  },
  {
    name: 'Solar Flare',
    chassis: 'baja-gt',
    paintHex: '#F95316',
    accentHex: '#FFF7ED',
    livery: 'flames',
    wheels: 'redline',
    weightBias: 0.56,
    gripBias: 0.65,
    downforceBias: 0.58,
  },
  {
    name: 'Royal Violet',
    chassis: 'apex-proto',
    paintHex: '#9333EA',
    accentHex: '#FDE047',
    livery: 'rally-stripes',
    wheels: 'gold-mesh',
    weightBias: 0.5,
    gripBias: 0.55,
    downforceBias: 0.52,
  },
  {
    name: 'Aqua Jet',
    chassis: 'twin-mill',
    paintHex: '#06B6D4',
    accentHex: '#FFFFFF',
    livery: 'clean',
    wheels: 'aero-disc',
    weightBias: 0.48,
    gripBias: 0.52,
    downforceBias: 0.48,
  },
  {
    name: 'Bubblegum GT',
    chassis: 'baja-gt',
    paintHex: '#EC4899',
    accentHex: '#FEF08A',
    livery: 'checkered',
    wheels: 'chrome-5spoke',
    weightBias: 0.52,
    gripBias: 0.6,
    downforceBias: 0.55,
  },
  {
    name: 'Mint Turbo',
    chassis: 'apex-proto',
    paintHex: '#10B981',
    accentHex: '#FFFFFF',
    livery: 'flames',
    wheels: 'redline',
    weightBias: 0.45,
    gripBias: 0.58,
    downforceBias: 0.5,
  },
  {
    name: 'Midnight Gold',
    chassis: 'twin-mill',
    paintHex: '#1E293B',
    accentHex: '#FACC15',
    livery: 'rally-stripes',
    wheels: 'gold-mesh',
    weightBias: 0.64,
    gripBias: 0.5,
    downforceBias: 0.46,
  },
  {
    name: 'Coral Comet',
    chassis: 'baja-gt',
    paintHex: '#FB7185',
    accentHex: '#1E293B',
    livery: 'clean',
    wheels: 'aero-disc',
    weightBias: 0.54,
    gripBias: 0.52,
    downforceBias: 0.54,
  },
];

export function computeCarPhysicsSpec(custom: CarCustomization): CarPhysicsSpec {
  let baseMass = 1.0;
  let baseDrag = 0.0062;
  let baseDownforce = 0.011;
  let baseGrip = 1.0;

  if (custom.chassis === 'twin-mill') {
    baseMass = 1.12;
    baseDrag = 0.0068;
    baseDownforce = 0.01;
    baseGrip = 0.96;
  } else if (custom.chassis === 'apex-proto') {
    baseMass = 0.94;
    baseDrag = 0.0056;
    baseDownforce = 0.015;
    baseGrip = 1.05;
  } else if (custom.chassis === 'baja-gt') {
    baseMass = 1.04;
    baseDrag = 0.0064;
    baseDownforce = 0.013;
    baseGrip = 1.1;
  }

  let wheelRoll = 0.0082;
  let wheelGrip = 1.0;
  if (custom.wheels === 'chrome-5spoke') {
    wheelRoll = 0.008;
    wheelGrip = 1.02;
  } else if (custom.wheels === 'gold-mesh') {
    wheelRoll = 0.0088;
    wheelGrip = 1.1;
  } else if (custom.wheels === 'aero-disc') {
    wheelRoll = 0.0066;
    baseDrag -= 0.0004;
    wheelGrip = 0.96;
  } else if (custom.wheels === 'redline') {
    wheelRoll = 0.0072;
    wheelGrip = 1.0;
  }

  const mass = baseMass * lerp(0.84, 1.24, custom.weightBias);
  const rollingCoeff = wheelRoll * lerp(0.75, 1.25, custom.gripBias);
  const dragCoeff = Math.max(
    0.0038,
    baseDrag + lerp(-0.0008, 0.0016, custom.downforceBias),
  );
  const downforceCoeff = baseDownforce * lerp(0.65, 1.65, custom.downforceBias);
  const lateralGrip = baseGrip * wheelGrip * lerp(0.82, 1.28, custom.gripBias);
  const boosterEfficiency = lerp(1.06, 0.95, custom.weightBias);

  return {
    mass,
    rollingCoeff,
    dragCoeff,
    downforceCoeff,
    lateralGrip,
    boosterEfficiency,
  };
}

export const CHASSIS_IDS: readonly ChassisId[] = ['apex-proto', 'twin-mill', 'baja-gt'];
export const WHEEL_IDS: readonly WheelId[] = ['chrome-5spoke', 'redline', 'aero-disc', 'gold-mesh'];

export function randomizeCarStats(
  custom: CarCustomization,
  options?: { randomizeParts?: boolean; rng?: () => number },
): CarCustomization {
  const rng = options?.rng ?? Math.random;
  const next: CarCustomization = {
    ...custom,
    weightBias: rng(),
    gripBias: rng(),
    downforceBias: rng(),
  };
  if (options?.randomizeParts) {
    next.chassis = CHASSIS_IDS[Math.floor(rng() * CHASSIS_IDS.length) % CHASSIS_IDS.length];
    next.wheels = WHEEL_IDS[Math.floor(rng() * WHEEL_IDS.length) % WHEEL_IDS.length];
  }
  return next;
}

/**
 * Create a variable-size starting grid (1..12 cars) positioned cleanly along the spacious sky launch pad!
 */
export function createStartingGrid(
  course: TrackCourse,
  playerCustomization: CarCustomization,
  carCount = 6,
  options?: { randomizeStats?: boolean; rng?: () => number },
): RacerState[] {
  const count = Math.max(1, Math.min(12, Math.round(carCount)));
  const configs: Array<{ custom: CarCustomization; isPlayer: boolean; id: string }> = [
    { id: 'player', custom: playerCustomization, isPlayer: true },
  ];

  for (let i = 0; i < count - 1; i++) {
    configs.push({
      id: `rival-${i + 1}`,
      custom: RIVAL_PRESETS[i % RIVAL_PRESETS.length],
      isPlayer: false,
    });
  }

  const ordered = [...configs];
  if (ordered.length >= 3) {
    const playerEntry = ordered.shift()!;
    ordered.splice(Math.min(2, ordered.length), 0, playerEntry);
  }

  const racers: RacerState[] = [];
  const lanes = Math.max(1, Math.min(10, course.trackLanes ?? Math.round(course.trackHalfWidth / 0.7)));
  const cols = Math.min(lanes, ordered.length);
  const rows = Math.ceil(ordered.length / cols);
  const rowSpacing = 1.55;
  const maxFrontS = Math.max(4.5, (course.startGateS ?? 12.6) - 1.0);
  const frontS = Math.min(maxFrontS, Math.max(4.5, 2.2 + rows * rowSpacing));
  const laneWidth = (course.trackHalfWidth * 2) / lanes;
  const firstLane = Math.floor((lanes - cols) / 2);

  for (let slot = 0; slot < ordered.length; slot++) {
    const entry = ordered[slot];
    const row = Math.floor(slot / cols);
    const col = slot % cols;
    const startS = Math.max(0.7, frontS - row * rowSpacing);
    const rawLaneCenter = -course.trackHalfWidth + (firstLane + col + 0.5) * laneWidth;
    const lateral =
      ordered.length === 1 || cols === 1
        ? 0
        : rawLaneCenter * (lanes <= 2 ? 0.89 : 0.96);
    const sample = sampleTrackAt(course, startS);
    const pos = add(
      add(sample.pos, scale(sample.right, lateral)),
      scale(sample.normal, 0.04),
    );

    const rng = options?.rng ?? Math.random;
    const finalCustom = options?.randomizeStats
      ? randomizeCarStats(entry.custom, { randomizeParts: !entry.isPlayer, rng })
      : { ...entry.custom };

    racers.push({
      id: entry.id,
      name: finalCustom.name,
      isPlayer: entry.isPlayer,
      customization: finalCustom,
      spec: computeCarPhysicsSpec(finalCustom),
      s: startS,
      lateral,
      lateralVel: 0,
      speed: 0,
      airborne: false,
      airTime: 0,
      loopDetached: false,
      inOcean: false,
      oceanTimer: 0,
      justSplashedOcean: false,
      hiddenForRespawn: false,
      waitingToStart: false,
      spawnPopTimer: 0,
      respawning: false,
      respawnProgress: 0,
      respawnStartPos: { ...pos },
      respawnTargetS: startS,
      justRespawned: false,
      divingToCanister: false,
      inWater: false,
      waterAge: 0,
      justSplashed: false,
      pos,
      vel: v3(0, 0, 0),
      forward: { ...sample.tangent },
      up: { ...sample.normal },
      right: { ...sample.right },
      pitchOffset: 0,
      rollOffset: 0,
      yawOffset: 0,
      pitchVel: 0,
      rollVel: 0,
      yawVel: 0,
      normalOffset: 0,
      normalVel: 0,
      bounceCount: 0,
      wheelSpin: 0,
      gForce: 1.0,
      peakGForce: 1.0,
      topSpeed: 0,
      inBooster: false,
      drafting: false,
      rubberBandActive: false,
      kineticCharge: 0.35,
      wallScrub: 0,
      justBoosted: false,
      justLandedImpact: 0,
      stallTimer: 0,
      finished: false,
      finishTime: 0,
      checkpointIndex: 0,
      aiLaneTarget: lateral,
      aiSkill: options?.randomizeStats ? 0.90 + (options?.rng ?? Math.random)() * 0.10 : 0.93 + (slot % 3) * 0.035,
      aiLaneTimer: 0.6 + slot * 0.25,
    });
  }

  return racers;
}

export function prepareShowModeGrid(racers: RacerState[]): RacerState[] {
  for (let idx = 0; idx < racers.length; idx++) {
    racers[idx].waitingToStart = idx > 0;
  }
  return racers;
}

export function activateShowCar(racer: RacerState): void {
  racer.waitingToStart = false;
  racer.speed = 0;
  racer.lateralVel = 0;
  racer.vel = v3(0, 0, 0);
  racer.stallTimer = 0;
}

/**
 * Real die-cast HotWheels cars have NO steering wheel and NO hidden rocket motor!
 * In simulation / TV watch mode, cars roll purely under gravity, momentum, banking,
 * boosters, and raised plastic guardrails — zero fake RC-car auto-centering!
 */
export function computeAutoPilotInput(
  _racer: RacerState,
  _course: TrackCourse,
  _allRacers: RacerState[],
  _dt: number,
): ControlInput {
  return { steer: 0, tuck: false, brake: false };
}

function clamp(val: number, lo: number, hi: number): number {
  return Math.max(lo, Math.min(hi, val));
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = clamp((x - edge0) / (edge1 - edge0), 0, 1);
  return t * t * (3 - 2 * t);
}

function rotateAroundAxis(v: Vec3, axis: Vec3, angle: number): Vec3 {
  if (Math.abs(angle) < 1e-7) return v;
  const c = Math.cos(angle);
  const s = Math.sin(angle);
  const kDotV = dot(axis, v);
  const kCrossV = cross(axis, v);
  return {
    x: v.x * c + kCrossV.x * s + axis.x * kDotV * (1 - c),
    y: v.y * c + kCrossV.y * s + axis.y * kDotV * (1 - c),
    z: v.z * c + kCrossV.z * s + axis.z * kDotV * (1 - c),
  };
}

/**
 * Bake local chassis pitch/yaw/roll offsets into the 3D world basis so transitioning
 * from on-track to free 3D flight has ZERO visual pop or snap!
 */
function bakeOffsetsIntoWorldBasis(racer: RacerState): void {
  let fwd = { ...racer.forward };
  let up = { ...racer.up };
  let right = { ...racer.right };

  if (Math.abs(racer.yawOffset) > 1e-5) {
    fwd = rotateAroundAxis(fwd, up, racer.yawOffset);
    right = normalize(cross(fwd, up));
  }
  if (Math.abs(racer.pitchOffset) > 1e-5) {
    const left = scale(right, -1);
    fwd = rotateAroundAxis(fwd, left, racer.pitchOffset);
    up = rotateAroundAxis(up, left, racer.pitchOffset);
  }
  if (Math.abs(racer.rollOffset) > 1e-5) {
    up = rotateAroundAxis(up, fwd, racer.rollOffset);
    right = normalize(cross(fwd, up));
  }

  racer.forward = normalize(fwd);
  racer.up = normalize(sub(up, scale(racer.forward, dot(up, racer.forward))));
  racer.right = normalize(cross(racer.forward, racer.up));
  racer.pitchOffset = 0;
  racer.rollOffset = 0;
  racer.yawOffset = 0;
}

/**
 * Find the geometrically closest track arc-length `s` to a 3D airborne position within a local window.
 * Keeps 3D collision against curved/sloping decks 100% honest with zero drift.
 */
function findNearestTrackS(course: TrackCourse, pos: Vec3, approxS: number, ignoreLoop: boolean): number {
  const sMin = Math.max(0, approxS - 3.5);
  const sMax = Math.min(course.totalLength, approxS + 14.0);
  let bestS = clamp(approxS, sMin, sMax);
  let bestDistSq = Infinity;

  const step = 0.75;
  for (let s = sMin; s <= sMax; s += step) {
    const smp = sampleTrackAt(course, s);
    if (ignoreLoop && smp.isLoop) continue;
    const dx = pos.x - smp.pos.x;
    const dy = pos.y - smp.pos.y;
    const dz = pos.z - smp.pos.z;
    const d2 = dx * dx + dy * dy + dz * dz;
    if (d2 < bestDistSq) {
      bestDistSq = d2;
      bestS = s;
    }
  }

  // Refine with tangent projection around bestS
  const base = sampleTrackAt(course, bestS);
  const proj = dot(sub(pos, base.pos), base.tangent);
  const refined = clamp(bestS + clamp(proj, -step, step), 0, course.totalLength);
  return refined;
}

function launchIntoFreeFlight(
  racer: RacerState,
  vel: Vec3,
  liftOffset: Vec3,
  pitchKick: number,
  rollKick: number,
  yawKick: number,
  loopDetached = false,
): void {
  bakeOffsetsIntoWorldBasis(racer);
  racer.airborne = true;
  racer.airTime = 0;
  racer.bounceCount = 0;
  racer.loopDetached = loopDetached;
  racer.inBooster = false;
  racer.normalOffset = 0;
  racer.normalVel = 0;
  racer.pos = add(racer.pos, liftOffset);
  racer.vel = vel;
  racer.pitchVel += pitchKick;
  racer.rollVel += rollKick;
  racer.yawVel += yawKick;
  racer.gForce = 0.0;
}

/**
 * Shared physical height of the raised orange HotWheels track side rails (matches trackBuilder.ts).
 * Raised to 0.62 units to prevent cars from slipping over the edges too easily while keeping clear sightlines.
 */
export const TRACK_WALL_HEIGHT = 0.62;
export const OCEAN_WATER_Y = 0.0;

/**
 * Full 3D body collision vertices of the die-cast car in local space: [right, up, forward].
 * Matches carBuilder.ts exact outer bounds so bumpers, roof, fenders, and wheels ALL collide
 * physically with the track deck, side rails, and ocean — NEVER just the midpoint!
 */
const CAR_BODY_POINTS: ReadonlyArray<readonly [number, number, number]> = [
  // Front bumper bottom left/right
  [-0.34, 0.0, 0.67],
  [0.34, 0.0, 0.67],
  // Rear bumper bottom left/right
  [-0.34, 0.0, -0.66],
  [0.34, 0.0, -0.66],
  // Mid underside / wheel outer left/right
  [-0.36, 0.0, 0.0],
  [0.36, 0.0, 0.0],
  // Front hood / nose upper left/right
  [-0.31, 0.3, 0.63],
  [0.31, 0.3, 0.63],
  // Roof / rear spoiler upper left/right
  [-0.33, 0.44, -0.58],
  [0.33, 0.44, -0.58],
];

const CAR_COM_UP = 0.18;

function getCarWorldPoint(racer: RacerState, lr: number, lu: number, lf: number): Vec3 {
  return {
    x: racer.pos.x + racer.right.x * lr + racer.up.x * lu + racer.forward.x * lf,
    y: racer.pos.y + racer.right.y * lr + racer.up.y * lu + racer.forward.y * lf,
    z: racer.pos.z + racer.right.z * lr + racer.up.z * lu + racer.forward.z * lf,
  };
}

function getCarWorldOmega(racer: RacerState): Vec3 {
  // Matches applyAirborneRotation axes: pitchVel around (-right), rollVel around (+forward), yawVel around (+up)
  return {
    x: -racer.right.x * racer.pitchVel + racer.forward.x * racer.rollVel + racer.up.x * racer.yawVel,
    y: -racer.right.y * racer.pitchVel + racer.forward.y * racer.rollVel + racer.up.y * racer.yawVel,
    z: -racer.right.z * racer.pitchVel + racer.forward.z * racer.rollVel + racer.up.z * racer.yawVel,
  };
}

/**
 * Apply a true Newtonian rigid-body collision impulse at a specific 3D world contact point on the car body!
 * Automatically produces realistic pitch-up on nose impacts, roll-righting on side impacts, and rail kicks.
 */
function applyRigidBodyImpulse(
  racer: RacerState,
  contactWorld: Vec3,
  normal: Vec3,
  restitution: number,
  frictionMu: number,
  weightScale = 1.0,
  flipPrevention = 0.0,
): number {
  const com = add(racer.pos, scale(racer.up, CAR_COM_UP));
  const lever = sub(contactWorld, com);
  const omega = getCarWorldOmega(racer);
  const vPoint = add(racer.vel, cross(omega, lever));
  const vN = dot(vPoint, normal);
  if (vN >= -0.02) return 0;

  const m = racer.spec.mass * Math.max(0.35, weightScale);
  const invM = 1 / m;
  // Die-cast box principal moments of inertia (length ~1.33, width ~0.72, height ~0.44)
  const iPitch = 0.2 * m;
  const iRoll = 0.095 * m;
  const iYaw = 0.22 * m;

  const rCrossN = cross(lever, normal);
  const leftAxis = scale(racer.right, -1);
  const cPitch = dot(rCrossN, leftAxis);
  const cRoll = dot(rCrossN, racer.forward);
  const cYaw = dot(rCrossN, racer.up);

  const angTerm = (cPitch * cPitch) / iPitch + (cRoll * cRoll) / iRoll + (cYaw * cYaw) / iYaw;
  const jN = (-(1 + restitution) * vN) / (invM + angTerm);
  const torqueScale = 1 - clamp(flipPrevention, 0, 1) * 0.92;

  racer.vel = add(racer.vel, scale(normal, jN * invM));
  racer.pitchVel = clamp(racer.pitchVel + ((jN * cPitch) / iPitch) * torqueScale, -14, 14);
  racer.rollVel = clamp(racer.rollVel + ((jN * cRoll) / iRoll) * torqueScale, -14, 14);
  racer.yawVel = clamp(racer.yawVel + ((jN * cYaw) / iYaw) * torqueScale, -12, 12);

  // Subtle Coulomb sliding friction impulse along surface tangent at the contact point
  if (frictionMu > 0) {
    const vTanVec = sub(vPoint, scale(normal, vN));
    const vTanLen = length(vTanVec);
    if (vTanLen > 0.08) {
      const tanDir = scale(vTanVec, 1 / vTanLen);
      const rCrossT = cross(lever, tanDir);
      const tPitch = dot(rCrossT, leftAxis);
      const tRoll = dot(rCrossT, racer.forward);
      const tYaw = dot(rCrossT, racer.up);
      const tanAng = (tPitch * tPitch) / iPitch + (tRoll * tRoll) / iRoll + (tYaw * tYaw) / iYaw;
      const jTMax = jN * frictionMu;
      const jT = -Math.min(jTMax, vTanLen / (invM + tanAng));
      racer.vel = add(racer.vel, scale(tanDir, jT * invM));
      racer.pitchVel = clamp(racer.pitchVel + ((jT * tPitch) / iPitch) * torqueScale, -14, 14);
      racer.rollVel = clamp(racer.rollVel + ((jT * tRoll) / iRoll) * torqueScale, -14, 14);
      racer.yawVel = clamp(racer.yawVel + ((jT * tYaw) / iYaw) * torqueScale, -12, 12);
    }
  }

  return -vN;
}

export function stepRacerPhysics(
  racer: RacerState,
  course: TrackCourse,
  input: ControlInput,
  allRacers: RacerState[],
  dt: number,
  raceTime: number,
  allowLaunch: boolean,
  cfg: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
): void {
  racer.justBoosted = false;
  racer.justLandedImpact = 0;
  racer.justSplashed = false;
  racer.justSplashedOcean = false;
  racer.justRespawned = false;
  racer.wallScrub = 0;
  racer.rubberBandActive = false;

  if (racer.spawnPopTimer > 0) {
    racer.spawnPopTimer = Math.max(0, racer.spawnPopTimer - dt);
  }

  if (!allowLaunch) {
    return;
  }

  // 1. Open-ocean finish splashdown buoyancy physics (normal races only)
  if (racer.inWater) {
    stepOpenOceanFinishPhysics(racer, dt);
    return;
  }

  // 2. Surrounding ocean splash -> sink -> vanish -> fresh video-game spawn on track (or instant void vanish in Demo Mode!)
  if (racer.inOcean || racer.respawning) {
    stepOceanRespawnPhysics(racer, course, dt);
    return;
  }

  // 3. Pure ballistic plunge off the final chute directly into the open turquoise ocean!
  if (racer.divingToCanister) {
    stepOceanFinishDivePhysics(racer, course, dt, raceTime, cfg);
    return;
  }

  // Gentle release roll off the starting gate pad so cars enter the opening downhill slope cleanly
  const launchPadS = Math.max(11.5, (course.startGateS ?? 12.6) - 1.1);
  if (racer.s < launchPadS && racer.speed < 5.5 && !racer.finished && !racer.airborne) {
    racer.speed += 9.5 * dt;
  }

  // Measure pack leader & pack cluster center for drafting wake & 0-100% pack-clustering rubber-banding!
  racer.drafting = false;
  let leaderS = racer.s;
  let packSumS = 0;
  let packCount = 0;
  if (allRacers.length > 1) {
    for (const other of allRacers) {
      if (!other.waitingToStart && !other.inWater && !other.inOcean && !other.respawning) {
        if (other.s > leaderS) leaderS = other.s;
        packSumS += other.s;
        packCount++;
      }
      if (
        !racer.airborne &&
        !racer.finished &&
        other.id !== racer.id &&
        !other.airborne &&
        !other.inWater &&
        !other.inOcean &&
        !other.respawning
      ) {
        const ds = other.s - racer.s;
        if (ds > 1.5 && ds < 9.0 && Math.abs(other.lateral - racer.lateral) < 0.9) {
          racer.drafting = true;
        }
      }
    }
  }
  const packMeanS = packCount > 0 ? packSumS / packCount : racer.s;
  const gapBehindLeader = Math.max(0, leaderS - racer.s);

  if (racer.airborne) {
    stepAirbornePhysics(racer, course, dt, cfg, packMeanS);
    return;
  }

  const sample = sampleTrackAt(course, racer.s);

  // Launch into UNCLAMPED 3D free flight across jump gaps — zero artificial speed floor or snap!
  if (sample.isGap) {
    const launchVel = add(
      add(scale(sample.tangent, racer.speed), scale(sample.right, racer.lateralVel)),
      scale(sample.normal, Math.max(0, racer.normalVel)),
    );
    const lipPitchKick = -clamp(sample.curvatureNormal * racer.speed * 0.2, -1.0, 1.2);
    const lipRollKick = clamp(racer.lateralVel * 0.1, -1.0, 1.0);
    launchIntoFreeFlight(
      racer,
      launchVel,
      scale(sample.normal, 0.08),
      lipPitchKick,
      lipRollKick,
      -racer.lateralVel * 0.04,
      false,
    );
    stepAirbornePhysics(racer, course, dt, cfg);
    return;
  }

  const gravity = cfg.gravity;
  const effMass = racer.spec.mass * cfg.carWeight;

  // 1. Gravity component along track tangent
  const gravAlongTangent = -gravity * sample.tangent.y;

  // 2. Normal acceleration (centripetal + gravity perpendicular + realistic aero downforce)
  const gravIntoTrack = gravity * sample.normal.y;
  const centripetal = racer.speed * racer.speed * sample.curvatureNormal;
  const aeroDownforce =
    ((racer.spec.downforceCoeff * cfg.downforce) / cfg.carWeight) *
    racer.speed *
    racer.speed *
    (input.tuck ? 1.15 : 1.0);
  const normalAccel = centripetal + gravIntoTrack + aeroDownforce;

  racer.gForce = Math.max(0, normalAccel / Math.max(1, gravity));
  if (racer.gForce > racer.peakGForce) {
    racer.peakGForce = racer.gForce;
  }

  // 3. REAL DETACHMENT EVERYWHERE (Loops AND Hill/Plunge Crests!)
  if (sample.isLoop && sample.normal.y < -0.2 && normalAccel < -0.8) {
    const detachVel = add(scale(sample.tangent, racer.speed), scale(sample.right, racer.lateralVel));
    launchIntoFreeFlight(racer, detachVel, scale(sample.normal, 0.14), 0.8, 0.35, 0, true);
    stepAirbornePhysics(racer, course, dt, cfg);
    return;
  }

  // Outside loops: tunable crest adhesion margin (0 = pure real-life zero glue!)
  const crestHoldMargin = cfg.crestGrip;
  if (!sample.isLoop && racer.s > 13.0 && normalAccel < -crestHoldMargin) {
    const launchVel = add(
      add(scale(sample.tangent, racer.speed), scale(sample.right, racer.lateralVel)),
      scale(sample.normal, Math.max(0.25, racer.normalVel + (-normalAccel - crestHoldMargin) * 0.04)),
    );
    const crestPitchKick = clamp((-sample.curvatureNormal) * racer.speed * 0.1, 0.08, 1.1);
    launchIntoFreeFlight(
      racer,
      launchVel,
      scale(sample.normal, 0.18),
      crestPitchKick,
      racer.lateralVel * 0.08,
      0,
      false,
    );
    stepAirbornePhysics(racer, course, dt, cfg);
    return;
  }

  // 4. Motorized Flywheel Booster Gate
  const wasInBooster = racer.inBooster;
  racer.inBooster = sample.isBooster && !racer.finished;
  let boosterAccel = 0;
  if (racer.inBooster) {
    const target = sample.boosterTargetSpeed * racer.spec.boosterEfficiency * cfg.boosterStrength;
    if (racer.speed < target) {
      boosterAccel = Math.min(110, (target - racer.speed) * 9.5 + 34);
    }
    racer.kineticCharge = Math.min(1, racer.kineticCharge + dt * 1.1);
    if (!wasInBooster) {
      racer.justBoosted = true;
      racer.pitchVel -= 1.6;
    }
  }

  // 5. Honest Rolling Resistance & Quadratic Aerodynamic Drag
  const rollingResist = racer.spec.rollingCoeff * cfg.rollingResistance * Math.max(0, normalAccel);
  let effectiveDrag = racer.spec.dragCoeff * cfg.airDrag;
  if (input.tuck && !racer.finished) {
    effectiveDrag *= 0.8;
  }
  if (racer.drafting) {
    effectiveDrag *= 0.78;
    racer.kineticCharge = Math.min(1, racer.kineticCharge + dt * 0.22);
  }
  const aeroDrag = (effectiveDrag * racer.speed * Math.abs(racer.speed)) / effMass;

  // Configurable 0-100% Pack-Clustering Rubber-Banding + Minimum Car Speed Burst!
  const rb = clamp(cfg.rubberBanding, 0, 1);
  let rubberBandPush = 0;
  let leaderTrimDrag = 0;
  if (
    rb > 0.01 &&
    allRacers.length > 1 &&
    !racer.finished &&
    !sample.isLoop &&
    !racer.inBooster &&
    racer.s > launchPadS
  ) {
    // At 100% rubber-banding, cars stay tightly clustered (trigger gap shrinks from 16m down to 1.8m!)
    const triggerGap = lerp(16.0, 1.8, rb);
    const maxCatchupSpeed = lerp(23.5, 36.0, rb);
    if (gapBehindLeader > triggerGap && racer.speed < maxCatchupSpeed) {
      const excessGap = gapBehindLeader - triggerGap;
      const gain = lerp(0.22, 2.2, rb * rb);
      const maxBoost = lerp(5.5, 32.0, rb * rb);
      rubberBandPush = Math.min(maxBoost, excessGap * gain + rb * rb * 3.2);
      racer.rubberBandActive = true;
    }

    // Gentle pacing trim for a runaway leader when rb > 35% so 100% rubber-banding keeps the pack clustered
    if (rb > 0.35 && packCount > 1) {
      const clusterStrength = (rb - 0.35) / 0.65;
      const leadAhead = Math.max(0, racer.s - packMeanS);
      const leadThreshold = lerp(16.0, 1.8, clusterStrength);
      const minSafeCruise = lerp(15.5, 11.5, clusterStrength);
      if (leadAhead > leadThreshold && racer.speed > minSafeCruise) {
        const trimGain = lerp(0.18, 1.65, clusterStrength * clusterStrength);
        const maxTrim = lerp(2.0, 18.0, clusterStrength * clusterStrength);
        leaderTrimDrag = Math.min(maxTrim, (leadAhead - leadThreshold) * trimGain);
      }
    }
  }

  // Always-on minimum car speed boost (including inside loops, on steep climbs, and when rubberBanding = 0)
  if (
    cfg.minCarSpeed > 0.1 &&
    !racer.finished &&
    !input.brake &&
    racer.s > launchPadS
  ) {
    const loopMinSpeed =
      sample.isLoop && sample.tangent.y > 0.1
        ? Math.max(cfg.minCarSpeed, Math.sqrt(gravity * 7.5) + 1.5)
        : cfg.minCarSpeed;

    if (racer.speed < loopMinSpeed) {
      const rbScale = lerp(0.85, 1.8, rb);
      const deficit = loopMinSpeed - racer.speed;
      const uphillComp = Math.max(0, -gravAlongTangent);
      const baseBurst = Math.min(11.0 * rbScale, (2.6 + deficit * 1.15) * rbScale);
      const minSpeedBurst = uphillComp + baseBurst + (racer.speed < 0 ? 16.0 : 0);
      rubberBandPush = Math.max(rubberBandPush, minSpeedBurst);
      racer.rubberBandActive = true;
    }
  }

  let kineticPush = 0;
  if (input.tuck && racer.kineticCharge > 0.02 && !racer.finished && !racer.inBooster) {
    const drain = Math.min(racer.kineticCharge, dt * 0.35);
    racer.kineticCharge -= drain;
    kineticPush = 3.8 * racer.spec.boosterEfficiency;
  }

  let brakeDecel = 0;
  if (input.brake && !racer.finished) {
    brakeDecel = 18.0 * racer.spec.lateralGrip;
  }

  const signVel = racer.speed >= 0 ? 1 : -1;
  const frictionSign = Math.abs(racer.speed) > 0.05 ? signVel : 0;
  const totalAccel =
    gravAlongTangent +
    boosterAccel +
    kineticPush +
    rubberBandPush -
    leaderTrimDrag -
    frictionSign * (rollingResist + Math.abs(aeroDrag) + brakeDecel);

  racer.speed += totalAccel * dt;

  // Anti-reverse clamp when minCarSpeed is enabled so cars never roll backward before/in loops
  if (
    cfg.minCarSpeed > 0.1 &&
    !racer.finished &&
    !input.brake &&
    racer.s > launchPadS &&
    racer.speed < 0
  ) {
    racer.speed = Math.min(cfg.minCarSpeed, Math.max(2.5, cfg.minCarSpeed * 0.45));
  }

  // Genuine dead-stall / valley-oscillation recovery if a car stalls or rolls backward for > 1.5s
  if (!racer.finished && racer.speed < 2.2 && !input.brake && (!sample.isLoop || sample.normal.y > -0.15)) {
    racer.stallTimer += dt;
    if (racer.stallTimer > 1.5) {
      racer.speed = sample.isLoop ? 18.0 : 14.5;
      racer.stallTimer = 0;
    }
  } else if (racer.speed > 5.0) {
    racer.stallTimer = 0;
  } else {
    racer.stallTimer = Math.max(0, racer.stallTimer - dt * 0.4);
  }

  // 6. REAL Free-Rolling Lateral, Configurable Angled-Track Sliding & Open-Lane Edge Avoidance!
  const slideScale = clamp(cfg.sideSlideScale, 0, 1);
  const centrifugalLat = -racer.speed * racer.speed * sample.curvatureLateral * 0.56 * slideScale;
  const bankGravLat = -gravity * sample.right.y * 0.85 * slideScale;
  const steerForce = (racer.finished ? 0 : input.steer) * 8.5 * racer.spec.lateralGrip;

  // Account for full car width + yaw rotation AND upright straight-level banked rail walls!
  const bodyHalfWidth = 0.36 + Math.abs(Math.sin(racer.yawOffset)) * 0.32;
  const railGeo = computeTrackRailGeometry(sample, cfg.railHeight);
  const maxLatRight = railGeo.maxLatForBody(bodyHalfWidth);
  const minLatLeft = railGeo.minLatForBody(bodyHalfWidth);

  // Subtle self-steering away from the very edge of the track toward an unoccupied lane ahead!
  let edgeAvoidForce = 0;
  let edgeSteeringActive = false;
  if (
    cfg.edgeAvoidance > 0.01 &&
    !racer.finished &&
    !sample.isLoop &&
    racer.s > launchPadS &&
    Math.abs(input.steer) < 0.05 &&
    racer.speed > 2.5
  ) {
    const lanes = Math.max(1, Math.min(10, course.trackLanes ?? Math.round(sample.halfWidth / 0.7)));
    const laneW = (sample.halfWidth * 2) / lanes;
    const innerSpan = Math.max(0.2, maxLatRight - minLatLeft);
    const edgeMargin = Math.min(laneW * 0.85, innerSpan * 0.42);
    const distRight = Math.max(0, maxLatRight - racer.lateral);
    const distLeft = Math.max(0, racer.lateral - minLatLeft);
    const minEdgeDist = Math.min(distLeft, distRight);
    const edgeUrgency = clamp(1 - minEdgeDist / Math.max(0.14, edgeMargin), 0, 1);

    // Check if another car is directly in front in our current lateral corridor
    let blockedAhead = false;
    for (const other of allRacers) {
      if (other.id === racer.id || other.waitingToStart || other.airborne || other.inWater || other.inOcean || other.respawning) continue;
      const ds = other.s - racer.s;
      if (ds > 0.8 && ds < 9.5 && Math.abs(other.lateral - racer.lateral) < 0.82) {
        blockedAhead = true;
        break;
      }
    }

    if (edgeUrgency > 0.01 || blockedAhead) {
      edgeSteeringActive = true;
      const safeMin = minLatLeft + Math.min(0.18, innerSpan * 0.15);
      const safeMax = maxLatRight - Math.min(0.18, innerSpan * 0.15);

      let bestTarget = 0;
      if (lanes === 1) {
        bestTarget = 0;
      } else {
        let bestScore = Infinity;
        for (let l = 0; l < lanes; l++) {
          const rawCenter = -sample.halfWidth + (l + 0.5) * laneW;
          const candLat = clamp(rawCenter, safeMin, safeMax);

          let occCost = 0;
          for (const other of allRacers) {
            if (other.id === racer.id || other.waitingToStart || other.airborne || other.inWater || other.inOcean || other.respawning) continue;
            const ds = other.s - racer.s;
            if (ds > -1.0 && ds < 11.5) {
              const latGap = Math.abs(other.lateral - candLat);
              if (latGap < 0.95) {
                const prox = 1 - Math.max(0, ds) / 11.5;
                occCost += (1 - latGap / 0.95) * (4.0 + prox * 7.5);
              }
            }
          }

          // Prefer interior lanes over the very outer edge lanes (on 3+ lanes) or away from hugged edge
          const isOuterLane = lanes >= 3 && (l === 0 || l === lanes - 1);
          const outerPenalty = isOuterLane ? 1.75 : 0;
          const movePenalty = Math.abs(candLat - racer.lateral) * 0.58;
          const score = occCost + outerPenalty + movePenalty;
          if (score < bestScore) {
            bestScore = score;
            bestTarget = candLat;
          }
        }
      }

      // Smooth lane target so cars never twitch or swerve erratically
      racer.aiLaneTarget = lerp(racer.aiLaneTarget, bestTarget, Math.min(1, dt * 4.5));
      const latErr = racer.aiLaneTarget - racer.lateral;
      const authority = Math.max(edgeUrgency, blockedAhead ? 0.45 : 0);
      const desiredVel = clamp(latErr * 2.2, -3.0, 3.0);
      const rawForce = (desiredVel - racer.lateralVel * 0.45) * (2.6 + authority * 3.2) * cfg.edgeAvoidance;
      const cap = 6.5 * cfg.edgeAvoidance;
      edgeAvoidForce = clamp(rawForce, -cap, cap);
    } else {
      racer.aiLaneTarget = lerp(racer.aiLaneTarget, racer.lateral, Math.min(1, dt * 2.2));
    }
  }

  const extraNoSlideDamp = edgeSteeringActive ? 0 : (1 - slideScale) * 1.6;
  const latDamping = -racer.lateralVel * (cfg.lateralDamping * racer.spec.lateralGrip + extraNoSlideDamp);

  racer.lateralVel += (steerForce + centrifugalLat + bankGravLat + edgeAvoidForce + latDamping) * dt;
  racer.lateral += racer.lateralVel * dt;

  const baseRailH = Math.max(0.25, cfg.railHeight);
  const rightVaultSpeed = cfg.railVaultThreshold * Math.max(1.0, railGeo.rightWallHeight / baseRailH);
  const leftVaultSpeed = cfg.railVaultThreshold * Math.max(1.0, railGeo.leftWallHeight / baseRailH);
  const wallBounceE = clamp(0.15 + cfg.bounceRestitution * 0.88, 0.15, 0.85);
  const isBanked = Math.abs(railGeo.bankAngle) > 0.05;

  const fp = clamp(cfg.flipPrevention, 0, 1);
  const railRotScale = 1 - fp * 0.78;
  if (racer.lateral > maxLatRight) {
    const impactLat = racer.lateralVel;
    if (!sample.isLoop && impactLat > rightVaultSpeed && racer.s > 14.0) {
      const vaultVel = add(
        add(scale(sample.tangent, racer.speed * 0.88), scale(sample.right, impactLat * 0.78)),
        scale(railGeo.flatUp, 2.8 + (impactLat - rightVaultSpeed) * 0.35),
      );
      launchIntoFreeFlight(
        racer,
        vaultVel,
        scale(railGeo.flatUp, railGeo.rightWallHeight * 0.7),
        0.5 * railRotScale,
        4.0 * railRotScale,
        -1.6 * railRotScale,
        false,
      );
      stepAirbornePhysics(racer, course, dt, cfg, packMeanS);
      return;
    }
    racer.lateral = maxLatRight;
    if (impactLat > 0.05) {
      racer.wallScrub = Math.min(1, impactLat * 0.35 + 0.12);
      racer.lateralVel = -impactLat * wallBounceE;
      racer.speed *= Math.max(0.88, 1 - impactLat * 0.013);
      racer.rollVel -= Math.min(3.8, impactLat * 0.55) * railRotScale;
      racer.yawVel += Math.min(3.0, impactLat * 0.38) * railRotScale;
      // Upright rail on a banked curve deflects cleanly back onto the deck rather than popping upward off the bank!
      racer.normalVel += isBanked ? Math.min(0.35, impactLat * 0.03) : Math.min(0.9, impactLat * 0.1);
    }
  } else if (racer.lateral < minLatLeft) {
    const impactLat = -racer.lateralVel;
    if (!sample.isLoop && impactLat > leftVaultSpeed && racer.s > 14.0) {
      const vaultVel = add(
        add(scale(sample.tangent, racer.speed * 0.88), scale(sample.right, -impactLat * 0.78)),
        scale(railGeo.flatUp, 2.8 + (impactLat - leftVaultSpeed) * 0.35),
      );
      launchIntoFreeFlight(
        racer,
        vaultVel,
        scale(railGeo.flatUp, railGeo.leftWallHeight * 0.7),
        0.5 * railRotScale,
        -4.0 * railRotScale,
        1.6 * railRotScale,
        false,
      );
      stepAirbornePhysics(racer, course, dt, cfg, packMeanS);
      return;
    }
    racer.lateral = minLatLeft;
    if (impactLat > 0.05) {
      racer.wallScrub = Math.min(1, impactLat * 0.35 + 0.12);
      racer.lateralVel = impactLat * wallBounceE;
      racer.speed *= Math.max(0.88, 1 - impactLat * 0.013);
      racer.rollVel += Math.min(3.8, impactLat * 0.55) * railRotScale;
      racer.yawVel -= Math.min(3.0, impactLat * 0.38) * railRotScale;
      racer.normalVel += isBanked ? Math.min(0.35, impactLat * 0.03) : Math.min(0.9, impactLat * 0.1);
    }
  }

  // 7. Advance arc-length along track
  const apexFactor = Math.max(0.84, 1 - racer.lateral * sample.curvatureLateral);
  racer.s += (racer.speed / apexFactor) * dt;
  if (racer.s < 0.2) {
    racer.s = 0.2;
    racer.speed = Math.max(0, racer.speed);
  }

  while (
    racer.checkpointIndex < course.checkpoints.length &&
    racer.s >= course.checkpoints[racer.checkpointIndex]
  ) {
    racer.checkpointIndex++;
  }

  if (racer.speed > racer.topSpeed) {
    racer.topSpeed = racer.speed;
  }

  // === PURE BALLISTIC LAUNCH OFF FINAL CHUTE STRAIGHT INTO THE OPEN TURQUOISE OCEAN! (Never in Endless Demo Mode!) ===
  if (!course.isEndlessDemo && racer.s >= course.totalLength - 0.15) {
    const lip = sampleTrackAt(course, course.totalLength);
    racer.s = course.totalLength;
    const realPlungeVel = add(
      add(scale(lip.tangent, racer.speed), scale(lip.right, racer.lateralVel)),
      scale(lip.normal, Math.max(0, racer.normalVel)),
    );
    racer.pos = add(
      add(lip.pos, scale(lip.right, racer.lateral)),
      scale(lip.normal, 0.04 + racer.normalOffset),
    );
    launchIntoFreeFlight(racer, realPlungeVel, v3(0, 0, 0), 0.45, racer.lateralVel * 0.15, 0, false);
    racer.divingToCanister = true;
    return;
  }

  // 8. Real Chassis Vertical Micro-Hop & Rotational Spring-Damper (ZERO instant flat gluing!)
  const downPull = Math.max(gravity * 0.6, normalAccel);
  if (racer.normalOffset > 0 || racer.normalVel > 0) {
    racer.normalVel -= downPull * dt;
    racer.normalOffset += racer.normalVel * dt;
    if (racer.normalOffset > 0.36 && !sample.isLoop) {
      const hopVel = add(
        add(scale(sample.tangent, racer.speed), scale(sample.right, racer.lateralVel)),
        scale(sample.normal, racer.normalVel),
      );
      launchIntoFreeFlight(racer, hopVel, scale(sample.normal, racer.normalOffset), 0, 0, 0, false);
      return;
    }
    if (racer.normalOffset <= 0) {
      racer.normalOffset = 0;
      if (racer.normalVel < -0.75) {
        racer.normalVel = -racer.normalVel * clamp(cfg.bounceRestitution * 0.86, 0.05, 0.72);
      } else {
        racer.normalVel = 0;
      }
    }
  }

  const slipYawTarget = clamp(-Math.atan2(racer.lateralVel, Math.max(4.5, Math.abs(racer.speed))) * 0.65, -0.45, 0.45);
  const bankRollTarget = clamp((centrifugalLat + bankGravLat) * 0.012 + racer.lateralVel * 0.025, -0.22, 0.22);
  const rotDampScale = clamp(cfg.angularDamping / 0.55, 0.25, 3.0);
  // Keep on-track suspension spring calmly & critically damped so landing pitch never chatters up and down!
  const levelK = 44.0 + fp * 18.0;
  const pitchDamp = Math.max(2 * Math.sqrt(levelK) * 0.96, 6.2 * rotDampScale + fp * 7.5);
  const rollDamp = Math.max(2 * Math.sqrt(levelK - 4.0) * 0.96, 5.6 * rotDampScale + fp * 7.0);

  racer.pitchVel += (-levelK * racer.pitchOffset - pitchDamp * racer.pitchVel) * dt;
  racer.rollVel += (-(levelK - 4.0) * (racer.rollOffset - bankRollTarget) - rollDamp * racer.rollVel) * dt;
  racer.yawVel += (-26.0 * (racer.yawOffset - slipYawTarget) - 4.6 * rotDampScale * racer.yawVel) * dt;

  racer.pitchOffset = clamp(racer.pitchOffset + racer.pitchVel * dt, -0.62, 0.62);
  racer.rollOffset = clamp(racer.rollOffset + racer.rollVel * dt, -0.62, 0.62);
  racer.yawOffset = clamp(racer.yawOffset + racer.yawVel * dt, -0.72, 0.72);

  // 9. Reconstruct 3D pose with full-body pitch/roll clearance so bumpers & fenders NEVER clip into the deck!
  const updated = sampleTrackAt(course, racer.s);
  const bodyTiltClearance =
    Math.abs(Math.sin(racer.pitchOffset)) * 0.64 + Math.abs(Math.sin(racer.rollOffset)) * 0.34;
  racer.pos = add(
    add(updated.pos, scale(updated.right, racer.lateral)),
    scale(updated.normal, 0.02 + racer.normalOffset + bodyTiltClearance),
  );
  racer.forward = updated.tangent;
  racer.up = updated.normal;
  racer.right = updated.right;
  racer.vel = add(
    add(scale(updated.tangent, racer.speed), scale(updated.right, racer.lateralVel)),
    scale(updated.normal, racer.normalVel),
  );
  racer.wheelSpin += (racer.speed / 0.2) * dt;
}

function findSafeRespawnS(course: TrackCourse, targetS: number): number {
  let safeS = Math.max(1.5, Math.min(course.totalLength - 8.0, targetS));
  let guard = 0;
  while (guard < 60 && safeS < course.totalLength - 4.0) {
    const smp = sampleTrackAt(course, safeS);
    if (!smp.isGap && !smp.isLoop) break;
    safeS += 1.2;
    guard++;
  }
  return safeS;
}

/**
 * Car fell off the track and splashed into the surrounding ocean!
 * Sinks visibly beneath the turquoise waves, disappears from the scene, then spawns cleanly back on the track!
 */
function enterOceanForRespawn(
  racer: RacerState,
  course: TrackCourse,
  targetS: number,
  waterlessDemo = false,
): void {
  racer.inOcean = !waterlessDemo;
  racer.justSplashedOcean = !waterlessDemo;
  racer.oceanTimer = waterlessDemo ? 0.88 : 0; // In waterless Demo Mode, vanish immediately & respawn cleanly!
  racer.hiddenForRespawn = waterlessDemo;
  racer.respawning = true;
  racer.respawnProgress = 0;
  racer.respawnStartPos = { ...racer.pos };
  racer.respawnTargetS = findSafeRespawnS(course, targetS);
  racer.airborne = false;
  racer.airTime = 0;
  racer.bounceCount = 0;
  racer.loopDetached = false;
  racer.divingToCanister = false;
  racer.normalOffset = 0;
  racer.normalVel = 0;
  racer.vel = v3(racer.vel.x * 0.26, Math.max(-4.2, Math.min(-1.4, racer.vel.y * 0.3)), racer.vel.z * 0.26);
  racer.pitchVel *= 0.4;
  racer.rollVel *= 0.4;
  racer.yawVel *= 0.4;
  racer.gForce = 0.5;
}

function stepOceanRespawnPhysics(racer: RacerState, course: TrackCourse, dt: number): void {
  racer.oceanTimer += dt;
  const sinkDuration = 0.88;
  const totalRespawnDelay = 1.32; // Splash + sink (~0.88s) + hidden vanish (~0.44s) -> fresh spawn on track!
  racer.respawnProgress = Math.min(1, racer.oceanTimer / totalRespawnDelay);

  if (racer.oceanTimer < sinkDuration && racer.inOcean) {
    // Phase 1: Visibly splash & sink down beneath the translucent turquoise ocean surface!
    const drag = Math.exp(-2.8 * dt);
    racer.vel.x *= drag;
    racer.vel.z *= drag;
    racer.vel.y = Math.max(-3.8, racer.vel.y * Math.exp(-1.9 * dt) - 3.4 * dt);
    racer.pos = add(racer.pos, scale(racer.vel, dt));

    const angDrag = Math.exp(-2.2 * dt);
    racer.pitchVel = racer.pitchVel * angDrag + 0.5 * dt;
    racer.rollVel *= angDrag;
    racer.yawVel *= angDrag;
    applyAirborneRotation(racer, dt);
    racer.speed = length(racer.vel);
    return;
  }

  // Phase 2: Removed from the scene (vanished after sinking) before video-game respawn!
  racer.hiddenForRespawn = true;

  if (racer.oceanTimer >= totalRespawnDelay) {
    // Phase 3: Freshly recreated / spawned right back on the solid track deck!
    const targetSample = sampleTrackAt(course, racer.respawnTargetS);
    racer.inOcean = false;
    racer.oceanTimer = 0;
    racer.hiddenForRespawn = false;
    racer.respawning = false;
    racer.justRespawned = true;
    racer.spawnPopTimer = 0.35;
    racer.s = racer.respawnTargetS;
    racer.lateral = 0;
    racer.lateralVel = 0;
    racer.speed = 15.5;
    // Drop softly onto the track from 0.24 units up so it sets down naturally on its 4 wheels!
    racer.normalOffset = 0.24;
    racer.normalVel = -1.1;
    racer.pitchOffset = 0;
    racer.rollOffset = 0;
    racer.yawOffset = 0;
    racer.pitchVel = 0;
    racer.rollVel = 0;
    racer.yawVel = 0;
    racer.pos = add(targetSample.pos, scale(targetSample.normal, 0.02 + racer.normalOffset));
    racer.forward = { ...targetSample.tangent };
    racer.up = { ...targetSample.normal };
    racer.right = { ...targetSample.right };
    racer.vel = scale(targetSample.tangent, racer.speed);
    racer.gForce = 1.0;
  }
}

/**
 * Pure ballistic plunge off the end of the track directly into the open turquoise ocean (Y = 0)!
 * Zero canister cylinder wall — cars splash cleanly into the surrounding open water!
 */
function stepOceanFinishDivePhysics(
  racer: RacerState,
  _course: TrackCourse,
  dt: number,
  raceTime: number,
  cfg: PhysicsConfig,
): void {
  racer.airTime += dt;
  racer.vel.y -= cfg.gravity * dt;
  racer.pos = add(racer.pos, scale(racer.vel, dt));

  const angDamp = Math.exp(-cfg.angularDamping * dt);
  racer.pitchVel *= angDamp;
  racer.rollVel *= angDamp;
  racer.yawVel *= angDamp;
  applyAirborneRotation(racer, dt);

  const vMag = length(racer.vel);
  racer.wheelSpin += (vMag / 0.22) * dt;

  // Full-body check against the open turquoise ocean surface (Y = 0)
  let minBodyY = Infinity;
  for (let i = 0; i < CAR_BODY_POINTS.length; i++) {
    const [lr, lu, lf] = CAR_BODY_POINTS[i];
    const py = racer.pos.y + racer.right.y * lr + racer.up.y * lu + racer.forward.y * lf;
    if (py < minBodyY) minBodyY = py;
  }

  // SPLASHDOWN! Hit the sparkling open ocean surface at the finish!
  if (minBodyY <= OCEAN_WATER_Y + 0.04) {
    racer.inWater = true;
    racer.divingToCanister = false;
    racer.airborne = false;
    racer.justSplashed = true;
    racer.waterAge = 0;
    if (!racer.finished) {
      racer.finished = true;
      racer.finishTime = raceTime;
    }
    racer.vel = v3(racer.vel.x * 0.34, Math.max(-4.5, racer.vel.y * 0.36), racer.vel.z * 0.34);
    racer.speed = length(racer.vel);
    racer.gForce = 1.5;
  }
}

function stepOpenOceanFinishPhysics(
  racer: RacerState,
  dt: number,
): void {
  racer.waterAge += dt;

  const dragFactor = Math.exp(-2.2 * dt);
  racer.vel.x *= dragFactor;
  racer.vel.z *= dragFactor;
  racer.vel.y *= Math.exp(-2.6 * dt);

  // Gently sink and bob beneath the sunlit turquoise lagoon surface!
  const sinkAccel = -2.1 + Math.sin(racer.waterAge * 2.4 + racer.pos.x) * 0.45;
  racer.vel.y += sinkAccel * dt;
  racer.pos = add(racer.pos, scale(racer.vel, dt));

  if (racer.pos.y > OCEAN_WATER_Y - 0.15) {
    racer.pos.y = OCEAN_WATER_Y - 0.15;
    if (racer.vel.y > 0) racer.vel.y *= -0.25;
  }
  if (racer.pos.y < -4.4) {
    racer.pos.y = -4.4;
    if (racer.vel.y < 0) racer.vel.y = 0;
    racer.vel.x *= Math.exp(-3.5 * dt);
    racer.vel.z *= Math.exp(-3.5 * dt);
  }

  const flatFwd = normalize(v3(racer.forward.x, 0, racer.forward.z));
  racer.forward = normalize(lerpV3(racer.forward, flatFwd, Math.min(1, dt * 1.8)));
  racer.right = normalize(cross(racer.forward, v3(0, 1, 0)));
  racer.up = normalize(cross(racer.right, racer.forward));

  const bobAmp = racer.pos.y > -4.0 ? 0.2 : 0.04;
  racer.pitchOffset = lerp(
    racer.pitchOffset,
    Math.sin(racer.waterAge * 2.1) * bobAmp,
    Math.min(1, dt * 3),
  );
  racer.rollOffset = lerp(
    racer.rollOffset,
    Math.cos(racer.waterAge * 1.8) * bobAmp,
    Math.min(1, dt * 3),
  );
  racer.speed = length(racer.vel);
  racer.gForce = 0.4;
}

function applyAirborneRotation(racer: RacerState, dt: number): void {
  let fwd = racer.forward;
  let up = racer.up;
  let right = racer.right;

  if (Math.abs(racer.pitchVel) > 1e-5) {
    const left = scale(right, -1);
    const a = racer.pitchVel * dt;
    fwd = rotateAroundAxis(fwd, left, a);
    up = rotateAroundAxis(up, left, a);
  }
  if (Math.abs(racer.rollVel) > 1e-5) {
    const a = racer.rollVel * dt;
    up = rotateAroundAxis(up, fwd, a);
    right = normalize(cross(fwd, up));
  }
  if (Math.abs(racer.yawVel) > 1e-5) {
    const a = racer.yawVel * dt;
    fwd = rotateAroundAxis(fwd, up, a);
    right = normalize(cross(fwd, up));
  }

  racer.forward = normalize(fwd);
  racer.up = normalize(sub(up, scale(racer.forward, dot(up, racer.forward))));
  racer.right = normalize(cross(racer.forward, racer.up));
}

/**
 * Full-Body 3D Rigid-Body Airborne & Multi-Bounce Track Collision Physics!
 * - Tests ALL 10 outer vertices of the car body (front/rear bumpers, wheels, hood, roof/spoiler)
 *   against the orange deck AND the taller 0.62 side walls — ZERO midpoint clipping even when vertical!
 * - Applies true Newtonian contact-point impulses & torque (r x J) so nose-first or tilted landings
 *   physically bounce and whip the other wheels onto the track!
 * - Missed jumps or loop drops fall all the way down into the surrounding ocean (Y = 0), splash,
 *   sink, vanish, and cleanly respawn back on the track!
 */
function stepAirbornePhysics(
  racer: RacerState,
  course: TrackCourse,
  dt: number,
  cfg: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
  packMeanS = racer.s,
): void {
  if (
    Math.abs(racer.pitchOffset) > 1e-5 ||
    Math.abs(racer.rollOffset) > 1e-5 ||
    Math.abs(racer.yawOffset) > 1e-5
  ) {
    bakeOffsetsIntoWorldBasis(racer);
  }
  racer.airTime += dt;
  racer.vel.y -= cfg.gravity * dt;
  const vMag = length(racer.vel);
  const drag = Math.min(0.35, ((racer.spec.dragCoeff * cfg.airDrag) / cfg.carWeight) * 0.45 * vMag * dt);
  racer.vel = scale(racer.vel, 1 - drag);

  racer.pos = add(racer.pos, scale(racer.vel, dt));
  racer.gForce = 0.0;
  racer.wheelSpin += (vMag / 0.22) * dt;

  // Geometrically accurate nearest-track projection along the 3D spline!
  racer.s = findNearestTrackS(course, racer.pos, racer.s, false);

  const fp = clamp(cfg.flipPrevention, 0, 1);
  const trackBelow = sampleTrackAt(course, racer.s);

  // Apex & descent activation window:
  // Flip prevention stays dormant while launching upward or during tiny surface hops,
  // then engages smoothly right as the car crests the top of its jump curve and comes back down!
  const normalVelRelTrack = dot(racer.vel, trackBelow.normal);
  const climbVel = Math.max(racer.vel.y, normalVelRelTrack);
  const descentGate = smoothstep(1.6, -1.6, climbVel);
  const airTimeGate = smoothstep(0.05, 0.16, racer.airTime);
  const activeLevelGate = descentGate * airTimeGate;

  // Natural rigid-body rotation in mid-air with smooth apex/descent Flip Prevention self-leveling!
  if (vMag > 1.5) {
    const velDir = scale(racer.vel, 1 / vMag);
    const nosePitchErr = -dot(velDir, racer.up);
    racer.pitchVel += nosePitchErr * 0.65 * (1 - fp * activeLevelGate * 0.75) * dt;
  }
  const airAngDamp = Math.exp(-(cfg.angularDamping + fp * (1.2 + 8.0 * activeLevelGate)) * dt);
  racer.pitchVel *= airAngDamp;
  racer.rollVel *= airAngDamp;
  racer.yawVel *= Math.exp(-(cfg.angularDamping + fp * activeLevelGate * 4.0) * dt);
  applyAirborneRotation(racer, dt);

  if (fp > 0.001 && activeLevelGate > 0.005 && !racer.loopDetached) {
    let alignSample = trackBelow;
    if (trackBelow.isGap) {
      // Look ahead across the gap for the landing downslope so cars line up cleanly to land on all 4 wheels!
      for (let look = 1.5; look <= 16.0; look += 1.5) {
        const probe = sampleTrackAt(course, Math.min(course.totalLength, racer.s + look));
        if (!probe.isGap && !probe.isLoop) {
          alignSample = probe;
          break;
        }
      }
    } else if (racer.vel.y < -0.5) {
      const ahead = sampleTrackAt(course, Math.min(course.totalLength, racer.s + 2.5));
      if (!ahead.isGap && !ahead.isLoop) alignSample = ahead;
    }

    // Rate-based leveling speed capped by a strict MAX physical movement distance for the car's outer bumpers
    // (radius ~0.72m from center of mass) so leveling NEVER snaps or causes sudden/instant motion!
    const CAR_LEVEL_RADIUS = 0.72;
    const MAX_CORNER_MOVE_SPEED = 3.9; // m/s max bumper arc speed during leveling at 100%
    const MAX_CORNER_MOVE_STEP = 0.068; // hard ceiling (meters) any point on the car can move in a single step
    const maxRateRadPerSec = MAX_CORNER_MOVE_SPEED / CAR_LEVEL_RADIUS; // ~5.42 rad/s at 100%
    const maxStepRad = MAX_CORNER_MOVE_STEP / CAR_LEVEL_RADIUS; // ~0.094 rad max per step (even on frame-drop spikes)

    const levelAngularSpeed = fp * maxRateRadPerSec * activeLevelGate;

    // Rotate strictly around the car's Center of Mass so leveling never bounces the body up or down!
    const comBefore = add(racer.pos, scale(racer.up, CAR_COM_UP));

    const upDot = clamp(dot(racer.up, alignSample.normal), -1, 1);
    const upAngle = Math.acos(upDot);
    if (upAngle > 1e-4) {
      let rotAxis = cross(racer.up, alignSample.normal);
      const axisLen = length(rotAxis);
      if (axisLen > 1e-4) {
        rotAxis = scale(rotAxis, 1 / axisLen);
      } else {
        // Perfectly upside-down (180 deg): roll smoothly around forward axis
        rotAxis = racer.forward;
      }
      // Smooth ease-out near 0 deg so the car glides into alignment instead of oscillating around level
      const nearLevelEase = Math.min(1, upAngle / 0.28);
      const desiredStep = levelAngularSpeed * (0.25 + 0.75 * nearLevelEase) * dt;
      const stepAngle = Math.min(upAngle, desiredStep, maxStepRad);
      racer.up = rotateAroundAxis(racer.up, rotAxis, stepAngle);
      racer.forward = rotateAroundAxis(racer.forward, rotAxis, stepAngle);
      racer.right = rotateAroundAxis(racer.right, rotAxis, stepAngle);
    }

    // Gently align heading in the plane of the car's up vector toward the landing slope tangent at proportional speed
    const targetFwdInPlane = sub(alignSample.tangent, scale(racer.up, dot(alignSample.tangent, racer.up)));
    const targetFwdLen = length(targetFwdInPlane);
    if (targetFwdLen > 0.15) {
      const desiredFwd = scale(targetFwdInPlane, 1 / targetFwdLen);
      const fwdDot = clamp(dot(racer.forward, desiredFwd), -1, 1);
      const yawAngle = Math.acos(fwdDot);
      if (yawAngle > 1e-4) {
        const yawSign = dot(cross(racer.forward, desiredFwd), racer.up) >= 0 ? 1 : -1;
        const yawEase = Math.min(1, yawAngle / 0.3);
        const yawStep = Math.min(yawAngle, levelAngularSpeed * 0.42 * (0.25 + 0.75 * yawEase) * dt, maxStepRad * 0.5) * yawSign;
        racer.forward = rotateAroundAxis(racer.forward, racer.up, yawStep);
      }
    }

    racer.forward = normalize(racer.forward);
    racer.up = normalize(sub(racer.up, scale(racer.forward, dot(racer.up, racer.forward))));
    racer.right = normalize(cross(racer.forward, racer.up));

    // Preserve exact COM world position (clamping underside shift to prevent any vertical jump)
    const idealPos = sub(comBefore, scale(racer.up, CAR_COM_UP));
    const shift = sub(idealPos, racer.pos);
    const shiftLen = length(shift);
    if (shiftLen > 1e-6) {
      const clampedShift = Math.min(shiftLen, 0.018);
      racer.pos = add(racer.pos, scale(shift, clampedShift / shiftLen));
    }
  }

  // Check if any corner of the car body touched the surrounding ocean at Y = 0!
  let minBodyY = Infinity;
  for (let i = 0; i < CAR_BODY_POINTS.length; i++) {
    const [lr, lu, lf] = CAR_BODY_POINTS[i];
    const py = racer.pos.y + racer.right.y * lr + racer.up.y * lu + racer.forward.y * lf;
    if (py < minBodyY) minBodyY = py;
  }

  const rb = clamp(cfg.rubberBanding, 0, 1);
  const clusteredRespawnS = (fallbackS: number) =>
    rb >= 0.45 ? Math.max(fallbackS, Math.min(course.totalLength - 12, packMeanS - 3.0)) : fallbackS;

  // Falling out of a vertical loop apex: fall into the ocean (or clean respawn in waterless Demo Mode!)
  if (racer.loopDetached) {
    if (course.isEndlessDemo) {
      if (racer.pos.y < trackBelow.pos.y - 7.5 || racer.airTime > 2.4) {
        enterOceanForRespawn(racer, course, clusteredRespawnS(Math.max(1.5, racer.s - 12.0)), true);
      }
    } else if (minBodyY <= OCEAN_WATER_Y + 0.06 || racer.airTime > 4.5) {
      enterOceanForRespawn(racer, course, clusteredRespawnS(Math.max(1.5, racer.s - 12.0)), false);
    }
    return;
  }

  // If car flew all the way to the diving chute lip while airborne, hand off cleanly to ocean finish plunge!
  if (!course.isEndlessDemo && racer.s >= course.totalLength - 0.35) {
    racer.divingToCanister = true;
    return;
  }

  const centerRel = sub(racer.pos, trackBelow.pos);
  const centerH = dot(centerRel, trackBelow.normal);

  // Only test track deck/rail collision if the car hasn't already fallen well underneath the track
  const aboveTrackBand = centerH > -0.85 && racer.airTime > 0.035;

  if (aboveTrackBand) {
    // === A. FULL-BODY 10-POINT DECK COLLISION (Prevents ANY bumper/roof/wheel from clipping into the track!) ===
    let deepestH = Infinity;
    let deepestPoint: Vec3 | null = null;
    let deepestSample = trackBelow;
    let bottomTouchingCount = 0;
    let contactSumX = 0;
    let contactSumY = 0;
    let contactSumZ = 0;
    let contactCount = 0;

    for (let i = 0; i < CAR_BODY_POINTS.length; i++) {
      const [lr, lu, lf] = CAR_BODY_POINTS[i];
      const pWorld = getCarWorldPoint(racer, lr, lu, lf);
      const relP = sub(pWorld, trackBelow.pos);
      const dsP = dot(relP, trackBelow.tangent);
      const ptSample =
        Math.abs(dsP) > 0.25 ? sampleTrackAt(course, clamp(racer.s + dsP, 0, course.totalLength)) : trackBelow;
      if (ptSample.isGap) continue;

      const relLocal = sub(pWorld, ptSample.pos);
      const ptH = dot(relLocal, ptSample.normal);
      const ptLat = dot(relLocal, ptSample.right);
      const ptFloorHalfW = ptSample.halfWidth / Math.max(0.55, Math.cos(ptSample.isLoop ? 0 : ptSample.bankAngle));

      if (Math.abs(ptLat) <= ptFloorHalfW + 0.06 && ptH <= 0.035 && ptH >= -0.62) {
        if (i < 6) bottomTouchingCount++;
        contactSumX += pWorld.x;
        contactSumY += pWorld.y;
        contactSumZ += pWorld.z;
        contactCount++;
        if (ptH < deepestH) {
          deepestH = ptH;
          deepestPoint = pWorld;
          deepestSample = ptSample;
        }
      }
    }

    if (deepestPoint && contactCount > 0) {
      const pushUp = Math.max(0, 0.025 - deepestH);
      if (pushUp > 0) {
        racer.pos = add(racer.pos, scale(deepestSample.normal, pushUp));
      }

      const contactPt = v3(
        contactSumX / contactCount + deepestSample.normal.x * pushUp,
        contactSumY / contactCount + deepestSample.normal.y * pushUp,
        contactSumZ / contactCount + deepestSample.normal.z * pushUp,
      );

      const uprightness = dot(racer.up, deepestSample.normal);
      let restitution = uprightness < 0.25 ? Math.min(0.85, cfg.bounceRestitution + 0.05) : cfg.bounceRestitution;
      if (uprightness > 0.72) {
        // Smoothly absorb upright wheel landings as flipPrevention leveling speed increases (zero cutoff jumps!)
        restitution *= lerp(1.0, 0.52, fp * fp);
      }
      const impactSpeed = applyRigidBodyImpulse(
        racer,
        contactPt,
        deepestSample.normal,
        restitution,
        0.12 * cfg.rollingResistance,
        cfg.carWeight,
        fp,
      );

      if (impactSpeed > 0.3) {
        racer.justLandedImpact = Math.min(1, impactSpeed / 9.0);
        racer.gForce = Math.min(6, 1.0 + impactSpeed * 0.26);
        if (impactSpeed * restitution > 1.05) {
          racer.bounceCount++;
        }
      }

      const postCenterRel = sub(racer.pos, deepestSample.pos);
      const postLat = dot(postCenterRel, deepestSample.right);
      const postNormalVel = dot(racer.vel, deepestSample.normal);
      const settleRailGeo = computeTrackRailGeometry(deepestSample, cfg.railHeight);
      const minLatSettle = settleRailGeo.minLatForBody(0.36);
      const maxLatSettle = settleRailGeo.maxLatForBody(0.36);

      const settleNormalCap = lerp(1.15, 2.35, fp);
      const canSettleOnWheels =
        !trackBelow.isGap &&
        uprightness > lerp(0.72, 0.64, fp) &&
        bottomTouchingCount >= 2 &&
        postLat >= minLatSettle - 0.18 &&
        postLat <= maxLatSettle + 0.18 &&
        postNormalVel <= settleNormalCap &&
        Math.abs(racer.pitchVel) < lerp(4.8, 7.5, fp) &&
        Math.abs(racer.rollVel) < lerp(4.8, 7.5, fp);

      if (canSettleOnWheels) {
        const pitchDiff = -Math.asin(clamp(dot(racer.forward, deepestSample.normal), -0.62, 0.62));
        const rollDiff = Math.asin(clamp(dot(racer.up, deepestSample.right), -0.62, 0.62));
        const yawDiff = -Math.asin(clamp(dot(racer.forward, deepestSample.right), -0.72, 0.72));
        const curDeckH = Math.max(0.02, dot(postCenterRel, deepestSample.normal));

        racer.airborne = false;
        racer.airTime = 0;
        racer.bounceCount = 0;
        racer.speed = dot(racer.vel, deepestSample.tangent);
        racer.lateral = clamp(postLat, minLatSettle, maxLatSettle);
        racer.lateralVel = dot(racer.vel, deepestSample.right);
        racer.pitchOffset = pitchDiff;
        racer.rollOffset = rollDiff;
        racer.yawOffset = yawDiff;
        racer.forward = deepestSample.tangent;
        racer.up = deepestSample.normal;
        racer.right = deepestSample.right;
        const bodyTiltClearance =
          Math.abs(Math.sin(racer.pitchOffset)) * 0.64 + Math.abs(Math.sin(racer.rollOffset)) * 0.34;
        // Preserve continuous landing height so settling onto wheels NEVER pops upward!
        racer.normalOffset = clamp(curDeckH - 0.02 - bodyTiltClearance, 0, 0.16);
        racer.normalVel = Math.max(0, postNormalVel * lerp(0.5, 0.16, fp));
        racer.pos = add(
          add(deepestSample.pos, scale(deepestSample.right, racer.lateral)),
          scale(deepestSample.normal, 0.02 + racer.normalOffset + bodyTiltClearance),
        );
        return;
      }

      if (uprightness < 0.25 && length(racer.vel) < 2.2 && racer.airTime > 1.6) {
        enterOceanForRespawn(racer, course, clusteredRespawnS(racer.s + 2.5), true);
        return;
      }
    }

    // === B. FULL-BODY UPRIGHT STRAIGHT-LEVEL SIDE-RAIL COLLISION (Catches cars even on steep banked turns!) ===
    const belowRailGeo = computeTrackRailGeometry(trackBelow, cfg.railHeight);
    const centerFlatX = dot(centerRel, belowRailGeo.flatRight);
    if (
      !trackBelow.isGap &&
      centerFlatX >= belowRailGeo.leftWallX - 0.22 &&
      centerFlatX <= belowRailGeo.rightWallX + 0.22
    ) {
      let maxRightPen = 0;
      let rightPenPt: Vec3 | null = null;
      let maxLeftPen = 0;
      let leftPenPt: Vec3 | null = null;

      for (let i = 0; i < CAR_BODY_POINTS.length; i++) {
        const [lr, lu, lf] = CAR_BODY_POINTS[i];
        const pWorld = getCarWorldPoint(racer, lr, lu, lf);
        const relP = sub(pWorld, trackBelow.pos);
        const ptX = dot(relP, belowRailGeo.flatRight);
        const ptY = dot(relP, belowRailGeo.flatUp);

        if (ptY >= belowRailGeo.rightFloorY - 0.14 && ptY <= belowRailGeo.rightTopY + 0.04) {
          const rightOver = ptX - (belowRailGeo.rightWallX - 0.02);
          if (rightOver > maxRightPen) {
            maxRightPen = rightOver;
            rightPenPt = pWorld;
          }
        }
        if (ptY >= belowRailGeo.leftFloorY - 0.14 && ptY <= belowRailGeo.leftTopY + 0.04) {
          const leftOver = belowRailGeo.leftWallX + 0.02 - ptX;
          if (leftOver > maxLeftPen) {
            maxLeftPen = leftOver;
            leftPenPt = pWorld;
          }
        }
      }

      const railRest = clamp(0.2 + cfg.bounceRestitution * 0.72, 0.15, 0.85);
      if (rightPenPt && maxRightPen > 0) {
        const inward = scale(belowRailGeo.flatRight, -1);
        racer.pos = add(racer.pos, scale(inward, maxRightPen));
        const hitSpd = applyRigidBodyImpulse(
          racer,
          add(rightPenPt, scale(inward, maxRightPen)),
          inward,
          railRest,
          0.08,
          cfg.carWeight,
          fp,
        );
        if (hitSpd > 0.4) racer.wallScrub = Math.min(1, hitSpd * 0.25);
      } else if (leftPenPt && maxLeftPen > 0) {
        const inward = belowRailGeo.flatRight;
        racer.pos = add(racer.pos, scale(inward, maxLeftPen));
        const hitSpd = applyRigidBodyImpulse(
          racer,
          add(leftPenPt, scale(inward, maxLeftPen)),
          inward,
          railRest,
          0.08,
          cfg.carWeight,
          fp,
        );
        if (hitSpd > 0.4) racer.wallScrub = Math.min(1, hitSpd * 0.25);
      }
    }
  }

  // === C. FELL OFF THE TRACK -> SPLASH INTO SURROUNDING OCEAN (or clean void respawn in waterless Demo Mode!) ===
  if (course.isEndlessDemo) {
    if (centerH < -7.5 || racer.airTime > 3.2) {
      enterOceanForRespawn(racer, course, clusteredRespawnS(racer.s + 3.0), true);
    }
  } else if (minBodyY <= OCEAN_WATER_Y + 0.05 || racer.airTime > 5.5) {
    enterOceanForRespawn(racer, course, clusteredRespawnS(racer.s + 2.5), false);
  }
}

/**
 * Interactive Physics Lab test impulses so the user can immediately observe bounce,
 * lateral damping, rail vaulting, and crest airtime in Endless Demo Mode!
 */
export function nudgePackForTest(
  racers: RacerState[],
  kind: 'drop' | 'rail-kick' | 'speed-pulse',
): void {
  racers.forEach((r, idx) => {
    if (r.inWater || r.inOcean || r.respawning) return;
    if (kind === 'drop') {
      const vel = r.airborne
        ? v3(r.vel.x, r.vel.y + 3.5, r.vel.z)
        : add(scale(r.forward, Math.max(12, r.speed)), scale(r.up, 4.2));
      launchIntoFreeFlight(r, vel, scale(r.up, 1.3), (idx % 2 === 0 ? 1 : -1) * 1.4, (idx % 3 - 1) * 1.2, 0, false);
    } else if (kind === 'rail-kick') {
      const sign = idx % 2 === 0 ? 1 : -1;
      if (!r.airborne) {
        r.lateralVel += sign * 7.8;
        r.rollVel -= sign * 2.5;
      } else {
        r.vel = add(r.vel, scale(r.right, sign * 5.0));
      }
    } else if (kind === 'speed-pulse') {
      if (!r.airborne) {
        r.speed = Math.min(34, r.speed + 9.5);
        r.justBoosted = true;
      } else {
        r.vel = add(r.vel, scale(r.forward, 8.0));
      }
    }
  });
}

export function resolvePackCollisions(
  racers: RacerState[],
  cfg: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
): void {
  const minLongitudinal = 1.45;
  const minLateral = 0.72;
  const flipRotScale = 1 - clamp(cfg.flipPrevention, 0, 1) * 0.88;

  for (let i = 0; i < racers.length; i++) {
    const a = racers[i];
    for (let j = i + 1; j < racers.length; j++) {
      const b = racers[j];

      if (a.waitingToStart || b.waitingToStart) {
        continue;
      }

      if (a.inWater && b.inWater) {
        const diff = sub(b.pos, a.pos);
        const dist = length(diff);
        const minDist = 1.25;
        if (dist < minDist && dist > 1e-4) {
          const push = (minDist - dist) * 0.45;
          const dir = scale(diff, 1 / dist);
          a.pos = sub(a.pos, scale(dir, push));
          b.pos = add(b.pos, scale(dir, push));
          a.pos.y = Math.max(-4.4, a.pos.y);
          b.pos.y = Math.max(-4.4, b.pos.y);
        }
        continue;
      }

      if (
        a.inOcean ||
        b.inOcean ||
        a.respawning ||
        b.respawning ||
        a.inWater ||
        b.inWater ||
        a.divingToCanister ||
        b.divingToCanister
      ) {
        continue;
      }

      // Real 3D elastic bump if either car is airborne/bouncing near another car!
      if (a.airborne || b.airborne) {
        const diff = sub(b.pos, a.pos);
        const dist = length(diff);
        const min3d = 1.1;
        if (dist < min3d && dist > 1e-4) {
          const dir = scale(diff, 1 / dist);
          const push = (min3d - dist) * 0.5;
          a.pos = sub(a.pos, scale(dir, push));
          b.pos = add(b.pos, scale(dir, push));
          const relVel = dot(sub(b.vel, a.vel), dir);
          if (relVel < 0) {
            const jImp = -0.8 * relVel;
            a.vel = sub(a.vel, scale(dir, jImp));
            b.vel = add(b.vel, scale(dir, jImp));
            a.rollVel += (Math.random() - 0.5) * 2.5 * flipRotScale;
            b.rollVel += (Math.random() - 0.5) * 2.5 * flipRotScale;
          }
        }
        continue;
      }

      const ds = b.s - a.s;
      const dl = b.lateral - a.lateral;
      if (Math.abs(ds) < minLongitudinal && Math.abs(dl) < minLateral) {
        if (Math.abs(dl) > Math.abs(ds) * 0.45) {
          const push = (minLateral - Math.abs(dl)) * 0.52;
          const sign = dl >= 0 ? 1 : -1;
          a.lateral -= sign * push;
          b.lateral += sign * push;
          const avgLatVel = (a.lateralVel + b.lateralVel) * 0.5;
          a.lateralVel = avgLatVel - sign * 1.1;
          b.lateralVel = avgLatVel + sign * 1.1;
          a.rollVel += sign * 1.8 * flipRotScale;
          b.rollVel -= sign * 1.8 * flipRotScale;
          a.yawVel -= sign * 1.1 * flipRotScale;
          b.yawVel += sign * 1.1 * flipRotScale;
        } else {
          const push = (minLongitudinal - Math.abs(ds)) * 0.5;
          const sign = ds >= 0 ? 1 : -1;
          a.s -= sign * push;
          b.s += sign * push;

          const totalM = a.spec.mass + b.spec.mass;
          const va = a.speed;
          const vb = b.speed;
          const e = 0.76;
          a.speed = (a.spec.mass * va + b.spec.mass * vb + b.spec.mass * e * (vb - va)) / totalM;
          b.speed = (b.spec.mass * vb + a.spec.mass * va + a.spec.mass * e * (va - vb)) / totalM;
          const impact = Math.abs(va - vb);
          a.pitchVel -= sign * Math.min(2.8, impact * 0.35) * flipRotScale;
          b.pitchVel += sign * Math.min(2.8, impact * 0.35) * flipRotScale;
          a.normalVel += Math.min(0.8, impact * 0.08) * flipRotScale;
          b.normalVel += Math.min(0.8, impact * 0.08) * flipRotScale;
        }
      }
    }
  }
}

export function sortStandings(racers: RacerState[]): RacerState[] {
  return [...racers].sort((a, b) => {
    if (a.finished && b.finished) return a.finishTime - b.finishTime;
    if (a.finished) return -1;
    if (b.finished) return 1;
    return b.s - a.s;
  });
}
