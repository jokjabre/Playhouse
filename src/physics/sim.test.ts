import assert from 'node:assert/strict';
import test from 'node:test';
import {
  computeLeadCompensatedPoint,
  computeLeadGroupTarget,
  computeSafeCameraHeight,
  createCameraDirectorState,
  stepC1CameraRig,
  stepCameraDirectorFocus,
} from '../camera';
import {
  computeCarPhysicsSpec,
  createStartingGrid,
  DEFAULT_PLAYER_CAR,
  paceTimeScale,
  sortStandings,
  speedToScaleKmh,
} from '../entities';
import { dot, length } from '../math/vec3';
import {
  applyParsedFileSections,
  buildSectionedSaveFile,
  BUILTIN_PHYSICS_PRESETS,
  BUILTIN_SECTION_PRESETS,
  loadFactoryPhysics,
  mergePhysicsSections,
  parseSectionedSaveFile,
  PHYSICS_SECTION_IDS,
  physicsConfigsEqual,
  physicsSectionEquals,
  sanitizeCustomTrackConfig,
  sanitizePhysicsConfig,
  saveDefaultRacePhysics,
  saveFactoryPhysics,
} from '../storage';
import {
  appendEndlessDemoChunk,
  COURSE_PRESETS,
  computeTrackRailGeometry,
  createEndlessDemoCourse,
  generateProceduralCourse,
  resolveCourse,
  sampleTrackAt,
  TRACK_COURSES,
} from '../track';
import {
  buildTrackSpatialIndex,
  computeAutoPilotInput,
  createPhysicsEngineClient,
  DEFAULT_PHYSICS_CONFIG,
  packRacersToBuffer,
  resolvePackCollisions,
  SIM_GRAVITY,
  stepRacerPhysics,
  unpackRacersFromBuffer,
} from './index';

test('unscripted procedural generator produces varied downhill tracks (including 0-loop and multi-loop seeds)', () => {
  const randomCourses = Array.from({ length: 16 }, (_, i) =>
    generateProceduralCourse({ seed: 10000 + i * 7919, loopCount: 'random', style: 'anything' }),
  );

  // Verify genuine structural variety across seeds: some with 0 loops, some with >=1 loop, varied lengths!
  const hasZeroLoop = randomCourses.some((c) => c.loopCount === 0);
  const hasLoops = randomCourses.some((c) => c.loopCount >= 1);
  const distinctLoopCounts = new Set(randomCourses.map((c) => c.loopCount));
  const distinctJumpCounts = new Set(randomCourses.map((c) => c.jumpCount));

  assert.ok(hasZeroLoop, 'Freeform random seeds should naturally generate some 0-loop tracks');
  assert.ok(hasLoops, 'Freeform random seeds should also generate tracks with loops');
  assert.ok(distinctLoopCounts.size >= 3, 'Seeds should vary loop counts naturally');
  assert.ok(distinctJumpCounts.size >= 3, 'Seeds should vary jump counts naturally');

  const coursesToValidate = [
    ...TRACK_COURSES,
    ...randomCourses.slice(0, 6),
    resolveCourse('anything', 'endless', 777, 1),
    resolveCourse('anything', 'endless', 777, 2),
    resolveCourse('anything', 'endless', 777, 3),
  ];

  for (const course of coursesToValidate) {
    assert.ok(
      course.totalLength > 260,
      `${course.id} should be a long downhill track (>260 units), got ${course.totalLength.toFixed(1)}`,
    );

    const first = course.samples[0];
    const last = course.samples[course.samples.length - 1];
    assert.ok(
      first.pos.y > last.pos.y + 30,
      `${course.id} should descend significantly downhill (start Y=${first.pos.y.toFixed(1)}, end Y=${last.pos.y.toFixed(1)})`,
    );
    assert.ok(
      last.pos.y >= 2.6 && last.pos.y <= 4.5,
      `${course.id} diving chute lip Y=${last.pos.y.toFixed(2)} should sit just above the open ocean at Y=0`,
    );
    assert.ok(course.splashZone.radius >= 8.0 && course.splashZone.waterLevel === 0);

    for (let i = 0; i < course.samples.length; i++) {
      const s = course.samples[i];
      assert.ok(s.pos.y >= 2.2, `${course.id} sample ${i} y=${s.pos.y.toFixed(2)} too low above ocean`);
      assert.ok(Math.abs(length(s.tangent) - 1) < 1e-3);
      assert.ok(Math.abs(length(s.normal) - 1) < 1e-3);
      assert.ok(Math.abs(length(s.right) - 1) < 1e-3);
      assert.ok(Math.abs(dot(s.tangent, s.normal)) < 1e-3);

      if (i > 0) {
        const prev = course.samples[i - 1];
        assert.ok(
          dot(s.normal, prev.normal) > 0.72,
          `${course.id} normal discontinuity at sample ${i}: dot=${dot(s.normal, prev.normal)}`,
        );
      }
    }
  }
});

test('explicit loop count overrides (0, 1, 2, 3, 5) are honored exactly when chosen', () => {
  for (const count of [0, 1, 2, 3, 5] as const) {
    const course = resolveCourse('anything', count, 4242);
    assert.equal(course.loopCount, count, `Expected exact loopCount=${count}, got ${course.loopCount}`);
    assert.equal(course.loops.length, count);
  }
});

test('starting grid supports variable car counts (1, 3, 6, 8, 12) cleanly without initial overlap', () => {
  const course = TRACK_COURSES[0];
  for (const count of [1, 3, 6, 8, 12] as const) {
    const grid = createStartingGrid(course, DEFAULT_PLAYER_CAR, count);
    assert.equal(grid.length, count);
    assert.equal(grid.filter((r) => r.isPlayer).length, 1);

    for (let i = 0; i < grid.length; i++) {
      assert.ok(grid[i].s >= 0.5 && grid[i].s <= 12.2);
      for (let j = i + 1; j < grid.length; j++) {
        const ds = Math.abs(grid[i].s - grid[j].s);
        const dl = Math.abs(grid[i].lateral - grid[j].lateral);
        assert.ok(ds > 1.2 || dl > 1.0);
      }
    }
  }
});

test('vertical loop apex has downward inward normal and fast vs slow adhesion behaves realistically', () => {
  const course = generateProceduralCourse({ seed: 517331, style: 'stunt-park', loopCount: 2 });
  const loop = course.loops[0];
  assert.ok(loop, 'Stunt track with loopCount=2 must contain a loop');
  const apexS = (loop.sStart + loop.sEnd) * 0.5;
  const apex = sampleTrackAt(course, apexS);
  assert.equal(apex.isLoop, true);
  assert.ok(apex.normal.y < -0.9);

  const [fastCar] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  fastCar.s = apexS;
  fastCar.speed = 20;
  stepRacerPhysics(fastCar, course, { steer: 0, tuck: false, brake: false }, [fastCar], 0.016, 2.0, true);
  assert.equal(fastCar.airborne, false);
  assert.ok(fastCar.gForce > 2.2);

  const [slowCar] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  slowCar.s = apexS;
  slowCar.speed = 4;
  stepRacerPhysics(slowCar, course, { steer: 0, tuck: false, brake: false }, [slowCar], 0.016, 2.0, true);
  assert.equal(slowCar.airborne, true);
  assert.equal(slowCar.loopDetached, true);
});

test('fallen car splashes into surrounding ocean, sinks, vanishes from view, and spawns freshly back on track', () => {
  const course = generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 });
  const firstGap = course.samples.find((s) => s.isGap);
  assert.ok(firstGap, 'Jumps & Hills track must include a jump gap');

  const [slowCar] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  slowCar.s = firstGap.s;
  slowCar.pos = { ...firstGap.pos };
  slowCar.forward = { ...firstGap.tangent };
  slowCar.up = { ...firstGap.normal };
  slowCar.right = { ...firstGap.right };
  slowCar.speed = 2.0; // Way too slow to clear the gap!

  let sawOceanSplash = false;
  let sawSunkBelowSurface = false;
  let sawHiddenForRespawn = false;
  let sawFreshSpawn = false;

  for (let i = 0; i < 420; i++) {
    stepRacerPhysics(slowCar, course, { steer: 0, tuck: false, brake: false }, [slowCar], 1 / 60, i / 60, true);
    if (slowCar.justSplashedOcean) {
      sawOceanSplash = true;
    }
    if (slowCar.inOcean && slowCar.pos.y < -1.2) {
      sawSunkBelowSurface = true;
    }
    if (slowCar.hiddenForRespawn) {
      sawHiddenForRespawn = true;
    }
    if (slowCar.justRespawned) {
      sawFreshSpawn = true;
      break;
    }
  }

  assert.ok(sawOceanSplash, 'Fallen car should splash into the surrounding ocean water at Y=0');
  assert.ok(sawSunkBelowSurface, 'Car should sink visibly below the ocean surface');
  assert.ok(sawHiddenForRespawn, 'Sunken car should be hidden/removed from video before respawning');
  assert.ok(sawFreshSpawn, 'Car should freshly spawn back onto solid track after sinking');
  assert.equal(slowCar.airborne, false);
  assert.equal(slowCar.inOcean, false);
  assert.equal(slowCar.hiddenForRespawn, false);
  assert.ok(slowCar.spawnPopTimer > 0.2, 'Freshly spawned car should trigger clean spawn pop-in');
  assert.ok(slowCar.speed > 10, 'Freshly spawned car should resume rolling smoothly');
});

test('full-body 3D collision stops vertically pitched airborne cars at the bumper without clipping through the track', () => {
  const course = generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 });
  const flatSpot = course.samples.find((s) => s.s > 24 && !s.isGap && !s.isLoop && Math.abs(s.curvatureNormal) < 0.03);
  assert.ok(flatSpot, 'Course should have a solid flat section');

  const [vertCar] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  vertCar.s = flatSpot.s;
  vertCar.airborne = true;
  vertCar.airTime = 0.5;
  // Drop car nose-down nearly vertically (~82 deg) onto the track surface!
  vertCar.pitchOffset = 1.43; // nose down (+pitch rotates +Z forward downward in YXZ!)
  vertCar.pos = {
    x: flatSpot.pos.x + flatSpot.normal.x * 0.9,
    y: flatSpot.pos.y + flatSpot.normal.y * 0.9,
    z: flatSpot.pos.z + flatSpot.normal.z * 0.9,
  };
  vertCar.vel = {
    x: flatSpot.tangent.x * 10 - flatSpot.normal.x * 6.0,
    y: flatSpot.tangent.y * 10 - flatSpot.normal.y * 6.0,
    z: flatSpot.tangent.z * 10 - flatSpot.normal.z * 6.0,
  };
  vertCar.forward = { ...flatSpot.tangent };
  vertCar.up = { ...flatSpot.normal };
  vertCar.right = { ...flatSpot.right };

  let minCenterClearance = Infinity;
  let sawBumperImpact = false;

  for (let i = 0; i < 45; i++) {
    stepRacerPhysics(vertCar, course, { steer: 0, tuck: false, brake: false }, [vertCar], 1 / 60, i / 60, true);
    const localTrack = sampleTrackAt(course, vertCar.s);
    const dx = vertCar.pos.x - localTrack.pos.x;
    const dy = vertCar.pos.y - localTrack.pos.y;
    const dz = vertCar.pos.z - localTrack.pos.z;
    const centerClearance = dx * localTrack.normal.x + dy * localTrack.normal.y + dz * localTrack.normal.z;
    const noseDownness = Math.abs(dot(vertCar.forward, localTrack.normal));
    if (noseDownness > 0.75) {
      minCenterClearance = Math.min(minCenterClearance, centerClearance);
    }
    if (vertCar.justLandedImpact > 0) {
      sawBumperImpact = true;
    }
  }

  assert.ok(sawBumperImpact, 'Vertically pitched car should register full-body bumper collision');
  assert.ok(
    minCenterClearance >= 0.42 && Number.isFinite(minCenterClearance),
    `Vertically pitched car center must never sink through track to midpoint (min clearance was ${minCenterClearance.toFixed(3)})`,
  );
});

