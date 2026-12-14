import type { SoundEngine } from '../audio/soundEngine';
import { activateShowCar, sortStandings, speedToScaleKmh } from '../entities';
import { recordPersonalBest } from '../storage';
import type { LoopCountSetting, RacerState, RaceSnapshot, TrackCourse } from '../types';
import type { ParticleSystemHandle } from './particles';

export interface RaceFlowState {
  showActiveIndex: number;
  showCarElapsed: number;
  showNextCarTimer: number;
  showPanningToNext: boolean;
  showPanElapsed: number;
  finishReported: boolean;
  finishHoldTimer: number;
  allSplashedHoldTimer?: number;
  stageTransitionBanner: string | null;
  countdown: number;
  lastBeepInt: number;
}

export interface RaceFlowContext {
  flow: RaceFlowState;
  course: TrackCourse;
  racers: RacerState[];
  player: RacerState;
  activeShowCar: RacerState | null;
  isShowMode: boolean;
  loopCount: LoopCountSetting;
  endlessStage: number;
  autoPilot: boolean;
  dt: number;
  sound: SoundEngine;
  particles: ParticleSystemHandle;
  onEndlessStageAdvance: () => void;
  onRaceFinish: (snapshot: RaceSnapshot) => void;
}

export function buildRaceSnapshot(
  course: TrackCourse,
  racers: RacerState[],
  player: RacerState,
): { rank: number; snapshot: RaceSnapshot } {
  const sorted = sortStandings(racers);
  const rank = sorted.findIndex((r) => r.isPlayer) + 1;
  const pb = recordPersonalBest(course.id, player.finishTime);

  return {
    rank,
    snapshot: {
      courseId: course.id,
      courseName: course.name,
      playerRank: rank,
      totalRacers: racers.length,
      playerFinishTime: player.finishTime,
      personalBestTime: pb.best,
      isNewBest: pb.isNewBest,
      topSpeedKmh: Math.round(speedToScaleKmh(player.topSpeed)),
      peakGForce: Number(player.peakGForce.toFixed(1)),
      standings: sorted.map((r) => ({
        id: r.id,
        name: r.name,
        isPlayer: r.isPlayer,
        paintHex: r.customization.paintHex,
        finished: r.finished,
        finishTime: r.finishTime,
        progress: Math.min(1, r.s / Math.max(1, course.totalLength)),
        topSpeedKmh: Math.round(speedToScaleKmh(r.topSpeed)),
      })),
    },
  };
}

function stepShowModeFinish(ctx: RaceFlowContext): void {
  const { flow, course, racers, player, activeShowCar, loopCount, dt, sound, particles } = ctx;
  if (!activeShowCar || !activeShowCar.inWater || flow.finishReported) return;

  const isLastCar = flow.showActiveIndex >= racers.length - 1;
  if (!isLastCar) {
    flow.showNextCarTimer += dt;
    if (flow.showNextCarTimer >= 1.6) {
      flow.showActiveIndex += 1;
      flow.showNextCarTimer = 0;
      flow.showCarElapsed = 0;
      flow.showPanningToNext = true;
      flow.showPanElapsed = 0;
    }
    return;
  }

  if (loopCount === 'endless') {
    if (flow.finishHoldTimer === 0) {
      sound.playFinishFanfare(true);
      particles.spawn(
        course.splashZone.center.x,
        4.2,
        course.splashZone.center.z,
        0,
        5.0,
        0,
        28,
        'confetti',
      );
    }
    flow.finishHoldTimer += dt;
    if (flow.finishHoldTimer >= 3.2) {
      flow.finishReported = true;
      ctx.onEndlessStageAdvance();
    }
    return;
  }

  flow.finishHoldTimer += dt;
  if (flow.finishHoldTimer >= 2.2) {
    flow.finishReported = true;
    const { rank, snapshot } = buildRaceSnapshot(course, racers, player);
    sound.playFinishFanfare(rank === 1);
    ctx.onRaceFinish(snapshot);
  }
}

function stepEndlessRaceFinish(ctx: RaceFlowContext): void {
  const { flow, course, racers, endlessStage, dt, sound, particles } = ctx;
  const carsInWaterNow = racers.filter((r) => r.inWater).length;
  if (carsInWaterNow === 0 || flow.finishReported) return;

  if (flow.finishHoldTimer === 0) {
    const leader = sortStandings(racers)[0];
    sound.playFinishFanfare(true);
    particles.spawn(
      course.splashZone.center.x,
      4.2,
      course.splashZone.center.z,
      0,
      5.0,
      0,
      28,
      'confetti',
    );
    flow.stageTransitionBanner = `Ocean Splashdown! Stage ${endlessStage} · ${leader.name} Leads!`;
  }

  flow.finishHoldTimer += dt;

  const allDone = racers.every(
    (r) => r.inWater || r.inOcean || r.hiddenForRespawn || r.stallTimer > 5.5,
  );
  if (allDone) {
    flow.allSplashedHoldTimer = (flow.allSplashedHoldTimer ?? 0) + dt;
  }

  if ((flow.allSplashedHoldTimer ?? 0) >= 2.4 || flow.finishHoldTimer >= 11.0) {
    flow.finishReported = true;
    ctx.onEndlessStageAdvance();
  }
}

function stepNormalRaceFinish(ctx: RaceFlowContext): void {
  const { flow, course, racers, player, dt, sound } = ctx;
  if (!player.inWater || flow.finishReported) return;

  if (flow.finishHoldTimer === 0) {
    flow.stageTransitionBanner = 'Ocean Splashdown!';
  }
  flow.finishHoldTimer += dt;
  if (flow.finishHoldTimer >= 2.8) {
    flow.finishReported = true;
    const { rank, snapshot } = buildRaceSnapshot(course, racers, player);
    sound.playFinishFanfare(rank === 1);
    ctx.onRaceFinish(snapshot);
  }
}

export function stepRaceFinishFlow(ctx: RaceFlowContext): void {
  if (ctx.course.isEndlessDemo) return;
  if (ctx.isShowMode) {
    stepShowModeFinish(ctx);
    return;
  }
  if (ctx.loopCount === 'endless') {
    stepEndlessRaceFinish(ctx);
    return;
  }
  stepNormalRaceFinish(ctx);
}

export function completeShowPanArrival(
  flow: RaceFlowState,
  activeShowCar: RacerState,
  autoPilot: boolean,
): void {
  flow.showPanningToNext = false;
  flow.showPanElapsed = 0;
  flow.showCarElapsed = 0;
  activateShowCar(activeShowCar);
  flow.countdown = autoPilot ? 0.25 : 0.45;
  flow.lastBeepInt = 4;
}
