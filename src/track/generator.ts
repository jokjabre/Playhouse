import { mulberry32, nextRng, v3 } from "../math/vec3";
import type { CustomTrackConfig, LoopCountSetting, TrackCourse, Vec3 } from "../types";
import { createEndlessDemoCourse } from "./endlessStream";
import {
  buildCourseFromSegments,
  clampTrackLanes,
  injectMidSegmentBoosters,
  OCEAN_CHUTE_LIP_Y,
  TRACK_MIN_ELEVATION,
  trackHalfWidthForLanes,
  type SegmentDef,
} from "./geometry";
import {
  BASE_JUMP_ADJECTIVES,
  COURSE_PRESETS,
  FALLBACK_CUSTOM_TRACK,
  NAME_ADJECTIVES,
  NAME_NOUNS,
  pickWeighted,
  type FeatureKind,
  type TrackStyle,
} from "./presets";

/**
 * Unscripted Freeform Procedural Downhill HotWheels Track Generator!
 * Zero repeating templates — every seed builds a completely original downhill ride from scratch
 * that finishes right above the turquoise ocean for an open-water splashdown!
 */
export function generateProceduralCourse(options: {
  seed: number;
  loopCount?: number | 'random';
  id?: string;
  name?: string;
  subtitle?: string;
  difficulty?: 'Beginner' | 'Intermediate' | 'Pro';
  style?: TrackStyle;
  trackLanes?: number;
  customTrack?: CustomTrackConfig;
}): TrackCourse {
  const rng = mulberry32(options.seed);
  const lanes = clampTrackLanes(options.trackLanes);
  const style: TrackStyle = options.style ?? 'anything';
  const customCfg: CustomTrackConfig = options.customTrack ?? FALLBACK_CUSTOM_TRACK;
  const loopMode = options.loopCount ?? 'random';
  const exactLoopTarget = typeof loopMode === 'number' ? Math.max(0, Math.min(8, Math.round(loopMode))) : null;

  // === DEDICATED KID-FRIENDLY BASE JUMP GENERATOR ===
  // Simple, fast, hugely rewarding straight downhill plunge with occasional loop or mini-wave
  // and a soaring launch ramp directly into the sparkling turquoise ocean!
  if (style === 'base-jump') {
    const segs: SegmentDef[] = [];
    const launchPadLength = lanes === 1 ? 20.0 : 12.0;
    const startGateS = lanes === 1 ? 19.2 : 11.6;
    let bjLoops = 0;

    segs.push({ kind: 'straight', length: launchPadLength, deltaY: lanes === 1 ? -2.0 : -1.3 });

    // Decide whether this run features a surprise vertical loop (~45% of seeds, never every single time)
    const loopBudget =
      exactLoopTarget !== null
        ? Math.min(2, exactLoopTarget)
        : rng() < 0.46
          ? rng() < 0.16
            ? 2
            : 1
          : 0;

    // Pick one of 4 distinct straight downhill slope archetypes so consecutive runs stay exciting!
    const slopeVariant = Math.floor(rng() * 4);
    if (slopeVariant === 0) {
      // Mega Sky Cliff Plunge: tall, dramatic uninterrupted drop
      segs.push({ kind: 'straight', length: 30 + rng() * 14, deltaY: -(17 + rng() * 8) });
    } else if (slopeVariant === 1) {
      // Double-Step Waterfall: steep upper chute -> turbo shelf -> second steep drop
      segs.push({ kind: 'straight', length: 16 + rng() * 8, deltaY: -(9.5 + rng() * 4.5) });
      segs.push({
        kind: 'straight',
        length: 9 + rng() * 4,
        deltaY: -1.6,
        booster: { targetSpeed: 23.0 + rng() * 3.5, power: 92 },
      });
      segs.push({ kind: 'straight', length: 16 + rng() * 8, deltaY: -(8.5 + rng() * 4.5) });
    } else if (slopeVariant === 2) {
      // Playful Wave Slope: steep drop -> gentle roller crest for a fun little pop -> plunge
      segs.push({ kind: 'straight', length: 17 + rng() * 7, deltaY: -(10.5 + rng() * 4.0) });
      segs.push({ kind: 'straight', length: 8.5 + rng() * 2.5, deltaY: 1.5 + rng() * 1.0 });
      segs.push({ kind: 'straight', length: 16 + rng() * 8, deltaY: -(9.5 + rng() * 4.0) });
    } else {
      // Rocket Launch Sprint: early turbo boost straight into a long fast downhill slope
      segs.push({
        kind: 'straight',
        length: 8.0,
        deltaY: -2.2,
        booster: { targetSpeed: 24.0 + rng() * 3.5, power: 96 },
      });
      segs.push({ kind: 'straight', length: 26 + rng() * 12, deltaY: -(13.5 + rng() * 6.5) });
    }

    if (loopBudget > 0) {
      const loopR = 4.3 + rng() * 0.7;
      for (let l = 0; l < loopBudget; l++) {
        segs.push({
          kind: 'straight',
          length: 7.5,
          deltaY: 0,
          booster: { targetSpeed: 27.5 + rng() * 2.0, power: 100 },
        });
        segs.push({ kind: 'loop', radius: Math.max(4.1, loopR - l * 0.2), lateralShift: 3.6 });
        bjLoops++;
      }
      segs.push({ kind: 'straight', length: 13 + rng() * 7, deltaY: -(5.5 + rng() * 3.5) });
    } else if (rng() < 0.34) {
      // Occasional fast straight gap hop on non-loop runs for fresh visual variety
      segs.push({
        kind: 'straight',
        length: 7.5,
        deltaY: -0.8,
        booster: { targetSpeed: 22.0 + rng() * 2.5, power: 88 },
      });
      segs.push({
        kind: 'jump',
        rampLength: 4.8 + rng() * 1.0,
        rampRise: 0.75 + rng() * 0.45,
        gapLength: 5.5 + rng() * 2.2,
        landingLength: 10.5 + rng() * 2.5,
        landingDrop: 3.8 + rng() * 1.6,
      });
    }

    // Varied ocean launch kicker ramp (low fast skim, classic ski jump, or towering sky launch!)
    const jumpStyleRoll = rng();
    const kickerLength = jumpStyleRoll < 0.33 ? 6.5 : jumpStyleRoll < 0.7 ? 7.8 : 8.8;
    const kickerRise =
      jumpStyleRoll < 0.33
        ? 1.1 + rng() * 0.4
        : jumpStyleRoll < 0.7
          ? 1.7 + rng() * 0.55
          : 2.3 + rng() * 0.65;
    const finishLipY =
      jumpStyleRoll < 0.33
        ? 4.6 + rng() * 1.2
        : jumpStyleRoll < 0.7
          ? 6.4 + rng() * 1.8
          : 8.5 + rng() * 2.0;

    segs.push({
      kind: 'straight',
      length: 10.0 + rng() * 4.0,
      deltaY: -2.0,
      booster: { targetSpeed: 22.5 + rng() * 4.0, power: 92 },
    });
    segs.push({
      kind: 'kicker',
      length: kickerLength,
      rise: kickerRise,
    });

    const bjAdj = BASE_JUMP_ADJECTIVES[Math.abs(options.seed) % BASE_JUMP_ADJECTIVES.length];
    const baseName =
      options.name ?? (bjLoops > 0 ? `${bjAdj} Loop Jump` : `${bjAdj} Base Jump`);

    return buildCourseFromSegments({
      id: options.id ?? `seed-${options.seed}-base-jump-${lanes}L`,
      name: baseName,
      subtitle:
        options.subtitle ??
        `Fast straight ocean base jump · ${bjLoops > 0 ? `${bjLoops} ${bjLoops === 1 ? 'loop' : 'loops'} & ` : ''}big splashdown`,
      difficulty: options.difficulty ?? (bjLoops > 0 ? 'Intermediate' : 'Beginner'),
      parTimeSec: bjLoops > 0 ? 7.5 : 5.5,
      startPos: v3(0, 0, 0),
      startYawDeg: 0,
      segments: segs,
      trackLanes: lanes,
      startGateS,
      finishLipY,
      seed: options.seed,
      isProcedural: true,
    });
  }

  const customLoopBudget =
    customCfg.loops <= 0
      ? 0
      : Math.max(
          1,
          Math.min(
            8,
            Math.round((customCfg.loops / 10) * Math.max(2, customCfg.lengthMeters / 85)),
          ),
        );

  const seedLoopAppetite =
    style === 'custom'
      ? customLoopBudget
      : style === 'show-jumping'
        ? 0
        : style === 'jumps-slopes'
          ? rng() < 0.65
            ? 0
            : 1 + Math.floor(rng() * 2)
          : style === 'grand-flow'
            ? rng() < 0.55
              ? 0
              : 1 + Math.floor(rng() * 2)
            : style === 'stunt-park'
              ? 2 + Math.floor(rng() * 3)
              : rng() < 0.35
                ? 0
                : rng() < 0.6
                  ? 1
                  : rng() < 0.85
                    ? 2 + Math.floor(rng() * 2)
                    : 4;

  const targetLoopBudget = exactLoopTarget !== null ? exactLoopTarget : seedLoopAppetite;
  let loopsPlaced = 0;

  const segments: SegmentDef[] = [];
  let estLength = 0;
  let yawDeg = 0;
  let lastFeature: FeatureKind | null = null;

  const pushSeg = (seg: SegmentDef) => {
    segments.push(seg);
    if (seg.kind === 'straight') {
      estLength += Math.hypot(seg.length, seg.deltaY ?? 0);
    } else if (seg.kind === 'turn') {
      const arc = (seg.radius * (Math.abs(seg.angleDeg) * Math.PI)) / 180;
      estLength += Math.hypot(arc, seg.deltaY ?? 0);
      yawDeg += seg.angleDeg;
    } else if (seg.kind === 'loop') {
      estLength += Math.PI * 2 * seg.radius;
    } else if (seg.kind === 'kicker') {
      estLength += Math.hypot(seg.length, seg.rise);
    } else if (seg.kind === 'jump') {
      estLength += seg.rampLength + seg.gapLength + seg.landingLength;
    }
  };

  // === 1. SPACIOUS LAUNCH PAD (fits 1..12 cars across 1..10 lanes) + RANDOMIZED OPENING DROP ===
  const launchPadLength = lanes === 1 ? 22.0 : 13.0;
  const startGateS = lanes === 1 ? 21.2 : 12.6;
  pushSeg({ kind: 'straight', length: launchPadLength, deltaY: lanes === 1 ? -1.8 : -1.1 });

  if (style === 'custom') {
    // Honor Custom sliders right from the opening drop (never inject turns/hills if user set them to 0!)
    const canOpenTurn = customCfg.turns > 0 || customCfg.helixes > 0;
    const canOpenHill = customCfg.hills > 0;
    const openRoll = rng();
    if (canOpenTurn && openRoll < 0.34) {
      const dir = rng() < 0.5 ? 1 : -1;
      pushSeg({ kind: 'straight', length: 9 + rng() * 5, deltaY: -3.4 });
      pushSeg({
        kind: 'turn',
        radius: 20 + rng() * 10,
        angleDeg: dir * (38 + Math.round(rng() * 38)),
        deltaY: -(5.2 + rng() * 3.2),
        bankDeg: 25 + Math.round(rng() * 10),
      });
    } else if (canOpenHill && openRoll < 0.6) {
      pushSeg({ kind: 'straight', length: 12, deltaY: -5.2 });
      pushSeg({ kind: 'straight', length: 10, deltaY: 1.4 });
      pushSeg({ kind: 'straight', length: 15, deltaY: -6.2 });
    } else {
      const steepBoost = customCfg.slopes >= 6 ? 1.25 : 0.9;
      pushSeg({
        kind: 'straight',
        length: 16 + rng() * 10,
        deltaY: -(6.5 + rng() * 4.5) * steepBoost,
      });
    }
  } else {
    const openStyle = rng();
    if (openStyle < 0.38) {
      pushSeg({ kind: 'straight', length: 18 + rng() * 14, deltaY: -(7.5 + rng() * 5.0) });
    } else if (openStyle < 0.72) {
      const dir = rng() < 0.5 ? 1 : -1;
      pushSeg({ kind: 'straight', length: 10 + rng() * 6, deltaY: -3.5 });
      pushSeg({
        kind: 'turn',
        radius: 20 + rng() * 10,
        angleDeg: dir * (40 + Math.round(rng() * 40)),
        deltaY: -(5.5 + rng() * 3.5),
        bankDeg: 26 + Math.round(rng() * 10),
      });
    } else {
      pushSeg({ kind: 'straight', length: 12, deltaY: -5.2 });
      pushSeg({ kind: 'straight', length: 10, deltaY: 1.4 });
      pushSeg({ kind: 'straight', length: 16, deltaY: -6.8 });
    }
  }

  const targetLength =
    style === 'custom'
      ? Math.max(75, customCfg.lengthMeters - 30)
      : Math.max(330 + rng() * 190, targetLoopBudget * 75 + 240);

  let guardSteps = 0;
  const maxSteps = style === 'custom' ? 36 : 28;
  while (estLength < targetLength && guardSteps < maxSteps) {
    guardSteps++;

    const remainingLength = Math.max(1, targetLength - estLength);
    const loopsRemaining = Math.max(0, targetLoopBudget - loopsPlaced);

    let wPlunge = 1.3;
    let wStraight = 1.4;
    let wHills = 1.3;
    let wShowJump = 0.0;
    let wJump = 1.35;
    let wTurn = 1.5;
    let wChicane = 1.0;
    let wHelix = 0.65;
    let wBooster = 0.85;
    let wLoop = loopsRemaining > 0 ? 1.15 : 0;

    if (style === 'custom') {
      wPlunge = customCfg.slopes;
      wStraight = customCfg.straights;
      wHills = customCfg.hills;
      wJump = customCfg.jumps * 0.65;
      wShowJump = customCfg.jumps * 0.35;
      wTurn = customCfg.turns * 0.72;
      wChicane = customCfg.turns * 0.48;
      wHelix = customCfg.helixes * 0.75;
      wBooster = customCfg.boosters * 0.85;
      wLoop = loopsRemaining > 0 && customCfg.loops > 0 ? customCfg.loops * 0.95 : 0;

      // Graceful fallback when every element slider is 0 -> smooth straight slope
      const totalCustomWeight =
        wPlunge + wStraight + wHills + wJump + wShowJump + wTurn + wChicane + wHelix + wBooster + wLoop;
      if (totalCustomWeight <= 0) {
        wStraight = 1.0;
      }
    } else if (style === 'show-jumping') {
      wShowJump = 4.6;
      wHills = 1.8;
      wPlunge = 1.2;
      wJump = 0.0;
      wStraight = 0.5;
      wTurn = 1.1;
      wChicane = 0.4;
      wHelix = 0.0;
      wBooster = 0.4;
      wLoop = loopsRemaining > 0 ? 1.4 : 0;
    } else if (style === 'jumps-slopes') {
      wJump = 2.4;
      wShowJump = 0.7;
      wHills = 2.1;
      wPlunge = 1.8;
      wHelix = 0.4;
    } else if (style === 'grand-flow') {
      wStraight = 2.2;
      wTurn = 2.2;
      wChicane = 1.8;
      wHelix = 1.5;
      wJump = 0.9;
    } else if (style === 'stunt-park') {
      wJump = 2.0;
      wBooster = 1.5;
      wLoop = loopsRemaining > 0 ? 2.1 : 0;
    }

    if (
      (exactLoopTarget !== null || (style === 'custom' && customCfg.loops >= 4)) &&
      loopsRemaining > 0 &&
      remainingLength < loopsRemaining * 70 + 60
    ) {
      wLoop = Math.max(wLoop, 8.0);
    }

    if (lastFeature === 'descending-helix') wHelix *= 0.15;
    if (lastFeature === 'booster-straight') wBooster *= 0.1;
    if (lastFeature === 's-chicane') wChicane *= 0.35;
    if (lastFeature === 'sweeping-turn') wTurn *= 0.55;

    const chosen = pickWeighted<FeatureKind>(
      [
        { item: 'steep-plunge', weight: wPlunge },
        { item: 'long-straight', weight: wStraight },
        { item: 'camelback-hills', weight: wHills },
        { item: 'show-jump-series', weight: wShowJump },
        { item: 'jump-combo', weight: wJump },
        { item: 'sweeping-turn', weight: wTurn },
        { item: 's-chicane', weight: wChicane },
        { item: 'descending-helix', weight: wHelix },
        { item: 'loop-combo', weight: wLoop },
        { item: 'booster-straight', weight: wBooster },
      ],
      rng,
    );

    if (chosen === 'steep-plunge') {
      pushSeg({
        kind: 'straight',
        length: 16 + rng() * 14,
        deltaY: -(6.8 + rng() * 6.0),
      });
      if (rng() < 0.35) {
        pushSeg({ kind: 'straight', length: 12 + rng() * 10, deltaY: -(1.5 + rng() * 2.0) });
      }
    } else if (chosen === 'long-straight') {
      const streak = rng() < 0.35 ? 2 : 1;
      for (let k = 0; k < streak; k++) {
        pushSeg({
          kind: 'straight',
          length: 16 + rng() * 18,
          deltaY: -(2.0 + rng() * 3.8),
        });
      }
    } else if (chosen === 'camelback-hills') {
      const hills = style === 'show-jumping' ? 2 + Math.floor(rng() * 2) : 2 + Math.floor(rng() * 3);
      for (let h = 0; h < hills; h++) {
        if (style === 'show-jumping') {
          // Calibrated flow hills: smooth climb into a long, generous downslope catch ramp so airborne crests land directly on the downslope!
          pushSeg({ kind: 'straight', length: 10.5 + rng() * 3.0, deltaY: 2.0 + rng() * 1.1 });
          pushSeg({ kind: 'straight', length: 15.0 + rng() * 4.0, deltaY: -(5.6 + rng() * 2.2) });
        } else {
          pushSeg({ kind: 'straight', length: 9 + rng() * 5, deltaY: -(3.6 + rng() * 2.6) });
          pushSeg({ kind: 'straight', length: 8 + rng() * 5, deltaY: 1.4 + rng() * 1.4 });
        }
      }
      pushSeg({ kind: 'straight', length: 13 + rng() * 7, deltaY: -(4.8 + rng() * 2.5) });
    } else if (chosen === 'show-jump-series') {
      // Engineered ski-jump / Trackmania-style downslope landings: cars launch cleanly and touch down directly onto a long descending catch slope!
      const streak = 2 + (rng() < 0.45 ? 1 : 0);
      for (let j = 0; j < streak; j++) {
        pushSeg({
          kind: 'straight',
          length: 8.5,
          deltaY: -0.9,
          booster: { targetSpeed: 21.5 + rng() * 2.5, power: 90 },
        });
        const rampLength = 5.4 + rng() * 1.1;
        const rampRise = 0.95 + rng() * 0.45;
        const gapLength = 6.8 + rng() * 2.2;
        const landingLength = 14.2 + rng() * 2.6;
        const landingDrop = 4.6 + rng() * 1.6;
        pushSeg({
          kind: 'jump',
          rampLength,
          rampRise,
          gapLength,
          landingLength,
          landingDrop,
        });
        pushSeg({
          kind: 'straight',
          length: 9.0 + rng() * 4.0,
          deltaY: -(2.4 + rng() * 1.4),
        });
      }
    } else if (chosen === 'jump-combo') {
      const streakRoll = rng();
      const jumpStreak = streakRoll < 0.52 ? 1 : streakRoll < 0.84 ? 2 : 3;

      for (let j = 0; j < jumpStreak; j++) {
        const useBooster = j === 0 ? rng() < 0.58 : rng() < 0.45;
        if (useBooster) {
          pushSeg({
            kind: 'straight',
            length: 7.5,
            deltaY: -0.6,
            booster: { targetSpeed: 20.5 + rng() * 4.5, power: 82 },
          });
        } else {
          pushSeg({ kind: 'straight', length: 12 + rng() * 6, deltaY: -(4.8 + rng() * 2.4) });
        }

        const rampLength = 4.6 + rng() * 1.8;
        const rampRise = 0.62 + rng() * 0.78;
        const gapLength = 5.2 + rng() * 4.2;
        const landingDrop = 2.8 + rng() * 2.6;
        pushSeg({
          kind: 'jump',
          rampLength,
          rampRise,
          gapLength,
          landingLength: 8.5 + rng() * 3.0,
          landingDrop,
        });

        pushSeg({
          kind: 'straight',
          length: j < jumpStreak - 1 ? 8 + rng() * 5 : 10 + rng() * 8,
          deltaY: -(2.2 + rng() * 2.0),
        });
      }
    } else if (chosen === 'sweeping-turn') {
      let dir = rng() < 0.5 ? 1 : -1;
      if (yawDeg > 115) dir = -1;
      else if (yawDeg < -115) dir = 1;
      const angle = 35 + Math.round(rng() * 75);
      const radius = 18 + rng() * 16;
      const drop = -(3.8 + (angle / 90) * 5.2 + rng() * 2.0);
      pushSeg({
        kind: 'turn',
        radius,
        angleDeg: dir * angle,
        deltaY: drop,
        bankDeg: 22 + Math.round(rng() * 16),
      });
    } else if (chosen === 's-chicane') {
      let dir = rng() < 0.5 ? 1 : -1;
      const bends = rng() < 0.4 ? 3 : 2;
      for (let b = 0; b < bends; b++) {
        const ang = 32 + Math.round(rng() * 32);
        pushSeg({
          kind: 'turn',
          radius: 17 + rng() * 9,
          angleDeg: dir * ang,
          deltaY: -(3.2 + rng() * 2.2),
          bankDeg: 24 + Math.round(rng() * 10),
        });
        if (rng() < 0.45) {
          pushSeg({ kind: 'straight', length: 6 + rng() * 6, deltaY: -1.6 });
        }
        dir = -dir;
      }
    } else if (chosen === 'descending-helix') {
      const dir = rng() < 0.5 ? 1 : -1;
      const ang = 210 + Math.round(rng() * 110);
      const radius = 19 + rng() * 8;
      pushSeg({
        kind: 'turn',
        radius,
        angleDeg: dir * ang,
        deltaY: -(15.5 + rng() * 7.5),
        bankDeg: 34 + Math.round(rng() * 6),
      });
      pushSeg({ kind: 'straight', length: 12 + rng() * 8, deltaY: -3.2 });
    } else if (chosen === 'loop-combo' && loopsRemaining > 0) {
      const maxChain = Math.min(loopsRemaining, 3);
      let chainCount = 1;
      if (maxChain >= 2) {
        const r = rng();
        if (maxChain >= 3 && r < 0.22) chainCount = 3;
        else if (r < 0.52) chainCount = 2;
      }

      const loopR = 4.4 + rng() * 0.9;
      for (let l = 0; l < chainCount; l++) {
        const rHere = Math.max(4.2, loopR - l * 0.2);
        const boostTarget = 26.8 + (rHere - 4.4) * 2.2;
        pushSeg({
          kind: 'straight',
          length: 7.5,
          deltaY: 0,
          booster: { targetSpeed: boostTarget, power: 100 },
        });
        pushSeg({ kind: 'loop', radius: rHere, lateralShift: 3.6 });
        loopsPlaced++;
      }
      pushSeg({ kind: 'straight', length: 11 + rng() * 9, deltaY: -(2.8 + rng() * 2.4) });
    } else if (chosen === 'booster-straight') {
      pushSeg({
        kind: 'straight',
        length: 8.0,
        deltaY: -0.5,
        booster: { targetSpeed: 23.0 + rng() * 4.0, power: 88 },
      });
      pushSeg({ kind: 'straight', length: 12 + rng() * 10, deltaY: -(2.5 + rng() * 2.5) });
    }

    lastFeature = chosen;
  }

  while (exactLoopTarget !== null && loopsPlaced < exactLoopTarget) {
    const rHere = 4.6 + rng() * 0.5;
    pushSeg({
      kind: 'straight',
      length: 7.5,
      deltaY: 0,
      booster: { targetSpeed: 27.5, power: 100 },
    });
    pushSeg({ kind: 'loop', radius: rHere, lateralShift: 3.6 });
    loopsPlaced++;
    pushSeg({ kind: 'straight', length: 11.0, deltaY: -3.0 });
  }

  // === 3. FINAL DOWNHILL APPROACH & OPEN-OCEAN CHUTE OR SKY KICKER ===
  let finishLipY = OCEAN_CHUTE_LIP_Y;
  if (style === 'custom' && customCfg.oceanJump > 0) {
    const t = customCfg.oceanJump / 10;
    pushSeg({
      kind: 'straight',
      length: 11.0,
      deltaY: -2.4,
      booster:
        customCfg.boosters > 0 || customCfg.oceanJump >= 3
          ? { targetSpeed: 20.5 + t * 5.0, power: 86 }
          : undefined,
    });
    pushSeg({
      kind: 'kicker',
      length: 6.2 + t * 2.8,
      rise: 0.75 + t * 2.1,
    });
    finishLipY = OCEAN_CHUTE_LIP_Y + 0.8 + t * 5.8;
  } else {
    pushSeg({
      kind: 'straight',
      length: 12.0,
      deltaY: -3.2,
      booster:
        style === 'custom' && customCfg.boosters === 0
          ? undefined
          : { targetSpeed: 18.5, power: 72 },
    });
    pushSeg({ kind: 'straight', length: 10.0, deltaY: -2.4 });
  }

  // Place mid-straight & mid-hill speed burst gates (skip in Custom mode when user explicitly set Boosters to 0)
  if (!(style === 'custom' && customCfg.boosters === 0)) {
    injectMidSegmentBoosters(segments, 1);
  }

  const adj = NAME_ADJECTIVES[Math.abs(options.seed) % NAME_ADJECTIVES.length];
  const noun = NAME_NOUNS[Math.abs(Math.floor(options.seed / 7)) % NAME_NOUNS.length];
  const baseName = options.name ?? (style === 'custom' ? `Custom ${adj} ${noun}` : `${adj} ${noun}`);
  const estPar = Number((estLength / 15.5).toFixed(1));

  return buildCourseFromSegments({
    id: options.id ?? `seed-${options.seed}-${style}-${lanes}L`,
    name: baseName,
    subtitle:
      options.subtitle ??
      `Unscripted ocean coaster · ${loopsPlaced} ${loopsPlaced === 1 ? 'loop' : 'loops'} & ocean plunge`,
    difficulty:
      options.difficulty ?? (loopsPlaced >= 3 ? 'Pro' : loopsPlaced >= 1 ? 'Intermediate' : 'Beginner'),
    parTimeSec: estPar,
    startPos: v3(0, 0, 0),
    startYawDeg: 0,
    segments,
    trackLanes: lanes,
    startGateS,
    finishLipY,
    seed: options.seed,
    isProcedural: true,
  });
}

