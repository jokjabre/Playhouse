import assert from 'node:assert/strict';
import test from 'node:test';
import type { SoundEngine } from '../audio/soundEngine';
import { createStartingGrid, DEFAULT_PLAYER_CAR } from '../entities';
import { BUILTIN_SHOW_PRESETS } from '../storage';
import { generateProceduralCourse } from '../track';
import type { ParticleSystemHandle } from './particles';
import { stepRaceFinishFlow, type RaceFlowContext, type RaceFlowState } from './raceFlow';
import { pickNextVarietyShow } from './varietyDirector';

function createFlowState(): RaceFlowState {
  return {
    showActiveIndex: 0,
    showCarElapsed: 0,
    showNextCarTimer: 0,
    showPanningToNext: false,
    showPanElapsed: 0,
    finishReported: false,
    finishHoldTimer: 0,
    allSplashedHoldTimer: 0,
    stageTransitionBanner: null,
    countdown: 0,
    lastBeepInt: 0,
  };
}

function createNoopSound(): SoundEngine {
  return {
    playFinishFanfare: () => {},
  } as unknown as SoundEngine;
}

function createNoopParticles(): ParticleSystemHandle {
  return {
    spawn: () => {},
  } as unknown as ParticleSystemHandle;
}

function createTestContext(carCount = 2): {
  ctx: RaceFlowContext;
  getAdvanceCount: () => number;
} {
  const course = generateProceduralCourse({ style: 'anything', seed: 4242 });
  const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, carCount);
  let advanceCount = 0;

  const ctx: RaceFlowContext = {
    flow: createFlowState(),
    course,
    racers,
    player: racers[0],
    activeShowCar: null,
    isShowMode: false,
    loopCount: 'endless',
    endlessStage: 1,
    autoPilot: true,
    dt: 0.1,
    sound: createNoopSound(),
    particles: createNoopParticles(),
    onEndlessStageAdvance: () => {
      advanceCount += 1;
    },
    onRaceFinish: () => {},
  };

  return {
    ctx,
    getAdvanceCount: () => advanceCount,
  };
}

test('stepEndlessRaceFinish waits past 4.2s when a trailing car is still racing on track', () => {
  const { ctx, getAdvanceCount } = createTestContext(2);
  ctx.racers[0].inWater = true;
  ctx.racers[1].inWater = false;
  ctx.racers[1].inOcean = false;
  ctx.racers[1].hiddenForRespawn = false;
  ctx.racers[1].stallTimer = 0;

  // Step 45 frames of 0.1s = 4.5s (past legacy 4.2s)
  for (let i = 0; i < 45; i++) {
    stepRaceFinishFlow(ctx);
  }

  assert.equal(getAdvanceCount(), 0);
  assert.equal(ctx.flow.finishReported, false);
  assert.equal(ctx.flow.allSplashedHoldTimer, 0);
});

test('stepEndlessRaceFinish advances 2.4s after all cars splash into water', () => {
  const { ctx, getAdvanceCount } = createTestContext(2);
  ctx.racers[0].inWater = true;
  ctx.racers[1].inWater = false;

  // Leader splashes alone for 2.0s
  for (let i = 0; i < 20; i++) {
    stepRaceFinishFlow(ctx);
  }
  assert.equal(getAdvanceCount(), 0);

  // Second car splashes in
  ctx.racers[1].inWater = true;

  // 2.2s after both in water: still celebrating
  for (let i = 0; i < 22; i++) {
    stepRaceFinishFlow(ctx);
  }
  assert.equal(getAdvanceCount(), 0);

  // Reach >= 2.4s celebration hold
  for (let i = 0; i < 3; i++) {
    stepRaceFinishFlow(ctx);
  }
  assert.equal(getAdvanceCount(), 1);
  assert.equal(ctx.flow.finishReported, true);
});

test('stepEndlessRaceFinish enforces 11.0s safety cap even if a straggler never reaches water', () => {
  const { ctx, getAdvanceCount } = createTestContext(2);
  ctx.racers[0].inWater = true;
  ctx.racers[1].inWater = false;
  ctx.racers[1].stallTimer = 0;

  // Step 10.8s (still under 11.0s)
  for (let i = 0; i < 108; i++) {
    stepRaceFinishFlow(ctx);
  }
  assert.equal(getAdvanceCount(), 0);

  // Step past 11.0s cap
  for (let i = 0; i < 3; i++) {
    stepRaceFinishFlow(ctx);
  }
  assert.equal(getAdvanceCount(), 1);
  assert.equal(ctx.flow.finishReported, true);
});

test('pickNextVarietyShow never returns the same preset id consecutively when pool has multiple presets', () => {
  let current = BUILTIN_SHOW_PRESETS[0];
  let seed = 13;
  const deterministicRng = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 0x100000000;
  };

  for (let round = 1; round <= 20; round++) {
    const next = pickNextVarietyShow(current, BUILTIN_SHOW_PRESETS, round, deterministicRng);
    assert.notEqual(next.id, current.id);
    assert.equal(next.autoVariety, true);
    current = next;
  }

  // Respects user explicit mute ('off')
  const mutedCurrent = { ...BUILTIN_SHOW_PRESETS[0], sirenMode: 'off' as const };
  const nextMuted = pickNextVarietyShow(mutedCurrent, BUILTIN_SHOW_PRESETS, 1, () => 0.5);
  assert.equal(nextMuted.sirenMode, 'off');
});
