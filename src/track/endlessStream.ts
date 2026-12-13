import { nextRng, v3 } from "../math/vec3";
import type {
  BoosterPlacement,
  CustomTrackConfig,
  LoopPlacement,
  TrackChunkSlice,
  TrackCourse,
  TrackObstaclePlacement,
  TrackSample,
} from "../types";
import {
  appendSegmentsToArrays,
  clampTrackLanes,
  generateTrackObstacles,
  injectMidSegmentBoosters,
  recomputeCurvatures,
  trackHalfWidthForLanes,
  type BuilderCursor,
  type SegmentDef,
} from "./geometry";
import { FALLBACK_CUSTOM_TRACK, pickWeighted, type FeatureKind, type TrackStyle } from "./presets";

export function createEndlessDemoCourse(
  seed: number,
  style: TrackStyle = 'anything',
  trackLanes = 2,
  customTrack?: CustomTrackConfig,
): TrackCourse {
  const lanes = clampTrackLanes(trackLanes);
  const halfWidth = trackHalfWidthForLanes(lanes);
  const launchPadLength = lanes === 1 ? 22.0 : 13.0;
  const startGateS = lanes === 1 ? 21.2 : 12.6;
  const rngBox = { s: seed >>> 0 };
  const samples: TrackSample[] = [];
  const boosters: BoosterPlacement[] = [];
  const loops: LoopPlacement[] = [];
  const cursor: BuilderCursor = {
    pos: v3(0, 26, 0),
    yaw: 0,
    s: 0,
    segmentIndex: 0,
  };

  // Opening spacious launch pad + booster plunge so demo pack gets straight into action!
  const openingSegs: SegmentDef[] = [
    { kind: 'straight', length: launchPadLength, deltaY: lanes === 1 ? -1.7 : -1.0 },
    { kind: 'straight', length: 18.0, deltaY: -6.5 },
    { kind: 'straight', length: 10.0, deltaY: -1.5, booster: { targetSpeed: 21.5, power: 84 } },
  ];
  const jumpCount = appendSegmentsToArrays(cursor, openingSegs, samples, boosters, loops, halfWidth);
  recomputeCurvatures(samples, 0);

  const obstacles: TrackObstaclePlacement[] = [];

  const initialChunk: TrackChunkSlice = {
    id: 0,
    sStart: 0,
    sEnd: cursor.s,
    sampleStartIndex: 0,
    sampleEndIndex: samples.length - 1,
    boosterStartIndex: 0,
    boosterEndIndex: boosters.length,
    loopStartIndex: 0,
    loopEndIndex: loops.length,
    obstacleStartIndex: 0,
    obstacleEndIndex: 0,
  };

  const effectiveStyle: TrackStyle = style === 'endless-no-finish' ? 'anything' : style;
  const course: TrackCourse = {
    id: `demo-endless-${seed}-${lanes}L`,
    name: 'Endless Sky Coaster',
    subtitle: 'Infinite on-the-fly coaster with no water and no finish line',
    difficulty: 'Intermediate',
    parTimeSec: 0,
    totalLength: cursor.s,
    trackHalfWidth: halfWidth,
    trackLanes: lanes,
    startGateS,
    samples,
    boosters,
    loops,
    obstacles,
    checkpoints: [],
    startElevation: 26,
    loopCount: loops.length,
    jumpCount,
    splashZone: { center: v3(0, -100, 0), radius: 1, waterLevel: -100, entryForward: v3(1, 0, 0) },
    isEndlessDemo: true,
    streamCursor: {
      pos: { ...cursor.pos },
      yaw: cursor.yaw,
      s: cursor.s,
      segmentIndex: cursor.segmentIndex,
      rngState: rngBox.s,
      chunkId: 1,
      style: effectiveStyle,
      lastFeature: null,
      customTrack: customTrack ? { ...customTrack } : undefined,
    },
    chunks: [initialChunk],
    seed,
    isProcedural: true,
  };

  // Pre-stream 3 generous chunks (~450m) ahead immediately!
  appendEndlessDemoChunk(course);
  appendEndlessDemoChunk(course);
  appendEndlessDemoChunk(course);

  return course;
}

