import type { ControlInput, RacerState, TrackCourse } from "../types";

export function computeAutoPilotInput(
  _racer: RacerState,
  _course: TrackCourse,
  _allRacers: RacerState[],
  _dt: number,
): ControlInput {
  return { steer: 0, tuck: false, brake: false };
}
