import type {
  ControlInput,
  PhysicsConfig,
  RacerState,
  TrackChunkSlice,
  TrackCourse,
} from '../types';
import { nudgePackForTest } from './collisions';
import {
  captureRacerPoses,
  createFixedStepAccumulator,
  FIXED_STEP_DT,
  POSE_STRIDE,
  snapDiscontinuousPoses,
} from './fixedStep';
import type { PhysicsWorkerRequest, PhysicsWorkerSnapshot } from './physicsWorker';
import {
  clearStepEventBuffer,
  EVENT_STRIDE,
  stepSimulationSubStep,
  unpackRacersFromBuffer,
} from './simulationStep';
import { createTrackSpatialIndex, type TrackSpatialIndex } from './spatialIndex';

export interface PhysicsEngineStepRequest {
  simDt: number;
  physicsConfig: PhysicsConfig;
  manualDrive: ControlInput;
  autoPilot: boolean;
  isDemo: boolean;
  isShowMode: boolean;
  showActiveIndex: number;
  raceTime: number;
  showCarElapsed: number;
}

export interface PhysicsEngineStepResult {
  prevPoses: Float32Array;
  events: Float32Array;
  alpha: number;
  stepsRun: number;
  usingWorker: boolean;
}

export interface PhysicsEngineClient {
  readonly isWorkerActive: () => boolean;
  init: (course: TrackCourse, racers: RacerState[]) => void;
  appendChunk: (course: TrackCourse, chunk: TrackChunkSlice) => void;
  nudge: (racers: RacerState[], kind: 'drop' | 'rail-kick' | 'speed-pulse') => void;
  activateShowCar: (racers: RacerState[], index: number) => void;
  step: (racers: RacerState[], course: TrackCourse, req: PhysicsEngineStepRequest) => PhysicsEngineStepResult;
  dispose: () => void;
}

export interface PhysicsEngineClientOptions {
  preferWorker?: boolean;
}

/**
 * Unified headless physics driver:
 * - Offloads fixed-timestep physics to `physicsWorker.ts` when Web Workers are available.
 * - Falls back seamlessly to deterministic synchronous execution when Workers are unavailable
 *   (Node tests, `?worker=0`, or restricted Smart TV WebViews).
 */
