import assert from 'node:assert/strict';
import test from 'node:test';
import {
  STREAM_DISCOVERY_UDP_PORT,
  STREAM_HTTP_PORT,
  STREAM_PROTOCOL_VERSION,
  normalizeStreamQualityPreset,
  getDefaultStreamPresetForViewport,
  isMixedContentHttpTarget,
  parseFirestoreStreamAnswer,
  parseFirestoreStreamHost,
  parseStreamControlMessage,
  parseStreamDiscoveryBeacon,
  parseStreamDriveMessage,
  parseStreamHostInfo,
  sanitizeStreamDriveMessage,
} from './streamProtocol';
import { parseDirectHostTarget, resolveStreamTarget } from './lanStream';

test('stream protocol default ports and preset normalization match contract', () => {
  assert.equal(STREAM_PROTOCOL_VERSION, 1);
  assert.equal(STREAM_HTTP_PORT, 9480);
  assert.equal(STREAM_DISCOVERY_UDP_PORT, 9481);

  assert.equal(normalizeStreamQualityPreset('1080p60'), '1080p60');
  assert.equal(normalizeStreamQualityPreset(' 720P60 '), '720p60');
  assert.equal(normalizeStreamQualityPreset('auto'), 'auto');
  assert.equal(normalizeStreamQualityPreset('4k120'), null);
  assert.equal(normalizeStreamQualityPreset(42), null);
});

test('parseStreamDiscoveryBeacon validates fields, applies fallbackIp, and ignores malformed input', () => {
  const valid = JSON.stringify({
    type: 'playhouse-host',
    ver: 1,
    hostId: 'ph-abc123',
    name: 'Living Room PC',
    ip: '',
    httpPort: 9480,
    wsPort: 9482,
    res: '1920x1080',
    fps: 60,
    busy: false,
    encoder: 'h264_nvenc',
    preset: '1080p60',
    extraFutureField: 'ignored-ok',
  });
  const beacon = parseStreamDiscoveryBeacon(valid, '192.168.0.11');
  assert.deepEqual(beacon, {
    type: 'playhouse-host',
    ver: 1,
    hostId: 'ph-abc123',
    name: 'Living Room PC',
    ip: '192.168.0.11',
    httpPort: 9480,
    wsPort: 9482,
    res: '1920x1080',
    fps: 60,
    busy: false,
    encoder: 'h264_nvenc',
    preset: '1080p60',
  });

  assert.equal(parseStreamDiscoveryBeacon('{bad json'), null);
  assert.equal(parseStreamDiscoveryBeacon('[]'), null);
  assert.equal(parseStreamDiscoveryBeacon(JSON.stringify({ type: 'other-service', ver: 1, hostId: 'x', name: 'y', ip: '1.2.3.4' })), null);
  assert.equal(parseStreamDiscoveryBeacon(JSON.stringify({ ver: 0, hostId: 'x', name: 'y', ip: '1.2.3.4' })), null);
  assert.equal(parseStreamDiscoveryBeacon(JSON.stringify({ ver: 1, hostId: '', name: 'y', ip: '1.2.3.4' })), null);
  assert.equal(parseStreamDiscoveryBeacon(JSON.stringify({ ver: 1, hostId: 'x', name: 'y', ip: '1.2.3.4', httpPort: 99999 })), null);
});

test('parseStreamHostInfo handles valid info payloads and rejects invalid roots', () => {
  const info = parseStreamHostInfo({
    ver: 1,
    hostId: 'ph-1',
    name: 'PC Host',
    lanIps: ['192.168.0.11', ''],
    httpPort: 9480,
    wsPort: 9482,
    busy: true,
    encoder: 'h264_nvenc',
    preset: '720p60',
    width: 1280,
    height: 720,
    fps: 60,
    presets: ['1080p60', '720p60', 'invalid'],
  });
  assert.ok(info);
  assert.deepEqual(info.lanIps, ['192.168.0.11']);
  assert.equal(info.busy, true);
  assert.equal(info.res, '1280x720');
  assert.deepEqual(info.presets, ['1080p60', '720p60']);
  assert.equal(parseStreamHostInfo('null'), null);
  assert.equal(parseStreamHostInfo({ ver: 1 }), null);
});

test('DataChannel control and drive parsers enforce schema and clamp bounds', () => {
  assert.deepEqual(parseStreamControlMessage('{"action":"pause"}'), { action: 'pause' });
  assert.deepEqual(parseStreamControlMessage('{"action":"next"}'), { action: 'next' });
  assert.deepEqual(parseStreamControlMessage('{"action":"shuffle"}'), { action: 'shuffle' });
  assert.deepEqual(parseStreamControlMessage('{"action":"preset","preset":"720p60"}'), {
    action: 'preset',
    preset: '720p60',
  });
  assert.equal(parseStreamControlMessage('{"action":"preset","preset":"bogus"}'), null);
  assert.equal(parseStreamControlMessage('{"action":"destroy"}'), null);
  assert.equal(parseStreamControlMessage('{not-json'), null);

  assert.deepEqual(
    parseStreamDriveMessage('{"steer":2.5,"throttle":1.8,"brake":true,"airPitch":-4.0}'),
    { steer: 1, throttle: 1, brake: true, airPitch: -1 },
  );
  assert.deepEqual(
    parseStreamDriveMessage('{"steer":-0.25,"throttle":-1,"brake":0.9,"airPitch":0.3}'),
    { steer: -0.25, throttle: 0, brake: true, airPitch: 0.3 },
  );
  assert.deepEqual(
    sanitizeStreamDriveMessage({ steer: Number.NaN, throttle: 2, brake: false, airPitch: Number.POSITIVE_INFINITY }),
    { steer: 0, throttle: 1, brake: false, airPitch: 0 },
  );
  assert.equal(parseStreamDriveMessage('{"steer":"left"}'), null);
  assert.equal(parseStreamDriveMessage('null'), null);
});

