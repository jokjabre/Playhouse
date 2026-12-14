import assert from 'node:assert/strict';
import test from 'node:test';
import type { CustomCameraRig } from '../types';
import { computeCustomRigOffset } from './modes';

const BASE_RIG: CustomCameraRig = {
  anchor: 'pack',
  motion: 'follow',
  side: 8.0,
  height: 7.5,
  back: 6.0,
  fov: 46,
  orbitSpeed: 0.5,
  lookAhead: 3.0,
};

test('computeCustomRigOffset returns exact local follow offset with pointer zoom', () => {
  const res = computeCustomRigOffset(BASE_RIG, 12.5, 0.9, 2.5);
  assert.equal(res.localSide, 8.0);
  assert.equal(res.localHeight, 7.5);
  assert.equal(res.localBack, 8.5);
});

test('computeCustomRigOffset orbits smoothly at expected radius and angle', () => {
  const orbitRig: CustomCameraRig = {
    ...BASE_RIG,
    motion: 'orbit',
    side: 6.0,
    back: 8.0, // hypot(6, 8) = 10
    orbitSpeed: 0.5,
  };

  // angle = 0 -> directly behind at radius = 10
  const atZero = computeCustomRigOffset(orbitRig, 0, 0, 0);
  assert.ok(Math.abs(atZero.localSide - 0) < 1e-6);
  assert.ok(Math.abs(atZero.localBack - 10) < 1e-6);
  assert.equal(atZero.localHeight, 7.5);

  // angle = PI/2 -> right side at radius = 12 (with +2 zoomOffset)
  const atQuarter = computeCustomRigOffset(orbitRig, Math.PI, 0, 2);
  assert.ok(Math.abs(atQuarter.localSide - 12) < 1e-6);
  assert.ok(Math.abs(atQuarter.localBack - 0) < 1e-6);
  assert.ok(Math.abs(Math.hypot(atQuarter.localSide, atQuarter.localBack) - 12) < 1e-6);

  // Pointer orbit override adds directly to angle
  const withPointer = computeCustomRigOffset({ ...orbitRig, orbitSpeed: 0 }, 10, Math.PI, 0);
  assert.ok(Math.abs(withPointer.localSide - 0) < 1e-6);
  assert.ok(Math.abs(withPointer.localBack - -10) < 1e-6);
});

test('computeCustomRigOffset enforces minimum orbit radius and height floor', () => {
  const tightRig: CustomCameraRig = {
    ...BASE_RIG,
    motion: 'orbit',
    side: 1,
    back: 1,
    height: 0.5,
  };
  const res = computeCustomRigOffset(tightRig, 0, 0, -10);
  assert.equal(res.localHeight, 1.5);
  assert.ok(Math.abs(Math.hypot(res.localSide, res.localBack) - 3.5) < 1e-6);
});