test('jump landings physically bounce off the plastic deck instead of snapping/gluing flat on first contact', () => {
  const course = generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 });
  const landingSample = course.samples.find((s, i) => i > 30 && !s.isGap && course.samples[i - 1]?.isGap);
  assert.ok(landingSample, 'Course should have a solid landing deck right after a jump gap');

  const [car] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  // Drop car onto the landing deck from above at real jump descent speed
  car.s = landingSample.s + 2.0;
  const target = sampleTrackAt(course, car.s);
  car.airborne = true;
  car.airTime = 0.4;
  car.bounceCount = 0;
  car.pos = {
    x: target.pos.x + target.normal.x * 0.65,
    y: target.pos.y + target.normal.y * 0.65,
    z: target.pos.z + target.normal.z * 0.65,
  };
  car.vel = {
    x: target.tangent.x * 16 - target.normal.x * 6.5,
    y: target.tangent.y * 16 - target.normal.y * 6.5,
    z: target.tangent.z * 16 - target.normal.z * 6.5,
  };
  car.forward = { ...target.tangent };
  car.up = { ...target.normal };
  car.right = { ...target.right };

  let bouncedStayAirborne = false;
  let settledLater = false;
  const bounceCfg = { ...DEFAULT_PHYSICS_CONFIG, bounceRestitution: 0.42 };
  for (let i = 0; i < 120; i++) {
    stepRacerPhysics(car, course, { steer: 0, tuck: false, brake: false }, [car], 1 / 60, i / 60, true, bounceCfg);
    if (car.justLandedImpact > 0 && car.airborne && car.bounceCount >= 1) {
      bouncedStayAirborne = true;
    }
    if (bouncedStayAirborne && !car.airborne) {
      settledLater = true;
      break;
    }
  }

  assert.ok(bouncedStayAirborne, 'Car landing hard from a jump must physically bounce back into the air instead of gluing flat');
  assert.ok(settledLater, 'Car should naturally settle onto its wheels after bouncing');
});

test('fast cars catch real crest airtime over convex drops and extreme lateral hits can vault the side rail', () => {
  const course = generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 });
  // Find a convex crest sample (strong negative curvatureNormal outside a gap/loop)
  const crest = course.samples.find((s) => s.s > 16 && !s.isGap && !s.isLoop && s.curvatureNormal < -0.1);
  assert.ok(crest, 'Jumps & Hills track should contain a convex hill/plunge crest');

  const [fastCar] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  fastCar.s = crest.s;
  fastCar.speed = 20;
  fastCar.pos = { ...crest.pos };
  fastCar.forward = { ...crest.tangent };
  fastCar.up = { ...crest.normal };
  fastCar.right = { ...crest.right };
  stepRacerPhysics(fastCar, course, { steer: 0, tuck: false, brake: false }, [fastCar], 1 / 60, 2.0, true);
  assert.equal(fastCar.airborne, true, 'Fast car over a sharp convex crest should launch into real airtime');

  // Taller side rails (0.62) contain moderate lateral hits cleanly without slipping off,
  // while an extreme high-energy slam can still vault over into 3D free flight!
  const flatSpot = course.samples.find((s) => s.s > 20 && !s.isGap && !s.isLoop && Math.abs(s.curvatureNormal) < 0.03);
  assert.ok(flatSpot);

  const [moderateCar] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  moderateCar.s = flatSpot.s;
  moderateCar.speed = 16;
  moderateCar.lateral = flatSpot.halfWidth - 0.37;
  moderateCar.lateralVel = 9.0;
  moderateCar.pos = { ...flatSpot.pos };
  moderateCar.forward = { ...flatSpot.tangent };
  moderateCar.up = { ...flatSpot.normal };
  moderateCar.right = { ...flatSpot.right };
  stepRacerPhysics(moderateCar, course, { steer: 0, tuck: false, brake: false }, [moderateCar], 1 / 60, 2.0, true);
  assert.equal(moderateCar.airborne, false, 'Higher side rails should cleanly contain moderate lateral hits');

  const [wildCar] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  wildCar.s = flatSpot.s;
  wildCar.speed = 16;
  wildCar.lateral = flatSpot.halfWidth - 0.37;
  wildCar.lateralVel = 15.0;
  wildCar.pos = { ...flatSpot.pos };
  wildCar.forward = { ...flatSpot.tangent };
  wildCar.up = { ...flatSpot.normal };
  wildCar.right = { ...flatSpot.right };
  stepRacerPhysics(wildCar, course, { steer: 0, tuck: false, brake: false }, [wildCar], 1 / 60, 2.0, true);
  assert.equal(wildCar.airborne, true, 'Extreme lateral slam can still vault over the taller side rail');
});

test('calm pace scale removes frantic fast mode and speed-burst rubber banding only helps trailing cars', () => {
  assert.ok(paceTimeScale('chill') <= 0.55);
  assert.ok(paceTimeScale('chill') < paceTimeScale('gentle'));
  assert.ok(paceTimeScale('gentle') < paceTimeScale('smooth'));
  assert.ok(paceTimeScale('smooth') <= 1.0, 'Top pace (Smooth) should never exceed 1.0x');

  const course = TRACK_COURSES[1];
  const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, 2);
  racers[0].s = 80;
  racers[0].speed = 16;
  racers[1].s = 40; // 40 units behind leader!
  racers[1].speed = 16;

  stepRacerPhysics(racers[0], course, { steer: 0, tuck: false, brake: false }, racers, 1 / 60, 5.0, true);
  stepRacerPhysics(racers[1], course, { steer: 0, tuck: false, brake: false }, racers, 1 / 60, 5.0, true);

  assert.equal(racers[0].rubberBandActive, false, 'Leader should never get rubber-band altered');
  assert.equal(racers[1].rubberBandActive, true, 'Trailing car far behind should get a clean speed burst');
  assert.ok(racers[1].speed > racers[0].speed, 'Trailing car speed burst should accelerate it toward the pack');

  const spec = computeCarPhysicsSpec(DEFAULT_PLAYER_CAR);
  assert.ok(spec.mass > 0 && spec.dragCoeff > 0);
});

test('cars traverse diverse 0-loop, random-loop, and multi-loop downhill coasters cleanly into the open ocean', () => {
  const runs = [
    { course: generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 }), carCount: 6 },
    { course: generateProceduralCourse({ seed: 104729, style: 'anything', loopCount: 'random' }), carCount: 8 },
    { course: generateProceduralCourse({ seed: 517331, style: 'stunt-park', loopCount: 3 }), carCount: 12 },
  ];

  for (const { course, carCount } of runs) {
    const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, carCount);
    const dt = 1 / 60;
    let time = 0;

    for (let step = 0; step < 60 * 140; step++) {
      time += dt;
      for (const r of racers) {
        const input = r.isPlayer
          ? { steer: 0, tuck: false, brake: false }
          : computeAutoPilotInput(r, course, racers, dt);
        stepRacerPhysics(r, course, input, racers, dt, time, true);
      }
      resolvePackCollisions(racers);
      if (racers.every((r) => r.inWater && r.waterAge > 1.0)) break;
    }

    const zone = course.splashZone;
    for (const r of racers) {
      assert.equal(r.inWater, true, `Car ${r.id} never reached open ocean splashdown on ${course.id}`);
      assert.ok(r.pos.y >= -4.8 && r.pos.y <= zone.waterLevel + 0.35);
    }

    const player = racers.find((r) => r.isPlayer)!;
    assert.ok(speedToScaleKmh(player.topSpeed) > 180);
    assert.equal(sortStandings(racers).length, carCount);
    assert.ok(SIM_GRAVITY > 0);
  }
});

test('endless demo track streams new chunks smoothly on the fly with no water and no finish line', () => {
  const demo = createEndlessDemoCourse(88421, 'anything');
  assert.equal(demo.isEndlessDemo, true);
  const initialLength = demo.totalLength;
  const initialChunks = demo.chunks?.length ?? 0;
  assert.ok(initialLength > 200);
  assert.ok(initialChunks >= 2);

  // Append several chunks dynamically and verify geometric continuity
  for (let i = 0; i < 4; i++) {
    const prevEnd = demo.samples[demo.samples.length - 1];
    const chunk = appendEndlessDemoChunk(demo);
    assert.ok(chunk !== null, 'appendEndlessDemoChunk should produce a new chunk');
    assert.ok(demo.totalLength > prevEnd.s + 30);
  }

  for (let i = 1; i < demo.samples.length; i++) {
    const prev = demo.samples[i - 1];
    const curr = demo.samples[i];
    assert.ok(dot(prev.normal, curr.normal) > 0.7, `Normal jump in endless demo at index ${i}`);
  }

  // Run cars for 40 simulated seconds while streaming ahead — none should finish or enter ocean!
  const racers = createStartingGrid(demo, DEFAULT_PLAYER_CAR, 4);
  const dt = 1 / 60;
  for (let step = 0; step < 60 * 40; step++) {
    const leadS = Math.max(...racers.map((r) => r.s));
    if (demo.totalLength - leadS < 220) {
      appendEndlessDemoChunk(demo);
    }
    for (const r of racers) {
      const input = computeAutoPilotInput(r, demo, racers, dt);
      stepRacerPhysics(r, demo, input, racers, dt, step * dt, true);
      assert.equal(r.finished, false, 'Demo track should never finish');
      assert.equal(r.inWater, false, 'Demo track should have no ocean finish');
      assert.equal(r.inOcean, false, 'Demo track should have no ocean water');
    }
    resolvePackCollisions(racers);
  }
  assert.ok(Math.max(...racers.map((r) => r.s)) > 260, 'Demo cars should travel smoothly across streamed chunks');
});

test('live PhysicsConfig parameters measurably change gravity, rubber banding, bounce, and clamping', () => {
  const sanitized = sanitizePhysicsConfig({
    gravity: 999,
    carWeight: -5,
    bounceRestitution: 2.0,
    rubberBanding: -2,
    railHeight: 5,
  });
  assert.equal(sanitized.gravity, 32);
  assert.equal(sanitized.carWeight, 0.5);
  assert.equal(sanitized.bounceRestitution, 0.85);
  assert.equal(sanitized.rubberBanding, 0);
  assert.equal(sanitized.railHeight, 1.0);

  // Verify rubberBanding = 0 disables catch-up burst completely
  const course = TRACK_COURSES[1];
  const racersOff = createStartingGrid(course, DEFAULT_PLAYER_CAR, 2);
  racersOff[0].s = 80;
  racersOff[0].speed = 16;
  racersOff[1].s = 40;
  racersOff[1].speed = 16;
  const noRubberCfg = { ...DEFAULT_PHYSICS_CONFIG, rubberBanding: 0 };
  stepRacerPhysics(racersOff[1], course, { steer: 0, tuck: false, brake: false }, racersOff, 1 / 60, 5.0, true, noRubberCfg);
  assert.equal(racersOff[1].rubberBandActive, false, 'Setting rubberBanding=0 must disable catch-up bursts');

  // Verify high gravity accelerates downhill faster than low gravity
  const lowGCar = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1)[0];
  const highGCar = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1)[0];
  lowGCar.s = 12;
  highGCar.s = 12;
  lowGCar.speed = 10;
  highGCar.speed = 10;
  const lowGCfg = { ...DEFAULT_PHYSICS_CONFIG, gravity: 7 };
  const highGCfg = { ...DEFAULT_PHYSICS_CONFIG, gravity: 28 };
  for (let i = 0; i < 60; i++) {
    stepRacerPhysics(lowGCar, course, { steer: 0, tuck: false, brake: false }, [lowGCar], 1 / 60, i / 60, true, lowGCfg);
    stepRacerPhysics(highGCar, course, { steer: 0, tuck: false, brake: false }, [highGCar], 1 / 60, i / 60, true, highGCfg);
  }
  assert.ok(highGCar.speed > lowGCar.speed + 2.0, 'Higher gravity config must pull cars downhill noticeably faster');
});

