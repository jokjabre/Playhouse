import type {
  BoosterPlacement,
  ControlInput,
  LoopPlacement,
  PhysicsConfig,
  RacerState,
  TrackChunkSlice,
  TrackCourse,
  TrackObstaclePlacement,
  TrackSample,
} from '../types';
import { nudgePackForTest } from './collisions';
import {
  captureRacerPoses,
  createFixedStepAccumulator,
  FIXED_STEP_DT,
  POSE_STRIDE,
  snapDiscontinuousPoses,
} from './fixedStep';
import {
  clearStepEventBuffer,
  EVENT_STRIDE,
  packRacersToBuffer,
  STATE_FLOAT_STRIDE,
  stepSimulationSubStep,
} from './simulationStep';
import { createTrackSpatialIndex, type TrackSpatialIndex } from './spatialIndex';

export type PhysicsWorkerRequest =
  | {
      type: 'init';
      epoch: number;
      course: TrackCourse;
      racers: RacerState[];
    }
  | {
      type: 'appendChunk';
      epoch: number;
      samples: TrackSample[];
      boosters: BoosterPlacement[];
      loops: LoopPlacement[];
      obstacles?: TrackObstaclePlacement[];
      chunk: TrackChunkSlice;
      totalLength: number;
    }
  | {
      type: 'nudge';
      epoch: number;
      kind: 'drop' | 'rail-kick' | 'speed-pulse';
    }
  | {
      type: 'activateShowCar';
      epoch: number;
      index: number;
    }
  | {
      type: 'step';
      epoch: number;
      simDt: number;
      physicsConfig: PhysicsConfig;
      manualDrive: ControlInput;
      autoPilot: boolean;
      isDemo: boolean;
      isShowMode: boolean;
      showActiveIndex: number;
      raceTime: number;
      showCarElapsed: number;
    };

export interface PhysicsWorkerSnapshot {
  type: 'snapshot';
  epoch: number;
  prevPoses: Float32Array;
  currFloats: Float32Array;
  currFlags: Uint32Array;
  events: Float32Array;
  alpha: number;
  stepsRun: number;
  raceTime: number;
  showCarElapsed: number;
}

const workerScope = self as unknown as {
  onmessage: ((ev: MessageEvent<PhysicsWorkerRequest>) => void) | null;
  postMessage: (msg: PhysicsWorkerSnapshot, transfer?: Transferable[]) => void;
};

let activeEpoch = 0;
let course: TrackCourse | null = null;
let racers: RacerState[] = [];
let spatialIndex: TrackSpatialIndex = createTrackSpatialIndex(16);
const accumulator = createFixedStepAccumulator(FIXED_STEP_DT);
let prevPoses: Float32Array = new Float32Array(0);

workerScope.onmessage = (ev: MessageEvent<PhysicsWorkerRequest>) => {
  const msg = ev.data;
  if (!msg) return;

  if (msg.type === 'init') {
    activeEpoch = msg.epoch;
    course = msg.course;
    racers = msg.racers;
    spatialIndex = createTrackSpatialIndex(Math.max(16, racers.length));
    accumulator.reset();
    prevPoses = captureRacerPoses(racers);
    return;
  }

  if (msg.epoch !== activeEpoch || !course) return;

  if (msg.type === 'appendChunk') {
    for (let i = 0; i < msg.samples.length; i++) course.samples.push(msg.samples[i]);
    for (let i = 0; i < msg.boosters.length; i++) course.boosters.push(msg.boosters[i]);
    for (let i = 0; i < msg.loops.length; i++) course.loops.push(msg.loops[i]);
    if (msg.obstacles && msg.obstacles.length > 0) {
      if (!course.obstacles) course.obstacles = [];
      for (let i = 0; i < msg.obstacles.length; i++) course.obstacles.push(msg.obstacles[i]);
    }
    course.totalLength = msg.totalLength;
    if (course.chunks) course.chunks.push(msg.chunk);
    return;
  }

  if (msg.type === 'nudge') {
    nudgePackForTest(racers, msg.kind);
    return;
  }

  if (msg.type === 'activateShowCar') {
    const target = racers[msg.index];
    if (target) {
      target.waitingToStart = false;
      target.hiddenForRespawn = false;
      target.spawnPopTimer = 0.35;
      snapDiscontinuousPoses(prevPoses, racers);
    }
    return;
  }

  if (msg.type === 'step') {
    const n = racers.length;
    const events = new Float32Array(n * EVENT_STRIDE);
    clearStepEventBuffer(events);

    let localRaceTime = msg.raceTime;
    let localShowElapsed = msg.showCarElapsed;

    const { stepsRun, alpha } = accumulator.advance(
      msg.simDt,
      (subDt) => {
        localRaceTime += subDt;
        if (msg.isShowMode) localShowElapsed += subDt;
        spatialIndex = stepSimulationSubStep({
          racers,
          course: course!,
          physicsConfig: msg.physicsConfig,
          manualDrive: msg.manualDrive,
          autoPilot: msg.autoPilot,
          isDemo: msg.isDemo,
          isShowMode: msg.isShowMode,
          showActiveIndex: msg.showActiveIndex,
          raceTime: localRaceTime,
          showCarElapsed: localShowElapsed,
          subDt,
          spatialIndex,
          eventBuffer: events,
        });
      },
      () => {
        prevPoses = captureRacerPoses(racers, prevPoses);
      },
    );

    if (stepsRun > 0) {
      snapDiscontinuousPoses(prevPoses, racers);
    }

    const prevCopy = new Float32Array(n * POSE_STRIDE);
    prevCopy.set(prevPoses.subarray(0, n * POSE_STRIDE));

    const packed = packRacersToBuffer(
      racers,
      new Float32Array(n * STATE_FLOAT_STRIDE),
      new Uint32Array(n),
    );

    const response: PhysicsWorkerSnapshot = {
      type: 'snapshot',
      epoch: activeEpoch,
      prevPoses: prevCopy,
      currFloats: packed.floats,
      currFlags: packed.flags,
      events,
      alpha,
      stepsRun,
      raceTime: localRaceTime,
      showCarElapsed: localShowElapsed,
    };

    workerScope.postMessage(response, [
      prevCopy.buffer,
      packed.floats.buffer,
      packed.flags.buffer,
      events.buffer,
    ]);
  }
};
