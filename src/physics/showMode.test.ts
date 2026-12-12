import assert from 'node:assert/strict';
import test from 'node:test';
import { createCameraDirectorState, stepCameraDirectorFocus } from '../camera';
import {
  activateShowCar,
  computeCarPhysicsSpec,
  createStartingGrid,
  DEFAULT_PLAYER_CAR,
  prepareShowModeGrid,
  randomizeFullCar,
  sortStandings,
  WINDOW_TINT_PALETTE,
} from '../entities';
import {
  computeAutoPilotInput,
  DEFAULT_PHYSICS_CONFIG,
  resolvePackCollisions,
  stepRacerPhysics,
} from './index';
import { generateProceduralCourse, resolveCourse, sampleTrackAt } from '../track';

test('prepareShowModeGrid keeps exact starting grid slots in front-row-first order', () => {
  const course = resolveCourse('anything', 1, 101, 1, 2);
  const rawGrid = createStartingGrid(course, DEFAULT_PLAYER_CAR, 6);
  const expectedPositions = rawGrid.map((r) => ({ s: r.s, lateral: r.lateral, pos: { ...r.pos } }));

  const showGrid = prepareShowModeGrid(rawGrid);

  assert.equal(showGrid.length, 6);
  assert.equal(showGrid[0].waitingToStart, false);

  for (let i = 0; i < showGrid.length; i++) {
    assert.equal(showGrid[i].s, expectedPositions[i].s);
    assert.equal(showGrid[i].lateral, expectedPositions[i].lateral);
    assert.deepEqual(showGrid[i].pos, expectedPositions[i].pos);
    if (i > 0) {
      assert.equal(showGrid[i].waitingToStart, true);
      assert.ok(showGrid[i - 1].s >= showGrid[i].s - 1e-6, 'front row cars precede back row');
    }
  }
});

test('activateShowCar clears waitingToStart without moving car from its grid slot', () => {
  const course = resolveCourse('anything', 1, 202, 1, 2);
  const showGrid = prepareShowModeGrid(createStartingGrid(course, DEFAULT_PLAYER_CAR, 3));

  const second = showGrid[1];
  const parkedS = second.s;
  const parkedLateral = second.lateral;
  const parkedPos = { ...second.pos };
  assert.equal(second.waitingToStart, true);

  activateShowCar(second);
  assert.equal(second.waitingToStart, false);
  assert.equal(second.s, parkedS);
  assert.equal(second.lateral, parkedLateral);
  assert.deepEqual(second.pos, parkedPos);
});

test('resolvePackCollisions ignores waitingToStart cars', () => {
  const course = resolveCourse('anything', 0, 303, 1, 2);
  const showGrid = prepareShowModeGrid(createStartingGrid(course, DEFAULT_PLAYER_CAR, 3));

  const firstBeforeS = showGrid[0].s;
  const secondBeforeS = showGrid[1].s;
  resolvePackCollisions(showGrid, DEFAULT_PHYSICS_CONFIG);

  assert.equal(showGrid[0].s, firstBeforeS);
  assert.equal(showGrid[1].s, secondBeforeS);
});

test('stepCameraDirectorFocus with suppressStuntFraming smoothly pans back to parked car', () => {
  const course = resolveCourse('anything', 1, 505, 1, 2);
  const showGrid = prepareShowModeGrid(createStartingGrid(course, DEFAULT_PLAYER_CAR, 3));
  const nextParked = showGrid[1];

  const camState = createCameraDirectorState();
  camState.initialized = true;
  camState.smoothS = course.totalLength - 4;
  camState.smoothPos = { ...course.splashZone.center };
  camState.jumpBlend = 0.8;
  camState.loopBlend = 0.7;

  const dt = 1 / 60;
  const panSpeed = Math.max(145, course.totalLength * 0.9);
  for (let step = 0; step < 180; step++) {
    stepCameraDirectorFocus(camState, course, [nextParked], dt, panSpeed, true);
  }

  const distToParked = Math.hypot(
    camState.smoothPos.x - nextParked.pos.x,
    camState.smoothPos.y - nextParked.pos.y,
    camState.smoothPos.z - nextParked.pos.z,
  );
  assert.ok(distToParked < 1.2, `camera director should converge near parked car (got ${distToParked})`);
  assert.ok(camState.loopBlend < 0.05, `loopBlend should decay during pan-back (got ${camState.loopBlend})`);
  assert.ok(camState.jumpBlend < 0.05, `jumpBlend should decay during pan-back (got ${camState.jumpBlend})`);
});

