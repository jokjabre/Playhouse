import type { RacerState } from '../types';

/** Deterministic fixed simulation step (120 Hz) for FPS-invariant physics. */
export const FIXED_STEP_DT = 1 / 120;
export const MAX_FIXED_STEPS_PER_FRAME = 12;

/**
 * Flat float stride for visual pose interpolation per racer:
 * [0..2]  pos (x, y, z)
 * [3..5]  forward (x, y, z)
 * [6..8]  up (x, y, z)
 * [9..11] right (x, y, z)
 * [12]    pitchOffset
 * [13]    yawOffset
 * [14]    rollOffset
 * [15]    wheelSpin
 */
export const POSE_STRIDE = 16;

export interface FixedStepAccumulator {
  readonly fixedDt: number;
  readonly maxStepsPerFrame: number;
  getAccumulator: () => number;
  getAlpha: () => number;
  reset: () => void;
  advance: (
    simDt: number,
    onSubStep: (subDt: number, stepIndex: number, totalSteps: number) => void,
    onBeforeLastStep?: () => void,
  ) => { stepsRun: number; alpha: number };
}

export function createFixedStepAccumulator(
  fixedDt = FIXED_STEP_DT,
  maxStepsPerFrame = MAX_FIXED_STEPS_PER_FRAME,
): FixedStepAccumulator {
  let accumulator = 0;

  return {
    fixedDt,
    maxStepsPerFrame,
    getAccumulator: () => accumulator,
    getAlpha: () => Math.max(0, Math.min(1, accumulator / fixedDt)),
    reset: () => {
      accumulator = 0;
    },
    advance: (simDt, onSubStep, onBeforeLastStep) => {
      const clampedDt = Math.min(Math.max(0, simDt), fixedDt * maxStepsPerFrame);
      accumulator = Math.min(accumulator + clampedDt, fixedDt * maxStepsPerFrame);
      const steps = Math.floor(accumulator / fixedDt + 1e-9);
      for (let i = 0; i < steps; i++) {
        if (i === steps - 1) {
          onBeforeLastStep?.();
        }
        onSubStep(fixedDt, i, steps);
        accumulator = Math.max(0, accumulator - fixedDt);
      }
      const alpha = Math.max(0, Math.min(1, accumulator / fixedDt));
      return { stepsRun: steps, alpha };
    },
  };
}

export function captureRacerPoses(racers: RacerState[], target?: Float32Array): Float32Array {
  const needed = racers.length * POSE_STRIDE;
  const out = target && target.length >= needed ? target : new Float32Array(needed);
  for (let i = 0; i < racers.length; i++) {
    const r = racers[i];
    const o = i * POSE_STRIDE;
    out[o] = r.pos.x;
    out[o + 1] = r.pos.y;
    out[o + 2] = r.pos.z;
    out[o + 3] = r.forward.x;
    out[o + 4] = r.forward.y;
    out[o + 5] = r.forward.z;
    out[o + 6] = r.up.x;
    out[o + 7] = r.up.y;
    out[o + 8] = r.up.z;
    out[o + 9] = r.right.x;
    out[o + 10] = r.right.y;
    out[o + 11] = r.right.z;
    out[o + 12] = r.pitchOffset;
    out[o + 13] = r.yawOffset;
    out[o + 14] = r.rollOffset;
    out[o + 15] = r.wheelSpin;
  }
  return out;
}

/**
 * Prevents interpolation smearing across teleports (respawns, show-mode spawns, or >2.5m single-step jumps).
 */
export function snapDiscontinuousPoses(prevPoses: Float32Array, racers: RacerState[]): void {
  const maxCheck = Math.min(racers.length, Math.floor(prevPoses.length / POSE_STRIDE));
  for (let i = 0; i < maxCheck; i++) {
    const r = racers[i];
    const o = i * POSE_STRIDE;
    const dx = r.pos.x - prevPoses[o];
    const dy = r.pos.y - prevPoses[o + 1];
    const dz = r.pos.z - prevPoses[o + 2];
    const distSq = dx * dx + dy * dy + dz * dz;
    if (r.justRespawned || r.hiddenForRespawn || distSq > 6.25) {
      prevPoses[o] = r.pos.x;
      prevPoses[o + 1] = r.pos.y;
      prevPoses[o + 2] = r.pos.z;
      prevPoses[o + 3] = r.forward.x;
      prevPoses[o + 4] = r.forward.y;
      prevPoses[o + 5] = r.forward.z;
      prevPoses[o + 6] = r.up.x;
      prevPoses[o + 7] = r.up.y;
      prevPoses[o + 8] = r.up.z;
      prevPoses[o + 9] = r.right.x;
      prevPoses[o + 10] = r.right.y;
      prevPoses[o + 11] = r.right.z;
      prevPoses[o + 12] = r.pitchOffset;
      prevPoses[o + 13] = r.yawOffset;
      prevPoses[o + 14] = r.rollOffset;
      prevPoses[o + 15] = r.wheelSpin;
    }
  }
}
