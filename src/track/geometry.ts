import {
  cross,
  dot,
  length,
  lerp,
  lerpV3,
  mulberry32,
  normalize,
  rotateAroundAxis,
  scale,
  smoothstep01,
  smoothstepDeriv,
  sub,
  v3,
} from "../math/vec3";
import type {
  BoosterPlacement,
  LoopPlacement,
  OceanSplashZone,
  TrackCourse,
  TrackObstaclePlacement,
  TrackSample,
  Vec3,
} from "../types";

export type SegmentDef =
  | {
      kind: 'straight';
      length: number;
      deltaY?: number;
      booster?: { targetSpeed: number; power?: number };
    }
  | {
      kind: 'turn';
      radius: number;
      angleDeg: number; // + right turn, - left turn
      deltaY?: number;
      bankDeg: number;
    }
  | {
      kind: 'loop';
      radius: number;
      lateralShift: number;
    }
  | {
      kind: 'jump';
      rampLength: number;
      rampRise: number;
      gapLength: number;
      landingLength: number;
      landingDrop: number;
    }
  | {
      kind: 'kicker';
      length: number;
      rise: number;
      booster?: { targetSpeed: number; power?: number };
    };

export interface BuilderCursor {
  pos: Vec3;
  yaw: number;
  s: number;
  segmentIndex: number;
}

export const LANE_HALF_WIDTH = 0.7; // 1 lane = 1.4 wide, 2 lanes = 2.8 wide, 10 lanes = 14.0 wide!
export function clampTrackLanes(lanes?: number): number {
  if (typeof lanes !== 'number' || !Number.isFinite(lanes)) return 2;
  return Math.max(1, Math.min(10, Math.round(lanes)));
}
export function trackHalfWidthForLanes(lanes?: number): number {
  return clampTrackLanes(lanes) * LANE_HALF_WIDTH;
}

/**
 * Ocean sits at Y = 0.0 — just a small bit below the lowest point of the track (2.4..3.2)!
 * At the finish lip (Y = 3.2), cars plunge straight off the orange chute into the open turquoise ocean!
 */
export const TRACK_MIN_ELEVATION = 2.4;
export const OCEAN_CHUTE_LIP_Y = 3.2;

/**
 * Automatically places motorized flywheel speed burst gates in the middle of long straights
 * or uphill climbs/hills so cars maintain lively momentum without stalling or slowing down too much.
 */
export function injectMidSegmentBoosters(segments: SegmentDef[], skipLeadingCount = 1): void {
  let distSinceBooster = 45;
  for (let i = 0; i < segments.length; i++) {
    const seg = segments[i];
    const segLen =
      seg.kind === 'straight'
        ? Math.hypot(seg.length, seg.deltaY ?? 0)
        : seg.kind === 'turn'
          ? Math.hypot((seg.radius * Math.abs(seg.angleDeg) * Math.PI) / 180, seg.deltaY ?? 0)
          : seg.kind === 'loop'
            ? Math.PI * 2 * seg.radius
            : seg.kind === 'kicker'
              ? Math.hypot(seg.length, seg.rise)
              : seg.rampLength + seg.gapLength + seg.landingLength;

    if (seg.kind === 'straight' && seg.booster) {
      distSinceBooster = 0;
      continue;
    }
    if (i < skipLeadingCount) {
      distSinceBooster += segLen;
      continue;
    }
    if (seg.kind === 'straight') {
      const dy = seg.deltaY ?? 0;
      const isLongStraight = seg.length >= 16.5 && distSinceBooster >= 38;
      const isHillClimb = dy >= 1.0 && seg.length >= 7.5 && distSinceBooster >= 22;
      const isLongDryRun = seg.length >= 11.0 && dy > -3.2 && distSinceBooster >= 65;
      if (isLongStraight || isHillClimb || isLongDryRun) {
        seg.booster = {
          targetSpeed: isHillClimb ? 21.5 : 22.0,
          power: isHillClimb ? 88 : 84,
        };
        distSinceBooster = 0;
        continue;
      }
    }
    distSinceBooster += segLen;
  }
}