test('banked turns keep side rails upright and level so drifting or bouncing cars bounce back inside the track', () => {
  const course = generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 0 });
  const banked = course.samples.find((s) => !s.isGap && !s.isLoop && Math.abs(s.bankAngle) > 0.42);
  assert.ok(banked, 'Alpine Flow course should include a steep banked turn');

  const railH = DEFAULT_PHYSICS_CONFIG.railHeight;
  const rg = computeTrackRailGeometry(banked, railH);

  // Straight-level frame check: flatRight is strictly horizontal (y ≈ 0), flatUp is upright (y > 0.85)
  assert.ok(Math.abs(rg.flatRight.y) < 1e-3, `Banked flatRight must stay horizontal, got y=${rg.flatRight.y}`);
  assert.ok(rg.flatUp.y > 0.85, `Banked flatUp must stand upright, got y=${rg.flatUp.y}`);

  // Low-side rail top stays at straight-track level (+railH), making its wall taller than a flat rail!
  const lowSideIsRight = rg.rightFloorY < 0;
  if (lowSideIsRight) {
    assert.ok(Math.abs(rg.rightTopY - railH) < 1e-3, 'Low right rail top should stay at straight-track level');
    assert.ok(rg.rightWallHeight > railH + 0.45, 'Low right rail wall should extend down to banked floor');
    assert.ok(rg.leftTopY > rg.leftFloorY + railH, 'High left rail should remain upright above high floor edge');
  } else {
    assert.ok(Math.abs(rg.leftTopY - railH) < 1e-3, 'Low left rail top should stay at straight-track level');
    assert.ok(rg.leftWallHeight > railH + 0.45, 'Low left rail wall should extend down to banked floor');
    assert.ok(rg.rightTopY > rg.rightFloorY + railH, 'High right rail should remain upright above high floor edge');
  }

  // Physics check: a slightly airborne car drifting horizontally toward the LOW side of the banked turn
  // (which previously sailed right over the dropped tilted rail!) now hits the upright level rail and bounces back inside!
  const [car] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  const lowSign = lowSideIsRight ? 1 : -1;
  car.s = banked.s;
  car.airborne = true;
  car.airTime = 0.25;
  car.pos = {
    x: banked.pos.x + rg.flatRight.x * (lowSign * 0.9) + rg.flatUp.x * 0.12,
    y: banked.pos.y + rg.flatRight.y * (lowSign * 0.9) + rg.flatUp.y * 0.12,
    z: banked.pos.z + rg.flatRight.z * (lowSign * 0.9) + rg.flatUp.z * 0.12,
  };
  car.vel = {
    x: banked.tangent.x * 14 + rg.flatRight.x * (lowSign * 5.5),
    y: banked.tangent.y * 14 + rg.flatRight.y * (lowSign * 5.5),
    z: banked.tangent.z * 14 + rg.flatRight.z * (lowSign * 5.5),
  };
  car.forward = { ...banked.tangent };
  car.up = { ...rg.flatUp };
  car.right = { ...rg.flatRight };

  let bouncedBackInward = false;
  for (let i = 0; i < 30; i++) {
    stepRacerPhysics(car, course, { steer: 0, tuck: false, brake: false }, [car], 1 / 60, i / 60, true);
    const curSmp = sampleTrackAt(course, car.s);
    const curRg = computeTrackRailGeometry(curSmp, railH);
    const velAlongLow = dot(car.vel, curRg.flatRight) * lowSign;
    if (velAlongLow < 0) {
      bouncedBackInward = true;
      break;
    }
  }

  assert.ok(bouncedBackInward, 'Airborne car drifting toward the low side of a banked turn must hit the upright level rail and bounce back inside');
  assert.equal(car.inOcean, false, 'Car caught by the upright banked rail should stay inside the track');
});

test('minCarSpeed triggers catch-up speed burst scaled by rubberBanding when a car slows below threshold', () => {
  const course = generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 0 });
  const flatSpot = course.samples.find(
    (s) => s.s > 30 && !s.isGap && !s.isLoop && !s.isBooster && Math.abs(s.tangent.y) < 0.08,
  );
  assert.ok(flatSpot, 'Course should have a gentle non-booster spot');

  const makeSlowCar = () => {
    const [c] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
    c.s = flatSpot.s;
    c.speed = 4.0;
    c.pos = { ...flatSpot.pos };
    c.forward = { ...flatSpot.tangent };
    c.up = { ...flatSpot.normal };
    c.right = { ...flatSpot.right };
    return c;
  };

  const carBurst = makeSlowCar();
  const carStrong = makeSlowCar();
  const carOff = makeSlowCar();

  const cfgNormal = { ...DEFAULT_PHYSICS_CONFIG, minCarSpeed: 10.0, rubberBanding: 0.4 };
  const cfgStrong = { ...DEFAULT_PHYSICS_CONFIG, minCarSpeed: 10.0, rubberBanding: 1.0 };
  const cfgOff = { ...DEFAULT_PHYSICS_CONFIG, minCarSpeed: 0.0, rubberBanding: 0.5 };

  stepRacerPhysics(carBurst, course, { steer: 0, tuck: false, brake: false }, [carBurst], 1 / 60, 4.0, true, cfgNormal);
  stepRacerPhysics(carStrong, course, { steer: 0, tuck: false, brake: false }, [carStrong], 1 / 60, 4.0, true, cfgStrong);
  stepRacerPhysics(carOff, course, { steer: 0, tuck: false, brake: false }, [carOff], 1 / 60, 4.0, true, cfgOff);

  assert.equal(carBurst.rubberBandActive, true, 'Slow car below minCarSpeed should trigger speed burst');
  assert.equal(carOff.rubberBandActive, false, 'minCarSpeed=0 should not trigger speed burst for solo car');
  assert.ok(carBurst.speed > carOff.speed + 0.05, 'minCarSpeed burst should accelerate slow car noticeably');
  assert.ok(carStrong.speed > carBurst.speed + 0.05, 'Higher catch-up rubberBanding value should strengthen minCarSpeed burst');
});

test('variable track width supports 1 to 10 lanes cleanly with safe grid, loop clearance, and ocean clearance', () => {
  // 1-lane narrow track: single-file 12-car grid and tight rail bounds
  const narrow = generateProceduralCourse({ seed: 104729, style: 'anything', loopCount: 1, trackLanes: 1 });
  assert.equal(narrow.trackLanes, 1);
  assert.ok(Math.abs(narrow.trackHalfWidth - 0.7) < 1e-4);
  const narrowGrid = createStartingGrid(narrow, DEFAULT_PLAYER_CAR, 12);
  assert.equal(narrowGrid.length, 12);
  for (const r of narrowGrid) {
    assert.equal(r.lateral, 0, '1-lane track should line up cars single-file along centerline');
    assert.ok(r.s < narrow.startGateS, 'All 12 single-file cars should fit behind the 1-lane start gate');
  }
  const narrowRail = computeTrackRailGeometry(narrow.samples[10], DEFAULT_PHYSICS_CONFIG.railHeight);
  assert.ok(narrowRail.maxLatForBody(0.36) <= 0.35 && narrowRail.maxLatForBody(0.36) >= 0.06);
  assert.ok(narrowRail.minLatForBody(0.36) >= -0.35 && narrowRail.minLatForBody(0.36) <= -0.06);

  // 10-lane mega highway: 10+ cars side-by-side, loop clears itself, banked edges stay above ocean!
  const wide = generateProceduralCourse({ seed: 517331, style: 'stunt-park', loopCount: 2, trackLanes: 10 });
  assert.equal(wide.trackLanes, 10);
  assert.ok(Math.abs(wide.trackHalfWidth - 7.0) < 1e-4);
  const wideGrid = createStartingGrid(wide, DEFAULT_PLAYER_CAR, 12);
  const distinctCols = new Set(wideGrid.map((r) => Math.round(r.lateral * 100)));
  assert.equal(distinctCols.size, 10, '10-lane track with 12 cars should spread across all 10 lanes');
  for (const lp of wide.loops) {
    assert.ok(lp.lateralShift >= wide.trackHalfWidth * 2 + 1.0, '10-lane loop must shift laterally past its own width');
  }
  for (const smp of wide.samples) {
    const rg = computeTrackRailGeometry(smp, DEFAULT_PHYSICS_CONFIG.railHeight);
    const lowFloorWorldY = smp.pos.y + Math.min(rg.leftFloorY, rg.rightFloorY) * rg.flatUp.y;
    assert.ok(lowFloorWorldY >= 0.3, `10-lane banked floor edge must stay above ocean Y=0, got ${lowFloorWorldY.toFixed(2)}`);
  }
});

test('mid-straight and mid-hill speed burst gates are automatically placed on long runs and climbs', () => {
  const alpine = generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 0 });
  assert.ok(
    alpine.boosters.length >= 3,
    `0-loop long flow track should include mid-straight/mid-hill booster gates, got ${alpine.boosters.length}`,
  );
  // Each booster should have a crisp centered trigger zone around sMid (never spanning > 9m)
  for (const b of alpine.boosters) {
    assert.ok(b.sEnd - b.sStart <= 10.0, `Booster span ${b.sEnd - b.sStart} should stay centered around the physical gate`);
  }

  const demo = createEndlessDemoCourse(88421, 'jumps-slopes', 4);
  assert.equal(demo.trackLanes, 4);
  assert.ok(demo.boosters.length >= 3, 'Endless demo track should also include mid-straight/hill booster gates');
});

test('saved default physics are auto-promoted to factory settings and can be updated cleanly', () => {
  const mem = new Map<string, string>();
  const prevWindow = (globalThis as { window?: unknown }).window;
  (globalThis as { window?: unknown }).window = {
    localStorage: {
      getItem: (k: string) => mem.get(k) ?? null,
      setItem: (k: string, v: string) => mem.set(k, v),
      removeItem: (k: string) => mem.delete(k),
    },
  };

  try {
    // Simulate a user who already had custom defaults saved before this update
    const priorSavedDefault = {
      ...DEFAULT_PHYSICS_CONFIG,
      gravity: 19.5,
      railHeight: 0.76,
      minCarSpeed: 10.5,
      trackLanes: 4,
    };
    saveDefaultRacePhysics(priorSavedDefault);

    // First loadFactoryPhysics() call auto-promotes those saved defaults into factory settings!
    const migratedFactory = loadFactoryPhysics();
    assert.equal(migratedFactory.gravity, 19.5);
    assert.equal(migratedFactory.railHeight, 0.76);
    assert.equal(migratedFactory.minCarSpeed, 10.5);
    assert.equal(migratedFactory.trackLanes, 4);

    // Explicit saveFactoryPhysics updates the stored factory baseline
    const nextFactory = saveFactoryPhysics({ ...migratedFactory, trackLanes: 6, minCarSpeed: 12.0 });
    assert.equal(nextFactory.trackLanes, 6);
    assert.equal(loadFactoryPhysics().trackLanes, 6);
    assert.equal(loadFactoryPhysics().minCarSpeed, 12.0);
  } finally {
    if (prevWindow === undefined) {
      delete (globalThis as { window?: unknown }).window;
    } else {
      (globalThis as { window?: unknown }).window = prevWindow;
    }
  }
});

