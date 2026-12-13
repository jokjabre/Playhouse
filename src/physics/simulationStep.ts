import type { ControlInput, PhysicsConfig, RacerState, TrackCourse } from '../types';
import { resolvePackCollisions } from './collisions';
import { computeAutoPilotInput } from './driver';
import { buildTrackSpatialIndex, type TrackSpatialIndex } from './spatialIndex';
import { stepRacerPhysics } from './trackPhysics';

/**
 * Compact per-racer event accumulator stride across fixed sub-steps:
 * [0] boosted (0 or 1)
 * [1] landedImpact (max impact magnitude across sub-steps)
 * [2] splashed (0 or 1)
 * [3] splashedOcean (0 or 1)
 * [4] respawned (0 or 1)
 * [5] wallScrub (max wallScrub across sub-steps)
 * [6] inBoosterActive (0 or 1)
 */
export const EVENT_STRIDE = 7;

/**
 * Compact per-racer numeric state stride for zero-copy Worker <-> Main Thread transfer.
 */
export const STATE_FLOAT_STRIDE = 42;

export const FLAG_AIRBORNE = 1 << 0;
export const FLAG_LOOP_DETACHED = 1 << 1;
export const FLAG_IN_OCEAN = 1 << 2;
export const FLAG_JUST_SPLASHED_OCEAN = 1 << 3;
export const FLAG_HIDDEN_FOR_RESPAWN = 1 << 4;
export const FLAG_WAITING_TO_START = 1 << 5;
export const FLAG_RESPAWNING = 1 << 6;
export const FLAG_JUST_RESPAWNED = 1 << 7;
export const FLAG_DIVING_TO_OCEAN = 1 << 8;
export const FLAG_IN_WATER = 1 << 9;
export const FLAG_JUST_SPLASHED = 1 << 10;
export const FLAG_IN_BOOSTER = 1 << 11;
export const FLAG_DRAFTING = 1 << 12;
export const FLAG_RUBBER_BAND_ACTIVE = 1 << 13;
export const FLAG_JUST_BOOSTED = 1 << 14;
export const FLAG_FINISHED = 1 << 15;

export interface SubStepParams {
  racers: RacerState[];
  course: TrackCourse;
  physicsConfig: PhysicsConfig;
  manualDrive: ControlInput;
  autoPilot: boolean;
  isDemo: boolean;
  isShowMode: boolean;
  showActiveIndex: number;
  raceTime: number;
  showCarElapsed: number;
  subDt: number;
  spatialIndex?: TrackSpatialIndex;
  eventBuffer?: Float32Array;
}

export function clearStepEventBuffer(buf: Float32Array): void {
  buf.fill(0);
}

/**
 * Advances all racers by a single fixed physics sub-step, using the O(N) spatial index for
 * drafting, lane avoidance, and pack collisions, while accumulating transient trigger events.
 */
export function stepSimulationSubStep(params: SubStepParams): TrackSpatialIndex {
  const {
    racers,
    course,
    physicsConfig,
    manualDrive,
    autoPilot,
    isDemo,
    isShowMode,
    showActiveIndex,
    raceTime,
    showCarElapsed,
    subDt,
    eventBuffer,
  } = params;

  const spatialIndex = buildTrackSpatialIndex(racers, params.spatialIndex);
  const activeShowCar = isShowMode ? (racers[showActiveIndex] ?? racers[0]) : null;

  for (let i = 0; i < racers.length; i++) {
    const r = racers[i];
    if (r.waitingToStart) continue;

    const isShowSolo = isShowMode && r === activeShowCar;
    const isManuallyDriven = !autoPilot && !isDemo && (isShowMode ? isShowSolo : r.isPlayer);
    const input = isManuallyDriven
      ? manualDrive
      : computeAutoPilotInput(r, course, racers, subDt, spatialIndex);

    stepRacerPhysics(
      r,
      course,
      input,
      isShowSolo ? [r] : racers,
      subDt,
      isShowSolo ? showCarElapsed : raceTime,
      true,
      physicsConfig,
      isShowSolo ? undefined : spatialIndex,
      isShowSolo ? undefined : i,
    );

    if (eventBuffer) {
      const eo = i * EVENT_STRIDE;
      if (r.justBoosted) eventBuffer[eo] = 1;
      if (r.justLandedImpact > eventBuffer[eo + 1]) eventBuffer[eo + 1] = r.justLandedImpact;
      if (r.justSplashed) eventBuffer[eo + 2] = 1;
      if (r.justSplashedOcean) eventBuffer[eo + 3] = 1;
      if (r.justRespawned) eventBuffer[eo + 4] = 1;
      if (r.wallScrub > eventBuffer[eo + 5]) eventBuffer[eo + 5] = r.wallScrub;
      if (r.inBooster && r.speed > 8) eventBuffer[eo + 6] = 1;
    }
  }

  // Rebuild order after s advances and resolve collisions in O(N)
  const postIndex = buildTrackSpatialIndex(racers, spatialIndex);
  resolvePackCollisions(racers, physicsConfig, postIndex);
  return postIndex;
}

