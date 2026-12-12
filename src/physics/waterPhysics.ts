import { add, clamp, cross, dot, length, lerp, lerpV3, normalize, scale, smoothstepRange, sub, v3 } from "../math/vec3";
import { sampleTrackAt } from "../track";
import type { PhysicsConfig, RacerState, TrackCourse } from "../types";
import { OCEAN_WATER_Y } from "./config";
import {
  applyAirborneRotation,
  applyRigidBodyImpulse,
  CAR_BODY_POINTS,
  getCarWorldPoint,
} from "./rigidBody";

export function findSafeRespawnS(course: TrackCourse, targetS: number): number {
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
export function enterOceanForRespawn(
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

export function stepOceanRespawnPhysics(racer: RacerState, course: TrackCourse, dt: number): void {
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
export function stepOceanFinishDivePhysics(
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

export function stepOpenOceanFinishPhysics(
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