test('sideSlideScale smoothly dials angled-track sideways sliding from 0% (none) to 100% (real-life)', () => {
  const course = generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 0, trackLanes: 6 });
  const banked = course.samples.find((s) => s.s > 25 && !s.isGap && !s.isLoop && Math.abs(s.bankAngle) > 0.35);
  assert.ok(banked, 'Course should include a steep banked turn');

  const makeCar = () => {
    const [c] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
    c.s = banked.s;
    c.speed = 13.0;
    c.lateral = 0;
    c.lateralVel = 0;
    c.pos = { ...banked.pos };
    c.forward = { ...banked.tangent };
    c.up = { ...banked.normal };
    c.right = { ...banked.right };
    return c;
  };

  const zeroSlideCar = makeCar();
  const realSlideCar = makeCar();
  const zeroCfg = { ...DEFAULT_PHYSICS_CONFIG, sideSlideScale: 0.0, edgeAvoidance: 0.0 };
  const realCfg = { ...DEFAULT_PHYSICS_CONFIG, sideSlideScale: 1.0, edgeAvoidance: 0.0 };

  for (let i = 0; i < 45; i++) {
    stepRacerPhysics(zeroSlideCar, course, { steer: 0, tuck: false, brake: false }, [zeroSlideCar], 1 / 60, 4 + i / 60, true, zeroCfg);
    stepRacerPhysics(realSlideCar, course, { steer: 0, tuck: false, brake: false }, [realSlideCar], 1 / 60, 4 + i / 60, true, realCfg);
  }

  assert.ok(
    Math.abs(zeroSlideCar.lateral) < 0.05,
    `sideSlideScale=0 should eliminate sideways sliding on banked track, got lateral=${zeroSlideCar.lateral.toFixed(3)}`,
  );
  assert.ok(
    Math.abs(realSlideCar.lateral) > Math.abs(zeroSlideCar.lateral) + 0.35,
    `sideSlideScale=1 should slide noticeably more on banked track (real=${realSlideCar.lateral.toFixed(3)}, zero=${zeroSlideCar.lateral.toFixed(3)})`,
  );
});

test('edgeAvoidance gently steers cars away from outer rails and prefers unoccupied lanes ahead', () => {
  const course = generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 0, trackLanes: 4 });
  const straight = course.samples.find(
    (s) =>
      s.s > 25 &&
      s.s < course.totalLength - 40 &&
      !s.isGap &&
      !s.isLoop &&
      !sampleTrackAt(course, s.s + 12).isGap &&
      !sampleTrackAt(course, s.s + 24).isGap &&
      Math.abs(s.bankAngle) < 0.12 &&
      Math.abs(s.curvatureNormal) < 0.03,
  );
  assert.ok(straight, 'Course should have a continuous solid straight section');

  // 4-lane centers: -2.1, -0.7, +0.7, +2.1 (halfWidth = 2.8)
  const makeEdgeCar = () => {
    const [c] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
    c.s = straight.s;
    c.speed = 14.0;
    c.lateral = straight.halfWidth - 0.5; // right next to outer right rail (~+2.3)
    c.aiLaneTarget = c.lateral;
    c.lateralVel = 0;
    c.pos = { ...straight.pos };
    c.forward = { ...straight.tangent };
    c.up = { ...straight.normal };
    c.right = { ...straight.right };
    return c;
  };

  const steeringCar = makeEdgeCar();
  const passiveCar = makeEdgeCar();
  const steerCfg = { ...DEFAULT_PHYSICS_CONFIG, sideSlideScale: 0.0, edgeAvoidance: 0.85 };
  const passiveCfg = { ...DEFAULT_PHYSICS_CONFIG, sideSlideScale: 0.0, edgeAvoidance: 0.0 };

  for (let i = 0; i < 65; i++) {
    stepRacerPhysics(steeringCar, course, { steer: 0, tuck: false, brake: false }, [steeringCar], 1 / 60, 4 + i / 60, true, steerCfg);
    stepRacerPhysics(passiveCar, course, { steer: 0, tuck: false, brake: false }, [passiveCar], 1 / 60, 4 + i / 60, true, passiveCfg);
  }

  assert.ok(
    steeringCar.lateral < passiveCar.lateral - 0.6,
    `Car near right edge with edgeAvoidance enabled should steer inward (steer=${steeringCar.lateral.toFixed(2)}, passive=${passiveCar.lateral.toFixed(2)})`,
  );

  // Now place an obstacle car ahead in the adjacent interior lane (+0.7) and confirm the car shifts further past it toward the open lane (-0.7)
  const openLaneTestCars = createStartingGrid(course, DEFAULT_PLAYER_CAR, 2);
  const follower = openLaneTestCars[0];
  const blocker = openLaneTestCars[1];
  follower.s = straight.s;
  follower.speed = 14.0;
  follower.lateral = straight.halfWidth - 0.5;
  follower.aiLaneTarget = follower.lateral;
  follower.lateralVel = 0;
  blocker.s = straight.s + 4.5;
  blocker.speed = 14.0;
  blocker.lateral = 0.7; // blocks the nearest interior lane (+0.7)
  blocker.lateralVel = 0;

  for (let i = 0; i < 110; i++) {
    stepRacerPhysics(follower, course, { steer: 0, tuck: false, brake: false }, openLaneTestCars, 1 / 60, 4 + i / 60, true, steerCfg);
    blocker.s = follower.s + 4.5; // keep blocker directly ahead in lane +0.7
  }

  assert.ok(
    follower.lateral < 0.1,
    `Car should steer past occupied +0.7 lane toward open -0.7 lane, got lateral=${follower.lateral.toFixed(2)}`,
  );
});

test('starter physics profiles include at least 10 diverse presets and sanitize cleanly', () => {
  assert.ok(BUILTIN_PHYSICS_PRESETS.length >= 10, `Expected at least 10 starter profiles, got ${BUILTIN_PHYSICS_PRESETS.length}`);
  const ids = new Set(BUILTIN_PHYSICS_PRESETS.map((p) => p.id));
  const names = new Set(BUILTIN_PHYSICS_PRESETS.map((p) => p.name));
  assert.equal(ids.size, BUILTIN_PHYSICS_PRESETS.length);
  assert.equal(names.size, BUILTIN_PHYSICS_PRESETS.length);

  for (const preset of BUILTIN_PHYSICS_PRESETS) {
    const clean = sanitizePhysicsConfig(preset.config);
    assert.ok(clean.sideSlideScale >= 0 && clean.sideSlideScale <= 1);
    assert.ok(clean.edgeAvoidance >= 0 && clean.edgeAvoidance <= 1.5);
    assert.ok(clean.flipPrevention >= 0 && clean.flipPrevention <= 1);
    assert.ok(clean.rubberBanding >= 0 && clean.rubberBanding <= 1);
    assert.equal(clean.sideSlideScale, preset.config.sideSlideScale);
    assert.equal(clean.edgeAvoidance, preset.config.edgeAvoidance);
    assert.equal(clean.flipPrevention, preset.config.flipPrevention);
    assert.equal(clean.rubberBanding, preset.config.rubberBanding);
  }
});

test('flipPrevention 100% self-levels airborne cars upright onto landing slopes while 0% allows real tumbling', () => {
  const course = generateProceduralCourse({ seed: 44812, style: 'show-jumping', loopCount: 0, trackLanes: 4 });
  const landingSample = course.samples.find((s, i) => i > 25 && !s.isGap && course.samples[i - 1]?.isGap);
  assert.ok(landingSample, 'Show-jumping course must include a jump landing slope');

  const makeTumblingCar = () => {
    const [c] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
    const target = sampleTrackAt(course, landingSample.s + 2.5);
    c.s = target.s;
    c.airborne = true;
    c.airTime = 0.25;
    c.pitchOffset = 1.55;
    c.rollOffset = 2.25;
    c.pitchVel = 4.5;
    c.rollVel = 6.2;
    c.pos = {
      x: target.pos.x + target.normal.x * 2.2,
      y: target.pos.y + target.normal.y * 2.2,
      z: target.pos.z + target.normal.z * 2.2,
    };
    c.vel = {
      x: target.tangent.x * 18 - target.normal.x * 2.0,
      y: target.tangent.y * 18 - target.normal.y * 2.0,
      z: target.tangent.z * 18 - target.normal.z * 2.0,
    };
    c.forward = { ...target.tangent };
    c.up = { ...target.normal };
    c.right = { ...target.right };
    return c;
  };

  const levelCar = makeTumblingCar();
  const tumbleCar = makeTumblingCar();
  const noFlipCfg = { ...DEFAULT_PHYSICS_CONFIG, flipPrevention: 1.0, bounceRestitution: 0.16 };
  const rawPhysCfg = { ...DEFAULT_PHYSICS_CONFIG, flipPrevention: 0.0, bounceRestitution: 0.42 };

  let maxRawTiltAngle = 0;
  for (let i = 0; i < 90; i++) {
    stepRacerPhysics(levelCar, course, { steer: 0, tuck: false, brake: false }, [levelCar], 1 / 60, 2 + i / 60, true, noFlipCfg);
    stepRacerPhysics(tumbleCar, course, { steer: 0, tuck: false, brake: false }, [tumbleCar], 1 / 60, 2 + i / 60, true, rawPhysCfg);
    if (i > 6) {
      const smpRaw = sampleTrackAt(course, tumbleCar.s);
      const upDot = Math.max(-1, Math.min(1, dot(tumbleCar.up, smpRaw.normal)));
      const tiltRad = Math.acos(upDot);
      maxRawTiltAngle = Math.max(maxRawTiltAngle, tiltRad);
    }
  }

  assert.equal(levelCar.airborne, false, '100% flipPrevention car should settle cleanly onto its wheels');
  assert.ok(
    Math.abs(levelCar.rollOffset) < 0.12 && Math.abs(levelCar.pitchOffset) < 0.2,
    `100% flipPrevention should level car upright (roll=${levelCar.rollOffset.toFixed(3)}, pitch=${levelCar.pitchOffset.toFixed(3)})`,
  );
  assert.ok(
    maxRawTiltAngle > 1.2,
    `0% flipPrevention should preserve real tumbling physics (maxRawTiltAngle=${maxRawTiltAngle.toFixed(2)} rad)`,
  );
});

test('rubberBanding 100% keeps multi-car pack tightly clustered compared to 0% free spread', () => {
  const course = generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 0, trackLanes: 4 });

  const runPack = (rb: number) => {
    const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, 6);
    // Give artificial starting spread across 36 meters and speed differences
    racers.forEach((r, idx) => {
      const targetS = 68 - idx * 7.2;
      const smp = sampleTrackAt(course, targetS);
      r.s = targetS;
      r.speed = 19.5 - idx * 1.1;
      r.pos = {
        x: smp.pos.x + smp.right.x * r.lateral + smp.normal.x * 0.04,
        y: smp.pos.y + smp.right.y * r.lateral + smp.normal.y * 0.04,
        z: smp.pos.z + smp.right.z * r.lateral + smp.normal.z * 0.04,
      };
      r.forward = { ...smp.tangent };
      r.up = { ...smp.normal };
      r.right = { ...smp.right };
    });

    const cfg = {
      ...DEFAULT_PHYSICS_CONFIG,
      gravity: 15.5,
      boosterStrength: 1.0,
      minCarSpeed: 8.0,
      rubberBanding: rb,
      sideSlideScale: 0.1,
    };
    const dt = 1 / 60;
    for (let step = 0; step < 60 * 14; step++) {
      for (const r of racers) {
        const input = computeAutoPilotInput(r, course, racers, dt);
        stepRacerPhysics(r, course, input, racers, dt, step * dt, true, cfg);
      }
      resolvePackCollisions(racers, cfg);
      if (racers.some((r) => r.s >= course.totalLength - 30)) break;
    }
    const sVals = racers.map((r) => r.s);
    return Math.max(...sVals) - Math.min(...sVals);
  };

  const spreadClustered = runPack(1.0);
  const spreadOff = runPack(0.0);

  assert.ok(
    spreadClustered < 20,
    `100% rubberBanding should keep the 6-car pack tightly clustered, got spread=${spreadClustered.toFixed(1)}m`,
  );
  assert.ok(
    spreadOff > spreadClustered + 18,
    `0% rubberBanding should allow much wider pack spread (off=${spreadOff.toFixed(1)}m vs 100%=${spreadClustered.toFixed(1)}m)`,
  );
});