export function createPhysicsEngineClient(
  options: PhysicsEngineClientOptions = {},
): PhysicsEngineClient {
  const preferWorker = options.preferWorker ?? true;

  let worker: Worker | null = null;
  let workerFailed = false;
  let epoch = 0;
  let pendingWorkerStep = false;
  let latestSnapshot: PhysicsWorkerSnapshot | null = null;
  let accumulatedWorkerDt = 0;

  // Local fallback & interpolation state
  const localAccumulator = createFixedStepAccumulator(FIXED_STEP_DT);
  let localSpatialIndex: TrackSpatialIndex = createTrackSpatialIndex(16);
  let prevPoses: Float32Array = new Float32Array(0);
  let lastAlpha = 1;
  let syncEventBuf: Float32Array = new Float32Array(0);
  const emptyEvents: Float32Array = new Float32Array(0);

  const ensureWorker = (): Worker | null => {
    if (!preferWorker || workerFailed) return null;
    if (worker) return worker;
    if (typeof Worker === 'undefined' || typeof window === 'undefined') {
      workerFailed = true;
      return null;
    }
    try {
      const w = new Worker(new URL('./physicsWorker.ts', import.meta.url), { type: 'module' });
      w.onmessage = (ev: MessageEvent<PhysicsWorkerSnapshot>) => {
        const snap = ev.data;
        if (!snap || snap.epoch !== epoch) return;
        pendingWorkerStep = false;
        latestSnapshot = snap;
      };
      const failWorker = () => {
        workerFailed = true;
        pendingWorkerStep = false;
        latestSnapshot = null;
        try {
          w.terminate();
        } catch {
          // ignore
        }
        worker = null;
      };
      w.onerror = failWorker;
      w.onmessageerror = failWorker;
      worker = w;
      return worker;
    } catch {
      workerFailed = true;
      return null;
    }
  };

  const postToWorker = (msg: PhysicsWorkerRequest) => {
    const w = ensureWorker();
    if (!w) return false;
    try {
      w.postMessage(msg);
      return true;
    } catch {
      workerFailed = true;
      pendingWorkerStep = false;
      try {
        w.terminate();
      } catch {
        // ignore
      }
      worker = null;
      return false;
    }
  };

  const init = (course: TrackCourse, racers: RacerState[]) => {
    epoch++;
    pendingWorkerStep = false;
    latestSnapshot = null;
    accumulatedWorkerDt = 0;
    localAccumulator.reset();
    localSpatialIndex = createTrackSpatialIndex(Math.max(16, racers.length));
    prevPoses = captureRacerPoses(racers, prevPoses);
    lastAlpha = 1;
    if (syncEventBuf.length < racers.length * EVENT_STRIDE) {
      syncEventBuf = new Float32Array(racers.length * EVENT_STRIDE);
    }

    if (preferWorker && !workerFailed) {
      // Strip non-cloneable or redundant references? Course & racers are pure JSON-like POD objects.
      postToWorker({
        type: 'init',
        epoch,
        course,
        racers,
      });
    }
  };

  const appendChunk = (course: TrackCourse, chunk: TrackChunkSlice) => {
    if (!worker || workerFailed) return;
    const obsStart = chunk.obstacleStartIndex ?? 0;
    const obsEnd = chunk.obstacleEndIndex ?? 0;
    postToWorker({
      type: 'appendChunk',
      epoch,
      samples: course.samples.slice(chunk.sampleStartIndex, chunk.sampleEndIndex + 1),
      boosters: course.boosters.slice(chunk.boosterStartIndex, chunk.boosterEndIndex),
      loops: course.loops.slice(chunk.loopStartIndex, chunk.loopEndIndex),
      obstacles:
        course.obstacles && obsEnd > obsStart
          ? course.obstacles.slice(obsStart, obsEnd)
          : undefined,
      chunk,
      totalLength: course.totalLength,
    });
  };

  const nudge = (racers: RacerState[], kind: 'drop' | 'rail-kick' | 'speed-pulse') => {
    if (worker && !workerFailed) {
      postToWorker({ type: 'nudge', epoch, kind });
    } else {
      nudgePackForTest(racers, kind);
    }
  };

  const activateShowCar = (racers: RacerState[], index: number) => {
    const target = racers[index];
    if (target) {
      target.waitingToStart = false;
      target.hiddenForRespawn = false;
      target.spawnPopTimer = 0.35;
      snapDiscontinuousPoses(prevPoses, racers);
    }
    if (worker && !workerFailed) {
      postToWorker({ type: 'activateShowCar', epoch, index });
    }
  };

  const step = (
    racers: RacerState[],
    course: TrackCourse,
    req: PhysicsEngineStepRequest,
  ): PhysicsEngineStepResult => {
    const n = racers.length;
    if (prevPoses.length < n * POSE_STRIDE) {
      prevPoses = captureRacerPoses(racers);
    }

    // Worker mode: apply latest completed snapshot immediately, then dispatch next step off-thread
    if (worker && !workerFailed) {
      let eventsOut: Float32Array = emptyEvents;
      let stepsRun = 0;

      if (latestSnapshot && latestSnapshot.epoch === epoch) {
        const snap = latestSnapshot;
        latestSnapshot = null;
        unpackRacersFromBuffer(racers, snap.currFloats, snap.currFlags, snap.events);
        prevPoses = snap.prevPoses;
        lastAlpha = snap.alpha;
        eventsOut = snap.events;
        stepsRun = snap.stepsRun;
      }

      accumulatedWorkerDt = Math.min(0.12, accumulatedWorkerDt + Math.max(0, req.simDt));
      if (!pendingWorkerStep && accumulatedWorkerDt > 1e-6) {
        const sendDt = accumulatedWorkerDt;
        accumulatedWorkerDt = 0;
        pendingWorkerStep = true;
        const ok = postToWorker({
          type: 'step',
          epoch,
          simDt: sendDt,
          physicsConfig: req.physicsConfig,
          manualDrive: req.manualDrive,
          autoPilot: req.autoPilot,
          isDemo: req.isDemo,
          isShowMode: req.isShowMode,
          showActiveIndex: req.showActiveIndex,
          raceTime: req.raceTime,
          showCarElapsed: req.showCarElapsed,
        });
        if (!ok) {
          pendingWorkerStep = false;
        }
      }

      return {
        prevPoses,
        events: eventsOut,
        alpha: lastAlpha,
        stepsRun,
        usingWorker: true,
      };
    }

    // Synchronous main-thread fallback (deterministic fixed-step accumulator)
    if (syncEventBuf.length < n * EVENT_STRIDE) {
      syncEventBuf = new Float32Array(n * EVENT_STRIDE);
    }
    clearStepEventBuffer(syncEventBuf);

    let localRaceTime = req.raceTime;
    let localShowElapsed = req.showCarElapsed;

    const { stepsRun, alpha } = localAccumulator.advance(
      req.simDt,
      (subDt) => {
        localRaceTime += subDt;
        if (req.isShowMode) localShowElapsed += subDt;
        localSpatialIndex = stepSimulationSubStep({
          racers,
          course,
          physicsConfig: req.physicsConfig,
          manualDrive: req.manualDrive,
          autoPilot: req.autoPilot,
          isDemo: req.isDemo,
          isShowMode: req.isShowMode,
          showActiveIndex: req.showActiveIndex,
          raceTime: localRaceTime,
          showCarElapsed: localShowElapsed,
          subDt,
          spatialIndex: localSpatialIndex,
          eventBuffer: syncEventBuf,
        });
      },
      () => {
        prevPoses = captureRacerPoses(racers, prevPoses);
      },
    );

    if (stepsRun > 0) {
      snapDiscontinuousPoses(prevPoses, racers);
    }
    lastAlpha = alpha;

    return {
      prevPoses,
      events: syncEventBuf,
      alpha,
      stepsRun,
      usingWorker: false,
    };
  };

  const dispose = () => {
    if (worker) {
      try {
        worker.terminate();
      } catch {
        // ignore
      }
      worker = null;
    }
    latestSnapshot = null;
    pendingWorkerStep = false;
  };

  return {
    isWorkerActive: () => Boolean(worker && !workerFailed),
    init,
    appendChunk,
    nudge,
    activateShowCar,
    step,
    dispose,
  };
}
