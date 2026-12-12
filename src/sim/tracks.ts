import type {
  BoosterPlacement,
  CustomTrackConfig,
  LoopCountSetting,
  LoopPlacement,
  OceanSplashZone,
  TrackChunkSlice,
  TrackCourse,
  TrackSample,
  Vec3,
} from './types';

// Vector helpers (pure math, zero Three.js dependency so unit tests run instantaneously)
export function v3(x: number, y: number, z: number): Vec3 {
  return { x, y, z };
}

export function add(a: Vec3, b: Vec3): Vec3 {
  return { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z };
}

export function sub(a: Vec3, b: Vec3): Vec3 {
  return { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z };
}

export function scale(a: Vec3, k: number): Vec3 {
  return { x: a.x * k, y: a.y * k, z: a.z * k };
}

export function dot(a: Vec3, b: Vec3): number {
  return a.x * b.x + a.y * b.y + a.z * b.z;
}

export function cross(a: Vec3, b: Vec3): Vec3 {
  return {
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  };
}

export function length(a: Vec3): number {
  return Math.hypot(a.x, a.y, a.z);
}

export function normalize(a: Vec3): Vec3 {
  const l = length(a);
  if (l < 1e-8) return { x: 0, y: 1, z: 0 };
  return { x: a.x / l, y: a.y / l, z: a.z / l };
}

export function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

export function lerpV3(a: Vec3, b: Vec3, t: number): Vec3 {
  return {
    x: lerp(a.x, b.x, t),
    y: lerp(a.y, b.y, t),
    z: lerp(a.z, b.z, t),
  };
}

function smoothstep(t: number): number {
  const c = Math.max(0, Math.min(1, t));
  return c * c * (3 - 2 * c);
}

function smoothstepDeriv(t: number): number {
  const c = Math.max(0, Math.min(1, t));
  return 6 * c * (1 - c);
}