test('parseDirectHostTarget and resolveStreamTarget route native HTTP hosts vs room codes', () => {
  assert.equal(parseDirectHostTarget('192.168.0.11'), 'http://192.168.0.11:9480');
  assert.equal(parseDirectHostTarget('192.168.0.11:9500'), 'http://192.168.0.11:9500');
  assert.equal(parseDirectHostTarget('http://10.0.0.5:9480/'), 'http://10.0.0.5:9480');
  assert.equal(parseDirectHostTarget('https://host.example.com'), 'https://host.example.com');
  assert.equal(parseDirectHostTarget('localhost:9480'), 'http://localhost:9480');
  assert.equal(parseDirectHostTarget('K7M4'), null);
  assert.equal(parseDirectHostTarget(''), null);

  assert.deepEqual(resolveStreamTarget('K7M4'), {
    kind: 'room-code',
    value: 'K7M4',
    roomCode: 'K7M4',
  });
  assert.deepEqual(resolveStreamTarget('192.168.0.11'), {
    kind: 'direct-http',
    value: 'http://192.168.0.11:9480',
    hostUrl: 'http://192.168.0.11:9480',
  });
  assert.deepEqual(resolveStreamTarget('K7M4', 'http://192.168.0.22:9480'), {
    kind: 'direct-http',
    value: 'http://192.168.0.22:9480',
    hostUrl: 'http://192.168.0.22:9480',
  });
  assert.equal(resolveStreamTarget('   '), null);
  assert.deepEqual(resolveStreamTarget('K7M-9P2'), {
    kind: 'room-code',
    value: 'K7M9P2',
    roomCode: 'K7M9P2',
  });
});

test('Firestore stream signaling parsers and mixed-content helper', () => {
  const host = parseFirestoreStreamHost({
    active: true,
    hostId: 'ph-pc-1',
    name: 'Living Room PC',
    encoder: 'h264_nvenc',
    preset: '1080p60',
    width: 1920,
    height: 1080,
    fps: 60,
    busy: false,
    httpPort: 9480,
    updatedAt: 1735300000000,
  });
  assert.ok(host);
  assert.equal(host.active, true);
  assert.equal(host.name, 'Living Room PC');
  assert.equal(host.width, 1920);
  assert.equal(parseFirestoreStreamHost(null), null);

  const okAnswer = parseFirestoreStreamAnswer({
    offerId: 'off-1',
    ok: true,
    sessionToken: 'tok-abc',
    type: 'answer',
    sdp: 'v=0\r\n',
    preset: '720p60',
    busy: false,
    canReplace: true,
    error: '',
    hostIce: [
      { candidate: 'candidate:1 1 UDP 123 192.168.0.11 9484 typ host', sdpMid: '0', sdpMLineIndex: 0 },
      { candidate: '' },
    ],
    answeredAt: 1735300001000,
  });
  assert.ok(okAnswer);
  assert.equal(okAnswer.offerId, 'off-1');
  assert.equal(okAnswer.ok, true);
  assert.equal(okAnswer.preset, '720p60');
  assert.equal(okAnswer.hostIce.length, 1);

  const busyAnswer = parseFirestoreStreamAnswer({
    offerId: 'off-2',
    ok: false,
    busy: true,
    error: 'busy',
  });
  assert.ok(busyAnswer);
  assert.equal(busyAnswer.busy, true);
  assert.equal(busyAnswer.ok, false);
  assert.equal(parseFirestoreStreamAnswer({ ok: true }), null);

  assert.equal(isMixedContentHttpTarget('http://192.168.0.11:9480', 'https:'), true);
  assert.equal(isMixedContentHttpTarget('http://localhost:9480', 'https:'), false);
  assert.equal(isMixedContentHttpTarget('http://127.0.0.1:9480', 'https:'), false);
  assert.equal(isMixedContentHttpTarget('https://host.example.com', 'https:'), false);
  assert.equal(isMixedContentHttpTarget('http://192.168.0.11:9480', 'http:'), false);

  assert.equal(getDefaultStreamPresetForViewport(1024, 600, 1), '720p60');
  assert.equal(getDefaultStreamPresetForViewport(1280, 720, 1), '720p60');
  assert.equal(getDefaultStreamPresetForViewport(1920, 1080, 1), '1080p60');
  assert.equal(getDefaultStreamPresetForViewport(800, 480, 2), '1080p60');
  assert.equal(getDefaultStreamPresetForViewport(Number.NaN, 0), '1080p60');
});
