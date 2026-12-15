import assert from 'node:assert/strict';
import test from 'node:test';
import {
  loadGodotWebEngine,
  probeGodotWebScript,
  resolveGodotBaseUrl,
  type GodotBridgeWindowLike,
  type GodotEvent,
  type PlayhouseGodotWindowApi,
} from './godotBridge';

function flushAsync(): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, 25));
}

test('resolveGodotBaseUrl normalizes default and custom URLs with trailing slash', () => {
  assert.equal(resolveGodotBaseUrl(), './godot/');
  assert.equal(resolveGodotBaseUrl('./custom-godot'), './custom-godot/');
  assert.equal(resolveGodotBaseUrl('https://cdn.example.com/godot/'), 'https://cdn.example.com/godot/');
  assert.equal(resolveGodotBaseUrl('  https://cdn.example.com/v1  '), 'https://cdn.example.com/v1/');
});

test('probeGodotWebScript rejects 404 and SPA text/html fallbacks, accepts JS response', async () => {
  const fetch404 = (async () =>
    ({
      ok: false,
      status: 404,
      headers: new Headers(),
    }) as Response) as typeof fetch;

  const res404 = await probeGodotWebScript('./godot/', fetch404);
  assert.equal(res404.available, false);
  assert.equal(res404.reason, 'http-404');

  const fetchSpaHtml = (async () =>
    ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'text/html; charset=utf-8' }),
    }) as Response) as typeof fetch;

  const resSpa = await probeGodotWebScript('./godot/', fetchSpaHtml);
  assert.equal(resSpa.available, false);
  assert.equal(resSpa.reason, 'spa-html-fallback');

  const fetchValidJs = (async () =>
    ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'application/javascript; charset=utf-8' }),
    }) as Response) as typeof fetch;

  const resJs = await probeGodotWebScript('./godot/', fetchValidJs);
  assert.equal(resJs.available, true);
  assert.equal(resJs.scriptUrl, './godot/playhouse.js');
});

test('loadGodotWebEngine falls back to GIS mock bridge when playhouse.js is absent and flushes queued commands', async () => {
  const win: GodotBridgeWindowLike = {};
  const events: GodotEvent[] = [];
  const fetch404 = (async () =>
    ({
      ok: false,
      status: 404,
      headers: new Headers(),
    }) as Response) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      baseUrl: './godot/',
      diagnosticsIntervalMs: 0,
      deps: { fetchFn: fetch404, windowObj: win },
    },
  );

  bridge.subscribeEvents((ev) => events.push(ev));

  // Queue commands before ready arrives
  bridge.loadPreset(JSON.stringify({ id: 'preset-sunset', name: 'Sunset Canyon', lightingMode: 'sunset' }));
  bridge.setCameraMode('chase');
  bridge.setPaused(true);
  bridge.setSirenMode('continuous', true);
  bridge.setSimSpeed(1.1);
  bridge.setMuted(true);
  bridge.shuffleTrack();

  assert.equal(bridge.isReady, false);
  assert.equal(bridge.getQueuedCommandCount(), 7);

  await flushAsync();

  assert.equal(bridge.mode, 'mock');
  assert.equal(bridge.isReady, true);
  assert.equal(bridge.getQueuedCommandCount(), 0);
  assert.equal(bridge.fallbackReason, 'http-404');

  const mockState = bridge.getMockState();
  assert.ok(mockState);
  assert.equal(mockState.activePresetId, 'preset-sunset');
  assert.equal(mockState.activePresetName, 'Sunset Canyon');
  assert.equal(mockState.cameraMode, 'chase');
  assert.equal(mockState.paused, true);
  assert.equal(mockState.sirenMode, 'continuous');
  assert.equal(mockState.emergencyLightsEnabled, true);
  assert.equal(mockState.simSpeed, 1.1);
  assert.equal(mockState.muted, true);
  assert.equal(mockState.trackShuffleCount, 1);

  assert.ok(events.some((e) => e.type === 'ready' && e.payload.engine === 'mock'));
  assert.ok(
    events.some(
      (e) =>
        e.type === 'diagnostics' &&
        e.payload.fps === 60 &&
        e.payload.canvasWidth === 1280 &&
        e.payload.canvasHeight === 720,
    ),
  );

  bridge.dispose();
  assert.equal(bridge.mode, 'disposed');
  assert.equal(bridge.isReady, false);
  assert.equal(bridge.getMockState(), null);
});

