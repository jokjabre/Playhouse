export { nudgePackForTest, resolvePackCollisions } from './collisions';
export {
  DEFAULT_PHYSICS_CONFIG,
  OCEAN_WATER_Y,
  SIM_GRAVITY,
  TRACK_WALL_HEIGHT,
} from './config';
export { computeAutoPilotInput, findNearestRacerAhead } from './driver';
export {
  captureRacerPoses,
  createFixedStepAccumulator,
  FIXED_STEP_DT,
  type FixedStepAccumulator,
  MAX_FIXED_STEPS_PER_FRAME,
  POSE_STRIDE,
  snapDiscontinuousPoses,
} from './fixedStep';
export {
  clearStepEventBuffer,
  EVENT_STRIDE,
  packRacersToBuffer,
  STATE_FLOAT_STRIDE,
  stepSimulationSubStep,
  unpackRacersFromBuffer,
} from './simulationStep';
export {
  buildTrackSpatialIndex,
  createTrackSpatialIndex,
  forEachNearbyByS,
  type TrackSpatialIndex,
} from './spatialIndex';
export { stepRacerPhysics } from './trackPhysics';
export {
  createPhysicsEngineClient,
  type PhysicsEngineClient,
  type PhysicsEngineStepRequest,
  type PhysicsEngineStepResult,
} from './workerClient';
