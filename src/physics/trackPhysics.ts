import { add, clamp, lerp, scale, v3 } from '../math/vec3';
import {
  computeObstacleLateral,
  computeTrackRailGeometry,
  sampleTrackAt,
  type TrackRailGeometry,
} from '../track';
import type { ControlInput, PhysicsConfig, RacerState, TrackCourse, TrackSample } from '../types';
import { stepAirbornePhysics } from './airbornePhysics';
import { DEFAULT_PHYSICS_CONFIG } from './config';
import { launchIntoFreeFlight } from './rigidBody';
import { forEachNearbyByS, type TrackSpatialIndex } from './spatialIndex';
import {
  stepOceanFinishDivePhysics,
  stepOceanRespawnPhysics,
  stepOpenOceanFinishPhysics,
} from './waterPhysics';

interface PackMetrics {
  packMeanS: number;
  packCount: number;
  gapBehindLeader: number;
}

function computePackMetrics(
  racer: RacerState,
  allRacers: RacerState[],
  spatialIndex?: TrackSpatialIndex,
  racerIdx?: number,
): PackMetrics {
  racer.drafting = false;

  if (spatialIndex && racerIdx !== undefined && spatialIndex.count === allRacers.length) {
    if (!racer.airborne && !racer.finished && allRacers.length > 1) {
      forEachNearbyByS(allRacers, spatialIndex, racerIdx, 0, 9.0, (other, _otherIdx, ds) => {
        if (
          ds > 1.5 &&
          !other.airborne &&
          !other.inWater &&
          !other.inOcean &&
          !other.respawning &&
          !other.waitingToStart &&
          Math.abs(other.lateral - racer.lateral) < 0.9
        ) {
          racer.drafting = true;
          return true;
        }
      });
    }
    const leaderS = Math.max(racer.s, spatialIndex.leaderS);
    return {
      packMeanS: spatialIndex.packCount > 0 ? spatialIndex.packMeanS : racer.s,
      packCount: spatialIndex.packCount,
      gapBehindLeader: Math.max(0, leaderS - racer.s),
    };
  }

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
  return { packMeanS, packCount, gapBehindLeader };
}

function computeBoosterAccel(racer: RacerState, sample: TrackSample, cfg: PhysicsConfig, dt: number): number {
  const wasInBooster = racer.inBooster;
  racer.inBooster = sample.isBooster && !racer.finished;
  if (!racer.inBooster) return 0;

  let boosterAccel = 0;
  const target = sample.boosterTargetSpeed * racer.spec.boosterEfficiency * cfg.boosterStrength;
  if (racer.speed < target) {
    boosterAccel = Math.min(110, (target - racer.speed) * 9.5 + 34);
  }
  racer.kineticCharge = Math.min(1, racer.kineticCharge + dt * 1.1);
  if (!wasInBooster) {
    racer.justBoosted = true;
    racer.pitchVel -= 1.6;
  }
  return boosterAccel;
}

