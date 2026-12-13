import type { RacerState } from '../types';

/**
 * Reusable O(N) nearly-sorted spatial index over racers ordered ascending by track progress `s`.
 * Eliminates O(N^2) all-pairs checks in pack collisions, slipstream drafting, and lane avoidance.
 */
export interface TrackSpatialIndex {
  /** Racer indices sorted ascending by `racers[idx].s`. */
  order: Int32Array;
  /** Reverse lookup: `rankOf[racerIdx]` = position in `order`. */
  rankOf: Int32Array;
  /** Active number of indexed racers (`<= order.length`). */
  count: number;
  /** Mean track progress `s` of active on-track racers. */
  packMeanS: number;
  /** Count of active on-track racers included in `packMeanS`. */
  packCount: number;
  /** Highest track progress `s` among active on-track racers. */
  leaderS: number;
}

export function createTrackSpatialIndex(capacity = 16): TrackSpatialIndex {
  const safeCap = Math.max(1, capacity);
  const order = new Int32Array(safeCap);
  const rankOf = new Int32Array(safeCap);
  for (let i = 0; i < safeCap; i++) {
    order[i] = i;
    rankOf[i] = i;
  }
  return {
    order,
    rankOf,
    count: 0,
    packMeanS: 0,
    packCount: 0,
    leaderS: 0,
  };
}

/**
 * Updates `index` in-place from `racers` using insertion sort (O(N) on nearly-sorted packs)
 * and simultaneously computes pack mean/leader metrics in one pass.
 */
export function buildTrackSpatialIndex(
  racers: RacerState[],
  reuse?: TrackSpatialIndex,
): TrackSpatialIndex {
  const n = racers.length;
  const idx =
    reuse && reuse.order.length >= n ? reuse : createTrackSpatialIndex(Math.max(16, n));

  const wasSameSize = idx.count === n;
  idx.count = n;

  if (!wasSameSize) {
    for (let i = 0; i < n; i++) {
      idx.order[i] = i;
    }
  }

  // Insertion sort by ascending `s` — O(N) when frame-to-frame ordering barely changes
  const order = idx.order;
  for (let i = 1; i < n; i++) {
    const key = order[i];
    const keyS = racers[key].s;
    let j = i - 1;
    while (j >= 0 && racers[order[j]].s > keyS) {
      order[j + 1] = order[j];
      j--;
    }
    order[j + 1] = key;
  }

  let packSumS = 0;
  let packCount = 0;
  let leaderS = -Infinity;

  for (let rank = 0; rank < n; rank++) {
    const rIdx = order[rank];
    idx.rankOf[rIdx] = rank;
    const r = racers[rIdx];
    if (!r.waitingToStart && !r.inWater && !r.inOcean && !r.respawning) {
      if (r.s > leaderS) leaderS = r.s;
      packSumS += r.s;
      packCount++;
    }
  }

  idx.packCount = packCount;
  idx.packMeanS = packCount > 0 ? packSumS / packCount : n > 0 ? racers[0].s : 0;
  idx.leaderS = packCount > 0 ? leaderS : n > 0 ? racers[0].s : 0;

  return idx;
}

/**
 * Visits all neighbors of `racerIdx` whose `s` lies inside `[racer.s - behindDist, racer.s + aheadDist]`.
 */
export function forEachNearbyByS(
  racers: RacerState[],
  index: TrackSpatialIndex,
  racerIdx: number,
  behindDist: number,
  aheadDist: number,
  visitor: (other: RacerState, otherIdx: number, ds: number) => boolean | void,
): void {
  const rank = index.rankOf[racerIdx];
  const baseS = racers[racerIdx].s;
  const order = index.order;
  const count = index.count;

  // Scan ahead (ds >= 0)
  for (let k = rank + 1; k < count; k++) {
    const otherIdx = order[k];
    const other = racers[otherIdx];
    const ds = other.s - baseS;
    if (ds > aheadDist) break;
    if (visitor(other, otherIdx, ds) === true) return;
  }

  // Scan behind (ds <= 0)
  for (let k = rank - 1; k >= 0; k--) {
    const otherIdx = order[k];
    const other = racers[otherIdx];
    const ds = other.s - baseS;
    if (-ds > behindDist) break;
    if (visitor(other, otherIdx, ds) === true) return;
  }
}