test('Show-Jumping preset & track style feature abundant calibrated jumps and smooth upright slope landings', () => {
  const preset = BUILTIN_PHYSICS_PRESETS.find((p) => p.id === 'builtin-show-jumping');
  assert.ok(preset, 'Show-Jumping starter profile must exist');
  assert.equal(preset.recommendedStyle, 'show-jumping');
  assert.equal(preset.config.flipPrevention, 1.0);
  assert.equal(preset.config.sideSlideScale, 0.0);

  const course = generateProceduralCourse({ seed: 44812, style: 'show-jumping', loopCount: 'random', trackLanes: 4 });
  assert.equal(course.loopCount, 0, 'Show-Jumping track should focus on hills & jumps rather than loops');
  assert.ok(course.jumpCount >= 4, `Show-Jumping track should have >= 4 calibrated jumps, got ${course.jumpCount}`);

  const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, 6);
  const dt = 1 / 60;
  let time = 0;
  let flippedOnTrackCount = 0;

  for (let step = 0; step < 60 * 140; step++) {
    time += dt;
    for (const r of racers) {
      const input = computeAutoPilotInput(r, course, racers, dt);
      stepRacerPhysics(r, course, input, racers, dt, time, true, preset.config);
      if (!r.inWater && !r.inOcean && !r.divingToOcean) {
        const smp = sampleTrackAt(course, r.s);
        if (dot(r.up, smp.normal) < 0.25 || Math.abs(r.rollOffset) > 1.1 || Math.abs(r.pitchOffset) > 1.25) {
          flippedOnTrackCount++;
        }
      }
    }
    resolvePackCollisions(racers, preset.config);
    if (racers.every((r) => r.inWater && r.waterAge > 0.5)) break;
  }

  assert.equal(flippedOnTrackCount, 0, 'Show-Jumping preset (100% flipPrevention) should prevent roof flips on hills & jumps');
  for (const r of racers) {
    assert.equal(r.inWater, true, `Show-Jumping car ${r.id} should complete all jumps smoothly to ocean finish`);
  }
});

test('sanitizePhysicsConfig and physicsConfigsEqual handle transparent plastic toggles and 0-1 bounds', () => {
  const sanitized = sanitizePhysicsConfig({
    flipPrevention: 2.5,
    rubberBanding: 1.8,
    transparentTrack: false,
    transparentLoops: false,
    transparentRails: true,
  });
  assert.equal(sanitized.flipPrevention, 1.0);
  assert.equal(sanitized.rubberBanding, 1.0);
  assert.equal(sanitized.transparentTrack, false);
  assert.equal(sanitized.transparentLoops, false);
  assert.equal(sanitized.transparentRails, true);

  assert.equal(
    physicsConfigsEqual(sanitized, { ...sanitized, transparentTrack: true }),
    false,
    'physicsConfigsEqual must detect transparentTrack toggle changes',
  );
  assert.equal(
    physicsConfigsEqual(sanitized, { ...sanitized, transparentLoops: true }),
    false,
    'physicsConfigsEqual must detect transparentLoops toggle changes',
  );
  assert.equal(
    physicsConfigsEqual(sanitized, { ...sanitized, transparentRails: false }),
    false,
    'physicsConfigsEqual must detect transparentRails toggle changes',
  );
  assert.equal(physicsConfigsEqual(sanitized, { ...sanitized }), true);
});

test('flipPrevention activates only near jump apex/descent, enforces max leveling step distance, and scales speed smoothly', () => {
  const course = generateProceduralCourse({ seed: 44812, style: 'show-jumping', loopCount: 0, trackLanes: 6 });
  const flatSpot = course.samples.find((s) => s.s > 30 && !s.isGap && !s.isLoop && Math.abs(s.curvatureNormal) < 0.04);
  assert.ok(flatSpot, 'Course should include a solid reference section');

  const makeAirCar = (vy: number, airTime: number, rollRad: number) => {
    const [c] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
    c.s = flatSpot.s;
    c.airborne = true;
    c.airTime = airTime;
    c.rollOffset = rollRad;
    c.pitchOffset = 0;
    c.rollVel = 0;
    c.pitchVel = 0;
    c.pos = {
      x: flatSpot.pos.x + flatSpot.normal.x * 24.0,
      y: flatSpot.pos.y + flatSpot.normal.y * 24.0,
      z: flatSpot.pos.z + flatSpot.normal.z * 24.0,
    };
    c.vel = {
      x: flatSpot.tangent.x * 12,
      y: flatSpot.tangent.y * 12 + vy,
      z: flatSpot.tangent.z * 12,
    };
    c.forward = { ...flatSpot.tangent };
    c.up = { ...flatSpot.normal };
    c.right = { ...flatSpot.right };
    return c;
  };

  // 1. While climbing steeply upward off a jump lip (vel.y = +7), even 100% flipPrevention stays dormant (zero takeoff jitter!)
  const climbingCar = makeAirCar(7.0, 0.04, 1.4);
  const fullCfg = { ...DEFAULT_PHYSICS_CONFIG, flipPrevention: 1.0, gravity: 12.0 };
  for (let i = 0; i < 12; i++) {
    stepRacerPhysics(climbingCar, course, { steer: 0, tuck: false, brake: false }, [climbingCar], 1 / 60, 2 + i / 60, true, fullCfg);
  }
  const smpClimb = sampleTrackAt(course, climbingCar.s);
  const climbTilt = Math.acos(Math.max(-1, Math.min(1, dot(climbingCar.up, smpClimb.normal))));
  assert.ok(
    climbTilt > 1.2,
    `While still climbing upward on a jump, 100% flipPrevention should stay dormant (got tilt=${climbTilt.toFixed(2)} rad)`,
  );

  // 2. At jump apex & coming down (vel.y = -2.2, airTime = 0.22), leveling engages smoothly with a strict max step distance cap!
  const measureDescent = (fp: number, descentSec: number) => {
    const c = makeAirCar(-2.2, 0.22, 2.0);
    const cfg = { ...DEFAULT_PHYSICS_CONFIG, flipPrevention: fp, gravity: 6.0 };
    const steps = Math.round(descentSec * 60);
    let maxCornerStepRad = 0;
    for (let i = 0; i < steps; i++) {
      const prevUp = { ...c.up };
      stepRacerPhysics(c, course, { steer: 0, tuck: false, brake: false }, [c], 1 / 60, 2 + i / 60, true, cfg);
      if (i > 0) {
        const dAng = Math.acos(Math.max(-1, Math.min(1, dot(prevUp, c.up))));
        if (dAng > maxCornerStepRad) maxCornerStepRad = dAng;
      }
    }
    const smp = sampleTrackAt(course, c.s);
    const finalTilt = Math.acos(Math.max(-1, Math.min(1, dot(c.up, smp.normal))));
    return { finalTilt, maxCornerStepRad };
  };

  // At 0%, car never tries to level even on a long descent (1.6s)
  const res0 = measureDescent(0.0, 1.6);
  assert.ok(res0.finalTilt > 1.7, `0% flipPrevention should not try to level, got tilt=${res0.finalTilt.toFixed(2)} rad`);

  // At 20%, quick descent (0.25s) barely rotates, while a long high-jump descent (2.2s) finishes leveling!
  const res20Short = measureDescent(0.2, 0.25);
  const res20Long = measureDescent(0.2, 2.2);
  assert.ok(res20Short.finalTilt > 1.4, `20% on quick descent should still be mid-roll, got ${res20Short.finalTilt.toFixed(2)} rad`);
  assert.ok(res20Long.finalTilt < 0.26, `20% on high-jump descent should finish leveling, got ${res20Long.finalTilt.toFixed(2)} rad`);

  // On a quick 0.28s descent, 85% is still mid-recovery while 100% is closer to level AND obeys the max step distance cap!
  const res85Short = measureDescent(0.85, 0.28);
  const res100Short = measureDescent(1.0, 0.28);
  assert.ok(
    res85Short.finalTilt > 0.2 && res85Short.finalTilt < 1.15,
    `85% on quick descent should smoothly approach level without snapping, got ${res85Short.finalTilt.toFixed(2)} rad`,
  );
  assert.ok(
    res100Short.finalTilt < res85Short.finalTilt,
    `100% (${res100Short.finalTilt.toFixed(2)}) should level faster than 85% (${res85Short.finalTilt.toFixed(2)})`,
  );
  // Hard cap: max corner displacement per step during 100% leveling stays <= 0.072m
  assert.ok(
    res100Short.maxCornerStepRad * 0.72 <= 0.072,
    `Single-frame leveling bumper travel must stay capped <= 0.072m, got ${(res100Short.maxCornerStepRad * 0.72).toFixed(4)}m`,
  );
});

test('most starter presets use 5+ track lanes while intentionally chaotic presets stay narrow', () => {
  const chaoticIds = new Set(['builtin-pinball-chaos', 'builtin-raw-diecast', 'builtin-balanced']);
  const widePresets = BUILTIN_PHYSICS_PRESETS.filter((p) => !chaoticIds.has(p.id));
  assert.ok(widePresets.length >= 7);
  for (const p of widePresets) {
    assert.ok(
      p.config.trackLanes >= 5,
      `Preset "${p.name}" should default to at least 5 lanes, got ${p.config.trackLanes}`,
    );
  }
  const pinball = BUILTIN_PHYSICS_PRESETS.find((p) => p.id === 'builtin-pinball-chaos')!;
  const rawToy = BUILTIN_PHYSICS_PRESETS.find((p) => p.id === 'builtin-raw-diecast')!;
  assert.ok(pinball.config.trackLanes <= 3, 'Pinball Bounce Chaos should stay narrow for chaotic rebounds');
  assert.ok(rawToy.config.trackLanes <= 3, 'Pure Real-Life Toy should stay narrow like classic toy track');
});

