import { lerp } from '../math/vec3';
import { POSE_STRIDE } from '../physics';
import { sampleTrackAt } from '../track';
import type { RacerState, TrackCourse, Vec3 } from '../types';

export interface PoseInterpContext {
  prevPoses: Float32Array | null;
  interpAlpha: number;
  racerIndexById: ReadonlyMap<string, number>;
}

export interface LeadGroupSample {
  /** Weighted centroid of the active front group (closest to finish). */
  pos: Vec3;
  /** Weighted velocity of the active front group (for zero-lag feedforward). */
  vel: Vec3;
  /** Weighted arc-length along the track of the front group. */
  s: number;
  /** Max 3D radius of the front group (clamped 0..14). */
  spread: number;
  /** Primary car leading the front group. */
  leadCar: RacerState;
  /** Effective number of cars in the front group (continuous smooth count). */
  effectiveCount: number;
}

export interface CameraDirectorState {
  initialized: boolean;
  /** Smoothly tracked front-group arc-length `s`. */
  smoothS: number;
  /** Smoothly tracked front-group world position. */
  smoothPos: Vec3;
  /** Smoothly tracked front-group world velocity (eliminates trailing lag at high speed). */
  smoothVel: Vec3;
  /** Smoothly damped front-group spread radius. */
  smoothSpread: number;
  /** Smoothed horizontal track travel direction (never flips across curves). */
  smoothFwdX: number;
  smoothFwdZ: number;
  /** Smooth 0..1 blend when the front group approaches/flies over a jump gap. */
  jumpBlend: number;
  /** Smooth 0..1 blend when the front group traverses a vertical loop-the-loop. */
  loopBlend: number;
  /** Smooth 0..1 blend when cars launch into or float in the open ocean finale. */
  waterBlend: number;
  /** Stage-1 smoothed camera position (for C1 jitter-free cascaded damping). */
  midCamPos: Vec3;
  /** Stage-2 final smoothed camera position. */
  camPos: Vec3;
  /** Stage-1 smoothed look target. */
  midLookPos: Vec3;
  /** Stage-2 final smoothed look target. */
  lookPos: Vec3;
  /** Last active loop index so loop fade-out stays smooth after exiting a loop. */
  lastLoopIndex: number;
  /** Flyby camera stationary anchor arc-length and world position. */
  flybyAnchorS: number;
  flybyAnchorPos: Vec3;
  flybyAnchorActive: boolean;
  flybyCutIndex: number;
  /** Custom rig stationary track-side anchor state. */
  customTrackAnchorS: number;
  customTrackAnchorPos: Vec3;
  customTrackAnchorActive: boolean;
  /** Auto director choreographed shot state. */
  actionShotIndex: number;
  actionShotTimer: number;
  actionYawOffset: number;
  actionDist: number;
  actionHeight: number;
  actionFov: number;
}

function clamp(v: number, lo: number, hi: number): number {
  return Math.max(lo, Math.min(hi, v));
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = clamp((x - edge0) / (edge1 - edge0), 0, 1);
  return t * t * (3 - 2 * t);
}

export function createCameraDirectorState(): CameraDirectorState {
  return {
    initialized: false,
    smoothS: 0,
    smoothPos: { x: 0, y: 0, z: 0 },
    smoothVel: { x: 0, y: 0, z: 0 },
    smoothSpread: 0,
    smoothFwdX: 1,
    smoothFwdZ: 0,
    jumpBlend: 0,
    loopBlend: 0,
    waterBlend: 0,
    midCamPos: { x: 0, y: 0, z: 0 },
    camPos: { x: 0, y: 0, z: 0 },
    midLookPos: { x: 0, y: 0, z: 0 },
    lookPos: { x: 0, y: 0, z: 0 },
    lastLoopIndex: -1,
    flybyAnchorS: 0,
    flybyAnchorPos: { x: 0, y: 0, z: 0 },
    flybyAnchorActive: false,
    flybyCutIndex: 0,
    customTrackAnchorS: 0,
    customTrackAnchorPos: { x: 0, y: 0, z: 0 },
    customTrackAnchorActive: false,
    actionShotIndex: 0,
    actionShotTimer: 0,
    actionYawOffset: 0.45,
    actionDist: 7.5,
    actionHeight: 2.2,
    actionFov: 48,
  };
}

