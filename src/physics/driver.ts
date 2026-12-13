import type { ControlInput, RacerState, TrackCourse } from '../types';
import { forEachNearbyByS, type TrackSpatialIndex } from './spatialIndex';

export function findNearestRacerAhead(
  racerIdx: number,
  allRacers: RacerState[],
  spatialIndex: TrackSpatialIndex,
  maxLookahead = 9.5,
  lateralBand = 0.85,
): RacerState | null {
  let nearest: RacerState | null = null;
  let bestDs = maxLookahead;
  const self = allRacers[racerIdx];

  forEachNearbyByS(allRacers, spatialIndex, racerIdx, 0, maxLookahead, (other, _otherIdx, ds) => {
    if (
      ds <= 0.5 ||
      other.waitingToStart ||
      other.airborne ||
      other.inWater ||
      other.inOcean ||
      other.respawning
    ) {
      return;
    }
    if (Math.abs(other.lateral - self.lateral) < lateralBand && ds < bestDs) {
      bestDs = ds;
      nearest = other;
      return true; // sorted ascending by s, so first valid match is closest
    }
  });

  return nearest;
}

export function computeAutoPilotInput(
  _racer: RacerState,
  _course: TrackCourse,
  _allRacers: RacerState[],
  _dt: number,
  _spatialIndex?: TrackSpatialIndex,
): ControlInput {
  return { steer: 0, tuck: false, brake: false };
}
