import assert from 'node:assert/strict';
import test from 'node:test';
import { computeFramedViewport, parseTrackSeed } from './framingController';

test('computeFramedViewport returns full container bounds in fill mode', () => {
  const desktop = computeFramedViewport(1920, 1080, 'fill');
  assert.deepEqual(desktop, {
    width: 1920,
    height: 1080,
    offsetX: 0,
    offsetY: 0,
    aspect: 1920 / 1080,
    isCropped: false,
  });

  const mobile = computeFramedViewport(390, 844, 'fill');
  assert.deepEqual(mobile, {
    width: 390,
    height: 844,
    offsetX: 0,
    offsetY: 0,
    aspect: 390 / 844,
    isCropped: false,
  });
});

test('computeFramedViewport pillarboxes 9:16 cleanly on 1920x1080 desktop', () => {
  const shorts = computeFramedViewport(1920, 1080, '9:16');
  assert.equal(shorts.width, 608);
  assert.equal(shorts.height, 1080);
  assert.equal(shorts.offsetX, Math.floor((1920 - 608) / 2));
  assert.equal(shorts.offsetY, 0);
  assert.equal(shorts.isCropped, true);
  assert.ok(Math.abs(shorts.aspect - 9 / 16) < 0.01);
});

test('computeFramedViewport letterboxes 16:9 cleanly on 390x844 mobile', () => {
  const wide = computeFramedViewport(390, 844, '16:9');
  assert.equal(wide.width, 390);
  assert.equal(wide.height, 219);
  assert.equal(wide.offsetX, 0);
  assert.equal(wide.offsetY, Math.floor((844 - 219) / 2));
  assert.equal(wide.isCropped, true);
  assert.ok(Math.abs(wide.aspect - 16 / 9) < 0.01);
});

test('computeFramedViewport guards against zero or negative dimensions', () => {
  const res = computeFramedViewport(0, -100, '16:9');
  assert.equal(res.width, 1);
  assert.equal(res.height, 1);
  assert.equal(res.offsetX, 0);
  assert.equal(res.offsetY, 0);
});

test('parseTrackSeed parses valid numbers, whitespace, optional hash, and rejects invalid or negative inputs', () => {
  assert.equal(parseTrackSeed('123456'), 123456);
  assert.equal(parseTrackSeed('  #98765  '), 98765);
  assert.equal(parseTrackSeed('0'), 1);
  assert.equal(parseTrackSeed('2147483647'), 1);
  assert.equal(parseTrackSeed(''), null);
  assert.equal(parseTrackSeed('   '), null);
  assert.equal(parseTrackSeed('abc'), null);
  assert.equal(parseTrackSeed('123abc'), null);
  assert.equal(parseTrackSeed('-42'), null);
});