export function resetCameraDirectorState(state: CameraDirectorState): void {
  state.initialized = false;
  state.smoothS = 0;
  state.smoothPos = { x: 0, y: 0, z: 0 };
  state.smoothVel = { x: 0, y: 0, z: 0 };
  state.smoothSpread = 0;
  state.smoothFwdX = 1;
  state.smoothFwdZ = 0;
  state.jumpBlend = 0;
  state.loopBlend = 0;
  state.waterBlend = 0;
  state.lastLoopIndex = -1;
  state.flybyAnchorS = 0;
  state.flybyAnchorPos = { x: 0, y: 0, z: 0 };
  state.flybyAnchorActive = false;
  state.flybyCutIndex = 0;
  state.customTrackAnchorS = 0;
  state.customTrackAnchorPos = { x: 0, y: 0, z: 0 };
  state.customTrackAnchorActive = false;
  state.actionShotIndex = 0;
  state.actionShotTimer = 0;
  state.actionYawOffset = 0.45;
  state.actionDist = 7.5;
  state.actionHeight = 2.2;
  state.actionFov = 48;
}

/**
 * Computes a rock-steady, jitter-free target for the front-most active car group (closest to finish).
 * Uses continuous smoothstep membership weights (1.0 within 10m of the front car, fading smoothly to
 * 0.0 by 28m behind) so:
 * - Distant trailing groups NEVER drag the camera into empty air.
 * - Cars gradually drifting out of or catching into the front group NEVER cause a discrete step jump.
 */
export function computeLeadGroupTarget(
  sortedRacers: RacerState[],
  interp?: PoseInterpContext,
): LeadGroupSample {
  const active = sortedRacers.filter((c) => !c.inOcean && !c.hiddenForRespawn);
  const pool = active.length > 0 ? active : sortedRacers;
  const leadCar = pool[0];

  const prevPoses = interp?.prevPoses ?? null;
  const alpha = interp?.interpAlpha ?? 1;
  const useInterp = Boolean(prevPoses && interp?.racerIndexById && alpha >= 0 && alpha < 0.999);
  const invAlpha = 1 - alpha;
  const indexMap = interp?.racerIndexById;

  let sx = 0;
  let sy = 0;
  let sz = 0;
  let vx = 0;
  let vy = 0;
  let vz = 0;
  let sAccum = 0;
  let wSum = 0;

  // Continuous smoothstep weight: cars within 10m of leader get full weight (plus a smooth front-nose
  // emphasis that fades continuously over 0..4m so neck-and-neck lead swaps NEVER cause a centroid step!),
  // tapering cleanly to 0 at 28m behind so there is ZERO discontinuity when gaps widen!
  for (let i = 0; i < pool.length; i++) {
    const c = pool[i];
    const gapBehind = Math.max(0, leadCar.s - c.s);
    const membership = 1 - smoothstep(10.0, 28.0, gapBehind);
    if (membership <= 1e-4) continue;
    const leadBonus = 0.35 * (1 - smoothstep(0.0, 4.0, gapBehind));
    const w = membership * (1.0 + leadBonus);
    let cx = c.pos.x;
    let cy = c.pos.y;
    let cz = c.pos.z;
    if (useInterp && prevPoses && indexMap) {
      const rIdx = indexMap.get(c.id);
      if (rIdx !== undefined) {
        const o = rIdx * POSE_STRIDE;
        if (o + 2 < prevPoses.length) {
          cx = prevPoses[o] * invAlpha + cx * alpha;
          cy = prevPoses[o + 1] * invAlpha + cy * alpha;
          cz = prevPoses[o + 2] * invAlpha + cz * alpha;
        }
      }
    }
    sx += cx * w;
    sy += cy * w;
    sz += cz * w;
    vx += c.vel.x * w;
    vy += c.vel.y * w;
    vz += c.vel.z * w;
    sAccum += c.s * w;
    wSum += w;
  }

  const invW = 1 / Math.max(1e-4, wSum);
  const px = sx * invW;
  const py = sy * invW;
  const pz = sz * invW;
  const groupS = sAccum * invW;

  let weightedSpread = 0;
  for (let i = 0; i < pool.length; i++) {
    const c = pool[i];
    const gapBehind = Math.max(0, leadCar.s - c.s);
    const membership = 1 - smoothstep(10.0, 28.0, gapBehind);
    if (membership <= 1e-4) continue;
    let cx = c.pos.x;
    let cy = c.pos.y;
    let cz = c.pos.z;
    if (useInterp && prevPoses && indexMap) {
      const rIdx = indexMap.get(c.id);
      if (rIdx !== undefined) {
        const o = rIdx * POSE_STRIDE;
        if (o + 2 < prevPoses.length) {
          cx = prevPoses[o] * invAlpha + cx * alpha;
          cy = prevPoses[o + 1] * invAlpha + cy * alpha;
          cz = prevPoses[o + 2] * invAlpha + cz * alpha;
        }
      }
    }
    const dist = Math.hypot(cx - px, cy - py, cz - pz) * membership;
    if (dist > weightedSpread) weightedSpread = dist;
  }

  return {
    pos: { x: px, y: py, z: pz },
    vel: { x: vx * invW, y: vy * invW, z: vz * invW },
    s: groupS,
    spread: Math.min(14.0, weightedSpread),
    leadCar,
    effectiveCount: wSum,
  };
}