test('cameraDirector anchors on the front group closest to finish and glides smoothly with zero jitter across wide group gaps', () => {
  const course = generateProceduralCourse({ seed: 381947, style: 'grand-flow', loopCount: 0, trackLanes: 6 });
  const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, 6);

  // Split 6 cars into two widely separated groups: front 3 cars near s=195..200, trailing 3 cars way back at s=100..105
  const placeCar = (idx: number, s: number) => {
    const smp = sampleTrackAt(course, s);
    racers[idx].s = s;
    racers[idx].pos = { ...smp.pos };
    racers[idx].inOcean = false;
    racers[idx].hiddenForRespawn = false;
  };
  placeCar(0, 200);
  placeCar(1, 197);
  placeCar(2, 194);
  placeCar(3, 106);
  placeCar(4, 103);
  placeCar(5, 100);

  const sorted = sortStandings(racers);
  const frontGroup = computeLeadGroupTarget(sorted);
  assert.ok(
    frontGroup.s >= 194 && frontGroup.s <= 200,
    `Camera must anchor on the front group closest to finish (194..200m), got s=${frontGroup.s.toFixed(1)}m`,
  );

  // Smoothly drift car 2 from 6m behind leader out to 34m behind leader and confirm ZERO discrete jump!
  let prevS = frontGroup.s;
  let maxDriftStep = 0;
  for (let gap = 6; gap <= 34; gap += 0.5) {
    placeCar(2, 200 - gap);
    const nextGroup = computeLeadGroupTarget(sortStandings(racers));
    maxDriftStep = Math.max(maxDriftStep, Math.abs(nextGroup.s - prevS));
    prevS = nextGroup.s;
  }
  assert.ok(
    maxDriftStep < 0.35,
    `Drifting car exiting front group must fade smoothly without any discrete step jump (maxDriftStep=${maxDriftStep.toFixed(3)}m)`,
  );

  // Now simulate all 3 front cars suddenly splashing into the ocean so focus transitions to the group 94m behind:
  // verify the 2-stage C1 rig glides smoothly with zero teleport/snap!
  const director = createCameraDirectorState();
  placeCar(0, 200);
  placeCar(1, 197);
  placeCar(2, 194);
  const initG = stepCameraDirectorFocus(director, course, sortStandings(racers), 1 / 60);
  stepC1CameraRig(
    director,
    { x: initG.pos.x + 14, y: initG.pos.y + 10, z: initG.pos.z - 10 },
    initG.pos,
    2.6,
    4.0,
    1 / 60,
  );

  // Front 3 cars splash into ocean simultaneously!
  racers[0].inOcean = true;
  racers[1].inOcean = true;
  racers[2].inOcean = true;

  let maxCamStepPerFrame = 0;
  let prevCam = { ...director.camPos };
  for (let frame = 0; frame < 180; frame++) {
    const dt = 1 / 60;
    const g = stepCameraDirectorFocus(director, course, sortStandings(racers), dt);
    const targetCam = { x: director.smoothPos.x + 14, y: director.smoothPos.y + 10, z: director.smoothPos.z - 10 };
    stepC1CameraRig(director, targetCam, director.smoothPos, 2.6, 4.0, dt);
    const stepDist = Math.hypot(
      director.camPos.x - prevCam.x,
      director.camPos.y - prevCam.y,
      director.camPos.z - prevCam.z,
    );
    maxCamStepPerFrame = Math.max(maxCamStepPerFrame, stepDist);
    prevCam = { ...director.camPos };
    assert.ok(g.s >= 100 && g.s <= 106);
  }

  assert.ok(
    maxCamStepPerFrame < 1.2,
    `Transitioning across a 94m group gap must glide smoothly without snapping (maxCamStep=${maxCamStepPerFrame.toFixed(2)}m/frame)`,
  );
  assert.ok(
    Math.abs(director.smoothS - 103.5) < 6.0,
    `After gentle 3s crane glide, camera should cleanly arrive at the next active group (smoothS=${director.smoothS.toFixed(1)}m)`,
  );
});

test('Endless Track (no finish) is listed in COURSE_PRESETS and streams infinitely in TV Endless Watch mode', () => {
  const preset = COURSE_PRESETS.find((p) => p.id === 'endless-no-finish');
  assert.ok(preset, 'COURSE_PRESETS should include endless-no-finish mode');
  assert.equal(preset.badge, 'No Finish');

  const course = resolveCourse('endless-no-finish', 'endless', 77123, 1, 6);
  assert.equal(course.isEndlessDemo, true, 'endless-no-finish must resolve to a no-finish streaming course');
  assert.equal(course.trackLanes, 6);
  assert.ok(course.streamCursor, 'endless-no-finish course must have an active streamCursor');

  const initialLen = course.totalLength;
  const chunk = appendEndlessDemoChunk(course);
  assert.ok(chunk, 'endless-no-finish course must stream new chunks on the fly');
  assert.ok(course.totalLength > initialLen + 20, 'Streaming a chunk must extend totalLength seamlessly');
});

test('cameraDirector velocity feedforward eliminates trailing lag and keeps camera safely above steep track decks', () => {
  const course = generateProceduralCourse({ seed: 44812, style: 'show-jumping', loopCount: 0, trackLanes: 6 });
  const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, 6);
  const director = createCameraDirectorState();

  // Simulate high-speed pack racing smoothly at ~22 m/s along the hilly show-jumping track
  const dt = 1 / 60;
  let maxTrailingLag = 0;
  for (let step = 0; step < 180; step++) {
    for (const r of racers) {
      stepRacerPhysics(r, course, { steer: 0, tuck: false, brake: false }, racers, dt, step * dt, true, {
        ...DEFAULT_PHYSICS_CONFIG,
        flipPrevention: 1.0,
      });
    }
    const sorted = sortStandings(racers);
    const group = stepCameraDirectorFocus(director, course, sorted, dt);
    const camAnchor = computeLeadCompensatedPoint(director, 4.2, 1.45, 0.04);
    const lookAnchor = computeLeadCompensatedPoint(director, 6.0, 1.55, 0.08);
    const safeY = computeSafeCameraHeight(course, director.smoothS, camAnchor.y + 6.5, 4.4);
    const targetCam = { x: camAnchor.x + 6.0, y: safeY, z: camAnchor.z - 4.0 };
    const targetLook = {
      x: lookAnchor.x + director.smoothFwdX * 1.8,
      y: lookAnchor.y + 0.15,
      z: lookAnchor.z + director.smoothFwdZ * 1.8,
    };
    stepC1CameraRig(director, targetCam, targetLook, 4.2, 6.0, dt);

    // After initial 1s settle, verify lookPos never trails far behind the moving pack!
    if (step > 60) {
      const smp = sampleTrackAt(course, group.s);
      const alongTrackOffset =
        (group.pos.x - director.lookPos.x) * smp.tangent.x +
        (group.pos.y - director.lookPos.y) * smp.tangent.y +
        (group.pos.z - director.lookPos.z) * smp.tangent.z;
      if (alongTrackOffset > maxTrailingLag) maxTrailingLag = alongTrackOffset;

      // Also verify safeY stays strictly above local track deck behind & at the pack
      const deckBehind = sampleTrackAt(course, Math.max(0, director.smoothS - 5)).pos.y;
      assert.ok(
        safeY >= deckBehind + 4.35,
        `Camera target height (${safeY.toFixed(2)}) must stay well above local track deck (${deckBehind.toFixed(2)})`,
      );
    }
  }

  assert.ok(
    maxTrailingLag < 2.2,
    `Velocity-compensated look point should keep fast cars centered (maxTrailingLag=${maxTrailingLag.toFixed(2)}m)`,
  );
});

test('3-axis camera settings (cameraSide, cameraHeight, cameraBack) sanitize, clamp, and compare cleanly', () => {
  const defaults = sanitizePhysicsConfig({});
  assert.equal(defaults.cameraSide, DEFAULT_PHYSICS_CONFIG.cameraSide);
  assert.equal(defaults.cameraHeight, DEFAULT_PHYSICS_CONFIG.cameraHeight);
  assert.equal(defaults.cameraBack, DEFAULT_PHYSICS_CONFIG.cameraBack);

  // Supports negative X (left side) and negative Z (front hero view), clamping out-of-range inputs
  const custom = sanitizePhysicsConfig({
    cameraSide: -12.5,
    cameraHeight: 4.5,
    cameraBack: -9.0,
  });
  assert.equal(custom.cameraSide, -12.5);
  assert.equal(custom.cameraHeight, 4.5);
  assert.equal(custom.cameraBack, -9.0);
  assert.equal(physicsConfigsEqual(defaults, custom), false);

  const clamped = sanitizePhysicsConfig({
    cameraSide: -99,
    cameraHeight: -5,
    cameraBack: 120,
  });
  assert.equal(clamped.cameraSide, -18.0);
  assert.equal(clamped.cameraHeight, 1.5);
  assert.equal(clamped.cameraBack, 24.0);

  const clampedHigh = sanitizePhysicsConfig({
    cameraSide: 99,
    cameraHeight: 99,
    cameraBack: -99,
  });
  assert.equal(clampedHigh.cameraSide, 18.0);
  assert.equal(clampedHigh.cameraHeight, 24.0);
  assert.equal(clampedHigh.cameraBack, -16.0);
});

test('per-tab presets and section-scoped merges modify only their own tab while preserving camera and other tabs', () => {
  // Every section tab must have its own curated preset list
  for (const sec of PHYSICS_SECTION_IDS) {
    assert.ok(
      BUILTIN_SECTION_PRESETS[sec].length >= 5,
      `Expected >= 5 built-in presets for tab "${sec}", got ${BUILTIN_SECTION_PRESETS[sec].length}`,
    );
  }

  // Suppose the user customized their camera & track lanes, then loads Show-Jumping in the Grip tab
  const withCustomCam = {
    ...DEFAULT_PHYSICS_CONFIG,
    cameraSide: -9.5,
    cameraHeight: 11.0,
    cameraBack: -6.0,
    trackLanes: 8,
  };
  const showJumpGrip = BUILTIN_SECTION_PRESETS.grip.find((p) => p.id === 'sec-grip-show-jumping');
  assert.ok(showJumpGrip, 'Grip tab must include Show-Jumping preset');

  const afterGripPreset = mergePhysicsSections(withCustomCam, showJumpGrip.values, ['grip']);
  assert.equal(afterGripPreset.flipPrevention, 1.0);
  assert.equal(afterGripPreset.sideSlideScale, 0.0);
  // Camera and Track must remain 100% untouched!
  assert.equal(afterGripPreset.cameraSide, -9.5);
  assert.equal(afterGripPreset.cameraHeight, 11.0);
  assert.equal(afterGripPreset.cameraBack, -6.0);
  assert.equal(afterGripPreset.trackLanes, 8);
  assert.equal(physicsSectionEquals(withCustomCam, afterGripPreset, 'camera'), true);
  assert.equal(physicsSectionEquals(withCustomCam, afterGripPreset, 'track'), true);
  assert.equal(physicsSectionEquals(withCustomCam, afterGripPreset, 'grip'), false);

  // Scoped "Apply Cam as Default" only copies camera keys into saved default without touching unsaved grip edits
  const savedDefault = { ...DEFAULT_PHYSICS_CONFIG };
  const updatedDefaultCamOnly = mergePhysicsSections(savedDefault, afterGripPreset, ['camera']);
  assert.equal(updatedDefaultCamOnly.cameraSide, -9.5);
  assert.equal(updatedDefaultCamOnly.cameraHeight, 11.0);
  assert.equal(updatedDefaultCamOnly.cameraBack, -6.0);
  assert.equal(updatedDefaultCamOnly.flipPrevention, DEFAULT_PHYSICS_CONFIG.flipPrevention);
  assert.equal(updatedDefaultCamOnly.trackLanes, DEFAULT_PHYSICS_CONFIG.trackLanes);
});