export function appendSegmentsToArrays(
  cursor: BuilderCursor,
  segments: SegmentDef[],
  samples: TrackSample[],
  boosters: BoosterPlacement[],
  loops: LoopPlacement[],
  halfWidth = trackHalfWidthForLanes(2),
): number {
  let jumpsAdded = 0;

  const pushSample = (
    pos: Vec3,
    tangentRaw: Vec3,
    normalRaw: Vec3,
    bankAngle: number,
    isGap: boolean,
    isLoop: boolean,
    isBooster: boolean,
    boosterTargetSpeed: number,
  ) => {
    const tangent = normalize(tangentRaw);
    const nProj = sub(normalRaw, scale(tangent, dot(normalRaw, tangent)));
    const normal = normalize(nProj);
    const right = normalize(cross(tangent, normal));

    if (samples.length > 0) {
      const prev = samples[samples.length - 1];
      const ds = length(sub(pos, prev.pos));
      if (ds < 1e-4) return;
      cursor.s += ds;
    }

    samples.push({
      s: cursor.s,
      pos: { ...pos },
      tangent,
      normal,
      right,
      curvatureNormal: 0,
      curvatureLateral: 0,
      bankAngle,
      halfWidth,
      isGap,
      isLoop,
      isBooster,
      boosterTargetSpeed,
      segmentIndex: cursor.segmentIndex,
    });
  };

  for (const seg of segments) {
    const fwdX = Math.cos(cursor.yaw);
    const fwdZ = Math.sin(cursor.yaw);
    const rightX = -Math.sin(cursor.yaw);
    const rightZ = Math.cos(cursor.yaw);
    const startPos = { ...cursor.pos };

    if (seg.kind === 'straight') {
      const len = Math.max(2.0, seg.length);
      const steps = Math.max(8, Math.ceil(len / 0.6));
      const dy = seg.deltaY ?? 0;
      const sStart = cursor.s;
      const isBoost = Boolean(seg.booster);
      const boostTarget = seg.booster?.targetSpeed ?? 0;
      const halfBoostSpan = Math.min(0.36, 4.2 / len);
      const uBoostStart = 0.5 - halfBoostSpan;
      const uBoostEnd = 0.5 + halfBoostSpan;

      for (let i = 0; i <= steps; i++) {
        if (i === 0 && samples.length > 0) continue;
        const u = i / steps;
        const horiz = u * len;
        const y = startPos.y + dy * smoothstep01(u);
        const dydh = (dy * smoothstepDeriv(u)) / len;

        const pos = v3(startPos.x + fwdX * horiz, y, startPos.z + fwdZ * horiz);
        const tangent = normalize(v3(fwdX, dydh, fwdZ));
        const right = v3(rightX, 0, rightZ);
        const normal = normalize(cross(right, tangent));
        pushSample(
          pos,
          tangent,
          normal,
          0,
          false,
          false,
          isBoost && u >= uBoostStart && u <= uBoostEnd,
          boostTarget,
        );
      }

      if (seg.booster) {
        const sEnd = cursor.s;
        boosters.push({
          id: `booster-${boosters.length + 1}`,
          sStart: lerp(sStart, sEnd, uBoostStart),
          sEnd: lerp(sStart, sEnd, uBoostEnd),
          sMid: lerp(sStart, sEnd, 0.5),
          targetSpeed: seg.booster.targetSpeed,
          power: seg.booster.power ?? 85,
        });
      }

      cursor.pos = v3(startPos.x + fwdX * len, startPos.y + dy, startPos.z + fwdZ * len);
    } else if (seg.kind === 'turn') {
      const angleRad = (seg.angleDeg * Math.PI) / 180;
      const sign = angleRad >= 0 ? 1 : -1;
      const absAngle = Math.abs(angleRad);
      const effectiveRadius = Math.max(seg.radius, halfWidth + 9.0);
      const arcLen = effectiveRadius * absAngle;
      const steps = Math.max(18, Math.ceil(arcLen / 0.6));
      const dy = seg.deltaY ?? 0;
      const maxSafeBankRad = Math.atan(1.65 / Math.max(1.4, halfWidth));
      const maxBank = Math.min((seg.bankDeg * Math.PI) / 180, maxSafeBankRad);

      const centerX = startPos.x + sign * rightX * effectiveRadius;
      const centerZ = startPos.z + sign * rightZ * effectiveRadius;
      const startRadialAngle = Math.atan2(startPos.z - centerZ, startPos.x - centerX);

      for (let i = 0; i <= steps; i++) {
        if (i === 0 && samples.length > 0) continue;
        const u = i / steps;
        const theta = startRadialAngle + sign * absAngle * u;
        const x = centerX + Math.cos(theta) * effectiveRadius;
        const z = centerZ + Math.sin(theta) * effectiveRadius;
        const y = startPos.y + dy * smoothstep01(u);

        const curYaw = cursor.yaw + sign * absAngle * u;
        const tx = Math.cos(curYaw);
        const tz = Math.sin(curYaw);
        const dyds = (dy * smoothstepDeriv(u)) / arcLen;
        const tangent = normalize(v3(tx, dyds, tz));

        let bankFactor = 1;
        if (u < 0.22) bankFactor = smoothstep01(u / 0.22);
        else if (u > 0.78) bankFactor = smoothstep01((1 - u) / 0.22);

        const bank = maxBank * bankFactor;
        const baseRight = v3(-Math.sin(curYaw), 0, Math.cos(curYaw));
        const baseUp = normalize(cross(baseRight, tangent));
        const bankedNormal = rotateAroundAxis(baseUp, tangent, -sign * bank);

        pushSample(v3(x, y, z), tangent, bankedNormal, sign * bank, false, false, false, 0);
      }

      const endTheta = startRadialAngle + sign * absAngle;
      cursor.pos = v3(
        centerX + Math.cos(endTheta) * effectiveRadius,
        startPos.y + dy,
        centerZ + Math.sin(endTheta) * effectiveRadius,
      );
      cursor.yaw += angleRad;
    } else if (seg.kind === 'loop') {
      const R = seg.radius;
      const effectiveShift = Math.max(seg.lateralShift, halfWidth * 2 + 1.2);
      const steps = 64;
      const sStart = cursor.s;
      const fwd = v3(fwdX, 0, fwdZ);
      const right = v3(rightX, 0, rightZ);
      const loopCenter = v3(
        startPos.x + right.x * (effectiveShift * 0.5),
        startPos.y + R,
        startPos.z + right.z * (effectiveShift * 0.5),
      );

      for (let i = 0; i <= steps; i++) {
        if (i === 0 && samples.length > 0) continue;
        const u = i / steps;
        const phi = u * Math.PI * 2;
        const horizDisp = R * Math.sin(phi);
        const vertDisp = R * (1 - Math.cos(phi));
        const latDisp = effectiveShift * smoothstep01(u);

        const pos = v3(
          startPos.x + fwd.x * horizDisp + right.x * latDisp,
          startPos.y + vertDisp,
          startPos.z + fwd.z * horizDisp + right.z * latDisp,
        );

        const dHoriz = R * Math.cos(phi) * Math.PI * 2;
        const dVert = R * Math.sin(phi) * Math.PI * 2;
        const dLat = effectiveShift * smoothstepDeriv(u);

        const tangent = normalize(
          v3(fwd.x * dHoriz + right.x * dLat, dVert, fwd.z * dHoriz + right.z * dLat),
        );
        const inward = v3(-fwd.x * Math.sin(phi), Math.cos(phi), -fwd.z * Math.sin(phi));
        pushSample(pos, tangent, inward, 0, false, true, false, 0);
      }

      loops.push({
        sStart,
        sEnd: cursor.s,
        center: loopCenter,
        radius: R,
        normalAxis: right,
        tangentEntry: fwd,
        lateralShift: effectiveShift,
      });

      cursor.pos = v3(
        startPos.x + right.x * effectiveShift,
        startPos.y,
        startPos.z + right.z * effectiveShift,
      );
    } else if (seg.kind === 'jump') {
      jumpsAdded++;
      const right = v3(rightX, 0, rightZ);

      const rampSteps = Math.max(8, Math.ceil(seg.rampLength / 0.5));
      for (let i = 0; i <= rampSteps; i++) {
        if (i === 0 && samples.length > 0) continue;
        const u = i / rampSteps;
        const h = u * seg.rampLength;
        const y = startPos.y + seg.rampRise * u * u;
        const dydh = (2 * seg.rampRise * u) / seg.rampLength;
        const pos = v3(startPos.x + fwdX * h, y, startPos.z + fwdZ * h);
        const tangent = normalize(v3(fwdX, dydh, fwdZ));
        const normal = normalize(cross(right, tangent));
        pushSample(pos, tangent, normal, 0, false, false, false, 0);
      }

      const lipPos = v3(
        startPos.x + fwdX * seg.rampLength,
        startPos.y + seg.rampRise,
        startPos.z + fwdZ * seg.rampLength,
      );

      const gapSteps = Math.max(10, Math.ceil(seg.gapLength / 0.55));
      const landStartY = lipPos.y - seg.landingDrop * 0.25;
      const launchSlope = (2 * seg.rampRise) / seg.rampLength;
      const landEntrySlope = (-2 * (seg.landingDrop * 0.75)) / seg.landingLength;
      for (let i = 1; i <= gapSteps; i++) {
        const u = i / gapSteps;
        const h = u * seg.gapLength;
        const h00 = 2 * u * u * u - 3 * u * u + 1;
        const h10 = u * u * u - 2 * u * u + u;
        const h01 = -2 * u * u * u + 3 * u * u;
        const h11 = u * u * u - u * u;
        const m0 = launchSlope * seg.gapLength;
        const m1 = landEntrySlope * seg.gapLength;
        const arcY = h00 * lipPos.y + h10 * m0 + h01 * landStartY + h11 * m1;

        const dh00 = 6 * u * u - 6 * u;
        const dh10 = 3 * u * u - 4 * u + 1;
        const dh01 = -6 * u * u + 6 * u;
        const dh11 = 3 * u * u - 2 * u;
        const dydh = (dh00 * lipPos.y + dh10 * m0 + dh01 * landStartY + dh11 * m1) / seg.gapLength;

        const pos = v3(lipPos.x + fwdX * h, arcY, lipPos.z + fwdZ * h);
        const tangent = normalize(v3(fwdX, dydh, fwdZ));
        const normal = normalize(cross(right, tangent));
        pushSample(pos, tangent, normal, 0, true, false, false, 0);
      }

      const landStartPos = v3(
        lipPos.x + fwdX * seg.gapLength,
        landStartY,
        lipPos.z + fwdZ * seg.gapLength,
      );
      const endY = startPos.y + seg.rampRise - seg.landingDrop;

      const landSteps = Math.max(12, Math.ceil(seg.landingLength / 0.5));
      for (let i = 1; i <= landSteps; i++) {
        const u = i / landSteps;
        const h = u * seg.landingLength;
        const dyRem = endY - landStartY;
        const curve = 1 - (1 - u) * (1 - u);
        const y = landStartY + dyRem * curve;
        const dydh = (2 * dyRem * (1 - u)) / seg.landingLength;
        const pos = v3(landStartPos.x + fwdX * h, y, landStartPos.z + fwdZ * h);
        const tangent = normalize(v3(fwdX, dydh, fwdZ));
        const normal = normalize(cross(right, tangent));
        pushSample(pos, tangent, normal, 0, false, false, false, 0);
      }

      cursor.pos = v3(
        landStartPos.x + fwdX * seg.landingLength,
        endY,
        landStartPos.z + fwdZ * seg.landingLength,
      );
    } else if (seg.kind === 'kicker') {
      jumpsAdded++;
      const len = Math.max(3.5, seg.length);
      const rise = Math.max(0.2, seg.rise);
      const steps = Math.max(10, Math.ceil(len / 0.45));
      const right = v3(rightX, 0, rightZ);
      const sStart = cursor.s;
      const isBoost = Boolean(seg.booster);
      const boostTarget = seg.booster?.targetSpeed ?? 0;

      for (let i = 0; i <= steps; i++) {
        if (i === 0 && samples.length > 0) continue;
        const u = i / steps;
        const h = u * len;
        const y = startPos.y + rise * u * u;
        const dydh = (2 * rise * u) / len;
        const pos = v3(startPos.x + fwdX * h, y, startPos.z + fwdZ * h);
        const tangent = normalize(v3(fwdX, dydh, fwdZ));
        const normal = normalize(cross(right, tangent));
        pushSample(pos, tangent, normal, 0, false, false, isBoost && u <= 0.65, boostTarget);
      }

      if (seg.booster) {
        const sEnd = cursor.s;
        boosters.push({
          id: `booster-${boosters.length + 1}`,
          sStart,
          sEnd: lerp(sStart, sEnd, 0.65),
          sMid: lerp(sStart, sEnd, 0.32),
          targetSpeed: seg.booster.targetSpeed,
          power: seg.booster.power ?? 88,
        });
      }

      cursor.pos = v3(startPos.x + fwdX * len, startPos.y + rise, startPos.z + fwdZ * len);
    }

    cursor.segmentIndex++;
  }

  return jumpsAdded;
}