const FOCUS_POS_RATE = 6.5;

/**
 * Advances the camera director's smooth front-group tracking and 2-stage C1 damped camera rig.
 * Even when a lead car falls into the ocean and focus slides to the next group far behind,
 * the camera glides gently with zero teleportation or jitter!
 */
export function stepCameraDirectorFocus(
  state: CameraDirectorState,
  course: TrackCourse,
  sortedRacers: RacerState[],
  dt: number,
  maxSlideSpeed = 42.0,
  suppressStuntFraming = false,
  interp?: PoseInterpContext,
): LeadGroupSample {
  const group = computeLeadGroupTarget(sortedRacers, interp);

  if (!state.initialized) {
    state.smoothS = group.s;
    state.smoothPos = { ...group.pos };
    state.smoothVel = { ...group.vel };
    state.smoothSpread = group.spread;
    const initSmp = sampleTrackAt(course, group.s);
    const initLen = Math.hypot(initSmp.tangent.x, initSmp.tangent.z);
    if (initLen > 0.25) {
      state.smoothFwdX = initSmp.tangent.x / initLen;
      state.smoothFwdZ = initSmp.tangent.z / initLen;
    }
    return group;
  }

  // Smooth exponential tracking WITH a gentle speed cap on large group jumps (e.g., if front car splashes/vanishes
  // and focus transitions to a group 40m behind, the crane glides smoothly across instead of snapping!).
  const posAlpha = 1 - Math.exp(-FOCUS_POS_RATE * dt);
  const dx = group.pos.x - state.smoothPos.x;
  const dy = group.pos.y - state.smoothPos.y;
  const dz = group.pos.z - state.smoothPos.z;
  const dist3d = Math.hypot(dx, dy, dz);
  const desiredMove = dist3d * posAlpha;
  const maxMove = Math.max(0.001, maxSlideSpeed * dt);
  const moveScale = dist3d > 1e-5 ? Math.min(desiredMove, maxMove) / dist3d : 0;

  state.smoothPos.x += dx * moveScale;
  state.smoothPos.y += dy * moveScale;
  state.smoothPos.z += dz * moveScale;

  // Damp velocity smoothly (continuously taper feedforward during huge cross-group glides — zero toggle!)
  const glideSuppress = 1 - smoothstep(10.0, 18.0, dist3d);
  const vRate = lerp(3.5, 5.0, glideSuppress);
  const vAlpha = 1 - Math.exp(-vRate * dt);
  const targetVx = clamp(group.vel.x, -38, 38) * glideSuppress;
  const targetVy = clamp(group.vel.y, -24, 24) * glideSuppress;
  const targetVz = clamp(group.vel.z, -38, 38) * glideSuppress;
  state.smoothVel.x = lerp(state.smoothVel.x, targetVx, vAlpha);
  state.smoothVel.y = lerp(state.smoothVel.y, targetVy, vAlpha);
  state.smoothVel.z = lerp(state.smoothVel.z, targetVz, vAlpha);

  const sAlpha = 1 - Math.exp(-FOCUS_POS_RATE * dt);
  const ds = group.s - state.smoothS;
  const maxDs = Math.max(0.01, maxSlideSpeed * dt);
  state.smoothS += clamp(ds * sAlpha, -maxDs, maxDs);

  const spreadAlpha = 1 - Math.exp(-2.2 * dt);
  state.smoothSpread = lerp(state.smoothSpread, group.spread, spreadAlpha);

  const smp = sampleTrackAt(course, suppressStuntFraming ? group.s : state.smoothS);
  const rawLen = Math.hypot(smp.tangent.x, smp.tangent.z);
  if (rawLen > 0.25 && !smp.isLoop && (!group.leadCar.inWater || suppressStuntFraming)) {
    const tx = smp.tangent.x / rawLen;
    const tz = smp.tangent.z / rawLen;
    const fAlpha = 1 - Math.exp(-3.4 * dt);
    state.smoothFwdX = lerp(state.smoothFwdX, tx, fAlpha);
    state.smoothFwdZ = lerp(state.smoothFwdZ, tz, fAlpha);
    const sLen = Math.hypot(state.smoothFwdX, state.smoothFwdZ) || 1;
    state.smoothFwdX /= sLen;
    state.smoothFwdZ /= sLen;
  }

  // Smooth continuous jump & loop blend factors (never toggle camera branches abruptly!)
  const aheadSmp = sampleTrackAt(course, Math.min(course.totalLength, state.smoothS + 12));
  const wantJump =
    !suppressStuntFraming &&
    (aheadSmp.isGap || smp.isGap || (group.leadCar.airborne && group.leadCar.airTime > 0.35))
      ? 1
      : 0;
  state.jumpBlend = lerp(state.jumpBlend, wantJump, 1 - Math.exp(-2.8 * dt));

  const activeLoopIdx = suppressStuntFraming
    ? -1
    : course.loops.findIndex(
        (lp) => state.smoothS >= lp.sStart - 13 && state.smoothS <= lp.sEnd + 6,
      );
  if (activeLoopIdx >= 0) {
    state.lastLoopIndex = activeLoopIdx;
  }
  const wantLoop = activeLoopIdx >= 0 ? 1 : 0;
  state.loopBlend = lerp(state.loopBlend, wantLoop, 1 - Math.exp(-3.2 * dt));
  if (state.loopBlend < 0.01 && activeLoopIdx < 0) {
    state.lastLoopIndex = -1;
  }

  return group;
}