test('sectioned JSON save files export cleanly by section and allow selectively loading chosen sections', () => {
  const exportedCfg = {
    ...DEFAULT_PHYSICS_CONFIG,
    gravity: 22.0,
    carWeight: 1.5,
    flipPrevention: 1.0,
    sideSlideScale: 0.0,
    trackLanes: 9,
    cameraSide: -11.0,
    cameraHeight: 12.5,
    cameraBack: -7.5,
  };

  // Full v2 sectioned export contains all 5 explicit sections
  const fullFile = buildSectionedSaveFile(exportedCfg);
  assert.equal(fullFile.version, 2);
  assert.deepEqual(Object.keys(fullFile.sections).sort(), [...PHYSICS_SECTION_IDS].sort());
  assert.equal(fullFile.sections.camera?.cameraSide, -11.0);
  assert.equal(fullFile.sections.grip?.flipPrevention, 1.0);
  assert.equal(fullFile.sections.track?.trackLanes, 9);

  // Parse v2 file and selectively load ONLY grip + track (leaving user's current camera & speed untouched!)
  const parsed = parseSectionedSaveFile(fullFile);
  assert.ok(parsed);
  assert.equal(parsed.availableSections.length, 5);

  const currentUserCfg = {
    ...DEFAULT_PHYSICS_CONFIG,
    gravity: 13.5,
    cameraSide: 4.0,
    cameraHeight: 6.0,
    cameraBack: 3.5,
  };
  const selectivelyLoaded = applyParsedFileSections(currentUserCfg, parsed.sections, ['grip', 'track']);
  assert.equal(selectivelyLoaded.flipPrevention, 1.0);
  assert.equal(selectivelyLoaded.sideSlideScale, 0.0);
  assert.equal(selectivelyLoaded.trackLanes, 9);
  // Untouched sections remain identical to currentUserCfg!
  assert.equal(selectivelyLoaded.gravity, 13.5);
  assert.equal(selectivelyLoaded.cameraSide, 4.0);
  assert.equal(selectivelyLoaded.cameraHeight, 6.0);
  assert.equal(selectivelyLoaded.cameraBack, 3.5);

  // Partial export (only camera + grip) detects only those 2 sections on parse
  const partialFile = buildSectionedSaveFile(exportedCfg, ['grip', 'camera']);
  const parsedPartial = parseSectionedSaveFile(partialFile);
  assert.ok(parsedPartial);
  assert.deepEqual(parsedPartial.availableSections, ['grip', 'camera']);

  // Legacy v1 flat file still parses cleanly into all 5 sections for selective import
  const legacyParsed = parseSectionedSaveFile({
    app: 'apex-diecast-physics',
    version: 1,
    config: exportedCfg,
  });
  assert.ok(legacyParsed);
  assert.equal(legacyParsed.availableSections.length, 5);
  assert.equal(legacyParsed.sections.camera?.cameraBack, -7.5);
});

test('Base Jump style generates fast straight varied ocean plunges (with occasional loop) that launch cars into the water', () => {
  const preset = COURSE_PRESETS.find((p) => p.id === 'base-jump');
  assert.ok(preset, 'COURSE_PRESETS should include base-jump style');

  const runs = Array.from({ length: 24 }, (_, i) =>
    resolveCourse('base-jump', 'random', 41000 + i * 3571, 1, 6),
  );

  let zeroLoopCount = 0;
  let withLoopCount = 0;
  const distinctLengths = new Set<number>();

  for (const c of runs) {
    assert.ok(c.totalLength >= 65 && c.totalLength <= 230, `Base Jump should be fast & punchy, got ${c.totalLength}`);
    const lip = c.samples[c.samples.length - 1];
    assert.ok(lip.tangent.y > 0.12, `Base Jump should end with upward launch kicker, got tangent.y=${lip.tangent.y}`);
    assert.ok(lip.pos.y >= 4.2, `Base Jump launch lip should sit high above ocean, got y=${lip.pos.y}`);
    assert.ok(c.splashZone.center.x > lip.pos.x + 7.5, 'Ocean splash zone should sit ahead of kicker lip');

    // Strictly straight heading (only optional loop lateral shifts along Z, never curved turns!)
    assert.ok(lip.tangent.x > 0.75, `Base Jump should point straight ahead (+X), got tangent.x=${lip.tangent.x}`);

    if (c.loopCount === 0) zeroLoopCount++;
    else withLoopCount++;
    distinctLengths.add(Math.round(c.totalLength / 5));
  }

  assert.ok(zeroLoopCount >= 4, `Base Jump should frequently have 0 loops, got ${zeroLoopCount}/24`);
  assert.ok(withLoopCount >= 4, `Base Jump should occasionally include a loop, got ${withLoopCount}/24`);
  assert.ok(distinctLengths.size >= 4, `Base Jump should vary across seeds, got ${distinctLengths.size} length buckets`);

  // Simulate cars running a Base Jump course end-to-end and splashing into the ocean!
  const simCourse = runs[0];
  const racers = createStartingGrid(simCourse, DEFAULT_PLAYER_CAR, 3);
  const dt = 1 / 60;
  let maxAirHeight = 0;
  for (let step = 0; step < 900; step++) {
    const t = step * dt;
    for (const r of racers) {
      const inp = computeAutoPilotInput(r, simCourse, racers, dt);
      stepRacerPhysics(r, simCourse, inp, racers, dt, t, true, DEFAULT_PHYSICS_CONFIG);
      if (r.divingToOcean && r.pos.y > maxAirHeight) {
        maxAirHeight = r.pos.y;
      }
    }
    resolvePackCollisions(racers, DEFAULT_PHYSICS_CONFIG);
    if (racers.every((r) => r.inWater)) break;
  }

  assert.ok(
    racers.some((r) => r.inWater && r.finished),
    'Cars on Base Jump should launch off the ramp and splash down into the ocean',
  );
  assert.ok(maxAirHeight >= 4.5, `Cars should soar high over the ocean off the Base Jump ramp, got peak y=${maxAirHeight}`);
});

test('Custom Mix style honors element sliders, length, ocean jump ramp, and all-zero fallback cleanly', () => {
  const preset = COURSE_PRESETS.find((p) => p.id === 'custom');
  assert.ok(preset, 'COURSE_PRESETS should include custom style');

  const sanitized = sanitizeCustomTrackConfig({
    slopes: 99,
    loops: -5,
    lengthMeters: 50,
    oceanJump: 42,
  });
  assert.equal(sanitized.slopes, 10);
  assert.equal(sanitized.loops, 0);
  assert.equal(sanitized.lengthMeters, 100);
  assert.equal(sanitized.oceanJump, 10);

  // 1. Straight-only, zero-loop, zero-jump track with high ocean ramp
  const straightRampCfg = sanitizeCustomTrackConfig({
    slopes: 10,
    straights: 5,
    hills: 0,
    jumps: 0,
    loops: 0,
    turns: 0,
    helixes: 0,
    boosters: 2,
    lengthMeters: 175,
    oceanJump: 9,
  });
  const straightCourse = resolveCourse('custom', 'random', 55101, 1, 6, straightRampCfg);
  assert.equal(straightCourse.loopCount, 0, 'loops: 0 must produce zero loops');
  const straightLip = straightCourse.samples[straightCourse.samples.length - 1];
  assert.ok(Math.abs(straightLip.pos.z) < 0.5, `turns: 0 & helixes: 0 should stay straight, got z=${straightLip.pos.z}`);
  assert.ok(straightLip.tangent.y > 0.15 && straightLip.pos.y > 6.0, 'oceanJump: 9 should end with high upward launch ramp');

  // 2. High-loop, long, zero-oceanJump chute track
  const loopyCfg = sanitizeCustomTrackConfig({
    slopes: 2,
    straights: 2,
    hills: 0,
    jumps: 0,
    loops: 10,
    turns: 0,
    helixes: 0,
    boosters: 5,
    lengthMeters: 550,
    oceanJump: 0,
  });
  const loopyCourse = resolveCourse('custom', 'random', 55102, 1, 6, loopyCfg);
  assert.ok(loopyCourse.loopCount >= 3, `loops: 10 on long track should place multiple loops, got ${loopyCourse.loopCount}`);
  assert.ok(loopyCourse.totalLength > straightCourse.totalLength + 180, 'lengthMeters slider should scale track length');
  const chuteLip = loopyCourse.samples[loopyCourse.samples.length - 1];
  assert.ok(chuteLip.tangent.y <= 0.02, `oceanJump: 0 should use flat/downhill chute, got tangent.y=${chuteLip.tangent.y}`);

  // 3. Jumps-heavy custom track vs zero-jumps track
  const jumpyCfg = sanitizeCustomTrackConfig({
    slopes: 0,
    straights: 0,
    hills: 0,
    jumps: 10,
    loops: 0,
    turns: 0,
    helixes: 0,
    boosters: 2,
    lengthMeters: 300,
    oceanJump: 0,
  });
  const jumpyCourse = resolveCourse('custom', 'random', 55103, 1, 6, jumpyCfg);
  assert.ok(jumpyCourse.jumpCount >= 2, `jumps: 10 should generate multiple jumps, got ${jumpyCourse.jumpCount}`);
  assert.equal(jumpyCourse.loopCount, 0);

  // 4. All-zero elements fallback still builds a valid playable track without crashing
  const allZeroCfg = sanitizeCustomTrackConfig({
    slopes: 0,
    straights: 0,
    hills: 0,
    jumps: 0,
    loops: 0,
    turns: 0,
    helixes: 0,
    boosters: 0,
    lengthMeters: 150,
    oceanJump: 0,
  });
  const zeroCourse = resolveCourse('custom', 'random', 55104, 1, 4, allZeroCfg);
  assert.ok(zeroCourse.totalLength >= 100, 'All-zero fallback should still generate a valid downhill track');
  assert.equal(zeroCourse.loopCount, 0);
  assert.equal(zeroCourse.jumpCount, 0);
});

test('jump ramp lip curvature is not contaminated by gap samples and launch has zero position snap', () => {
  const course = generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 });
  const lipIndex = course.samples.findIndex((s, i) => i > 20 && !s.isGap && course.samples[i + 1]?.isGap);
  assert.ok(lipIndex > 0, 'Course should contain a jump takeoff lip');

  const lipSample = course.samples[lipIndex];
  assert.ok(
    lipSample.curvatureNormal >= -0.05,
    `Jump lip curvatureNormal (${lipSample.curvatureNormal.toFixed(4)}) should not be contaminated by downward gap samples`,
  );

  const [car] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  car.s = Math.max(14, lipSample.s - 6.0);
  const startSmp = sampleTrackAt(course, car.s);
  car.speed = 22;
  car.pos = {
    x: startSmp.pos.x + startSmp.normal.x * 0.02,
    y: startSmp.pos.y + startSmp.normal.y * 0.02,
    z: startSmp.pos.z + startSmp.normal.z * 0.02,
  };
  car.forward = { ...startSmp.tangent };
  car.up = { ...startSmp.normal };
  car.right = { ...startSmp.right };

  const dt = 1 / 60;
  let maxStepJump = 0;
  let launchedAirborne = false;
  for (let i = 0; i < 45; i++) {
    const prevPos = { ...car.pos };
    const spdBefore = car.airborne
      ? Math.hypot(car.vel.x, car.vel.y, car.vel.z)
      : Math.abs(car.speed);
    stepRacerPhysics(car, course, { steer: 0, tuck: false, brake: false }, [car], dt, 2.0 + i * dt, true);
    if (car.airborne) launchedAirborne = true;
    const delta = Math.hypot(car.pos.x - prevPos.x, car.pos.y - prevPos.y, car.pos.z - prevPos.z);
    const allowed = spdBefore * dt * 1.85 + 0.12;
    assert.ok(
      delta <= allowed,
      `Step ${i} moved ${delta.toFixed(4)}m > allowed ${allowed.toFixed(4)}m (speed=${spdBefore.toFixed(2)}, airborne=${car.airborne})`,
    );
    if (delta > maxStepJump) maxStepJump = delta;
  }
  assert.ok(launchedAirborne, 'Car should launch cleanly into airborne flight off the jump lip');
  assert.ok(maxStepJump < 0.85);
});

