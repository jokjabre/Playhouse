import { add, scale, v3 } from "../math/vec3";
import { sampleTrackAt } from "../track";
import type { CarCustomization, RacerState, TrackCourse } from "../types";
import { RIVAL_PRESETS } from "./carPresets";
import { computeCarPhysicsSpec, randomizeCarStats } from "./carSpec";

export function createStartingGrid(
  course: TrackCourse,
  playerCustomization: CarCustomization,
  carCount = 6,
  options?: {
    randomizeStats?: boolean;
    rng?: () => number;
    roster?: CarCustomization[];
  },
): RacerState[] {
  const count = Math.max(1, Math.min(16, Math.round(carCount)));
  const hasExplicitRoster = Boolean(options?.roster && options.roster.length > 0);
  const configs: Array<{ custom: CarCustomization; isPlayer: boolean; id: string }> = [];

  if (hasExplicitRoster && options?.roster) {
    for (let i = 0; i < count; i++) {
      configs.push({
        id: i === 0 ? 'player' : `rival-${i}`,
        custom: options.roster[i % options.roster.length],
        isPlayer: i === 0,
      });
    }
  } else {
    configs.push({ id: 'player', custom: playerCustomization, isPlayer: true });
    for (let i = 0; i < count - 1; i++) {
      configs.push({
        id: `rival-${i + 1}`,
        custom: RIVAL_PRESETS[i % RIVAL_PRESETS.length],
        isPlayer: false,
      });
    }
  }

  const ordered = [...configs];
  if (!hasExplicitRoster && ordered.length >= 3) {
    const playerEntry = ordered.shift()!;
    ordered.splice(Math.min(2, ordered.length), 0, playerEntry);
  }

  const racers: RacerState[] = [];
  const lanes = Math.max(1, Math.min(10, course.trackLanes ?? Math.round(course.trackHalfWidth / 0.7)));
  const cols = Math.min(lanes, ordered.length);
  const rows = Math.ceil(ordered.length / cols);
  const rowSpacing = 1.55;
  const maxFrontS = Math.max(4.5, (course.startGateS ?? 12.6) - 1.0);
  const frontS = Math.min(maxFrontS, Math.max(4.5, 2.2 + rows * rowSpacing));
  const laneWidth = (course.trackHalfWidth * 2) / lanes;
  const firstLane = Math.floor((lanes - cols) / 2);

  for (let slot = 0; slot < ordered.length; slot++) {
    const entry = ordered[slot];
    const row = Math.floor(slot / cols);
    const col = slot % cols;
    const startS = Math.max(0.7, frontS - row * rowSpacing);
    const rawLaneCenter = -course.trackHalfWidth + (firstLane + col + 0.5) * laneWidth;
    const lateral =
      ordered.length === 1 || cols === 1
        ? 0
        : rawLaneCenter * (lanes <= 2 ? 0.89 : 0.96);
    const sample = sampleTrackAt(course, startS);
    const pos = add(
      add(sample.pos, scale(sample.right, lateral)),
      scale(sample.normal, 0.04),
    );

    const rng = options?.rng ?? Math.random;
    const finalCustom = options?.randomizeStats
      ? randomizeCarStats(entry.custom, {
          randomizeParts: !entry.isPlayer && !hasExplicitRoster,
          rng,
        })
      : { ...entry.custom };

    racers.push({
      id: entry.id,
      name: finalCustom.name,
      isPlayer: entry.isPlayer,
      customization: finalCustom,
      spec: computeCarPhysicsSpec(finalCustom),
      s: startS,
      lateral,
      lateralVel: 0,
      speed: 0,
      airborne: false,
      airTime: 0,
      loopDetached: false,
      inOcean: false,
      oceanTimer: 0,
      justSplashedOcean: false,
      hiddenForRespawn: false,
      waitingToStart: false,
      spawnPopTimer: 0,
      respawning: false,
      respawnProgress: 0,
      respawnStartPos: { ...pos },
      respawnTargetS: startS,
      justRespawned: false,
      divingToOcean: false,
      inWater: false,
      waterAge: 0,
      justSplashed: false,
      pos,
      vel: v3(0, 0, 0),
      forward: { ...sample.tangent },
      up: { ...sample.normal },
      right: { ...sample.right },
      pitchOffset: 0,
      rollOffset: 0,
      yawOffset: 0,
      pitchVel: 0,
      rollVel: 0,
      yawVel: 0,
      normalOffset: 0,
      normalVel: 0,
      bounceCount: 0,
      wheelSpin: 0,
      gForce: 1.0,
      peakGForce: 1.0,
      topSpeed: 0,
      inBooster: false,
      drafting: false,
      rubberBandActive: false,
      kineticCharge: 0.35,
      wallScrub: 0,
      justBoosted: false,
      justLandedImpact: 0,
      stallTimer: 0,
      finished: false,
      finishTime: 0,
      checkpointIndex: 0,
      aiLaneTarget: lateral,
      aiSkill: options?.randomizeStats ? 0.90 + (options?.rng ?? Math.random)() * 0.10 : 0.93 + (slot % 3) * 0.035,
      aiLaneTimer: 0.6 + slot * 0.25,
    });
  }

  return racers;
}

export function prepareShowModeGrid(racers: RacerState[]): RacerState[] {
  for (let idx = 0; idx < racers.length; idx++) {
    racers[idx].waitingToStart = idx > 0;
  }
  return racers;
}

export function activateShowCar(racer: RacerState): void {
  racer.waitingToStart = false;
  racer.speed = 0;
  racer.lateralVel = 0;
  racer.vel = v3(0, 0, 0);
  racer.stallTimer = 0;
}

export function sortStandings(racers: RacerState[]): RacerState[] {
  return [...racers].sort((a, b) => {
    if (a.finished && b.finished) return a.finishTime - b.finishTime;
    if (a.finished) return -1;
    if (b.finished) return 1;
    return b.s - a.s;
  });
}