export function packRacersToBuffer(
  racers: RacerState[],
  outFloats?: Float32Array,
  outFlags?: Uint32Array,
): { floats: Float32Array; flags: Uint32Array } {
  const n = racers.length;
  const floats =
    outFloats && outFloats.length >= n * STATE_FLOAT_STRIDE
      ? outFloats
      : new Float32Array(n * STATE_FLOAT_STRIDE);
  const flags = outFlags && outFlags.length >= n ? outFlags : new Uint32Array(n);

  for (let i = 0; i < n; i++) {
    const r = racers[i];
    const o = i * STATE_FLOAT_STRIDE;
    floats[o] = r.s;
    floats[o + 1] = r.lateral;
    floats[o + 2] = r.lateralVel;
    floats[o + 3] = r.speed;
    floats[o + 4] = r.airTime;
    floats[o + 5] = r.oceanTimer;
    floats[o + 6] = r.spawnPopTimer;
    floats[o + 7] = r.respawnProgress;
    floats[o + 8] = r.respawnStartPos.x;
    floats[o + 9] = r.respawnStartPos.y;
    floats[o + 10] = r.respawnStartPos.z;
    floats[o + 11] = r.respawnTargetS;
    floats[o + 12] = r.waterAge;
    floats[o + 13] = r.pos.x;
    floats[o + 14] = r.pos.y;
    floats[o + 15] = r.pos.z;
    floats[o + 16] = r.vel.x;
    floats[o + 17] = r.vel.y;
    floats[o + 18] = r.vel.z;
    floats[o + 19] = r.forward.x;
    floats[o + 20] = r.forward.y;
    floats[o + 21] = r.forward.z;
    floats[o + 22] = r.up.x;
    floats[o + 23] = r.up.y;
    floats[o + 24] = r.up.z;
    floats[o + 25] = r.right.x;
    floats[o + 26] = r.right.y;
    floats[o + 27] = r.right.z;
    floats[o + 28] = r.pitchOffset;
    floats[o + 29] = r.rollOffset;
    floats[o + 30] = r.yawOffset;
    floats[o + 31] = r.pitchVel;
    floats[o + 32] = r.rollVel;
    floats[o + 33] = r.yawVel;
    floats[o + 34] = r.normalOffset;
    floats[o + 35] = r.normalVel;
    floats[o + 36] = r.bounceCount;
    floats[o + 37] = r.wheelSpin;
    floats[o + 38] = r.gForce;
    floats[o + 39] = r.peakGForce;
    floats[o + 40] = r.topSpeed;
    floats[o + 41] = r.finishTime;

    let mask = 0;
    if (r.airborne) mask |= FLAG_AIRBORNE;
    if (r.loopDetached) mask |= FLAG_LOOP_DETACHED;
    if (r.inOcean) mask |= FLAG_IN_OCEAN;
    if (r.justSplashedOcean) mask |= FLAG_JUST_SPLASHED_OCEAN;
    if (r.hiddenForRespawn) mask |= FLAG_HIDDEN_FOR_RESPAWN;
    if (r.waitingToStart) mask |= FLAG_WAITING_TO_START;
    if (r.respawning) mask |= FLAG_RESPAWNING;
    if (r.justRespawned) mask |= FLAG_JUST_RESPAWNED;
    if (r.divingToOcean) mask |= FLAG_DIVING_TO_OCEAN;
    if (r.inWater) mask |= FLAG_IN_WATER;
    if (r.justSplashed) mask |= FLAG_JUST_SPLASHED;
    if (r.inBooster) mask |= FLAG_IN_BOOSTER;
    if (r.drafting) mask |= FLAG_DRAFTING;
    if (r.rubberBandActive) mask |= FLAG_RUBBER_BAND_ACTIVE;
    if (r.justBoosted) mask |= FLAG_JUST_BOOSTED;
    if (r.finished) mask |= FLAG_FINISHED;
    flags[i] = mask;
  }

  return { floats, flags };
}