test('landing settle onto wheels has zero forward/backward position teleport', () => {
  const course = generateProceduralCourse({ seed: 229183, style: 'jumps-slopes', loopCount: 0 });
  const landingSample = course.samples.find((s, i) => i > 30 && !s.isGap && course.samples[i - 1]?.isGap);
  assert.ok(landingSample, 'Course should have a solid landing deck right after a jump gap');

  const [car] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  car.s = landingSample.s + 2.5;
  const target = sampleTrackAt(course, car.s);
  car.airborne = true;
  car.airTime = 0.45;
  car.bounceCount = 0;
  car.pitchOffset = 0;
  car.rollOffset = 0;
  car.yawOffset = 0;
  car.pos = {
    x: target.pos.x + target.normal.x * 0.72,
    y: target.pos.y + target.normal.y * 0.72,
    z: target.pos.z + target.normal.z * 0.72,
  };
  car.vel = {
    x: target.tangent.x * 16 - target.normal.x * 5.8,
    y: target.tangent.y * 16 - target.normal.y * 5.8,
    z: target.tangent.z * 16 - target.normal.z * 5.8,
  };
  // Slight nose-down pitch
  car.forward = {
    x: target.tangent.x - target.normal.x * 0.18,
    y: target.tangent.y - target.normal.y * 0.18,
    z: target.tangent.z - target.normal.z * 0.18,
  };
  car.up = {
    x: target.normal.x + target.tangent.x * 0.18,
    y: target.normal.y + target.tangent.y * 0.18,
    z: target.normal.z + target.tangent.z * 0.18,
  };
  car.right = { ...target.right };

  const cfg = { ...DEFAULT_PHYSICS_CONFIG, flipPrevention: 0.85, bounceRestitution: 0.36 };
  const dt = 1 / 60;
  let settled = false;
  let postSettleSteps = 0;

  for (let i = 0; i < 160; i++) {
    const prevPos = { ...car.pos };
    const wasAirborne = car.airborne;
    const spdBefore = wasAirborne
      ? Math.hypot(car.vel.x, car.vel.y, car.vel.z)
      : Math.abs(car.speed);
    stepRacerPhysics(car, course, { steer: 0, tuck: false, brake: false }, [car], dt, 2.0 + i * dt, true, cfg);
    const delta = Math.hypot(car.pos.x - prevPos.x, car.pos.y - prevPos.y, car.pos.z - prevPos.z);
    const allowed = spdBefore * dt * 1.9 + 0.18;
    assert.ok(
      delta <= allowed,
      `Step ${i} (wasAirborne=${wasAirborne}, nowAirborne=${car.airborne}) moved ${delta.toFixed(4)}m > allowed ${allowed.toFixed(4)}m`,
    );
    if (wasAirborne && !car.airborne) {
      settled = true;
    }
    if (settled && !car.airborne) {
      postSettleSteps++;
      if (postSettleSteps >= 10) break;
    }
  }

  assert.ok(settled, 'Car should settle onto its wheels');
  assert.ok(postSettleSteps >= 10, 'Car should remain smoothly grounded after settling');
});

test('fixed-timestep accumulator produces identical physics trajectories at 30 FPS, 60 FPS, and 165 FPS', () => {
  const course = generateProceduralCourse({ seed: 314159, style: 'jumps-slopes', loopCount: 1, trackLanes: 6 });

  const simulateAtFps = (fps: number) => {
    const racers = createStartingGrid(course, DEFAULT_PLAYER_CAR, 4, { randomizeStats: false });
    const client = createPhysicsEngineClient({ preferWorker: false });
    client.init(course, racers);
    const frameDt = 1 / fps;
    const totalFrames = Math.round(2.0 * fps);
    let raceTime = 0;
    for (let f = 0; f < totalFrames; f++) {
      client.step(racers, course, {
        simDt: frameDt,
        physicsConfig: DEFAULT_PHYSICS_CONFIG,
        manualDrive: { steer: 0, tuck: false, brake: false },
        autoPilot: true,
        isDemo: false,
        isShowMode: false,
        showActiveIndex: 0,
        raceTime,
        showCarElapsed: 0,
      });
      raceTime += frameDt;
    }
    client.dispose();
    return racers;
  };

  const at30 = simulateAtFps(30);
  const at60 = simulateAtFps(60);
  const at165 = simulateAtFps(165);

  for (let i = 0; i < at30.length; i++) {
    assert.ok(
      Math.abs(at30[i].s - at60[i].s) < 1e-6,
      `30 FPS vs 60 FPS diverged on racer ${i}: ${at30[i].s} vs ${at60[i].s}`,
    );
    assert.ok(
      Math.abs(at60[i].s - at165[i].s) < 0.02,
      `60 FPS vs 165 FPS diverged on racer ${i}: ${at60[i].s} vs ${at165[i].s}`,
    );
    assert.ok(
      Math.abs(at30[i].speed - at60[i].speed) < 1e-6,
      `30 FPS vs 60 FPS speed diverged on racer ${i}: ${at30[i].speed} vs ${at60[i].speed}`,
    );
  }
});

test('track-s spatial index sorts racers cleanly and prunes collisions in O(N) on 40-car packs', () => {
  const course = generateProceduralCourse({ seed: 90210, style: 'show-jumping', loopCount: 0, trackLanes: 8 });
  const baseGrid = createStartingGrid(course, DEFAULT_PLAYER_CAR, 12);
  const pack = Array.from({ length: 40 }, (_, i) => {
    const src = baseGrid[i % baseGrid.length];
    const s = 18 + (i % 20) * 6.5 + (i >= 20 ? 0.5 : 0);
    const smp = sampleTrackAt(course, s);
    return {
      ...src,
      id: `racer-${i}`,
      s,
      lateral: ((i % 5) - 2) * 0.4,
      speed: 14 + (i % 4),
      pos: { ...smp.pos },
      vel: { ...smp.tangent },
      forward: { ...smp.tangent },
      up: { ...smp.normal },
      right: { ...smp.right },
      respawnStartPos: { ...smp.pos },
    };
  });

  const idx = buildTrackSpatialIndex(pack);
  assert.equal(idx.count, 40);
  for (let k = 1; k < idx.count; k++) {
    assert.ok(
      pack[idx.order[k]].s >= pack[idx.order[k - 1]].s,
      'Spatial index order must be monotonically ascending by s',
    );
  }

  const { floats, flags } = packRacersToBuffer(pack);
  const clone = pack.map((r) => ({
    ...r,
    s: 0,
    speed: 0,
    pos: { x: 0, y: 0, z: 0 },
    vel: { x: 0, y: 0, z: 0 },
    forward: { x: 0, y: 0, z: 1 },
    up: { x: 0, y: 1, z: 0 },
    right: { x: 1, y: 0, z: 0 },
    respawnStartPos: { x: 0, y: 0, z: 0 },
  }));
  unpackRacersFromBuffer(clone, floats, flags);
  for (let i = 0; i < pack.length; i++) {
    assert.ok(Math.abs(clone[i].s - pack[i].s) < 1e-4);
    assert.ok(Math.abs(clone[i].speed - pack[i].speed) < 1e-4);
  }

  resolvePackCollisions(pack, DEFAULT_PHYSICS_CONFIG, idx);
  for (const r of pack) {
    assert.ok(Number.isFinite(r.s) && Number.isFinite(r.lateral) && Number.isFinite(r.speed));
  }
});

test('procedural track obstacles generate cleanly, boost through speed-rings, and deflect cleanly on solid obstacles', () => {
  const course = generateProceduralCourse({ seed: 61823, style: 'grand-flow', loopCount: 0, trackLanes: 6 });
  assert.ok(
    course.obstacles && course.obstacles.length >= 3,
    `Wide course should generate procedural obstacles, got ${course.obstacles?.length ?? 0}`,
  );
  // Obstacles must be sorted monotonically by s and never sit inside gaps, loops, or boosters
  for (let i = 0; i < course.obstacles.length; i++) {
    const obs = course.obstacles[i];
    if (i > 0) {
      assert.ok(obs.s >= course.obstacles[i - 1].s, 'Obstacles must be sorted monotonically by s');
    }
    const smp = sampleTrackAt(course, obs.s);
    assert.equal(smp.isGap, false, 'Obstacle must not sit inside a jump gap');
    assert.equal(smp.isLoop, false, 'Obstacle must not sit inside a loop');
    assert.equal(smp.isBooster, false, 'Obstacle must not sit on top of a booster gate');
  }

  // Test speed-ring boost & pylon deflection on deterministic synthetic obstacles
  const straight = course.samples.find(
    (s) => s.s > 30 && s.s < course.totalLength - 40 && !s.isGap && !s.isLoop && !s.isBooster,
  );
  assert.ok(straight, 'Course should have a clear non-booster sample');

  const testCourse = {
    ...course,
    obstacles: [
      { id: 'test-ring', kind: 'speed-ring' as const, s: straight.s + 0.5, lateral: 0, radius: 1.0 },
      { id: 'test-pylon', kind: 'pylon' as const, s: straight.s + 4.0, lateral: 0.1, radius: 0.28 },
    ],
  };

  // 1. Driving through speed-ring boosts speed and fires justBoosted
  const [ringCar] = createStartingGrid(testCourse, DEFAULT_PLAYER_CAR, 1);
  ringCar.s = straight.s + 0.25;
  ringCar.lateral = 0;
  ringCar.speed = 16.0;
  ringCar.pos = { ...straight.pos };
  ringCar.forward = { ...straight.tangent };
  ringCar.up = { ...straight.normal };
  ringCar.right = { ...straight.right };
  const speedBefore = ringCar.speed;
  let sawBoost = false;
  for (let i = 0; i < 6; i++) {
    stepRacerPhysics(
      ringCar,
      testCourse,
      { steer: 0, tuck: false, brake: false },
      [ringCar],
      1 / 60,
      2.0 + i / 60,
      true,
      DEFAULT_PHYSICS_CONFIG,
    );
    if (ringCar.justBoosted) sawBoost = true;
  }
  assert.equal(sawBoost, true, 'Driving through a speed-ring must fire justBoosted');
  assert.ok(
    ringCar.speed > speedBefore + 2.5,
    `Speed-ring should boost car speed noticeably (${speedBefore.toFixed(1)} -> ${ringCar.speed.toFixed(1)})`,
  );

  // 2. Clipping a solid pylon deflects laterally and registers wallScrub
  const [pylonCar] = createStartingGrid(testCourse, DEFAULT_PLAYER_CAR, 1);
  pylonCar.s = straight.s + 3.85;
  pylonCar.lateral = 0.22;
  pylonCar.lateralVel = 0;
  pylonCar.speed = 18.0;
  pylonCar.pos = { ...straight.pos };
  pylonCar.forward = { ...straight.tangent };
  pylonCar.up = { ...straight.normal };
  pylonCar.right = { ...straight.right };
  stepRacerPhysics(
    pylonCar,
    testCourse,
    { steer: 0, tuck: false, brake: false },
    [pylonCar],
    1 / 60,
    2.0,
    true,
    DEFAULT_PHYSICS_CONFIG,
  );
  assert.ok(pylonCar.wallScrub >= 0.5, 'Clipping a pylon must trigger wallScrub feedback');
  assert.ok(Math.abs(pylonCar.lateralVel) >= 2.0, 'Clipping a pylon must impart crisp lateral deflection');

  // 3. Endless demo streaming populates chunk obstacle index slices cleanly
  const endless = createEndlessDemoCourse(77312, 'stunt-park', 6);
  const prevObsCount = endless.obstacles?.length ?? 0;
  const chunk = appendEndlessDemoChunk(endless);
  assert.ok(chunk, 'Endless demo must append chunk cleanly');
  assert.ok(
    typeof chunk.obstacleStartIndex === 'number' && typeof chunk.obstacleEndIndex === 'number',
    'Appended endless chunk must record obstacle index slice',
  );
  assert.ok(
    (endless.obstacles?.length ?? 0) >= prevObsCount,
    'Endless course obstacles array must remain valid across chunk appends',
  );
});




