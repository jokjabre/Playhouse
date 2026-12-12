import { add, clamp, cross, dot, length, normalize, rotateAroundAxis, scale, sub, v3 } from "../math/vec3";
import { sampleTrackAt } from "../track";
import type { RacerState, TrackCourse, Vec3 } from "../types";

export function bakeOffsetsIntoWorldBasis(racer: RacerState): void {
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
export function findNearestTrackS(course: TrackCourse, pos: Vec3, approxS: number, ignoreLoop: boolean): number {
  const sMin = Math.max(0, approxS - 3.5);
  const sMax = Math.min(course.totalLength, approxS + 14.0);
  let bestS = clamp(approxS, sMin, sMax);
  let bestDistSq = Infinity;

  const coarseStep = 0.75;
  for (let s = sMin; s <= sMax; s += coarseStep) {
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

  // Tight fine pass around coarse winner for sub-centimeter continuity across jump lips
  const fineMin = Math.max(sMin, bestS - coarseStep);
  const fineMax = Math.min(sMax, bestS + coarseStep);
  const fineStep = 0.15;
  for (let s = fineMin; s <= fineMax; s += fineStep) {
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
  const refined = clamp(bestS + clamp(proj, -fineStep, fineStep), 0, course.totalLength);
  return refined;
}

export function launchIntoFreeFlight(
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

export function applyAirborneRotation(racer: RacerState, dt: number): void {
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

export const CAR_BODY_POINTS: ReadonlyArray<readonly [number, number, number]> = [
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

export const CAR_COM_UP = 0.18;

export function getCarWorldPoint(racer: RacerState, lr: number, lu: number, lf: number): Vec3 {
  return {
    x: racer.pos.x + racer.right.x * lr + racer.up.x * lu + racer.forward.x * lf,
    y: racer.pos.y + racer.right.y * lr + racer.up.y * lu + racer.forward.y * lf,
    z: racer.pos.z + racer.right.z * lr + racer.up.z * lu + racer.forward.z * lf,
  };
}

export function getCarWorldOmega(racer: RacerState): Vec3 {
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
export function applyRigidBodyImpulse(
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