export function recomputeCurvatures(samples: TrackSample[], fromIndex = 0): void {
  const start = Math.max(0, fromIndex);
  for (let i = start; i < samples.length; i++) {
    const cur = samples[i];
    let prevIdx = Math.max(0, i - 1);
    let nextIdx = Math.min(samples.length - 1, i + 1);
    if (!cur.isGap) {
      if (i > 0 && samples[i - 1].isGap) prevIdx = i;
      if (i < samples.length - 1 && samples[i + 1].isGap) nextIdx = i;
    }
    if (prevIdx === nextIdx) {
      cur.curvatureNormal = 0;
      cur.curvatureLateral = 0;
      continue;
    }
    const prev = samples[prevIdx];
    const next = samples[nextIdx];
    const ds = Math.max(1e-4, next.s - prev.s);
    const dT = scale(sub(next.tangent, prev.tangent), 1 / ds);
    cur.curvatureNormal = dot(dT, cur.normal);
    cur.curvatureLateral = dot(dT, cur.right);
  }
}

export function buildCourseFromSegments(config: {
  id: string;
  name: string;
  subtitle: string;
  difficulty: 'Beginner' | 'Intermediate' | 'Pro';
  parTimeSec: number;
  startPos: Vec3;
  startYawDeg: number;
  segments: SegmentDef[];
  trackLanes?: number;
  startGateS?: number;
  finishLipY?: number;
  seed?: number;
  isProcedural?: boolean;
}): TrackCourse {
  const lanes = clampTrackLanes(config.trackLanes);
  const halfWidth = trackHalfWidthForLanes(lanes);
  const samples: TrackSample[] = [];
  const boosters: BoosterPlacement[] = [];
  const loops: LoopPlacement[] = [];

  const cursor: BuilderCursor = {
    pos: { ...config.startPos },
    yaw: (config.startYawDeg * Math.PI) / 180,
    s: 0,
    segmentIndex: 0,
  };

  const jumpCount = appendSegmentsToArrays(cursor, config.segments, samples, boosters, loops, halfWidth);

  // Shift entire downhill track vertically so the lowest point sits safely above the ocean,
  // and the final lip sits at the requested elevation (standard 3.2m chute or high ocean base-jump ramp!).
  const endSample = samples[samples.length - 1];
  const minSampleY = samples.reduce((acc, s) => Math.min(acc, s.pos.y), Infinity);
  const targetLipY = config.finishLipY ?? OCEAN_CHUTE_LIP_Y;
  const shiftY = Math.max(targetLipY - endSample.pos.y, TRACK_MIN_ELEVATION - minSampleY);

  for (const s of samples) {
    s.pos.y += shiftY;
  }
  for (const lp of loops) {
    lp.center.y += shiftY;
  }

  recomputeCurvatures(samples, 0);

  const totalLength = samples[samples.length - 1]?.s ?? 1;
  const checkpoints = [totalLength * 0.25, totalLength * 0.5, totalLength * 0.75, totalLength];

  // Open-ocean finish splashdown focus point right where the cars actually splash down!
  const finalSample = samples[samples.length - 1];
  const entryFwd = normalize(v3(finalSample.tangent.x, 0, finalSample.tangent.z));
  let splashDist = 7.4;
  if (finalSample.tangent.y > 0.06 || finalSample.pos.y > OCEAN_CHUTE_LIP_Y + 0.8) {
    const vEst = 22.0;
    const gEst = 19.0;
    const horizComp = Math.max(0.35, Math.hypot(finalSample.tangent.x, finalSample.tangent.z));
    const vy = vEst * finalSample.tangent.y;
    const vx = vEst * horizComp;
    const h = Math.max(1.5, finalSample.pos.y);
    const tFlight = (vy + Math.sqrt(vy * vy + 2 * gEst * h)) / gEst;
    splashDist = Math.max(8.5, Math.min(34.0, vx * tFlight * 0.85));
  }
  const splashZone: OceanSplashZone = {
    center: v3(
      finalSample.pos.x + entryFwd.x * splashDist,
      0,
      finalSample.pos.z + entryFwd.z * splashDist,
    ),
    radius: Math.max(11.5, halfWidth + 8.5, splashDist * 0.42),
    waterLevel: 0,
    entryForward: entryFwd,
  };

  const obsSeed = ((config.seed ?? 1337) ^ 0x5f3759df) >>> 0;
  const obstacles = generateTrackObstacles({
    samples,
    halfWidth,
    lanes,
    sFrom: (config.startGateS ?? (lanes === 1 ? 21.2 : 12.6)) + 32,
    sTo: totalLength - 26,
    rng: mulberry32(obsSeed),
    idStart: 1,
    allowGates: lanes >= 3,
  });

  return {
    id: config.id,
    name: config.name,
    subtitle: config.subtitle,
    difficulty: config.difficulty,
    parTimeSec: config.parTimeSec,
    totalLength,
    trackHalfWidth: halfWidth,
    trackLanes: lanes,
    startGateS: config.startGateS ?? (lanes === 1 ? 21.2 : 12.6),
    samples,
    boosters,
    loops,
    obstacles,
    checkpoints,
    startElevation: samples[0]?.pos.y ?? 40,
    loopCount: loops.length,
    jumpCount,
    splashZone,
    seed: config.seed,
    isProcedural: config.isProcedural,
  };
}