function rotateAroundAxis(v: Vec3, axis: Vec3, angle: number): Vec3 {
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

function nextRng(stateBox: { s: number }): number {
  stateBox.s = (stateBox.s + 0x6d2b79f5) | 0;
  let t = Math.imul(stateBox.s ^ (stateBox.s >>> 15), 1 | stateBox.s);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}

function mulberry32(seed: number): () => number {
  const box = { s: seed >>> 0 };
  return () => nextRng(box);
}

export function createFreshSeed(): number {
  const timeMix = Date.now() & 0xfffff;
  const randMix = Math.floor(Math.random() * 900000);
  return ((timeMix * 2654435761) ^ randMix) >>> 0;
}

type SegmentDef =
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

interface BuilderCursor {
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
function injectMidSegmentBoosters(segments: SegmentDef[], skipLeadingCount = 1): void {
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

function appendSegmentsToArrays(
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
        const y = startPos.y + dy * smoothstep(u);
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
        const y = startPos.y + dy * smoothstep(u);

        const curYaw = cursor.yaw + sign * absAngle * u;
        const tx = Math.cos(curYaw);
        const tz = Math.sin(curYaw);
        const dyds = (dy * smoothstepDeriv(u)) / arcLen;
        const tangent = normalize(v3(tx, dyds, tz));

        let bankFactor = 1;
        if (u < 0.22) bankFactor = smoothstep(u / 0.22);
        else if (u > 0.78) bankFactor = smoothstep((1 - u) / 0.22);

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
        const latDisp = effectiveShift * smoothstep(u);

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

function recomputeCurvatures(samples: TrackSample[], fromIndex = 0): void {
  const start = Math.max(0, fromIndex);
  for (let i = start; i < samples.length; i++) {
    const prev = samples[Math.max(0, i - 1)];
    const next = samples[Math.min(samples.length - 1, i + 1)];
    const ds = Math.max(1e-4, next.s - prev.s);
    const dT = scale(sub(next.tangent, prev.tangent), 1 / ds);
    samples[i].curvatureNormal = dot(dT, samples[i].normal);
    samples[i].curvatureLateral = dot(dT, samples[i].right);
  }
}

function buildCourseFromSegments(config: {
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
    checkpoints,
    startElevation: samples[0]?.pos.y ?? 40,
    loopCount: loops.length,
    jumpCount,
    splashZone,
    seed: config.seed,
    isProcedural: config.isProcedural,
  };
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

const NAME_ADJECTIVES = [
  'Skyline',
  'Sunbeam',
  'Cloudburst',
  'Horizon',
  'Zephyr',
  'Golden',
  'Bluebird',
  'Cascade',
  'Alpine',
  'Breezy',
  'Starlight',
  'Canyon',
];

const NAME_NOUNS = [
  'Coaster',
  'Gravity Run',
  'Downhill',
  'Sky Chute',
  'Express',
  'Ridge Dive',
  'Plunge',
  'Speedway',
  'Flow Park',
  'Splashway',
];

export type TrackStyle =
  | 'anything'
  | 'show-jumping'
  | 'jumps-slopes'
  | 'grand-flow'
  | 'stunt-park'
  | 'base-jump'
  | 'custom'
  | 'endless-no-finish';

const BASE_JUMP_ADJECTIVES = [
  'Splash Cliff',
  'Turbo Wave',
  'Sky Dive',
  'Big Plunge',
  'Ocean Rocket',
  'Sunburst',
  'Mega Chute',
  'Cannonball',
];

const FALLBACK_CUSTOM_TRACK: CustomTrackConfig = {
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

type FeatureKind =
  | 'steep-plunge'
  | 'long-straight'
  | 'camelback-hills'
  | 'show-jump-series'
  | 'jump-combo'
  | 'sweeping-turn'
  | 's-chicane'
  | 'descending-helix'
  | 'loop-combo'
  | 'booster-straight';

function pickWeighted<T>(items: Array<{ item: T; weight: number }>, rng: () => number): T {
  const total = items.reduce((sum, x) => sum + Math.max(0, x.weight), 0);
  if (total <= 0) return items[0].item;
  let roll = rng() * total;
  for (const entry of items) {
    roll -= Math.max(0, entry.weight);
    if (roll <= 0) return entry.item;
  }
  return items[items.length - 1].item;
}

/**
 * Unscripted Freeform Procedural Downhill HotWheels Track Generator!
 * Zero repeating templates — every seed builds a completely original downhill ride from scratch
 * that finishes right above the turquoise ocean for an open-water splashdown!
 */
export function generateProceduralCourse(options: {
  seed: number;
  loopCount?: number | 'random';
  id?: string;
  name?: string;
  subtitle?: string;
  difficulty?: 'Beginner' | 'Intermediate' | 'Pro';
  style?: TrackStyle;
  trackLanes?: number;
  customTrack?: CustomTrackConfig;
}): TrackCourse {
  const rng = mulberry32(options.seed);
  const lanes = clampTrackLanes(options.trackLanes);
  const style: TrackStyle = options.style ?? 'anything';
  const customCfg: CustomTrackConfig = options.customTrack ?? FALLBACK_CUSTOM_TRACK;
  const loopMode = options.loopCount ?? 'random';
  const exactLoopTarget = typeof loopMode === 'number' ? Math.max(0, Math.min(8, Math.round(loopMode))) : null;

  // === DEDICATED KID-FRIENDLY BASE JUMP GENERATOR ===
  // Simple, fast, hugely rewarding straight downhill plunge with occasional loop or mini-wave
  // and a soaring launch ramp directly into the sparkling turquoise ocean!
  if (style === 'base-jump') {
    const segs: SegmentDef[] = [];
    const launchPadLength = lanes === 1 ? 20.0 : 12.0;
    const startGateS = lanes === 1 ? 19.2 : 11.6;
    let bjLoops = 0;

    segs.push({ kind: 'straight', length: launchPadLength, deltaY: lanes === 1 ? -2.0 : -1.3 });

    // Decide whether this run features a surprise vertical loop (~45% of seeds, never every single time)
    const loopBudget =
      exactLoopTarget !== null
        ? Math.min(2, exactLoopTarget)
        : rng() < 0.46
          ? rng() < 0.16
            ? 2
            : 1
          : 0;

    // Pick one of 4 distinct straight downhill slope archetypes so consecutive runs stay exciting!
    const slopeVariant = Math.floor(rng() * 4);
    if (slopeVariant === 0) {
      // Mega Sky Cliff Plunge: tall, dramatic uninterrupted drop
      segs.push({ kind: 'straight', length: 30 + rng() * 14, deltaY: -(17 + rng() * 8) });
    } else if (slopeVariant === 1) {
      // Double-Step Waterfall: steep upper chute -> turbo shelf -> second steep drop
      segs.push({ kind: 'straight', length: 16 + rng() * 8, deltaY: -(9.5 + rng() * 4.5) });
      segs.push({
        kind: 'straight',
        length: 9 + rng() * 4,
        deltaY: -1.6,
        booster: { targetSpeed: 23.0 + rng() * 3.5, power: 92 },
      });
      segs.push({ kind: 'straight', length: 16 + rng() * 8, deltaY: -(8.5 + rng() * 4.5) });
    } else if (slopeVariant === 2) {
      // Playful Wave Slope: steep drop -> gentle roller crest for a fun little pop -> plunge
      segs.push({ kind: 'straight', length: 17 + rng() * 7, deltaY: -(10.5 + rng() * 4.0) });
      segs.push({ kind: 'straight', length: 8.5 + rng() * 2.5, deltaY: 1.5 + rng() * 1.0 });
      segs.push({ kind: 'straight', length: 16 + rng() * 8, deltaY: -(9.5 + rng() * 4.0) });
    } else {
      // Rocket Launch Sprint: early turbo boost straight into a long fast downhill slope
      segs.push({
        kind: 'straight',
        length: 8.0,
        deltaY: -2.2,
        booster: { targetSpeed: 24.0 + rng() * 3.5, power: 96 },
      });
      segs.push({ kind: 'straight', length: 26 + rng() * 12, deltaY: -(13.5 + rng() * 6.5) });
    }

    if (loopBudget > 0) {
      const loopR = 4.3 + rng() * 0.7;
      for (let l = 0; l < loopBudget; l++) {
        segs.push({
          kind: 'straight',
          length: 7.5,
          deltaY: 0,
          booster: { targetSpeed: 27.5 + rng() * 2.0, power: 100 },
        });
        segs.push({ kind: 'loop', radius: Math.max(4.1, loopR - l * 0.2), lateralShift: 3.6 });
        bjLoops++;
      }
      segs.push({ kind: 'straight', length: 13 + rng() * 7, deltaY: -(5.5 + rng() * 3.5) });
    } else if (rng() < 0.34) {
      // Occasional fast straight gap hop on non-loop runs for fresh visual variety
      segs.push({
        kind: 'straight',
        length: 7.5,
        deltaY: -0.8,
        booster: { targetSpeed: 22.0 + rng() * 2.5, power: 88 },
      });
      segs.push({
        kind: 'jump',
        rampLength: 4.8 + rng() * 1.0,
        rampRise: 0.75 + rng() * 0.45,
        gapLength: 5.5 + rng() * 2.2,
        landingLength: 10.5 + rng() * 2.5,
        landingDrop: 3.8 + rng() * 1.6,
      });
    }

    // Varied ocean launch kicker ramp (low fast skim, classic ski jump, or towering sky launch!)
    const jumpStyleRoll = rng();
    const kickerLength = jumpStyleRoll < 0.33 ? 6.5 : jumpStyleRoll < 0.7 ? 7.8 : 8.8;
    const kickerRise =
      jumpStyleRoll < 0.33
        ? 1.1 + rng() * 0.4
        : jumpStyleRoll < 0.7
          ? 1.7 + rng() * 0.55
          : 2.3 + rng() * 0.65;
    const finishLipY =
      jumpStyleRoll < 0.33
        ? 4.6 + rng() * 1.2
        : jumpStyleRoll < 0.7
          ? 6.4 + rng() * 1.8
          : 8.5 + rng() * 2.0;

    segs.push({
      kind: 'straight',
      length: 10.0 + rng() * 4.0,
      deltaY: -2.0,
      booster: { targetSpeed: 22.5 + rng() * 4.0, power: 92 },
    });
    segs.push({
      kind: 'kicker',
      length: kickerLength,
      rise: kickerRise,
    });

    const bjAdj = BASE_JUMP_ADJECTIVES[Math.abs(options.seed) % BASE_JUMP_ADJECTIVES.length];
    const baseName =
      options.name ?? (bjLoops > 0 ? `${bjAdj} Loop Jump` : `${bjAdj} Base Jump`);

    return buildCourseFromSegments({
      id: options.id ?? `seed-${options.seed}-base-jump-${lanes}L`,
      name: baseName,
      subtitle:
        options.subtitle ??
        `Fast straight ocean base jump · ${bjLoops > 0 ? `${bjLoops} ${bjLoops === 1 ? 'loop' : 'loops'} & ` : ''}big splashdown`,
      difficulty: options.difficulty ?? (bjLoops > 0 ? 'Intermediate' : 'Beginner'),
      parTimeSec: bjLoops > 0 ? 7.5 : 5.5,
      startPos: v3(0, 0, 0),
      startYawDeg: 0,
      segments: segs,
      trackLanes: lanes,
      startGateS,
      finishLipY,
      seed: options.seed,
      isProcedural: true,
    });
  }

  const customLoopBudget =
    customCfg.loops <= 0
      ? 0
      : Math.max(
          1,
          Math.min(
            8,
            Math.round((customCfg.loops / 10) * Math.max(2, customCfg.lengthMeters / 85)),
          ),
        );

  const seedLoopAppetite =
    style === 'custom'
      ? customLoopBudget
      : style === 'show-jumping'
        ? 0
        : style === 'jumps-slopes'
          ? rng() < 0.65
            ? 0
            : 1 + Math.floor(rng() * 2)
          : style === 'grand-flow'
            ? rng() < 0.55
              ? 0
              : 1 + Math.floor(rng() * 2)
            : style === 'stunt-park'
              ? 2 + Math.floor(rng() * 3)
              : rng() < 0.35
                ? 0
                : rng() < 0.6
                  ? 1
                  : rng() < 0.85
                    ? 2 + Math.floor(rng() * 2)
                    : 4;

  const targetLoopBudget = exactLoopTarget !== null ? exactLoopTarget : seedLoopAppetite;
  let loopsPlaced = 0;

  const segments: SegmentDef[] = [];
  let estLength = 0;
  let yawDeg = 0;
  let lastFeature: FeatureKind | null = null;

  const pushSeg = (seg: SegmentDef) => {
    segments.push(seg);
    if (seg.kind === 'straight') {
      estLength += Math.hypot(seg.length, seg.deltaY ?? 0);
    } else if (seg.kind === 'turn') {
      const arc = (seg.radius * (Math.abs(seg.angleDeg) * Math.PI)) / 180;
      estLength += Math.hypot(arc, seg.deltaY ?? 0);
      yawDeg += seg.angleDeg;
    } else if (seg.kind === 'loop') {
      estLength += Math.PI * 2 * seg.radius;
    } else if (seg.kind === 'kicker') {
      estLength += Math.hypot(seg.length, seg.rise);
    } else if (seg.kind === 'jump') {
      estLength += seg.rampLength + seg.gapLength + seg.landingLength;
    }
  };

  // === 1. SPACIOUS LAUNCH PAD (fits 1..12 cars across 1..10 lanes) + RANDOMIZED OPENING DROP ===
  const launchPadLength = lanes === 1 ? 22.0 : 13.0;
  const startGateS = lanes === 1 ? 21.2 : 12.6;
  pushSeg({ kind: 'straight', length: launchPadLength, deltaY: lanes === 1 ? -1.8 : -1.1 });

  if (style === 'custom') {
    // Honor Custom sliders right from the opening drop (never inject turns/hills if user set them to 0!)
    const canOpenTurn = customCfg.turns > 0 || customCfg.helixes > 0;
    const canOpenHill = customCfg.hills > 0;
    const openRoll = rng();
    if (canOpenTurn && openRoll < 0.34) {
      const dir = rng() < 0.5 ? 1 : -1;
      pushSeg({ kind: 'straight', length: 9 + rng() * 5, deltaY: -3.4 });
      pushSeg({
        kind: 'turn',
        radius: 20 + rng() * 10,
        angleDeg: dir * (38 + Math.round(rng() * 38)),
        deltaY: -(5.2 + rng() * 3.2),
        bankDeg: 25 + Math.round(rng() * 10),
      });
    } else if (canOpenHill && openRoll < 0.6) {
      pushSeg({ kind: 'straight', length: 12, deltaY: -5.2 });
      pushSeg({ kind: 'straight', length: 10, deltaY: 1.4 });
      pushSeg({ kind: 'straight', length: 15, deltaY: -6.2 });
    } else {
      const steepBoost = customCfg.slopes >= 6 ? 1.25 : 0.9;
      pushSeg({
        kind: 'straight',
        length: 16 + rng() * 10,
        deltaY: -(6.5 + rng() * 4.5) * steepBoost,
      });
    }
  } else {
    const openStyle = rng();
    if (openStyle < 0.38) {
      pushSeg({ kind: 'straight', length: 18 + rng() * 14, deltaY: -(7.5 + rng() * 5.0) });
    } else if (openStyle < 0.72) {
      const dir = rng() < 0.5 ? 1 : -1;
      pushSeg({ kind: 'straight', length: 10 + rng() * 6, deltaY: -3.5 });
      pushSeg({
        kind: 'turn',
        radius: 20 + rng() * 10,
        angleDeg: dir * (40 + Math.round(rng() * 40)),
        deltaY: -(5.5 + rng() * 3.5),
        bankDeg: 26 + Math.round(rng() * 10),
      });
    } else {
      pushSeg({ kind: 'straight', length: 12, deltaY: -5.2 });
      pushSeg({ kind: 'straight', length: 10, deltaY: 1.4 });
      pushSeg({ kind: 'straight', length: 16, deltaY: -6.8 });
    }
  }

  const targetLength =
    style === 'custom'
      ? Math.max(75, customCfg.lengthMeters - 30)
      : Math.max(330 + rng() * 190, targetLoopBudget * 75 + 240);

  let guardSteps = 0;
  const maxSteps = style === 'custom' ? 36 : 28;
  while (estLength < targetLength && guardSteps < maxSteps) {
    guardSteps++;

    const remainingLength = Math.max(1, targetLength - estLength);
    const loopsRemaining = Math.max(0, targetLoopBudget - loopsPlaced);

    let wPlunge = 1.3;
    let wStraight = 1.4;
    let wHills = 1.3;
    let wShowJump = 0.0;
    let wJump = 1.35;
    let wTurn = 1.5;
    let wChicane = 1.0;
    let wHelix = 0.65;
    let wBooster = 0.85;
    let wLoop = loopsRemaining > 0 ? 1.15 : 0;

    if (style === 'custom') {
      wPlunge = customCfg.slopes;
      wStraight = customCfg.straights;
      wHills = customCfg.hills;
      wJump = customCfg.jumps * 0.65;
      wShowJump = customCfg.jumps * 0.35;
      wTurn = customCfg.turns * 0.72;
      wChicane = customCfg.turns * 0.48;
      wHelix = customCfg.helixes * 0.75;
      wBooster = customCfg.boosters * 0.85;
      wLoop = loopsRemaining > 0 && customCfg.loops > 0 ? customCfg.loops * 0.95 : 0;

      // Graceful fallback when every element slider is 0 -> smooth straight slope
      const totalCustomWeight =
        wPlunge + wStraight + wHills + wJump + wShowJump + wTurn + wChicane + wHelix + wBooster + wLoop;
      if (totalCustomWeight <= 0) {
        wStraight = 1.0;
      }
    } else if (style === 'show-jumping') {
      wShowJump = 4.6;
      wHills = 1.8;
      wPlunge = 1.2;
      wJump = 0.0;
      wStraight = 0.5;
      wTurn = 1.1;
      wChicane = 0.4;
      wHelix = 0.0;
      wBooster = 0.4;
      wLoop = loopsRemaining > 0 ? 1.4 : 0;
    } else if (style === 'jumps-slopes') {
      wJump = 2.4;
      wShowJump = 0.7;
      wHills = 2.1;
      wPlunge = 1.8;
      wHelix = 0.4;
    } else if (style === 'grand-flow') {
      wStraight = 2.2;
      wTurn = 2.2;
      wChicane = 1.8;
      wHelix = 1.5;
      wJump = 0.9;
    } else if (style === 'stunt-park') {
      wJump = 2.0;
      wBooster = 1.5;
      wLoop = loopsRemaining > 0 ? 2.1 : 0;
    }

    if (
      (exactLoopTarget !== null || (style === 'custom' && customCfg.loops >= 4)) &&
      loopsRemaining > 0 &&
      remainingLength < loopsRemaining * 70 + 60
    ) {
      wLoop = Math.max(wLoop, 8.0);
    }

    if (lastFeature === 'descending-helix') wHelix *= 0.15;
    if (lastFeature === 'booster-straight') wBooster *= 0.1;
    if (lastFeature === 's-chicane') wChicane *= 0.35;
    if (lastFeature === 'sweeping-turn') wTurn *= 0.55;

    const chosen = pickWeighted<FeatureKind>(
      [
        { item: 'steep-plunge', weight: wPlunge },
        { item: 'long-straight', weight: wStraight },
        { item: 'camelback-hills', weight: wHills },
        { item: 'show-jump-series', weight: wShowJump },
        { item: 'jump-combo', weight: wJump },
        { item: 'sweeping-turn', weight: wTurn },
        { item: 's-chicane', weight: wChicane },
        { item: 'descending-helix', weight: wHelix },
        { item: 'loop-combo', weight: wLoop },
        { item: 'booster-straight', weight: wBooster },
      ],
      rng,
    );

    if (chosen === 'steep-plunge') {
      pushSeg({
        kind: 'straight',
        length: 16 + rng() * 14,
        deltaY: -(6.8 + rng() * 6.0),
      });
      if (rng() < 0.35) {
        pushSeg({ kind: 'straight', length: 12 + rng() * 10, deltaY: -(1.5 + rng() * 2.0) });
      }
    } else if (chosen === 'long-straight') {
      const streak = rng() < 0.35 ? 2 : 1;
      for (let k = 0; k < streak; k++) {
        pushSeg({
          kind: 'straight',
          length: 16 + rng() * 18,
          deltaY: -(2.0 + rng() * 3.8),
        });
      }
    } else if (chosen === 'camelback-hills') {
      const hills = style === 'show-jumping' ? 2 + Math.floor(rng() * 2) : 2 + Math.floor(rng() * 3);
      for (let h = 0; h < hills; h++) {
        if (style === 'show-jumping') {
          // Calibrated flow hills: smooth climb into a long, generous downslope catch ramp so airborne crests land directly on the downslope!
          pushSeg({ kind: 'straight', length: 10.5 + rng() * 3.0, deltaY: 2.0 + rng() * 1.1 });
          pushSeg({ kind: 'straight', length: 15.0 + rng() * 4.0, deltaY: -(5.6 + rng() * 2.2) });
        } else {
          pushSeg({ kind: 'straight', length: 9 + rng() * 5, deltaY: -(3.6 + rng() * 2.6) });
          pushSeg({ kind: 'straight', length: 8 + rng() * 5, deltaY: 1.4 + rng() * 1.4 });
        }
      }
      pushSeg({ kind: 'straight', length: 13 + rng() * 7, deltaY: -(4.8 + rng() * 2.5) });
    } else if (chosen === 'show-jump-series') {
      // Engineered ski-jump / Trackmania-style downslope landings: cars launch cleanly and touch down directly onto a long descending catch slope!
      const streak = 2 + (rng() < 0.45 ? 1 : 0);
      for (let j = 0; j < streak; j++) {
        pushSeg({
          kind: 'straight',
          length: 8.5,
          deltaY: -0.9,
          booster: { targetSpeed: 21.5 + rng() * 2.5, power: 90 },
        });
        const rampLength = 5.4 + rng() * 1.1;
        const rampRise = 0.95 + rng() * 0.45;
        const gapLength = 6.8 + rng() * 2.2;
        const landingLength = 14.2 + rng() * 2.6;
        const landingDrop = 4.6 + rng() * 1.6;
        pushSeg({
          kind: 'jump',
          rampLength,
          rampRise,
          gapLength,
          landingLength,
          landingDrop,
        });
        pushSeg({
          kind: 'straight',
          length: 9.0 + rng() * 4.0,
          deltaY: -(2.4 + rng() * 1.4),
        });
      }
    } else if (chosen === 'jump-combo') {
      const streakRoll = rng();
      const jumpStreak = streakRoll < 0.52 ? 1 : streakRoll < 0.84 ? 2 : 3;

      for (let j = 0; j < jumpStreak; j++) {
        const useBooster = j === 0 ? rng() < 0.58 : rng() < 0.45;
        if (useBooster) {
          pushSeg({
            kind: 'straight',
            length: 7.5,
            deltaY: -0.6,
            booster: { targetSpeed: 20.5 + rng() * 4.5, power: 82 },
          });
        } else {
          pushSeg({ kind: 'straight', length: 12 + rng() * 6, deltaY: -(4.8 + rng() * 2.4) });
        }

        const rampLength = 4.6 + rng() * 1.8;
        const rampRise = 0.62 + rng() * 0.78;
        const gapLength = 5.2 + rng() * 4.2;
        const landingDrop = 2.8 + rng() * 2.6;
        pushSeg({
          kind: 'jump',
          rampLength,
          rampRise,
          gapLength,
          landingLength: 8.5 + rng() * 3.0,
          landingDrop,
        });

        pushSeg({
          kind: 'straight',
          length: j < jumpStreak - 1 ? 8 + rng() * 5 : 10 + rng() * 8,
          deltaY: -(2.2 + rng() * 2.0),
        });
      }
    } else if (chosen === 'sweeping-turn') {
      let dir = rng() < 0.5 ? 1 : -1;
      if (yawDeg > 115) dir = -1;
      else if (yawDeg < -115) dir = 1;
      const angle = 35 + Math.round(rng() * 75);
      const radius = 18 + rng() * 16;
      const drop = -(3.8 + (angle / 90) * 5.2 + rng() * 2.0);
      pushSeg({
        kind: 'turn',
        radius,
        angleDeg: dir * angle,
        deltaY: drop,
        bankDeg: 22 + Math.round(rng() * 16),
      });
    } else if (chosen === 's-chicane') {
      let dir = rng() < 0.5 ? 1 : -1;
      const bends = rng() < 0.4 ? 3 : 2;
      for (let b = 0; b < bends; b++) {
        const ang = 32 + Math.round(rng() * 32);
        pushSeg({
          kind: 'turn',
          radius: 17 + rng() * 9,
          angleDeg: dir * ang,
          deltaY: -(3.2 + rng() * 2.2),
          bankDeg: 24 + Math.round(rng() * 10),
        });
        if (rng() < 0.45) {
          pushSeg({ kind: 'straight', length: 6 + rng() * 6, deltaY: -1.6 });
        }
        dir = -dir;
      }
    } else if (chosen === 'descending-helix') {
      const dir = rng() < 0.5 ? 1 : -1;
      const ang = 210 + Math.round(rng() * 110);
      const radius = 19 + rng() * 8;
      pushSeg({
        kind: 'turn',
        radius,
        angleDeg: dir * ang,
        deltaY: -(15.5 + rng() * 7.5),
        bankDeg: 34 + Math.round(rng() * 6),
      });
      pushSeg({ kind: 'straight', length: 12 + rng() * 8, deltaY: -3.2 });
    } else if (chosen === 'loop-combo' && loopsRemaining > 0) {
      const maxChain = Math.min(loopsRemaining, 3);
      let chainCount = 1;
      if (maxChain >= 2) {
        const r = rng();
        if (maxChain >= 3 && r < 0.22) chainCount = 3;
        else if (r < 0.52) chainCount = 2;
      }

      const loopR = 4.4 + rng() * 0.9;
      for (let l = 0; l < chainCount; l++) {
        const rHere = Math.max(4.2, loopR - l * 0.2);
        const boostTarget = 26.8 + (rHere - 4.4) * 2.2;
        pushSeg({
          kind: 'straight',
          length: 7.5,
          deltaY: 0,
          booster: { targetSpeed: boostTarget, power: 100 },
        });
        pushSeg({ kind: 'loop', radius: rHere, lateralShift: 3.6 });
        loopsPlaced++;
      }
      pushSeg({ kind: 'straight', length: 11 + rng() * 9, deltaY: -(2.8 + rng() * 2.4) });
    } else if (chosen === 'booster-straight') {
      pushSeg({
        kind: 'straight',
        length: 8.0,
        deltaY: -0.5,
        booster: { targetSpeed: 23.0 + rng() * 4.0, power: 88 },
      });
      pushSeg({ kind: 'straight', length: 12 + rng() * 10, deltaY: -(2.5 + rng() * 2.5) });
    }

    lastFeature = chosen;
  }

  while (exactLoopTarget !== null && loopsPlaced < exactLoopTarget) {
    const rHere = 4.6 + rng() * 0.5;
    pushSeg({
      kind: 'straight',
      length: 7.5,
      deltaY: 0,
      booster: { targetSpeed: 27.5, power: 100 },
    });
    pushSeg({ kind: 'loop', radius: rHere, lateralShift: 3.6 });
    loopsPlaced++;
    pushSeg({ kind: 'straight', length: 11.0, deltaY: -3.0 });
  }

  // === 3. FINAL DOWNHILL APPROACH & OPEN-OCEAN CHUTE OR SKY KICKER ===
  let finishLipY = OCEAN_CHUTE_LIP_Y;
  if (style === 'custom' && customCfg.oceanJump > 0) {
    const t = customCfg.oceanJump / 10;
    pushSeg({
      kind: 'straight',
      length: 11.0,
      deltaY: -2.4,
      booster:
        customCfg.boosters > 0 || customCfg.oceanJump >= 3
          ? { targetSpeed: 20.5 + t * 5.0, power: 86 }
          : undefined,
    });
    pushSeg({
      kind: 'kicker',
      length: 6.2 + t * 2.8,
      rise: 0.75 + t * 2.1,
    });
    finishLipY = OCEAN_CHUTE_LIP_Y + 0.8 + t * 5.8;
  } else {
    pushSeg({
      kind: 'straight',
      length: 12.0,
      deltaY: -3.2,
      booster:
        style === 'custom' && customCfg.boosters === 0
          ? undefined
          : { targetSpeed: 18.5, power: 72 },
    });
    pushSeg({ kind: 'straight', length: 10.0, deltaY: -2.4 });
  }

  // Place mid-straight & mid-hill speed burst gates (skip in Custom mode when user explicitly set Boosters to 0)
  if (!(style === 'custom' && customCfg.boosters === 0)) {
    injectMidSegmentBoosters(segments, 1);
  }

  const adj = NAME_ADJECTIVES[Math.abs(options.seed) % NAME_ADJECTIVES.length];
  const noun = NAME_NOUNS[Math.abs(Math.floor(options.seed / 7)) % NAME_NOUNS.length];
  const baseName = options.name ?? (style === 'custom' ? `Custom ${adj} ${noun}` : `${adj} ${noun}`);
  const estPar = Number((estLength / 15.5).toFixed(1));

  return buildCourseFromSegments({
    id: options.id ?? `seed-${options.seed}-${style}-${lanes}L`,
    name: baseName,
    subtitle:
      options.subtitle ??
      `Unscripted ocean coaster · ${loopsPlaced} ${loopsPlaced === 1 ? 'loop' : 'loops'} & ocean plunge`,
    difficulty:
      options.difficulty ?? (loopsPlaced >= 3 ? 'Pro' : loopsPlaced >= 1 ? 'Intermediate' : 'Beginner'),
    parTimeSec: estPar,
    startPos: v3(0, 0, 0),
    startYawDeg: 0,
    segments,
    trackLanes: lanes,
    startGateS,
    finishLipY,
    seed: options.seed,
    isProcedural: true,
  });
}

/**
 * Endless On-The-Fly Streaming Demo Track Course (NO water, NO finish line!)
 * Designed for the interactive Physics Lab so cars drive forever across randomly streamed
 * hills, jumps, banked sweeps, boosters, and occasional loops while the user tweaks physics live!
 */
export function createEndlessDemoCourse(
  seed: number,
  style: TrackStyle = 'anything',
  trackLanes = 2,
  customTrack?: CustomTrackConfig,
): TrackCourse {
  const lanes = clampTrackLanes(trackLanes);
  const halfWidth = trackHalfWidthForLanes(lanes);
  const launchPadLength = lanes === 1 ? 22.0 : 13.0;
  const startGateS = lanes === 1 ? 21.2 : 12.6;
  const rngBox = { s: seed >>> 0 };
  const samples: TrackSample[] = [];
  const boosters: BoosterPlacement[] = [];
  const loops: LoopPlacement[] = [];
  const cursor: BuilderCursor = {
    pos: v3(0, 26, 0),
    yaw: 0,
    s: 0,
    segmentIndex: 0,
  };

  // Opening spacious launch pad + booster plunge so demo pack gets straight into action!
  const openingSegs: SegmentDef[] = [
    { kind: 'straight', length: launchPadLength, deltaY: lanes === 1 ? -1.7 : -1.0 },
    { kind: 'straight', length: 18.0, deltaY: -6.5 },
    { kind: 'straight', length: 10.0, deltaY: -1.5, booster: { targetSpeed: 21.5, power: 84 } },
  ];
  const jumpCount = appendSegmentsToArrays(cursor, openingSegs, samples, boosters, loops, halfWidth);
  recomputeCurvatures(samples, 0);

  const initialChunk: TrackChunkSlice = {
    id: 0,
    sStart: 0,
    sEnd: cursor.s,
    sampleStartIndex: 0,
    sampleEndIndex: samples.length - 1,
    boosterStartIndex: 0,
    boosterEndIndex: boosters.length,
    loopStartIndex: 0,
    loopEndIndex: loops.length,
  };

  const effectiveStyle: TrackStyle = style === 'endless-no-finish' ? 'anything' : style;
  const course: TrackCourse = {
    id: `demo-endless-${seed}-${lanes}L`,
    name: 'Endless Sky Coaster',
    subtitle: 'Infinite on-the-fly coaster with no water and no finish line',
    difficulty: 'Intermediate',
    parTimeSec: 0,
    totalLength: cursor.s,
    trackHalfWidth: halfWidth,
    trackLanes: lanes,
    startGateS,
    samples,
    boosters,
    loops,
    checkpoints: [],
    startElevation: 26,
    loopCount: loops.length,
    jumpCount,
    splashZone: { center: v3(0, -100, 0), radius: 1, waterLevel: -100, entryForward: v3(1, 0, 0) },
    isEndlessDemo: true,
    streamCursor: {
      pos: { ...cursor.pos },
      yaw: cursor.yaw,
      s: cursor.s,
      segmentIndex: cursor.segmentIndex,
      rngState: rngBox.s,
      chunkId: 1,
      style: effectiveStyle,
      lastFeature: null,
      customTrack: customTrack ? { ...customTrack } : undefined,
    },
    chunks: [initialChunk],
    seed,
    isProcedural: true,
  };

  // Pre-stream 3 generous chunks (~450m) ahead immediately!
  appendEndlessDemoChunk(course);
  appendEndlessDemoChunk(course);
  appendEndlessDemoChunk(course);

  return course;
}

/**
 * Generates & appends one fresh ~140-185m chunk onto an Endless Demo Track on the fly!
 * Balances elevation gracefully between Y = 12..48 with powered climbs and exciting drops so it runs forever!
 */
export function appendEndlessDemoChunk(course: TrackCourse): TrackChunkSlice | null {
  if (!course.isEndlessDemo || !course.streamCursor || !course.chunks) return null;

  const sc = course.streamCursor;
  const rngBox = { s: sc.rngState };
  const rng = () => nextRng(rngBox);
  const rawStyle = (sc.style as TrackStyle) || 'anything';
  const style: TrackStyle = rawStyle === 'endless-no-finish' ? 'anything' : rawStyle;

  const sampleStartIndex = Math.max(0, course.samples.length - 1);
  const sStart = course.samples[sampleStartIndex]?.s ?? sc.s;
  const boosterStartIndex = course.boosters.length;
  const loopStartIndex = course.loops.length;

  const segments: SegmentDef[] = [];
  let estLen = 0;
  let simY = sc.pos.y;
  let yawDeg = (sc.yaw * 180) / Math.PI;
  let lastFeature = sc.lastFeature as FeatureKind | null;

  const pushSeg = (seg: SegmentDef) => {
    segments.push(seg);
    if (seg.kind === 'straight') {
      estLen += Math.hypot(seg.length, seg.deltaY ?? 0);
      simY += seg.deltaY ?? 0;
    } else if (seg.kind === 'turn') {
      const arc = (seg.radius * (Math.abs(seg.angleDeg) * Math.PI)) / 180;
      estLen += Math.hypot(arc, seg.deltaY ?? 0);
      simY += seg.deltaY ?? 0;
      yawDeg += seg.angleDeg;
    } else if (seg.kind === 'loop') {
      estLen += Math.PI * 2 * seg.radius;
    } else if (seg.kind === 'jump') {
      estLen += seg.rampLength + seg.gapLength + seg.landingLength;
      simY += seg.rampRise - seg.landingDrop;
    }
  };

  // Gently keep altitude inside a clean endless sky band [14..46]
  if (simY < 16) {
    pushSeg({
      kind: 'straight',
      length: 9.0,
      deltaY: 0.4,
      booster: { targetSpeed: 24.5, power: 95 },
    });
    pushSeg({
      kind: 'straight',
      length: 22.0,
      deltaY: 11.5 + rng() * 5.0,
    });
    pushSeg({ kind: 'straight', length: 10.0, deltaY: -1.5 });
  } else if (simY > 46) {
    pushSeg({ kind: 'straight', length: 20.0, deltaY: -(10.0 + rng() * 4.5) });
  }

  const targetChunkLen = 145 + rng() * 45;
  let guard = 0;

  while (estLen < targetChunkLen && guard < 8) {
    guard++;

    let wPlunge = simY > 24 ? 1.3 : 0.45;
    let wStraight = 1.25;
    let wHills = 1.45;
    let wShowJump = 0.0;
    let wJump = 1.7;
    let wTurn = 1.5;
    let wChicane = 1.1;
    let wBooster = 0.95;
    let wLoop = 0.85;

    if (style === 'custom') {
      const cfg = sc.customTrack ?? FALLBACK_CUSTOM_TRACK;
      wPlunge = simY > 22 ? cfg.slopes : cfg.slopes * 0.45;
      wStraight = cfg.straights;
      wHills = cfg.hills;
      wJump = cfg.jumps * 0.65;
      wShowJump = cfg.jumps * 0.35;
      wTurn = cfg.turns * 0.72 + cfg.helixes * 0.4;
      wChicane = cfg.turns * 0.48;
      wBooster = cfg.boosters * 0.85;
      wLoop = cfg.loops * 0.85;
      if (wPlunge + wStraight + wHills + wJump + wShowJump + wTurn + wChicane + wBooster + wLoop <= 0) {
        wStraight = 1.0;
      }
    } else if (style === 'base-jump') {
      wPlunge = simY > 22 ? 3.2 : 1.0;
      wStraight = 2.0;
      wHills = 0.8;
      wJump = 2.2;
      wShowJump = 1.4;
      wTurn = 0.0;
      wChicane = 0.0;
      wBooster = 1.6;
      wLoop = 0.9;
    } else if (style === 'show-jumping') {
      wShowJump = 4.8;
      wHills = 2.0;
      wJump = 0.0;
      wTurn = 1.1;
      wChicane = 0.35;
      wLoop = 0.0;
      wPlunge = simY > 28 ? 1.0 : 0.25;
      wBooster = 0.4;
    } else if (style === 'jumps-slopes') {
      wJump = 2.6;
      wShowJump = 0.8;
      wHills = 2.2;
      wLoop = 0.3;
    } else if (style === 'grand-flow') {
      wStraight = 2.1;
      wTurn = 2.3;
      wChicane = 1.9;
      wLoop = 0.35;
    } else if (style === 'stunt-park') {
      wJump = 2.1;
      wLoop = 1.9;
      wBooster = 1.4;
    }

    if (lastFeature === 'loop-combo') wLoop *= 0.2;
    if (lastFeature === 'booster-straight') wBooster *= 0.15;
    if (lastFeature === 'sweeping-turn') wTurn *= 0.55;

    const chosen = pickWeighted<FeatureKind>(
      [
        { item: 'steep-plunge', weight: wPlunge },
        { item: 'long-straight', weight: wStraight },
        { item: 'camelback-hills', weight: wHills },
        { item: 'show-jump-series', weight: wShowJump },
        { item: 'jump-combo', weight: wJump },
        { item: 'sweeping-turn', weight: wTurn },
        { item: 's-chicane', weight: wChicane },
        { item: 'loop-combo', weight: wLoop },
        { item: 'booster-straight', weight: wBooster },
      ],
      rng,
    );

    if (chosen === 'steep-plunge') {
      pushSeg({ kind: 'straight', length: 18 + rng() * 12, deltaY: -(6.5 + rng() * 4.5) });
    } else if (chosen === 'long-straight') {
      pushSeg({
        kind: 'straight',
        length: 18 + rng() * 14,
        deltaY: simY < 20 ? 1.5 : -(2.2 + rng() * 2.5),
      });
    } else if (chosen === 'camelback-hills') {
      const hills = 2 + Math.floor(rng() * 2);
      for (let h = 0; h < hills; h++) {
        if (style === 'show-jumping') {
          pushSeg({ kind: 'straight', length: 10.5 + rng() * 2.5, deltaY: 2.2 + rng() * 1.1 });
          pushSeg({ kind: 'straight', length: 14.5 + rng() * 3.5, deltaY: -(4.8 + rng() * 1.8) });
        } else {
          pushSeg({ kind: 'straight', length: 9 + rng() * 4, deltaY: -(3.2 + rng() * 2.0) });
          pushSeg({ kind: 'straight', length: 9 + rng() * 4, deltaY: 2.0 + rng() * 1.6 });
        }
      }
      pushSeg({ kind: 'straight', length: 12, deltaY: -3.2 });
    } else if (chosen === 'show-jump-series') {
      const jumpStreak = rng() < 0.55 ? 2 : 1;
      for (let j = 0; j < jumpStreak; j++) {
        if (simY < 18) {
          pushSeg({
            kind: 'straight',
            length: 9.0,
            deltaY: 0.4,
            booster: { targetSpeed: 24.5, power: 95 },
          });
          pushSeg({ kind: 'straight', length: 16.0, deltaY: 7.5 });
        }
        pushSeg({
          kind: 'straight',
          length: 8.5,
          deltaY: -0.6,
          booster: { targetSpeed: 21.8 + rng() * 2.2, power: 90 },
        });
        pushSeg({
          kind: 'jump',
          rampLength: 5.5 + rng() * 1.0,
          rampRise: 0.95 + rng() * 0.45,
          gapLength: 6.8 + rng() * 2.0,
          landingLength: 14.2 + rng() * 2.2,
          landingDrop: 4.6 + rng() * 1.4,
        });
        pushSeg({ kind: 'straight', length: 10.0 + rng() * 3.5, deltaY: -2.0 });
      }
    } else if (chosen === 'jump-combo') {
      const jumpStreak = rng() < 0.65 ? 1 : 2;
      for (let j = 0; j < jumpStreak; j++) {
        pushSeg({
          kind: 'straight',
          length: 7.5,
          deltaY: -0.4,
          booster: { targetSpeed: 21.0 + rng() * 3.8, power: 86 },
        });
        pushSeg({
          kind: 'jump',
          rampLength: 4.8 + rng() * 1.4,
          rampRise: 0.72 + rng() * 0.65,
          gapLength: 5.5 + rng() * 3.8,
          landingLength: 9.0 + rng() * 2.5,
          landingDrop: 2.6 + rng() * 2.2,
        });
        pushSeg({ kind: 'straight', length: 10 + rng() * 5, deltaY: -1.8 });
      }
    } else if (chosen === 'sweeping-turn') {
      // Keep overall heading gently meandering forward without looping back into itself!
      let dir = rng() < 0.5 ? 1 : -1;
      if (yawDeg > 75) dir = -1;
      else if (yawDeg < -75) dir = 1;
      const angle = 35 + Math.round(rng() * 55);
      const radius = 19 + rng() * 14;
      pushSeg({
        kind: 'turn',
        radius,
        angleDeg: dir * angle,
        deltaY: simY < 20 ? 0.5 : -(3.2 + rng() * 3.0),
        bankDeg: 24 + Math.round(rng() * 14),
      });
    } else if (chosen === 's-chicane') {
      let dir = rng() < 0.5 ? 1 : -1;
      for (let b = 0; b < 2; b++) {
        pushSeg({
          kind: 'turn',
          radius: 18 + rng() * 8,
          angleDeg: dir * (34 + Math.round(rng() * 28)),
          deltaY: -(2.4 + rng() * 1.8),
          bankDeg: 24 + Math.round(rng() * 10),
        });
        dir = -dir;
      }
    } else if (chosen === 'loop-combo') {
      const rHere = 4.4 + rng() * 0.6;
      pushSeg({
        kind: 'straight',
        length: 7.5,
        deltaY: 0,
        booster: { targetSpeed: 27.2, power: 100 },
      });
      pushSeg({ kind: 'loop', radius: rHere, lateralShift: 3.6 });
      pushSeg({ kind: 'straight', length: 12.0, deltaY: -2.2 });
    } else {
      pushSeg({
        kind: 'straight',
        length: 8.0,
        deltaY: -0.4,
        booster: { targetSpeed: 23.5 + rng() * 3.5, power: 90 },
      });
      pushSeg({ kind: 'straight', length: 14.0, deltaY: -2.0 });
    }

    lastFeature = chosen;
  }

  // Automatically place mid-straight & mid-hill speed burst gates across streamed endless chunks too!
  injectMidSegmentBoosters(segments, 0);

  const cursor: BuilderCursor = {
    pos: { ...sc.pos },
    yaw: sc.yaw,
    s: sc.s,
    segmentIndex: sc.segmentIndex,
  };

  const jumpsAdded = appendSegmentsToArrays(
    cursor,
    segments,
    course.samples,
    course.boosters,
    course.loops,
    course.trackHalfWidth,
  );
  recomputeCurvatures(course.samples, Math.max(0, sampleStartIndex - 2));

  sc.pos = { ...cursor.pos };
  sc.yaw = cursor.yaw;
  sc.s = cursor.s;
  sc.segmentIndex = cursor.segmentIndex;
  sc.rngState = rngBox.s;
  sc.lastFeature = lastFeature;

  const chunk: TrackChunkSlice = {
    id: sc.chunkId++,
    sStart,
    sEnd: cursor.s,
    sampleStartIndex,
    sampleEndIndex: course.samples.length - 1,
    boosterStartIndex,
    boosterEndIndex: course.boosters.length,
    loopStartIndex,
    loopEndIndex: course.loops.length,
  };

  course.chunks.push(chunk);
  course.totalLength = cursor.s;
  course.loopCount = course.loops.length;
  course.jumpCount += jumpsAdded;

  return chunk;
}

export interface CoursePresetMeta {
  id: TrackStyle;
  name: string;
  subtitle: string;
  badge: string;
}

export const COURSE_PRESETS: CoursePresetMeta[] = [
  {
    id: 'anything',
    name: 'Anything Goes',
    subtitle: 'Pure unscripted seed — loops, jumps, slopes, straights & helixes in any order',
    badge: 'Pure Seed',
  },
  {
    id: 'show-jumping',
    name: 'Show-Jumping',
    subtitle: 'Engineered ski-jump downslopes & flowing hills for silky wheel-first landings',
    badge: 'Slope Jumps',
  },
  {
    id: 'jumps-slopes',
    name: 'Jumps & Hills',
    subtitle: 'Big sky jumps, rolling camelback slopes, long chutes & surprise combos',
    badge: 'Air & Flow',
  },
  {
    id: 'grand-flow',
    name: 'Alpine Flow',
    subtitle: 'Long sweeping downhill straights, banked S-curves & grand spirals',
    badge: 'Scenic',
  },
  {
    id: 'stunt-park',
    name: 'Stunt & Loops',
    subtitle: 'Higher chance of multi-loop streaks, boosters & dramatic sky jumps',
    badge: 'Stunts',
  },
  {
    id: 'base-jump',
    name: 'Base Jump',
    subtitle: 'Fast straight downhill plunge with occasional loop & soaring ocean splash',
    badge: 'Ocean Plunge',
  },
  {
    id: 'custom',
    name: 'Custom Mix',
    subtitle: 'Dial sliders for slopes, straights, hills, jumps, loops, curves & launch ramp',
    badge: 'Sliders',
  },
  {
    id: 'endless-no-finish',
    name: 'Endless Track',
    subtitle: 'Infinite sky coaster generated on the fly with no water and no finish line',
    badge: 'No Finish',
  },
];

export const TRACK_COURSES: TrackCourse[] = [
  generateProceduralCourse({ seed: 104729, style: 'anything', loopCount: 'random' }),
  generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 }),
  generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 'random' }),
  generateProceduralCourse({ seed: 517331, style: 'stunt-park', loopCount: 3 }),
];

export function resolveCourse(
  styleId: string,
  loopSetting: LoopCountSetting,
  proceduralSeed: number,
  endlessStage = 1,
  trackLanes = 2,
  customTrack?: CustomTrackConfig,
): TrackCourse {
  const preset = COURSE_PRESETS.find((p) => p.id === styleId) ?? COURSE_PRESETS[0];
  const lanes = clampTrackLanes(trackLanes);

  if (preset.id === 'endless-no-finish') {
    return createEndlessDemoCourse(proceduralSeed, 'anything', lanes, customTrack);
  }

  if (loopSetting === 'endless') {
    const stageSeed = (proceduralSeed + (endlessStage - 1) * 7919) >>> 0;
    const styles: TrackStyle[] = ['anything', 'show-jumping', 'jumps-slopes', 'grand-flow', 'stunt-park'];
    const stageStyle = preset.id === 'anything' ? styles[stageSeed % styles.length] : preset.id;
    return generateProceduralCourse({
      seed: stageSeed,
      loopCount: 'random',
      style: stageStyle,
      trackLanes: lanes,
      customTrack,
      id: `endless-${endlessStage}-${stageSeed}-${lanes}L`,
    });
  }

  return generateProceduralCourse({
    seed: proceduralSeed,
    loopCount: loopSetting,
    style: preset.id,
    trackLanes: lanes,
    customTrack,
    id: `seed-${proceduralSeed}-${preset.id}-${loopSetting}-${lanes}L`,
  });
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

export function getCourseById(id: string): TrackCourse {
  return TRACK_COURSES.find((c) => c.id === id) ?? TRACK_COURSES[0];
}
