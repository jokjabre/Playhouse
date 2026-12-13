import type { CameraMode, RacerState } from '../types';

export interface SlowMoState {
  /** Current smoothed simulation time scale (1.0 = normal, <1.0 = slow motion). */
  timeScale: number;
  /** Remaining real-time seconds of active slow-motion hold. */
  holdRemaining: number;
  /** Target time scale during active hold (e.g. 0.36..0.5). */
  targetScale: number;
  /** Real-time cooldown before another slow-mo event can trigger. */
  cooldown: number;
  /** Previous frame divingToOcean state for edge detection. */
  wasDiving: boolean;
  /** Previous frame finished state for edge detection. */
  wasFinished: boolean;
  /** Previous frame loop apex state for edge detection. */
  wasInLoopApex: boolean;
}

export interface SlowMoStepInput {
  dt: number;
  enabled: boolean;
  cameraMode: CameraMode;
  focusCar: Pick<
    RacerState,
    | 'airborne'
    | 'airTime'
    | 'speed'
    | 'divingToOcean'
    | 'justSplashed'
    | 'finished'
    | 'inOcean'
    | 'hiddenForRespawn'
  >;
  loopBlend: number;
}

function clamp(v: number, lo: number, hi: number): number {
  return Math.max(lo, Math.min(hi, v));
}

function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

export function createSlowMoState(): SlowMoState {
  return {
    timeScale: 1,
    holdRemaining: 0,
    targetScale: 1,
    cooldown: 0,
    wasDiving: false,
    wasFinished: false,
    wasInLoopApex: false,
  };
}

export function resetSlowMoState(state: SlowMoState): void {
  state.timeScale = 1;
  state.holdRemaining = 0;
  state.targetScale = 1;
  state.cooldown = 0;
  state.wasDiving = false;
  state.wasFinished = false;
  state.wasInLoopApex = false;
}

function isActionCameraMode(mode: CameraMode): boolean {
  return mode === 'action' || mode === 'spin' || mode === 'flyby';
}

/**
 * Advances the cinematic slow-motion director and returns the smoothed time scale
 * to apply to `simDt` while keeping camera & UI animations running at full real-time `dt`.
 */
export function stepSlowMo(state: SlowMoState, input: SlowMoStepInput): number {
  const { dt, enabled, cameraMode, focusCar, loopBlend } = input;
  const safeDt = clamp(dt, 0, 0.1);
  const inLoopApex = loopBlend > 0.78;

  if (!enabled) {
    state.holdRemaining = 0;
    state.targetScale = 1;
    state.cooldown = Math.max(0, state.cooldown - safeDt);
    state.timeScale = lerp(state.timeScale, 1, 1 - Math.exp(-8.0 * safeDt));
    state.wasDiving = focusCar.divingToOcean;
    state.wasFinished = focusCar.finished;
    state.wasInLoopApex = inLoopApex;
    return state.timeScale;
  }

  const isActionCam = isActionCameraMode(cameraMode);
  const airThreshold = isActionCam ? 0.24 : 0.34;
  const scaleBoost = isActionCam ? 0.92 : 1.0;

  if (state.cooldown <= 0 && state.holdRemaining <= 0) {
    if (focusCar.divingToOcean && !state.wasDiving) {
      state.targetScale = 0.36;
      state.holdRemaining = 1.25;
      state.cooldown = 5.0;
    } else if (focusCar.justSplashed && !focusCar.inOcean) {
      state.targetScale = 0.4;
      state.holdRemaining = 0.95;
      state.cooldown = 4.5;
    } else if (focusCar.finished && !state.wasFinished) {
      state.targetScale = 0.42;
      state.holdRemaining = 1.1;
      state.cooldown = 6.0;
    } else if (focusCar.airborne && focusCar.airTime >= airThreshold && focusCar.speed > 14) {
      state.targetScale = clamp(0.38 * scaleBoost, 0.32, 0.45);
      state.holdRemaining = isActionCam ? 1.15 : 0.9;
      state.cooldown = isActionCam ? 3.4 : 4.4;
    } else if (cameraMode !== 'hood' && inLoopApex && !state.wasInLoopApex && focusCar.speed > 12) {
      state.targetScale = clamp(0.48 * scaleBoost, 0.38, 0.52);
      state.holdRemaining = 0.85;
      state.cooldown = 4.8;
    }
  }

  if (state.holdRemaining > 0) {
    state.holdRemaining = Math.max(0, state.holdRemaining - safeDt);
    if (focusCar.hiddenForRespawn || (focusCar.inOcean && !focusCar.divingToOcean)) {
      state.holdRemaining = 0;
    }
  } else {
    state.cooldown = Math.max(0, state.cooldown - safeDt);
  }

  const desiredScale = state.holdRemaining > 0 ? state.targetScale : 1;
  const rate = state.holdRemaining > 0 ? 4.5 : 2.8;
  state.timeScale = lerp(state.timeScale, desiredScale, 1 - Math.exp(-rate * safeDt));

  state.wasDiving = focusCar.divingToOcean;
  state.wasFinished = focusCar.finished;
  state.wasInLoopApex = inLoopApex;

  return state.timeScale;
}