/**
 * Deterministic lateral position of any track obstacle at simulation time `timeSec`.
 * Shared between headless physics and Three.js instanced rendering so moving gates match 1:1.
 */
export function computeObstacleLateral(obs: TrackObstaclePlacement, timeSec: number): number {
  if (obs.kind !== 'gate' || !obs.swingAmp) return obs.lateral;
  return obs.lateral + Math.sin(timeSec * 1.45 + (obs.phase ?? 0)) * obs.swingAmp;
}

/**
 * Procedurally places fair, varied track obstacles (speed rings, chicane pylons, lane splitters,
 * and oscillating slalom gates) on solid non-loop, non-gap, non-booster sections.
 */
export function generateTrackObstacles(params: {
  samples: TrackSample[];
  halfWidth: number;
  lanes: number;
  sFrom: number;
  sTo: number;
  rng: () => number;
  idStart: number;
  allowGates?: boolean;
}): TrackObstaclePlacement[] {
  const { samples, halfWidth, lanes, sFrom, sTo, rng, allowGates = true } = params;
  const out: TrackObstaclePlacement[] = [];
  if (samples.length < 20 || lanes < 2 || sTo - sFrom < 16) return out;

  const isZoneClear = (sCenter: number): boolean => {
    // Binary search for sample near sCenter
    let lo = 0;
    let hi = samples.length - 1;
    while (hi - lo > 1) {
      const mid = (lo + hi) >> 1;
      if (samples[mid].s <= sCenter) lo = mid;
      else hi = mid;
    }
    const idx = lo;
    // Check ±10 samples (~6m) for gaps, loops, boosters, or extreme banking
    const iMin = Math.max(0, idx - 10);
    const iMax = Math.min(samples.length - 1, idx + 10);
    for (let i = iMin; i <= iMax; i++) {
      const smp = samples[i];
      if (smp.isGap || smp.isLoop || smp.isBooster) return false;
      if (Math.abs(smp.bankAngle) > 0.36) return false;
    }
    return true;
  };

  let nextId = params.idStart;
  let curS = sFrom + 8 + rng() * 14;
  while (curS < sTo) {
    if (!isZoneClear(curS)) {
      curS += 14;
      continue;
    }

    const roll = rng();
    if (roll < 0.36) {
      // Glowing cyan/gold overhead speed ring gate (always rewards cars driving through!)
      const maxOffset = Math.max(0, halfWidth - 1.35);
      const lat = maxOffset > 0.2 ? (rng() * 2 - 1) * maxOffset * 0.65 : 0;
      out.push({
        id: `obs-${nextId++}`,
        kind: 'speed-ring',
        s: curS,
        lateral: lat,
        radius: Math.min(1.15, Math.max(0.85, halfWidth * 0.48)),
      });
    } else if (roll < 0.62 && lanes >= 3) {
      // Sleek low center/offset lane splitter wedge on wide tracks
      const offset = lanes >= 5 ? (rng() < 0.5 ? 0 : (rng() < 0.5 ? -1 : 1) * 0.9) : 0;
      out.push({
        id: `obs-${nextId++}`,
        kind: 'splitter',
        s: curS,
        lateral: offset,
        radius: 0.36,
      });
    } else if (roll < 0.84) {
      // Staggered chicane safety pylons along alternating sides
      const sideSign = rng() < 0.5 ? -1 : 1;
      const pylonLat = sideSign * Math.max(0.45, halfWidth * 0.52);
      out.push({
        id: `obs-${nextId++}`,
        kind: 'pylon',
        s: curS,
        lateral: pylonLat,
        radius: 0.24,
      });
      if (curS + 9.5 < sTo && isZoneClear(curS + 9.5)) {
        out.push({
          id: `obs-${nextId++}`,
          kind: 'pylon',
          s: curS + 9.5,
          lateral: -pylonLat,
          radius: 0.24,
        });
      }
    } else if (allowGates && lanes >= 3) {
      // Gently oscillating slalom gate post
      const amp = Math.min(halfWidth - 0.85, Math.max(0.55, halfWidth * 0.45));
      out.push({
        id: `obs-${nextId++}`,
        kind: 'gate',
        s: curS,
        lateral: 0,
        radius: 0.26,
        swingAmp: amp,
        phase: rng() * Math.PI * 2,
      });
    } else {
      // Speed ring fallback on 2-lane tracks
      out.push({
        id: `obs-${nextId++}`,
        kind: 'speed-ring',
        s: curS,
        lateral: 0,
        radius: Math.min(1.05, halfWidth * 0.62),
      });
    }

    curS += 44 + rng() * 24;
  }

  return out;
}

