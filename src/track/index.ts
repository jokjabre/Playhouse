export { createFreshSeed } from '../math/vec3';
export { appendEndlessDemoChunk, createEndlessDemoCourse } from './endlessStream';
export {
  generateProceduralCourse,
  resolveCourse,
  TRACK_COURSES,
} from './generator';
export {
  clampTrackLanes,
  computeObstacleLateral,
  computeTrackRailGeometry,
  generateTrackObstacles,
  LANE_HALF_WIDTH,
  OCEAN_CHUTE_LIP_Y,
  sampleTrackAt,
  TRACK_MIN_ELEVATION,
  trackHalfWidthForLanes,
  type TrackRailGeometry,
} from './geometry';
export {
  COURSE_PRESETS,
  type CoursePresetMeta,
  type TrackStyle,
} from './presets';
