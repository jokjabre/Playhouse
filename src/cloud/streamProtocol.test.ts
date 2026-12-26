import assert from 'node:assert/strict';
import test from 'node:test';
import {
  STREAM_DISCOVERY_UDP_PORT,
  STREAM_HTTP_PORT,
  STREAM_PROTOCOL_VERSION,
  STREAM_WS_BRIDGE_PORT,
  encodeWsCommandEnvelope,
  normalizeStreamQualityPreset,
  parseStreamControlMessage,
  parseStreamDiscoveryBeacon,
  parseStreamDriveMessage,
  parseStreamHostInfo,
  parseWsAckEnvelope,
  parseWsCommandEnvelope,
  parseWsEventEnvelope,
  sanitizeStreamDriveMessage,
} from './streamProtocol';
import { parseDirectHostTarget, resolveStreamTarget } from './lanStream';

test('stream protocol default ports and preset normalization match contract', () => {
  assert.equal(STREAM_PROTOCOL_VERSION, 1);
  assert.equal(STREAM_HTTP_PORT, 9480);
  assert.equal(STREAM_DISCOVERY_UDP_PORT, 9481);
  assert.equal(STREAM_WS_BRIDGE_PORT, 9482);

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

test('WebSocket Studio bridge envelopes round-trip and reject malformed inputs', () => {
  const encoded = encodeWsCommandEnvelope('setPaused', [true], 7);
  assert.deepEqual(parseWsCommandEnvelope(encoded), {
    id: 7,
    method: 'setPaused',
    args: [true],
  });
  assert.deepEqual(parseWsCommandEnvelope('{"method":"nextScene"}'), {
    method: 'nextScene',
    args: [],
  });
  assert.equal(parseWsCommandEnvelope('{"method":"","args":[]}'), null);
  assert.equal(parseWsCommandEnvelope('{"method":"nextScene","args":"bad"}'), null);
  assert.equal(parseWsCommandEnvelope('{bad'), null);

  assert.deepEqual(
    parseWsEventEnvelope('{"event":"stateChanged","payload":{"paused":true}}'),
    { event: 'stateChanged', payload: { paused: true } },
  );
  assert.equal(parseWsEventEnvelope('{"event":"ready","payload":[]}'), null);
  assert.equal(parseWsEventEnvelope('{"payload":{}}'), null);

  assert.deepEqual(parseWsAckEnvelope('{"id":7,"ok":true}'), { id: 7, ok: true });
  assert.deepEqual(parseWsAckEnvelope('{"id":"a1","ok":false,"error":"unknown"}'), {
    id: 'a1',
    ok: false,
    error: 'unknown',
  });
  assert.equal(parseWsAckEnvelope('{"ok":true}'), null);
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
});