export function sampleTrackAt(course: TrackCourse, sInput: number): TrackSample {
  const samples = course.samples;
  const n = samples.length;
  if (n === 0) {
    throw new Error('Course has no samples');
  }
  const s = Math.max(samples[0].s, Math.min(course.totalLength, sInput));
  if (s <= samples[0].s) return samples[0];
  if (s >= samples[n - 1].s) return samples[n - 1];

  let lo = 0;
  let hi = n - 1;
  while (hi - lo > 1) {
    const mid = (lo + hi) >> 1;
    if (samples[mid].s <= s) lo = mid;
    else hi = mid;
  }

  const a = samples[lo];
  const b = samples[hi];
  const span = Math.max(1e-6, b.s - a.s);
  const t = (s - a.s) / span;

  const tangent = normalize(lerpV3(a.tangent, b.tangent, t));
  const normalRaw = lerpV3(a.normal, b.normal, t);
  const normal = normalize(sub(normalRaw, scale(tangent, dot(normalRaw, tangent))));
  const right = normalize(cross(tangent, normal));

  return {
    s,
    pos: lerpV3(a.pos, b.pos, t),
    tangent,
    normal,
    right,
    curvatureNormal: lerp(a.curvatureNormal, b.curvatureNormal, t),
    curvatureLateral: lerp(a.curvatureLateral, b.curvatureLateral, t),
    bankAngle: lerp(a.bankAngle, b.bankAngle, t),
    halfWidth: lerp(a.halfWidth, b.halfWidth, t),
    isGap: t < 0.5 ? a.isGap : b.isGap,
    isLoop: a.isLoop || b.isLoop,
    isBooster: a.isBooster || b.isBooster,
    boosterTargetSpeed: Math.max(a.boosterTargetSpeed, b.boosterTargetSpeed),
    segmentIndex: a.segmentIndex,
  };
}