/**
 * Generates & appends one fresh ~140-185m chunk onto an Endless Demo Track on the fly!
 * Balances elevation gracefully between Y = 12..48 with powered climbs and exciting drops so it runs forever!
 */
export function appendEndlessDemoChunk(course: TrackCourse): TrackChunkSlice | null {
  if (!course.isEndlessDemo || !course.streamCursor || !course.chunks) return null;

  const sc = course.streamCursor;
  const rngBox = { s: sc.rngState };
  const rng = () => nextRng(rngBox);
  const rawStyle = (sc.style as TrackStyle) || 'anything';
  const style: TrackStyle = rawStyle === 'endless-no-finish' ? 'anything' : rawStyle;

  const sampleStartIndex = Math.max(0, course.samples.length - 1);
  const sStart = course.samples[sampleStartIndex]?.s ?? sc.s;
  const boosterStartIndex = course.boosters.length;
  const loopStartIndex = course.loops.length;

  const segments: SegmentDef[] = [];
  let estLen = 0;
  let simY = sc.pos.y;
  let yawDeg = (sc.yaw * 180) / Math.PI;
  let lastFeature = sc.lastFeature as FeatureKind | null;

  const pushSeg = (seg: SegmentDef) => {
    segments.push(seg);
    if (seg.kind === 'straight') {
      estLen += Math.hypot(seg.length, seg.deltaY ?? 0);
      simY += seg.deltaY ?? 0;
    } else if (seg.kind === 'turn') {
      const arc = (seg.radius * (Math.abs(seg.angleDeg) * Math.PI)) / 180;
      estLen += Math.hypot(arc, seg.deltaY ?? 0);
      simY += seg.deltaY ?? 0;
      yawDeg += seg.angleDeg;
    } else if (seg.kind === 'loop') {
      estLen += Math.PI * 2 * seg.radius;
    } else if (seg.kind === 'jump') {
      estLen += seg.rampLength + seg.gapLength + seg.landingLength;
      simY += seg.rampRise - seg.landingDrop;
    }
  };

  // Gently keep altitude inside a clean endless sky band [14..46]
  if (simY < 16) {
    pushSeg({
      kind: 'straight',
      length: 9.0,
      deltaY: 0.4,
      booster: { targetSpeed: 24.5, power: 95 },
    });
    pushSeg({
      kind: 'straight',
      length: 22.0,
      deltaY: 11.5 + rng() * 5.0,
    });
    pushSeg({ kind: 'straight', length: 10.0, deltaY: -1.5 });
  } else if (simY > 46) {
    pushSeg({ kind: 'straight', length: 20.0, deltaY: -(10.0 + rng() * 4.5) });
  }

  const targetChunkLen = 145 + rng() * 45;
  let guard = 0;

  while (estLen < targetChunkLen && guard < 8) {
    guard++;

    let wPlunge = simY > 24 ? 1.3 : 0.45;
    let wStraight = 1.25;
    let wHills = 1.45;
    let wShowJump = 0.0;
    let wJump = 1.7;
    let wTurn = 1.5;
    let wChicane = 1.1;
    let wBooster = 0.95;
    let wLoop = 0.85;

    if (style === 'custom') {
      const cfg = sc.customTrack ?? FALLBACK_CUSTOM_TRACK;
      wPlunge = simY > 22 ? cfg.slopes : cfg.slopes * 0.45;
      wStraight = cfg.straights;
      wHills = cfg.hills;
      wJump = cfg.jumps * 0.65;
      wShowJump = cfg.jumps * 0.35;
      wTurn = cfg.turns * 0.72 + cfg.helixes * 0.4;
      wChicane = cfg.turns * 0.48;
      wBooster = cfg.boosters * 0.85;
      wLoop = cfg.loops * 0.85;
      if (wPlunge + wStraight + wHills + wJump + wShowJump + wTurn + wChicane + wBooster + wLoop <= 0) {
        wStraight = 1.0;
      }
    } else if (style === 'base-jump') {
      wPlunge = simY > 22 ? 3.2 : 1.0;
      wStraight = 2.0;
      wHills = 0.8;
      wJump = 2.2;
      wShowJump = 1.4;
      wTurn = 0.0;
      wChicane = 0.0;
      wBooster = 1.6;
      wLoop = 0.9;
    } else if (style === 'show-jumping') {
      wShowJump = 4.8;
      wHills = 2.0;
      wJump = 0.0;
      wTurn = 1.1;
      wChicane = 0.35;
      wLoop = 0.0;
      wPlunge = simY > 28 ? 1.0 : 0.25;
      wBooster = 0.4;
    } else if (style === 'jumps-slopes') {
      wJump = 2.6;
      wShowJump = 0.8;
      wHills = 2.2;
      wLoop = 0.3;
    } else if (style === 'grand-flow') {
      wStraight = 2.1;
      wTurn = 2.3;
      wChicane = 1.9;
      wLoop = 0.35;
    } else if (style === 'stunt-park') {
      wJump = 2.1;
      wLoop = 1.9;
      wBooster = 1.4;
    }

    if (lastFeature === 'loop-combo') wLoop *= 0.2;
    if (lastFeature === 'booster-straight') wBooster *= 0.15;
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
        { item: 'loop-combo', weight: wLoop },
        { item: 'booster-straight', weight: wBooster },
      ],
      rng,
    );

    if (chosen === 'steep-plunge') {
      pushSeg({ kind: 'straight', length: 18 + rng() * 12, deltaY: -(6.5 + rng() * 4.5) });
    } else if (chosen === 'long-straight') {
      pushSeg({
        kind: 'straight',
        length: 18 + rng() * 14,
        deltaY: simY < 20 ? 1.5 : -(2.2 + rng() * 2.5),
      });
    } else if (chosen === 'camelback-hills') {
      const hills = 2 + Math.floor(rng() * 2);
      for (let h = 0; h < hills; h++) {
        if (style === 'show-jumping') {
          pushSeg({ kind: 'straight', length: 10.5 + rng() * 2.5, deltaY: 2.2 + rng() * 1.1 });
          pushSeg({ kind: 'straight', length: 14.5 + rng() * 3.5, deltaY: -(4.8 + rng() * 1.8) });
        } else {
          pushSeg({ kind: 'straight', length: 9 + rng() * 4, deltaY: -(3.2 + rng() * 2.0) });
          pushSeg({ kind: 'straight', length: 9 + rng() * 4, deltaY: 2.0 + rng() * 1.6 });
        }
      }
      pushSeg({ kind: 'straight', length: 12, deltaY: -3.2 });
    } else if (chosen === 'show-jump-series') {
      const jumpStreak = rng() < 0.55 ? 2 : 1;
      for (let j = 0; j < jumpStreak; j++) {
        if (simY < 18) {
          pushSeg({
            kind: 'straight',
            length: 9.0,
            deltaY: 0.4,
            booster: { targetSpeed: 24.5, power: 95 },
          });
          pushSeg({ kind: 'straight', length: 16.0, deltaY: 7.5 });
        }
        pushSeg({
          kind: 'straight',
          length: 8.5,
          deltaY: -0.6,
          booster: { targetSpeed: 21.8 + rng() * 2.2, power: 90 },
        });
        pushSeg({
          kind: 'jump',
          rampLength: 5.5 + rng() * 1.0,
          rampRise: 0.95 + rng() * 0.45,
          gapLength: 6.8 + rng() * 2.0,
          landingLength: 14.2 + rng() * 2.2,
          landingDrop: 4.6 + rng() * 1.4,
        });
        pushSeg({ kind: 'straight', length: 10.0 + rng() * 3.5, deltaY: -2.0 });
      }
    } else if (chosen === 'jump-combo') {
      const jumpStreak = rng() < 0.65 ? 1 : 2;
      for (let j = 0; j < jumpStreak; j++) {
        pushSeg({
          kind: 'straight',
          length: 7.5,
          deltaY: -0.4,
          booster: { targetSpeed: 21.0 + rng() * 3.8, power: 86 },
        });
        pushSeg({
          kind: 'jump',
          rampLength: 4.8 + rng() * 1.4,
          rampRise: 0.72 + rng() * 0.65,
          gapLength: 5.5 + rng() * 3.8,
          landingLength: 9.0 + rng() * 2.5,
          landingDrop: 2.6 + rng() * 2.2,
        });
        pushSeg({ kind: 'straight', length: 10 + rng() * 5, deltaY: -1.8 });
      }
    } else if (chosen === 'sweeping-turn') {
      // Keep overall heading gently meandering forward without looping back into itself!
      let dir = rng() < 0.5 ? 1 : -1;
      if (yawDeg > 75) dir = -1;
      else if (yawDeg < -75) dir = 1;
      const angle = 35 + Math.round(rng() * 55);
      const radius = 19 + rng() * 14;
      pushSeg({
        kind: 'turn',
        radius,
        angleDeg: dir * angle,
        deltaY: simY < 20 ? 0.5 : -(3.2 + rng() * 3.0),
        bankDeg: 24 + Math.round(rng() * 14),
      });
    } else if (chosen === 's-chicane') {
      let dir = rng() < 0.5 ? 1 : -1;
      for (let b = 0; b < 2; b++) {
        pushSeg({
          kind: 'turn',
          radius: 18 + rng() * 8,
          angleDeg: dir * (34 + Math.round(rng() * 28)),
          deltaY: -(2.4 + rng() * 1.8),
          bankDeg: 24 + Math.round(rng() * 10),
        });
        dir = -dir;
      }
    } else if (chosen === 'loop-combo') {
      const rHere = 4.4 + rng() * 0.6;
      pushSeg({
        kind: 'straight',
        length: 7.5,
        deltaY: 0,
        booster: { targetSpeed: 27.2, power: 100 },
      });
      pushSeg({ kind: 'loop', radius: rHere, lateralShift: 3.6 });
      pushSeg({ kind: 'straight', length: 12.0, deltaY: -2.2 });
    } else {
      pushSeg({
        kind: 'straight',
        length: 8.0,
        deltaY: -0.4,
        booster: { targetSpeed: 23.5 + rng() * 3.5, power: 90 },
      });
      pushSeg({ kind: 'straight', length: 14.0, deltaY: -2.0 });
    }

    lastFeature = chosen;
  }

  // Automatically place mid-straight & mid-hill speed burst gates across streamed endless chunks too!
  injectMidSegmentBoosters(segments, 0);

  const cursor: BuilderCursor = {
    pos: { ...sc.pos },
    yaw: sc.yaw,
    s: sc.s,
    segmentIndex: sc.segmentIndex,
  };

  const jumpsAdded = appendSegmentsToArrays(
    cursor,
    segments,
    course.samples,
    course.boosters,
    course.loops,
    course.trackHalfWidth,
  );
  recomputeCurvatures(course.samples, Math.max(0, sampleStartIndex - 2));

  const obstacleStartIndex = course.obstacles ? course.obstacles.length : 0;
  if (!course.obstacles) course.obstacles = [];
  const chunkObstacles = generateTrackObstacles({
    samples: course.samples,
    halfWidth: course.trackHalfWidth,
    lanes: course.trackLanes,
    sFrom: sStart + 10,
    sTo: cursor.s - 10,
    rng,
    idStart: obstacleStartIndex + 1,
    allowGates: course.trackLanes >= 3,
  });
  for (let i = 0; i < chunkObstacles.length; i++) {
    course.obstacles.push(chunkObstacles[i]);
  }

  sc.pos = { ...cursor.pos };
  sc.yaw = cursor.yaw;
  sc.s = cursor.s;
  sc.segmentIndex = cursor.segmentIndex;
  sc.rngState = rngBox.s;
  sc.lastFeature = lastFeature;

  const chunk: TrackChunkSlice = {
    id: sc.chunkId++,
    sStart,
    sEnd: cursor.s,
    sampleStartIndex,
    sampleEndIndex: course.samples.length - 1,
    boosterStartIndex,
    boosterEndIndex: course.boosters.length,
    loopStartIndex,
    loopEndIndex: course.loops.length,
    obstacleStartIndex,
    obstacleEndIndex: course.obstacles.length,
  };

  course.chunks.push(chunk);
  course.totalLength = cursor.s;
  course.loopCount = course.loops.length;
  course.jumpCount += jumpsAdded;

  return chunk;
}