export function unpackRacersFromBuffer(
  racers: RacerState[],
  floats: Float32Array,
  flags: Uint32Array,
  events?: Float32Array,
): void {
  const n = Math.min(racers.length, flags.length);
  for (let i = 0; i < n; i++) {
    const r = racers[i];
    const o = i * STATE_FLOAT_STRIDE;
    r.s = floats[o];
    r.lateral = floats[o + 1];
    r.lateralVel = floats[o + 2];
    r.speed = floats[o + 3];
    r.airTime = floats[o + 4];
    r.oceanTimer = floats[o + 5];
    r.spawnPopTimer = floats[o + 6];
    r.respawnProgress = floats[o + 7];
    r.respawnStartPos.x = floats[o + 8];
    r.respawnStartPos.y = floats[o + 9];
    r.respawnStartPos.z = floats[o + 10];
    r.respawnTargetS = floats[o + 11];
    r.waterAge = floats[o + 12];
    r.pos.x = floats[o + 13];
    r.pos.y = floats[o + 14];
    r.pos.z = floats[o + 15];
    r.vel.x = floats[o + 16];
    r.vel.y = floats[o + 17];
    r.vel.z = floats[o + 18];
    r.forward.x = floats[o + 19];
    r.forward.y = floats[o + 20];
    r.forward.z = floats[o + 21];
    r.up.x = floats[o + 22];
    r.up.y = floats[o + 23];
    r.up.z = floats[o + 24];
    r.right.x = floats[o + 25];
    r.right.y = floats[o + 26];
    r.right.z = floats[o + 27];
    r.pitchOffset = floats[o + 28];
    r.rollOffset = floats[o + 29];
    r.yawOffset = floats[o + 30];
    r.pitchVel = floats[o + 31];
    r.rollVel = floats[o + 32];
    r.yawVel = floats[o + 33];
    r.normalOffset = floats[o + 34];
    r.normalVel = floats[o + 35];
    r.bounceCount = floats[o + 36];
    r.wheelSpin = floats[o + 37];
    r.gForce = floats[o + 38];
    r.peakGForce = floats[o + 39];
    r.topSpeed = floats[o + 40];
    r.finishTime = floats[o + 41];

    const mask = flags[i];
    r.airborne = (mask & FLAG_AIRBORNE) !== 0;
    r.loopDetached = (mask & FLAG_LOOP_DETACHED) !== 0;
    r.inOcean = (mask & FLAG_IN_OCEAN) !== 0;
    r.justSplashedOcean = (mask & FLAG_JUST_SPLASHED_OCEAN) !== 0;
    r.hiddenForRespawn = (mask & FLAG_HIDDEN_FOR_RESPAWN) !== 0;
    r.waitingToStart = (mask & FLAG_WAITING_TO_START) !== 0;
    r.respawning = (mask & FLAG_RESPAWNING) !== 0;
    r.justRespawned = (mask & FLAG_JUST_RESPAWNED) !== 0;
    r.divingToOcean = (mask & FLAG_DIVING_TO_OCEAN) !== 0;
    r.inWater = (mask & FLAG_IN_WATER) !== 0;
    r.justSplashed = (mask & FLAG_JUST_SPLASHED) !== 0;
    r.inBooster = (mask & FLAG_IN_BOOSTER) !== 0;
    r.drafting = (mask & FLAG_DRAFTING) !== 0;
    r.rubberBandActive = (mask & FLAG_RUBBER_BAND_ACTIVE) !== 0;
    r.justBoosted = (mask & FLAG_JUST_BOOSTED) !== 0;
    r.finished = (mask & FLAG_FINISHED) !== 0;

    if (events) {
      const eo = i * EVENT_STRIDE;
      r.wallScrub = events[eo + 5];
    }
  }
}