export interface TrackRailGeometry {
  bankAngle: number;
  /** Unbanked horizontal right vector (level as if track were straight) */
  flatRight: Vec3;
  /** Unbanked upright normal vector (straight up perpendicular to slope, zero sideways tilt) */
  flatUp: Vec3;
  /** Half-width measured along the banked floor plane (`halfWidth / cos(bank)`) */
  floorHalfWidth: number;
  /** Upright rail inner wall X positions in flatRight (`-halfWidth`, `+halfWidth`) */
  leftWallX: number;
  rightWallX: number;
  /** Left & right floor corner Y positions in flatUp */
  leftFloorY: number;
  rightFloorY: number;
  /** Left & right upright rail top Y positions in flatUp (stays level on the low side, upright catch-wall on the high side) */
  leftTopY: number;
  rightTopY: number;
  /** Effective vertical wall height above the floor on left & right sides */
  leftWallHeight: number;
  rightWallHeight: number;
  /** Safe lateral bounds along sample.right that keep wheels and roof cleanly inside the upright walls */
  minLatForBody: (bodyHalfWidth: number) => number;
  maxLatForBody: (bodyHalfWidth: number) => number;
}

/**
 * Computes the straight-level upright side-rail cross-section for any track sample.
 * When a turn tilts sideways (`bankAngle !== 0`), the roadbed floor banks smoothly while
 * BOTH side rails remain upright (vertical along `flatUp`) at the same horizontal width (`±halfWidth`)
 * and the lowered side's top stays at the straight-track level (`+wallH`), catching cars inside the track!
 */