test('loadGodotWebEngine boots real Godot Engine when playhouse.js is available and dispatches contract methods', async () => {
  const calls: Array<{ method: string; args: unknown[] }> = [];
  const win: GodotBridgeWindowLike = {};
  let quitCalled = false;

  const fakeApi: PlayhouseGodotWindowApi = {
    loadPreset: (json) => calls.push({ method: 'loadPreset', args: [json] }),
    setPaused: (p) => calls.push({ method: 'setPaused', args: [p] }),
    nextShow: () => calls.push({ method: 'nextShow', args: [] }),
    shuffleTrack: () => calls.push({ method: 'shuffleTrack', args: [] }),
    setCameraMode: (m) => calls.push({ method: 'setCameraMode', args: [m] }),
    setCustomCamera: (r) => calls.push({ method: 'setCustomCamera', args: [r] }),
    setLightingMode: (m) => calls.push({ method: 'setLightingMode', args: [m] }),
    setSirenMode: (m, l) => calls.push({ method: 'setSirenMode', args: [m, l] }),
    pulseSiren: () => calls.push({ method: 'pulseSiren', args: [] }),
    setSimSpeed: (s) => calls.push({ method: 'setSimSpeed', args: [s] }),
    setMuted: (m) => calls.push({ method: 'setMuted', args: [m] }),
    setEmbeddedMode: (e) => calls.push({ method: 'setEmbeddedMode', args: [e] }),
  };

  class FakeGodotEngine {
    async startGame() {
      win.PlayhouseGodot = fakeApi;
      win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ engine: 'godot', version: '4.4.1' }));
    }
    requestQuit() {
      quitCalled = true;
    }
  }

  const fetchJs = (async () =>
    ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'text/javascript' }),
    }) as Response) as typeof fetch;

  let loadedScriptUrl = '';
  const events: GodotEvent[] = [];

  const bridge = loadGodotWebEngine(
    { width: 1920, height: 1080 },
    {
      baseUrl: 'https://assets.example.com/godot',
      embeddedMode: true,
      deps: {
        fetchFn: fetchJs,
        windowObj: win,
        loadScript: async (src) => {
          loadedScriptUrl = src;
          win.Engine = FakeGodotEngine;
        },
      },
    },
  );

  bridge.subscribeEvents((e) => events.push(e));
  bridge.setLightingMode('night');
  bridge.pulseSiren();

  await flushAsync();

  assert.equal(loadedScriptUrl, 'https://assets.example.com/godot/playhouse.js');
  assert.equal(bridge.mode, 'godot');
  assert.equal(bridge.isReady, true);
  assert.equal(bridge.getMockState(), null);

  // Embedded mode is sent automatically on ready, followed by queued commands
  assert.deepEqual(
    calls.map((c) => c.method),
    ['setEmbeddedMode', 'setLightingMode', 'pulseSiren'],
  );
  assert.deepEqual(calls[0].args, [true]);
  assert.deepEqual(calls[1].args, ['night']);

  // Direct post-ready calls execute immediately
  bridge.nextShow();
  assert.equal(calls[calls.length - 1].method, 'nextShow');

  // Inbound Godot -> React events parse JSON payloads cleanly
  win.onPlayhouseGodotEvent?.(
    'diagnostics',
    JSON.stringify({ fps: 59, drawCalls: 42, triangles: 88000, canvasWidth: 1920, canvasHeight: 1080 }),
  );
  win.onPlayhouseGodotEvent?.(
    'roundFinished',
    JSON.stringify({ presetId: 'p1', presetName: 'Sky Loop', elapsedSec: 24.5 }),
  );

  assert.ok(events.some((e) => e.type === 'ready' && e.payload.version === '4.4.1'));
  assert.ok(events.some((e) => e.type === 'diagnostics' && e.payload.drawCalls === 42));
  assert.ok(events.some((e) => e.type === 'roundFinished' && e.payload.presetId === 'p1'));

  bridge.dispose();
  assert.equal(quitCalled, true);
  assert.equal(win.onPlayhouseGodotEvent, undefined);
});
