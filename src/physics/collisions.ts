import { add, clamp, dot, length, scale, sub, v3 } from '../math/vec3';
import type { PhysicsConfig, RacerState } from '../types';
import { DEFAULT_PHYSICS_CONFIG } from './config';
import { launchIntoFreeFlight } from './rigidBody';
import { buildTrackSpatialIndex, type TrackSpatialIndex } from './spatialIndex';

const COLLISION_S_WINDOW = 4.0;
const _waterIndices: number[] = [];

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

function resolvePairCollision(a: RacerState, b: RacerState, flipRotScale: number): void {
  const minLongitudinal = 1.45;
  const minLateral = 0.72;

  if (
    a.waitingToStart ||
    b.waitingToStart ||
    a.inOcean ||
    b.inOcean ||
    a.respawning ||
    b.respawning ||
    a.inWater ||
    b.inWater ||
    a.divingToOcean ||
    b.divingToOcean
  ) {
    return;
  }

  // Real 3D elastic bump if either car is airborne/bouncing near another car!
  if (a.airborne || b.airborne) {
    const diff = sub(b.pos, a.pos);
    const dist = length(diff);
    if (dist > 1e-4 && dist < 1.6) {
      const ref = a.airborne ? b : a;
      const rx = dot(diff, ref.right) / 0.72;
      const ry = dot(diff, ref.up) / 0.46;
      const rz = dot(diff, ref.forward) / 1.38;
      const ellipSq = rx * rx + ry * ry + rz * rz;
      if (ellipSq < 1.0 && ellipSq > 1e-6) {
        const dir = scale(diff, 1 / dist);
        const pen = Math.min(0.22, dist * (1 / Math.sqrt(ellipSq) - 1));
        if (a.airborne && b.airborne) {
          const push = pen * 0.5;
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
        } else {
          // Only one car is airborne: push the airborne car away cleanly without teleporting the grounded car
          const airCar = a.airborne ? a : b;
          const groundCar = a.airborne ? b : a;
          const awayDir = a.airborne ? scale(dir, -1) : dir;
          airCar.pos = add(airCar.pos, scale(awayDir, pen * 0.6));
          const relVel = dot(sub(airCar.vel, groundCar.vel), awayDir);
          if (relVel < 0) {
            const jImp = -0.75 * relVel;
            airCar.vel = add(airCar.vel, scale(awayDir, jImp));
            airCar.rollVel += (Math.random() - 0.5) * 2.2 * flipRotScale;

            const groundImp = jImp * 0.35;
            const toGroundDir = scale(awayDir, -1);
            groundCar.speed += dot(toGroundDir, groundCar.forward) * groundImp;
            groundCar.lateralVel += dot(toGroundDir, groundCar.right) * groundImp;
            groundCar.normalVel += Math.max(0, dot(toGroundDir, groundCar.up)) * groundImp;
          }
        }
      }
    }
    return;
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

export function resolvePackCollisions(
  racers: RacerState[],
  cfg: PhysicsConfig = DEFAULT_PHYSICS_CONFIG,
  spatialIndex?: TrackSpatialIndex,
): void {
  const n = racers.length;
  if (n < 2) return;

  const flipRotScale = 1 - clamp(cfg.flipPrevention, 0, 1) * 0.88;
  const idx = spatialIndex && spatialIndex.count === n ? spatialIndex : buildTrackSpatialIndex(racers);
  const order = idx.order;

  _waterIndices.length = 0;

  // Sweep ascending track progress `s`, pruning all pairs beyond COLLISION_S_WINDOW (4 m) -> O(N) scaling
  for (let k = 0; k < n; k++) {
    const idxA = order[k];
    const a = racers[idxA];
    if (a.waitingToStart) continue;
    if (a.inWater) {
      _waterIndices.push(idxA);
      continue;
    }
    if (a.inOcean || a.respawning || a.divingToOcean) continue;

    for (let m = k + 1; m < n; m++) {
      const b = racers[order[m]];
      if (b.s - a.s > COLLISION_S_WINDOW) break;
      resolvePairCollision(a, b, flipRotScale);
    }
  }

  // Resolve splashdown ocean-pool separation for finished floating cars
  const wLen = _waterIndices.length;
  for (let i = 0; i < wLen; i++) {
    const a = racers[_waterIndices[i]];
    for (let j = i + 1; j < wLen; j++) {
      const b = racers[_waterIndices[j]];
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
    }
  }
}