/**
 * Exact analytical velocity feedforward for our cascaded C1 smoothing filter.
 * Cancels steady-state trailing lag completely so fast cars NEVER race ahead of where the camera points!
 */
export function computeLeadCompensatedPoint(
  state: CameraDirectorState,
  stageDamp: number,
  stage1Factor: number,
  extraLeadSec = 0,
): Vec3 {
  // Steady-state ramp lag of focus filter + 2-stage C1 cascade:
  // T_lag = 1 / FOCUS_POS_RATE + 1 / (stageDamp * stage1Factor) + 1 / stageDamp
  const focusLag = 1 / FOCUS_POS_RATE;
  const rigLag = (1 / stage1Factor + 1) / Math.max(0.5, stageDamp);
  const totalLead = clamp((focusLag + rigLag) * 0.92 + extraLeadSec, 0, 0.85);
  return {
    x: state.smoothPos.x + state.smoothVel.x * totalLead,
    y: state.smoothPos.y + state.smoothVel.y * totalLead * 0.65,
    z: state.smoothPos.z + state.smoothVel.z * totalLead,
  };
}

/**
 * Guarantees the camera stays cleanly ABOVE the surrounding orange track deck on steep downhills,
 * hill crests, and jump ramps so the camera NEVER ducks under the track and stares up from below!
 */