/**
 * Endless On-The-Fly Streaming Demo Track Course (NO water, NO finish line!)
 * Designed for the interactive Physics Lab so cars drive forever across randomly streamed
 * hills, jumps, banked sweeps, boosters, and occasional loops while the user tweaks physics live!
 */

export const TRACK_COURSES: TrackCourse[] = [
  generateProceduralCourse({ seed: 104729, style: 'anything', loopCount: 'random' }),
  generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 }),
  generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 'random' }),
  generateProceduralCourse({ seed: 517331, style: 'stunt-park', loopCount: 3 }),
];

export function resolveCourse(
  styleId: string,
  loopSetting: LoopCountSetting,
  proceduralSeed: number,
  endlessStage = 1,
  trackLanes = 2,
  customTrack?: CustomTrackConfig,
): TrackCourse {
  const preset = COURSE_PRESETS.find((p) => p.id === styleId) ?? COURSE_PRESETS[0];
  const lanes = clampTrackLanes(trackLanes);

  if (preset.id === 'endless-no-finish') {
    return createEndlessDemoCourse(proceduralSeed, 'anything', lanes, customTrack);
  }

  if (loopSetting === 'endless') {
    const stageSeed = (proceduralSeed + (endlessStage - 1) * 7919) >>> 0;
    const styles: TrackStyle[] = ['anything', 'show-jumping', 'jumps-slopes', 'grand-flow', 'stunt-park'];
    const stageStyle = preset.id === 'anything' ? styles[stageSeed % styles.length] : preset.id;
    return generateProceduralCourse({
      seed: stageSeed,
      loopCount: 'random',
      style: stageStyle,
      trackLanes: lanes,
      customTrack,
      id: `endless-${endlessStage}-${stageSeed}-${lanes}L`,
    });
  }

  return generateProceduralCourse({
    seed: proceduralSeed,
    loopCount: loopSetting,
    style: preset.id,
    trackLanes: lanes,
    customTrack,
    id: `seed-${proceduralSeed}-${preset.id}-${loopSetting}-${lanes}L`,
  });
}

export function getCourseById(id: string): TrackCourse {
  return TRACK_COURSES.find((c) => c.id === id) ?? TRACK_COURSES[0];
}