export function computeTrackRailGeometry(sample: TrackSample, railHeight: number): TrackRailGeometry {
  const hw = sample.halfWidth;
  const wallH = Math.max(0.25, Math.min(1.0, railHeight));
  const rawBank = sample.isLoop ? 0 : sample.bankAngle;
  const bankAngle = Math.max(-0.78, Math.min(0.78, rawBank));
  const cosB = Math.cos(bankAngle);
  const sinB = Math.sin(bankAngle);
  const tanB = sinB / Math.max(0.55, cosB);

  // In tracks.ts, banked frame is: normal = flatUp*cosB - flatRight*sinB, right = flatRight*cosB + flatUp*sinB.
  // Inverting that 2D rotation recovers the exact straight-track horizontal right & upright normal!
  const flatUp: Vec3 =
    Math.abs(bankAngle) < 1e-5
      ? sample.normal
      : {
          x: sample.normal.x * cosB + sample.right.x * sinB,
          y: sample.normal.y * cosB + sample.right.y * sinB,
          z: sample.normal.z * cosB + sample.right.z * sinB,
        };

  const flatRight: Vec3 =
    Math.abs(bankAngle) < 1e-5
      ? sample.right
      : {
          x: sample.right.x * cosB - sample.normal.x * sinB,
          y: sample.right.y * cosB - sample.normal.y * sinB,
          z: sample.right.z * cosB - sample.normal.z * sinB,
        };

  const leftWallX = -hw;
  const rightWallX = hw;
  // Banked floor line in (flatRight, flatUp): sample.right = (cosB, +sinB) => y = +x * tan(bankAngle)
  const leftFloorY = -hw * tanB;
  const rightFloorY = hw * tanB;

  // On the lowered side (floorY < 0), keep the rail top up at straight-track level (+wallH)!
  // On the raised side (floorY > 0), keep a full upright vertical wall above the raised edge!
  const leftTopY = leftFloorY >= 0 ? leftFloorY + wallH + 0.15 * leftFloorY : Math.max(wallH, leftFloorY + wallH);
  const rightTopY = rightFloorY >= 0 ? rightFloorY + wallH + 0.15 * rightFloorY : Math.max(wallH, rightFloorY + wallH);

  const leftWallHeight = leftTopY - leftFloorY;
  const rightWallHeight = rightTopY - rightFloorY;
  const floorHalfWidth = hw / Math.max(0.55, cosB);

  // Car roof sits at +CAR_ROOF_H along sample.normal = (-sinB, cosB), so it leans toward -flatRight when sinB > 0
  // Clamp at ±0.06 so even a narrow 1-lane chute (hw = 0.7, bodyHalfWidth = 0.36) stays strictly inside the rails!
  const CAR_ROOF_H = 0.44;
  const minLatForBody = (bodyHalfWidth: number): number =>
    Math.min(-0.06, -(hw - CAR_ROOF_H * Math.max(0, sinB)) / Math.max(0.55, cosB) + bodyHalfWidth);
  const maxLatForBody = (bodyHalfWidth: number): number =>
    Math.max(0.06, (hw - CAR_ROOF_H * Math.max(0, -sinB)) / Math.max(0.55, cosB) - bodyHalfWidth);

  return {
    bankAngle,
    flatRight,
    flatUp,
    floorHalfWidth,
    leftWallX,
    rightWallX,
    leftFloorY,
    rightFloorY,
    leftTopY,
    rightTopY,
    leftWallHeight,
    rightWallHeight,
    minLatForBody,
    maxLatForBody,
  };
}