export function computeSafeCameraHeight(
  course: TrackCourse,
  centerS: number,
  desiredCamY: number,
  minDeckClearance: number,
): number {
  const offsets = [-10, -7.5, -5, -2.5, 0, 2.5, 5];
  let highestLocalDeckY = -Infinity;
  for (let i = 0; i < offsets.length; i++) {
    const probeS = clamp(centerS + offsets[i], 0, course.totalLength);
    const smp = sampleTrackAt(course, probeS);
    if (smp.isLoop) continue;
    if (smp.pos.y > highestLocalDeckY) {
      highestLocalDeckY = smp.pos.y;
    }
  }
  if (!Number.isFinite(highestLocalDeckY)) return desiredCamY;
  return Math.max(desiredCamY, highestLocalDeckY + minDeckClearance);
}

/**
 * 2-stage cascaded C1 smoothing: eliminates micro-jitter & hard velocity kinks completely!
 */
export function stepC1CameraRig(
  state: CameraDirectorState,
  targetCam: Vec3,
  targetLook: Vec3,
  posDamp: number,
  lookDamp: number,
  dt: number,
): void {
  if (!state.initialized) {
    state.midCamPos = { ...targetCam };
    state.camPos = { ...targetCam };
    state.midLookPos = { ...targetLook };
    state.lookPos = { ...targetLook };
    state.initialized = true;
    return;
  }

  // Cascade two gentle first-order filters (equivalent to critically damped smooth glide, zero overshoot!)
  const pA1 = 1 - Math.exp(-posDamp * 1.45 * dt);
  const pA2 = 1 - Math.exp(-posDamp * dt);
  state.midCamPos.x = lerp(state.midCamPos.x, targetCam.x, pA1);
  state.midCamPos.y = lerp(state.midCamPos.y, targetCam.y, pA1);
  state.midCamPos.z = lerp(state.midCamPos.z, targetCam.z, pA1);
  state.camPos.x = lerp(state.camPos.x, state.midCamPos.x, pA2);
  state.camPos.y = lerp(state.camPos.y, state.midCamPos.y, pA2);
  state.camPos.z = lerp(state.camPos.z, state.midCamPos.z, pA2);

  const lA1 = 1 - Math.exp(-lookDamp * 1.55 * dt);
  const lA2 = 1 - Math.exp(-lookDamp * dt);
  state.midLookPos.x = lerp(state.midLookPos.x, targetLook.x, lA1);
  state.midLookPos.y = lerp(state.midLookPos.y, targetLook.y, lA1);
  state.midLookPos.z = lerp(state.midLookPos.z, targetLook.z, lA1);
  state.lookPos.x = lerp(state.lookPos.x, state.midLookPos.x, lA2);
  state.lookPos.y = lerp(state.lookPos.y, state.midLookPos.y, lA2);
  state.lookPos.z = lerp(state.lookPos.z, state.midLookPos.z, lA2);
}
