import { add, clamp, cross, dot, length, lerp, lerpV3, normalize, rotateAroundAxis, scale, smoothstepRange, sub, v3 } from "../math/vec3";
import { computeTrackRailGeometry, sampleTrackAt } from "../track";
import type { PhysicsConfig, RacerState, TrackCourse, Vec3 } from "../types";
import { DEFAULT_PHYSICS_CONFIG, OCEAN_WATER_Y } from "./config";
import {
  applyAirborneRotation,
  applyRigidBodyImpulse,
  bakeOffsetsIntoWorldBasis,
  CAR_BODY_POINTS,
  CAR_COM_UP,
  findNearestTrackS,
  getCarWorldPoint,
} from "./rigidBody";
import { enterOceanForRespawn } from "./waterPhysics";

/**
 * Full-Body 3D Rigid-Body Airborne & Multi-Bounce Track Collision Physics!
 * - Tests ALL 10 outer vertices of the car body (front/rear bumpers, wheels, hood, roof/spoiler)
 *   against the orange deck AND the taller 0.62 side walls — ZERO midpoint clipping even when vertical!
 * - Applies true Newtonian contact-point impulses & torque (r x J) so nose-first or tilted landings
 *   physically bounce and whip the other wheels onto the track!
 * - Missed jumps or loop drops fall all the way down into the surrounding ocean (Y = 0), splash,
 *   sink, vanish, and cleanly respawn back on the track!
 */
export function stepAirbornePhysics(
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
  const descentGate = smoothstepRange(1.6, -1.6, climbVel);
  const airTimeGate = smoothstepRange(0.05, 0.16, racer.airTime);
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
        const settleSample = trackBelow;
        const settleRel = sub(racer.pos, settleSample.pos);
        const settleLat = dot(settleRel, settleSample.right);
        const settleBodyRail = computeTrackRailGeometry(settleSample, cfg.railHeight);
        const minSettle = settleBodyRail.minLatForBody(0.36);
        const maxSettle = settleBodyRail.maxLatForBody(0.36);

        const pitchDiff = -Math.asin(clamp(dot(racer.forward, settleSample.normal), -0.62, 0.62));
        const rollDiff = Math.asin(clamp(dot(racer.up, settleSample.right), -0.62, 0.62));
        const yawDiff = -Math.asin(clamp(dot(racer.forward, settleSample.right), -0.72, 0.72));
        const curDeckH = Math.max(0.02, dot(settleRel, settleSample.normal));

        racer.airborne = false;
        racer.airTime = 0;
        racer.bounceCount = 0;
        racer.speed = dot(racer.vel, settleSample.tangent);
        racer.lateral = clamp(settleLat, minSettle, maxSettle);
        racer.lateralVel = dot(racer.vel, settleSample.right);
        racer.pitchOffset = pitchDiff;
        racer.rollOffset = rollDiff;
        racer.yawOffset = yawDiff;
        racer.pitchVel *= 0.45;
        racer.rollVel *= 0.45;
        racer.yawVel *= 0.45;
        racer.forward = settleSample.tangent;
        racer.up = settleSample.normal;
        racer.right = settleSample.right;
        const bodyTiltClearance = Math.min(
          0.18,
          Math.abs(Math.sin(racer.pitchOffset)) * 0.42 + Math.abs(Math.sin(racer.rollOffset)) * 0.24,
        );
        // Preserve continuous landing height so settling onto wheels NEVER pops upward or snaps forward!
        racer.normalOffset = clamp(curDeckH - 0.02 - bodyTiltClearance, 0, 0.24);
        racer.normalVel = Math.max(0, postNormalVel * lerp(0.5, 0.16, fp));
        racer.pos = add(
          add(settleSample.pos, scale(settleSample.right, racer.lateral)),
          scale(settleSample.normal, 0.02 + racer.normalOffset + bodyTiltClearance),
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