test('sequential Show mode runs one car at a time in front-row-first order with individual finishTime', () => {
  const course = resolveCourse('base-jump', 0, 404, 1, 2);
  const showGrid = prepareShowModeGrid(createStartingGrid(course, DEFAULT_PLAYER_CAR, 3));

  const dt = 1 / 60;
  for (let idx = 0; idx < showGrid.length; idx++) {
    const active = showGrid[idx];
    if (idx > 0) {
      activateShowCar(active);
    }

    let elapsed = 0;
    let steps = 0;
    while (!active.inWater && steps < 60 * 90) {
      elapsed += dt;
      steps++;
      const input = computeAutoPilotInput(active, course, [active], dt);
      stepRacerPhysics(active, course, input, [active], dt, elapsed, true, DEFAULT_PHYSICS_CONFIG);
    }

    assert.equal(active.inWater, true, `Car ${idx} (${active.name}) should reach ocean`);
    assert.equal(active.finished, true, `Car ${idx} (${active.name}) should be marked finished`);
    assert.ok(active.finishTime > 0, `Car ${idx} should record positive individual finishTime`);

    for (let later = idx + 1; later < showGrid.length; later++) {
      assert.equal(showGrid[later].waitingToStart, true);
    }
  }

  const standings = sortStandings(showGrid);
  assert.equal(standings.length, 3);
  assert.ok(standings[0].finishTime <= standings[1].finishTime);
  assert.ok(standings[1].finishTime <= standings[2].finishTime);
});

test('minCarSpeed applies inside loops and from reverse even when rubberBanding is 0', () => {
  const course = generateProceduralCourse({ seed: 517331, style: 'stunt-park', loopCount: 2 });
  const loop = course.loops[0];
  assert.ok(loop, 'Stunt track must contain a loop');

  const entrySample = sampleTrackAt(course, loop.sStart + 2.5);
  const [car] = createStartingGrid(course, DEFAULT_PLAYER_CAR, 1);
  car.s = entrySample.s;
  car.speed = -2.0; // Rolling backwards at loop entry!
  car.pos = { ...entrySample.pos };
  car.forward = { ...entrySample.tangent };
  car.up = { ...entrySample.normal };
  car.right = { ...entrySample.right };

  const cfg = {
    ...DEFAULT_PHYSICS_CONFIG,
    minCarSpeed: 12.5,
    rubberBanding: 0.0,
  };

  const dt = 1 / 60;
  let clearedLoop = false;
  for (let step = 0; step < 60 * 6; step++) {
    stepRacerPhysics(car, course, { steer: 0, tuck: false, brake: false }, [car], dt, step * dt, true, cfg);
    assert.ok(car.speed >= 0, `Car should never stay in reverse (step=${step}, speed=${car.speed})`);
    if (step === 0) {
      assert.equal(car.rubberBandActive, true, 'minCarSpeed boost must activate even with rubberBanding=0');
    }
    if (car.s > loop.sEnd + 1.0) {
      clearedLoop = true;
      break;
    }
  }

  assert.ok(clearedLoop, 'Car with minCarSpeed enabled should accelerate out of reverse and clear the loop');
  assert.ok(car.speed >= cfg.minCarSpeed * 0.9, `Car speed should recover near minCarSpeed (got ${car.speed})`);
});

test('createStartingGrid with randomizeStats randomizes garage biases for all cars', () => {
  const course = resolveCourse('anything', 0, 777, 1, 4);
  let seed = 12345;
  const deterministicRng = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 4294967296;
  };

  const grid = createStartingGrid(course, DEFAULT_PLAYER_CAR, 6, {
    randomizeStats: true,
    rng: deterministicRng,
  });

  assert.equal(grid.length, 6);
  const weightSet = new Set<number>();
  for (const r of grid) {
    assert.ok(r.customization.weightBias >= 0 && r.customization.weightBias <= 1);
    assert.ok(r.customization.gripBias >= 0 && r.customization.gripBias <= 1);
    assert.ok(r.customization.downforceBias >= 0 && r.customization.downforceBias <= 1);
    weightSet.add(Number(r.customization.weightBias.toFixed(4)));
    assert.deepEqual(r.spec, computeCarPhysicsSpec(r.customization));
  }
  assert.ok(weightSet.size >= 4, 'Randomized cars should have diverse weightBias values');
});

test('createStartingGrid and randomizeFullCar randomize windowTintHex and hasSunroof', () => {
  const course = resolveCourse('anything', 0, 777, 1, 4);
  let seed = 98765;
  const deterministicRng = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 4294967296;
  };

  const validTints = new Set<string>(WINDOW_TINT_PALETTE.map((t) => t.hex));
  const grid = createStartingGrid(course, DEFAULT_PLAYER_CAR, 8, {
    randomizeStats: true,
    rng: deterministicRng,
  });

  const seenTints = new Set<string>();
  const seenSunroof = new Set<boolean>();
  for (const r of grid) {
    assert.ok(validTints.has(r.customization.windowTintHex));
    assert.equal(typeof r.customization.hasSunroof, 'boolean');
    if (!r.isPlayer) {
      seenTints.add(r.customization.windowTintHex);
      seenSunroof.add(r.customization.hasSunroof);
    }
  }
  assert.ok(seenTints.size >= 2, 'Rival cars should have diverse windowTintHex values');
  assert.equal(seenSunroof.size, 2, 'Rival cars should randomize both sunroof true and false');

  const rolled = randomizeFullCar(DEFAULT_PLAYER_CAR, deterministicRng);
  assert.ok(validTints.has(rolled.windowTintHex));
  assert.equal(typeof rolled.hasSunroof, 'boolean');
});
