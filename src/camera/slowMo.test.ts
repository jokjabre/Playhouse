import assert from 'node:assert/strict';
import test from 'node:test';
import { createSlowMoState, resetSlowMoState, stepSlowMo } from './slowMo';

function makeCar(overrides: Partial<Parameters<typeof stepSlowMo>[1]['focusCar']> = {}) {
  return {
    airborne: false,
    airTime: 0,
    speed: 24,
    divingToOcean: false,
    justSplashed: false,
    finished: false,
    inOcean: false,
    hiddenForRespawn: false,
    ...overrides,
  };
}

test('stepSlowMo triggers on big jump airtime, recovers to 1.0, and respects cooldown', () => {
  const state = createSlowMoState();

  // Normal driving stays at 1.0
  const normalScale = stepSlowMo(state, {
    dt: 0.016,
    enabled: true,
    cameraMode: 'action',
    focusCar: makeCar(),
    loopBlend: 0,
  });
  assert.equal(normalScale, 1);

  // Big jump triggers slow motion (eased entry)
  for (let i = 0; i < 30; i++) {
    stepSlowMo(state, {
      dt: 0.016,
      enabled: true,
      cameraMode: 'action',
      focusCar: makeCar({ airborne: true, airTime: 0.4 }),
      loopBlend: 0,
    });
  }
  assert.ok(state.timeScale < 0.55, `Expected slow-mo timeScale < 0.55, got ${state.timeScale}`);

  // After hold expires, timeScale recovers back toward 1.0
  for (let i = 0; i < 120; i++) {
    stepSlowMo(state, {
      dt: 0.016,
      enabled: true,
      cameraMode: 'action',
      focusCar: makeCar({ airborne: false, airTime: 0 }),
      loopBlend: 0,
    });
  }
  assert.ok(state.timeScale > 0.96, `Expected recovery near 1.0, got ${state.timeScale}`);

  // Immediate second jump during cooldown does not trigger slow-mo
  const duringCooldown = stepSlowMo(state, {
    dt: 0.016,
    enabled: true,
    cameraMode: 'action',
    focusCar: makeCar({ airborne: true, airTime: 0.5 }),
    loopBlend: 0,
  });
  assert.ok(duringCooldown > 0.95, `Expected cooldown to block re-trigger, got ${duringCooldown}`);
});

test('stepSlowMo triggers on ocean dive and cancels on respawn', () => {
  const state = createSlowMoState();
  for (let i = 0; i < 30; i++) {
    stepSlowMo(state, {
      dt: 0.016,
      enabled: true,
      cameraMode: 'spin',
      focusCar: makeCar({ divingToOcean: true }),
      loopBlend: 0,
    });
  }
  assert.ok(state.timeScale < 0.55, `Expected ocean dive slow-mo, got ${state.timeScale}`);

  // Respawn cancels hold immediately and ramps back up
  for (let i = 0; i < 90; i++) {
    stepSlowMo(state, {
      dt: 0.016,
      enabled: true,
      cameraMode: 'spin',
      focusCar: makeCar({ hiddenForRespawn: true }),
      loopBlend: 0,
    });
  }
  assert.ok(state.timeScale > 0.95, `Expected recovery after respawn, got ${state.timeScale}`);

  resetSlowMoState(state);
  assert.equal(state.timeScale, 1);
  assert.equal(state.holdRemaining, 0);
  assert.equal(state.cooldown, 0);
});