function computeRubberBandAndMinSpeed(
  racer: RacerState,
  sample: TrackSample,
  input: ControlInput,
  allRacers: RacerState[],
  pack: PackMetrics,
  launchPadS: number,
  gravAlongTangent: number,
  cfg: PhysicsConfig,
): { rubberBandPush: number; leaderTrimDrag: number } {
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
    const triggerGap = lerp(16.0, 1.8, rb);
    const maxCatchupSpeed = lerp(23.5, 36.0, rb);
    if (pack.gapBehindLeader > triggerGap && racer.speed < maxCatchupSpeed) {
      const excessGap = pack.gapBehindLeader - triggerGap;
      const gain = lerp(0.22, 2.2, rb * rb);
      const maxBoost = lerp(5.5, 32.0, rb * rb);
      rubberBandPush = Math.min(maxBoost, excessGap * gain + rb * rb * 3.2);
      racer.rubberBandActive = true;
    }

    if (rb > 0.35 && pack.packCount > 1) {
      const clusterStrength = (rb - 0.35) / 0.65;
      const leadAhead = Math.max(0, racer.s - pack.packMeanS);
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
  if (cfg.minCarSpeed > 0.1 && !racer.finished && !input.brake && racer.s > launchPadS) {
    const loopMinSpeed =
      sample.isLoop && sample.tangent.y > 0.1
        ? Math.max(cfg.minCarSpeed, Math.sqrt(cfg.gravity * 7.5) + 1.5)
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

  return { rubberBandPush, leaderTrimDrag };
}

function applyStallRecovery(
  racer: RacerState,
  sample: TrackSample,
  input: ControlInput,
  launchPadS: number,
  dt: number,
  cfg: PhysicsConfig,
): void {
  if (
    cfg.minCarSpeed > 0.1 &&
    !racer.finished &&
    !input.brake &&
    racer.s > launchPadS &&
    racer.speed < 0
  ) {
    racer.speed = Math.min(cfg.minCarSpeed, Math.max(2.5, cfg.minCarSpeed * 0.45));
  }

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
}

function computeEdgeAvoidanceForce(
  racer: RacerState,
  course: TrackCourse,
  sample: TrackSample,
  input: ControlInput,
  allRacers: RacerState[],
  minLatLeft: number,
  maxLatRight: number,
  launchPadS: number,
  dt: number,
  cfg: PhysicsConfig,
  spatialIndex?: TrackSpatialIndex,
  racerIdx?: number,
): { edgeAvoidForce: number; edgeSteeringActive: boolean } {
  if (
    cfg.edgeAvoidance <= 0.01 ||
    racer.finished ||
    sample.isLoop ||
    racer.s <= launchPadS ||
    Math.abs(input.steer) >= 0.05 ||
    racer.speed <= 2.5
  ) {
    return { edgeAvoidForce: 0, edgeSteeringActive: false };
  }

  const lanes = Math.max(1, Math.min(10, course.trackLanes ?? Math.round(sample.halfWidth / 0.7)));
  const laneW = (sample.halfWidth * 2) / lanes;
  const innerSpan = Math.max(0.2, maxLatRight - minLatLeft);
  const edgeMargin = Math.min(laneW * 0.85, innerSpan * 0.42);
  const distRight = Math.max(0, maxLatRight - racer.lateral);
  const distLeft = Math.max(0, racer.lateral - minLatLeft);
  const minEdgeDist = Math.min(distLeft, distRight);
  const edgeUrgency = clamp(1 - minEdgeDist / Math.max(0.14, edgeMargin), 0, 1);

  const useSpatial = Boolean(
    spatialIndex && racerIdx !== undefined && spatialIndex.count === allRacers.length,
  );

  let blockedAhead = false;
  if (useSpatial) {
    forEachNearbyByS(allRacers, spatialIndex!, racerIdx!, 0, 9.5, (other, _oIdx, ds) => {
      if (
        ds > 0.8 &&
        !other.waitingToStart &&
        !other.airborne &&
        !other.inWater &&
        !other.inOcean &&
        !other.respawning &&
        Math.abs(other.lateral - racer.lateral) < 0.82
      ) {
        blockedAhead = true;
        return true;
      }
    });
  } else {
    for (const other of allRacers) {
      if (other.id === racer.id || other.waitingToStart || other.airborne || other.inWater || other.inOcean || other.respawning) {
        continue;
      }
      const ds = other.s - racer.s;
      if (ds > 0.8 && ds < 9.5 && Math.abs(other.lateral - racer.lateral) < 0.82) {
        blockedAhead = true;
        break;
      }
    }
  }

  if (edgeUrgency <= 0.01 && !blockedAhead) {
    racer.aiLaneTarget = lerp(racer.aiLaneTarget, racer.lateral, Math.min(1, dt * 2.2));
    return { edgeAvoidForce: 0, edgeSteeringActive: false };
  }

  const safeMin = minLatLeft + Math.min(0.18, innerSpan * 0.15);
  const safeMax = maxLatRight - Math.min(0.18, innerSpan * 0.15);
  let bestTarget = 0;

  if (lanes > 1) {
    let bestScore = Infinity;
    for (let l = 0; l < lanes; l++) {
      const rawCenter = -sample.halfWidth + (l + 0.5) * laneW;
      const candLat = clamp(rawCenter, safeMin, safeMax);

      let occCost = 0;
      if (useSpatial) {
        forEachNearbyByS(allRacers, spatialIndex!, racerIdx!, 1.0, 11.5, (other, _oIdx, ds) => {
          if (other.waitingToStart || other.airborne || other.inWater || other.inOcean || other.respawning) {
            return;
          }
          const latGap = Math.abs(other.lateral - candLat);
          if (latGap < 0.95) {
            const prox = 1 - Math.max(0, ds) / 11.5;
            occCost += (1 - latGap / 0.95) * (4.0 + prox * 7.5);
          }
        });
      } else {
        for (const other of allRacers) {
          if (other.id === racer.id || other.waitingToStart || other.airborne || other.inWater || other.inOcean || other.respawning) {
            continue;
          }
          const ds = other.s - racer.s;
          if (ds > -1.0 && ds < 11.5) {
            const latGap = Math.abs(other.lateral - candLat);
            if (latGap < 0.95) {
              const prox = 1 - Math.max(0, ds) / 11.5;
              occCost += (1 - latGap / 0.95) * (4.0 + prox * 7.5);
            }
          }
        }
      }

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

  racer.aiLaneTarget = lerp(racer.aiLaneTarget, bestTarget, Math.min(1, dt * 4.5));
  const latErr = racer.aiLaneTarget - racer.lateral;
  const authority = Math.max(edgeUrgency, blockedAhead ? 0.45 : 0);
  const desiredVel = clamp(latErr * 2.2, -3.0, 3.0);
  const rawForce = (desiredVel - racer.lateralVel * 0.45) * (2.6 + authority * 3.2) * cfg.edgeAvoidance;
  const cap = 6.5 * cfg.edgeAvoidance;
  return { edgeAvoidForce: clamp(rawForce, -cap, cap), edgeSteeringActive: true };
}

function applyLateralAndRailPhysics(
  racer: RacerState,
  course: TrackCourse,
  sample: TrackSample,
  input: ControlInput,
  allRacers: RacerState[],
  railGeo: TrackRailGeometry,
  minLatLeft: number,
  maxLatRight: number,
  launchPadS: number,
  packMeanS: number,
  dt: number,
  cfg: PhysicsConfig,
  spatialIndex?: TrackSpatialIndex,
  racerIdx?: number,
): { vaulted: boolean; centrifugalLat: number; bankGravLat: number } {
  const slideScale = clamp(cfg.sideSlideScale, 0, 1);
  const centrifugalLat = -racer.speed * racer.speed * sample.curvatureLateral * 0.56 * slideScale;
  const bankGravLat = -cfg.gravity * sample.right.y * 0.85 * slideScale;
  const steerForce = (racer.finished ? 0 : input.steer) * 8.5 * racer.spec.lateralGrip;

  const { edgeAvoidForce, edgeSteeringActive } = computeEdgeAvoidanceForce(
    racer,
    course,
    sample,
    input,
    allRacers,
    minLatLeft,
    maxLatRight,
    launchPadS,
    dt,
    cfg,
    spatialIndex,
    racerIdx,
  );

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
        scale(railGeo.flatUp, 0.06),
        0.5 * railRotScale,
        4.0 * railRotScale,
        -1.6 * railRotScale,
        false,
      );
      stepAirbornePhysics(racer, course, dt, cfg, packMeanS);
      return { vaulted: true, centrifugalLat, bankGravLat };
    }
    racer.lateral = maxLatRight;
    if (impactLat > 0.05) {
      racer.wallScrub = Math.min(1, impactLat * 0.35 + 0.12);
      racer.lateralVel = -impactLat * wallBounceE;
      racer.speed *= Math.max(0.88, 1 - impactLat * 0.013);
      racer.rollVel -= Math.min(3.8, impactLat * 0.55) * railRotScale;
      racer.yawVel += Math.min(3.0, impactLat * 0.38) * railRotScale;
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
        scale(railGeo.flatUp, 0.06),
        0.5 * railRotScale,
        -4.0 * railRotScale,
        1.6 * railRotScale,
        false,
      );
      stepAirbornePhysics(racer, course, dt, cfg, packMeanS);
      return { vaulted: true, centrifugalLat, bankGravLat };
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

  return { vaulted: false, centrifugalLat, bankGravLat };
}

function applyTrackObstaclePhysics(
  racer: RacerState,
  course: TrackCourse,
  prevS: number,
  nextS: number,
  raceTime: number,
  minLatLeft: number,
  maxLatRight: number,
  cfg: PhysicsConfig,
): void {
  const obstacles = course.obstacles;
  if (!obstacles || obstacles.length === 0 || racer.finished) return;

  // Binary search first obstacle with s >= min(prevS, nextS) - 1.3
  const searchMinS = Math.min(prevS, nextS) - 1.3;
  const searchMaxS = Math.max(prevS, nextS) + 1.3;
  let lo = 0;
  let hi = obstacles.length;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (obstacles[mid].s < searchMinS) lo = mid + 1;
    else hi = mid;
  }

  const fp = clamp(cfg.flipPrevention, 0, 1);
  const rotScale = 1 - fp * 0.78;

  for (let i = lo; i < obstacles.length; i++) {
    const obs = obstacles[i];
    if (obs.s > searchMaxS) break;

    const obsLat = computeObstacleLateral(obs, raceTime);
    const dLat = racer.lateral - obsLat;

    if (obs.kind === 'speed-ring') {
      if (prevS < obs.s && nextS >= obs.s && Math.abs(dLat) <= obs.radius + 0.32) {
        const boostTarget = Math.min(30.0, (24.5 + racer.spec.boosterEfficiency * 2.2) * cfg.boosterStrength);
        if (racer.speed < boostTarget) {
          racer.speed = Math.min(boostTarget, racer.speed + 4.2 * cfg.boosterStrength);
        }
        racer.kineticCharge = Math.min(1, racer.kineticCharge + 0.35);
        racer.justBoosted = true;
        racer.pitchVel -= 1.1 * rotScale;
      }
      continue;
    }

    // Solid obstacle deflection (pylon, splitter wedge, oscillating slalom gate)
    if (Math.abs(nextS - obs.s) <= 0.92) {
      const hitRadius = obs.radius + 0.34;
      if (Math.abs(dLat) < hitRadius) {
        const pushSign = dLat >= 0 ? 1 : -1;
        const targetLat = clamp(obsLat + pushSign * (hitRadius + 0.04), minLatLeft, maxLatRight);
        racer.lateral = targetLat;
        const bounceSpeed = Math.max(2.6, Math.abs(racer.lateralVel) * 0.65 + 2.2);
        racer.lateralVel = pushSign * bounceSpeed;
        racer.speed *= 0.93;
        racer.wallScrub = Math.max(racer.wallScrub, 0.65);
        racer.rollVel -= pushSign * 2.2 * rotScale;
        racer.yawVel += pushSign * 1.8 * rotScale;
      }
    }
  }
}

function launchIntoOceanDive(racer: RacerState, course: TrackCourse): void {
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
  racer.divingToOcean = true;
}

function stepOnTrackSuspensionAndPose(
  racer: RacerState,
  course: TrackCourse,
  sample: TrackSample,
  normalAccel: number,
  centrifugalLat: number,
  bankGravLat: number,
  dt: number,
  cfg: PhysicsConfig,
): void {
  const downPull = Math.max(cfg.gravity * 0.6, normalAccel);
  if (racer.normalOffset > 0 || racer.normalVel > 0) {
    racer.normalVel -= downPull * dt;
    racer.normalOffset += racer.normalVel * dt;
    if (racer.normalOffset > 0.36 && !sample.isLoop) {
      const hopVel = add(
        add(scale(sample.tangent, racer.speed), scale(sample.right, racer.lateralVel)),
        scale(sample.normal, racer.normalVel),
      );
      launchIntoFreeFlight(racer, hopVel, v3(0, 0, 0), 0, 0, 0, false);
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

  const fp = clamp(cfg.flipPrevention, 0, 1);
  const slipYawTarget = clamp(
    -Math.atan2(racer.lateralVel, Math.max(4.5, Math.abs(racer.speed))) * 0.65,
    -0.45,
    0.45,
  );
  const bankRollTarget = clamp(
    (centrifugalLat + bankGravLat) * 0.012 + racer.lateralVel * 0.025,
    -0.22,
    0.22,
  );
  const rotDampScale = clamp(cfg.angularDamping / 0.55, 0.25, 3.0);
  const levelK = 44.0 + fp * 18.0;
  const pitchDamp = Math.max(2 * Math.sqrt(levelK) * 0.96, 6.2 * rotDampScale + fp * 7.5);
  const rollDamp = Math.max(2 * Math.sqrt(levelK - 4.0) * 0.96, 5.6 * rotDampScale + fp * 7.0);

  racer.pitchVel += (-levelK * racer.pitchOffset - pitchDamp * racer.pitchVel) * dt;
  racer.rollVel += (-(levelK - 4.0) * (racer.rollOffset - bankRollTarget) - rollDamp * racer.rollVel) * dt;
  racer.yawVel += (-26.0 * (racer.yawOffset - slipYawTarget) - 4.6 * rotDampScale * racer.yawVel) * dt;

  racer.pitchOffset = clamp(racer.pitchOffset + racer.pitchVel * dt, -0.62, 0.62);
  racer.rollOffset = clamp(racer.rollOffset + racer.rollVel * dt, -0.62, 0.62);
  racer.yawOffset = clamp(racer.yawOffset + racer.yawVel * dt, -0.72, 0.72);

  const updated = sampleTrackAt(course, racer.s);
  const bodyTiltClearance = Math.min(
    0.18,
    Math.abs(Math.sin(racer.pitchOffset)) * 0.42 + Math.abs(Math.sin(racer.rollOffset)) * 0.24,
  );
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

export function stepRacerPhysics(
  racer: RacerState,
  course: TrackCourse,
  input: ControlInput,
  allRacers: RacerState[],
  dt: number,
  raceTime: number,
  allowLaunch: boolean,
  cfg: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
  spatialIndex?: TrackSpatialIndex,
  racerIdx?: number,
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
  if (!allowLaunch) return;

  if (racer.inWater) {
    stepOpenOceanFinishPhysics(racer, dt);
    return;
  }
  if (racer.inOcean || racer.respawning) {
    stepOceanRespawnPhysics(racer, course, dt);
    return;
  }
  if (racer.divingToOcean) {
    stepOceanFinishDivePhysics(racer, course, dt, raceTime, cfg);
    return;
  }

  const launchPadS = Math.max(11.5, (course.startGateS ?? 12.6) - 1.1);
  if (racer.s < launchPadS && racer.speed < 5.5 && !racer.finished && !racer.airborne) {
    racer.speed += 9.5 * dt;
  }

  const pack = computePackMetrics(racer, allRacers, spatialIndex, racerIdx);

  if (racer.airborne) {
    stepAirbornePhysics(racer, course, dt, cfg, pack.packMeanS);
    return;
  }

  const sample = sampleTrackAt(course, racer.s);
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
      v3(0, 0, 0),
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
  const gravAlongTangent = -gravity * sample.tangent.y;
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

  if (sample.isLoop && sample.normal.y < -0.2 && normalAccel < -0.8) {
    const detachVel = add(scale(sample.tangent, racer.speed), scale(sample.right, racer.lateralVel));
    launchIntoFreeFlight(racer, detachVel, scale(sample.normal, 0.14), 0.8, 0.35, 0, true);
    stepAirbornePhysics(racer, course, dt, cfg);
    return;
  }

  const crestHoldMargin = cfg.crestGrip;
  if (!sample.isLoop && racer.s > 13.0 && normalAccel < -crestHoldMargin) {
    const launchVel = add(
      add(scale(sample.tangent, racer.speed), scale(sample.right, racer.lateralVel)),
      scale(sample.normal, Math.max(0.12, racer.normalVel + (-normalAccel - crestHoldMargin) * 0.02)),
    );
    const crestPitchKick = clamp(-sample.curvatureNormal * racer.speed * 0.1, 0.08, 1.1);
    launchIntoFreeFlight(
      racer,
      launchVel,
      scale(sample.normal, 0.04),
      crestPitchKick,
      racer.lateralVel * 0.08,
      0,
      false,
    );
    stepAirbornePhysics(racer, course, dt, cfg);
    return;
  }

  const boosterAccel = computeBoosterAccel(racer, sample, cfg, dt);
  const rollingResist = racer.spec.rollingCoeff * cfg.rollingResistance * Math.max(0, normalAccel);
  let effectiveDrag = racer.spec.dragCoeff * cfg.airDrag;
  if (input.tuck && !racer.finished) effectiveDrag *= 0.8;
  if (racer.drafting) {
    effectiveDrag *= 0.78;
    racer.kineticCharge = Math.min(1, racer.kineticCharge + dt * 0.22);
  }
  const aeroDrag = (effectiveDrag * racer.speed * Math.abs(racer.speed)) / effMass;

  const { rubberBandPush, leaderTrimDrag } = computeRubberBandAndMinSpeed(
    racer,
    sample,
    input,
    allRacers,
    pack,
    launchPadS,
    gravAlongTangent,
    cfg,
  );

  let kineticPush = 0;
  if (input.tuck && racer.kineticCharge > 0.02 && !racer.finished && !racer.inBooster) {
    const drain = Math.min(racer.kineticCharge, dt * 0.35);
    racer.kineticCharge -= drain;
    kineticPush = 3.8 * racer.spec.boosterEfficiency;
  }
  const brakeDecel = input.brake && !racer.finished ? 18.0 * racer.spec.lateralGrip : 0;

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
  applyStallRecovery(racer, sample, input, launchPadS, dt, cfg);

  const bodyHalfWidth = 0.36 + Math.abs(Math.sin(racer.yawOffset)) * 0.32;
  const railGeo = computeTrackRailGeometry(sample, cfg.railHeight);
  const maxLatRight = railGeo.maxLatForBody(bodyHalfWidth);
  const minLatLeft = railGeo.minLatForBody(bodyHalfWidth);

  const latResult = applyLateralAndRailPhysics(
    racer,
    course,
    sample,
    input,
    allRacers,
    railGeo,
    minLatLeft,
    maxLatRight,
    launchPadS,
    pack.packMeanS,
    dt,
    cfg,
    spatialIndex,
    racerIdx,
  );
  if (latResult.vaulted) return;

  const prevS = racer.s;
  const apexFactor = Math.max(0.84, 1 - racer.lateral * sample.curvatureLateral);
  racer.s += (racer.speed / apexFactor) * dt;
  if (racer.s < 0.2) {
    racer.s = 0.2;
    racer.speed = Math.max(0, racer.speed);
  }

  applyTrackObstaclePhysics(racer, course, prevS, racer.s, raceTime, minLatLeft, maxLatRight, cfg);

  while (
    racer.checkpointIndex < course.checkpoints.length &&
    racer.s >= course.checkpoints[racer.checkpointIndex]
  ) {
    racer.checkpointIndex++;
  }
  if (racer.speed > racer.topSpeed) {
    racer.topSpeed = racer.speed;
  }

  if (!course.isEndlessDemo && racer.s >= course.totalLength - 0.15) {
    launchIntoOceanDive(racer, course);
    return;
  }

  stepOnTrackSuspensionAndPose(
    racer,
    course,
    sample,
    normalAccel,
    latResult.centrifugalLat,
    latResult.bankGravLat,
    dt,
    cfg,
  );
}
