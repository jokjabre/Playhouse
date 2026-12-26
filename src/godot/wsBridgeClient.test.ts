import assert from 'node:assert/strict';
import test from 'node:test';
import type { GodotEvent } from './godotBridge';
import {
  createWsGodotBridgeClient,
  parseWsHostUrl,
  type WebSocketLike,
} from './wsBridgeClient';

class FakeWebSocket implements WebSocketLike {
  readyState = 0;
  sent: string[] = [];
  closed = false;
  onopen: ((ev: unknown) => void) | null = null;
  onmessage: ((ev: { data: unknown }) => void) | null = null;
  onerror: ((ev: unknown) => void) | null = null;
  onclose: ((ev: unknown) => void) | null = null;

  constructor(public readonly url: string) {}

  send(data: string): void {
    this.sent.push(data);
  }

  close(): void {
    this.closed = true;
    this.readyState = 3;
  }

  emitOpen(): void {
    this.readyState = 1;
    this.onopen?.({});
  }

  emitMessage(data: unknown): void {
    this.onmessage?.({ data });
  }

  emitClose(): void {
    this.readyState = 3;
    this.onclose?.({});
  }
}

test('parseWsHostUrl accepts valid ws/wss URLs and rejects invalid inputs', () => {
  assert.equal(parseWsHostUrl('?host=ws://192.168.0.11:9482'), 'ws://192.168.0.11:9482/');
  assert.equal(parseWsHostUrl('?foo=1&host=wss://pc.local:9482/studio'), 'wss://pc.local:9482/studio');
  assert.equal(parseWsHostUrl('?host=http://192.168.0.11:9480'), null);
  assert.equal(parseWsHostUrl('?host=not-a-url'), null);
  assert.equal(parseWsHostUrl(''), null);
  assert.equal(parseWsHostUrl('?remote=ABC123'), null);
});

test('createWsGodotBridgeClient queues commands pre-ready, flushes on ready, handles malformed JSON, and forwards events', () => {
  const sockets: FakeWebSocket[] = [];
  const events: GodotEvent[] = [];

  const client = createWsGodotBridgeClient('ws://127.0.0.1:9482', {
    embeddedMode: true,
    reconnectBaseMs: 5000,
    createWebSocket: (url) => {
      const ws = new FakeWebSocket(url);
      sockets.push(ws);
      return ws;
    },
  });

  client.subscribeEvents((ev) => events.push(ev));

  // Pre-ready commands queue FIFO; live pointer/drive inputs skip before ready
  client.setPaused(true);
  client.setLightingMode('night');
  client.setDriveInput(0.5, 1.0, false, 0.0);
  assert.equal(client.isReady, false);
  assert.equal(client.getQueuedCommandCount(), 2);

  const ws = sockets[0];
  assert.ok(ws);
  ws.emitOpen();

  // Malformed JSON and ack envelopes must not break the session
  ws.emitMessage('{not-valid-json');
  ws.emitMessage(JSON.stringify({ id: 99, ok: true }));
  ws.emitMessage(JSON.stringify({ event: 'unknownEvent', payload: {} }));
  assert.equal(client.isReady, false);

  // Receiving ready promotes bridge, sends setEmbeddedMode(true), and flushes FIFO queue
  ws.emitMessage(
    JSON.stringify({
      event: 'ready',
      payload: { version: '5.0.0', renderer: 'vulkan', activeSceneId: 's1' },
    }),
  );

  assert.equal(client.isReady, true);
  assert.equal(client.mode, 'godot');
  assert.equal(client.getQueuedCommandCount(), 0);

  const sentParsed = ws.sent.map((raw) => JSON.parse(raw) as { id: number; method: string; args: unknown[] });
  assert.deepEqual(
    sentParsed.map((c) => ({ method: c.method, args: c.args })),
    [
      { method: 'setEmbeddedMode', args: [true] },
      { method: 'setPaused', args: [true] },
      { method: 'setLightingMode', args: ['night'] },
    ],
  );

  // Post-ready commands send immediately, including clamped drive input
  client.setDriveInput(-2.0, 1.5, true, 3.0);
  client.nextScene();
  const extra = ws.sent.slice(3).map((raw) => JSON.parse(raw) as { method: string; args: unknown[] });
  assert.deepEqual(
    extra.map((c) => ({ method: c.method, args: c.args })),
    [
      { method: 'setDriveInput', args: [-1, 1, true, 1] },
      { method: 'nextScene', args: [] },
    ],
  );

  // Inbound stateChanged event forwards cleanly
  ws.emitMessage(
    JSON.stringify({
      event: 'stateChanged',
      payload: { activeSceneId: 's2', paused: false, qualityMode: 'ultra' },
    }),
  );
  assert.equal(events.length, 2);
  assert.equal(events[0].type, 'ready');
  assert.equal(events[1].type, 'stateChanged');
  if (events[1].type === 'stateChanged') {
    assert.equal(events[1].payload.activeSceneId, 's2');
    assert.equal(events[1].payload.qualityMode, 'ultra');
  }

  client.dispose();
  assert.equal(ws.closed, true);
  assert.equal(client.mode, 'disposed');
});
