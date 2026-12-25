import assert from 'node:assert/strict';
import test from 'node:test';
import { gzipSync } from 'node:zlib';
import {
  loadGodotWebEngine,
  prefetchChunkedGzipWasm,
  prefetchStaticGzipWasm,
  probeGodotWebScript,
  resolveGodotBaseUrl,
  type GodotBridgeWindowLike,
  type GodotEvent,
  type GodotLoadProgress,
  type GodotRuntimeModule,
  type PlayhouseGodotWindowApi,
} from './godotBridge';
import {
  buildImmediateStructuralKey,
  buildPhysicsKey,
  buildSceneComboKey,
  buildSliderStructuralKey,
  extractSceneComboPatch,
} from './useGodotBridgeSync';
import { BUILTIN_SCENES, cloneScene, resolveScene } from '../storage';

function flushAsync(): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, 25));
}

function createNoopApi(): PlayhouseGodotWindowApi {
  return {
    loadScene: () => {},
    setPaused: () => {},
    nextScene: () => {},
    shuffleTrack: () => {},
    setCameraMode: () => {},
    setCustomCamera: () => {},
    setLightingMode: () => {},
    setSirenMode: () => {},
    pulseSiren: () => {},
    setSimSpeed: () => {},
    setSoundPack: () => {},
    loadWavClip: () => {},
    setQualityMode: () => {},
    setMuted: () => {},
    setEmbeddedMode: () => {},
  };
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

test('loadGodotWebEngine enters error mode when playhouse.js is unavailable', async () => {
  const win: GodotBridgeWindowLike = {};
  const progressEvents: GodotLoadProgress[] = [];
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
      onProgress: (p) => progressEvents.push(p),
      deps: { fetchFn: fetch404, windowObj: win },
    },
  );

  bridge.setCameraMode('chase');
  assert.equal(bridge.isReady, false);
  assert.equal(bridge.getQueuedCommandCount(), 1);

  await flushAsync();

  assert.equal(bridge.mode, 'error');
  assert.equal(bridge.isReady, false);
  assert.match(bridge.errorMessage ?? '', /http-404/);
  assert.equal(progressEvents[progressEvents.length - 1]?.phase, 'error');

  bridge.dispose();
  assert.equal(bridge.mode, 'disposed');
  assert.equal(bridge.getQueuedCommandCount(), 0);
});

test('loadGodotWebEngine boots real Godot Engine when playhouse.js is available and dispatches contract methods', async () => {
  const calls: Array<{ method: string; args: unknown[] }> = [];
  const win: GodotBridgeWindowLike = {};
  let quitCalled = false;

  const fakeApi: PlayhouseGodotWindowApi = {
    loadScene: (json) => calls.push({ method: 'loadScene', args: [json] }),
    setPaused: (p) => calls.push({ method: 'setPaused', args: [p] }),
    nextScene: () => calls.push({ method: 'nextScene', args: [] }),
    shuffleTrack: () => calls.push({ method: 'shuffleTrack', args: [] }),
    setCameraMode: (m) => calls.push({ method: 'setCameraMode', args: [m] }),
    setCustomCamera: (r) => calls.push({ method: 'setCustomCamera', args: [r] }),
    setLightingMode: (m) => calls.push({ method: 'setLightingMode', args: [m] }),
    setSirenMode: (m, l) => calls.push({ method: 'setSirenMode', args: [m, l] }),
    pulseSiren: () => calls.push({ method: 'pulseSiren', args: [] }),
    setSimSpeed: (s) => calls.push({ method: 'setSimSpeed', args: [s] }),
    setSoundPack: (p) => calls.push({ method: 'setSoundPack', args: [p] }),
    loadWavClip: (p, k, b) => calls.push({ method: 'loadWavClip', args: [p, k, b] }),
    setQualityMode: (q) => calls.push({ method: 'setQualityMode', args: [q] }),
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
  assert.equal(bridge.errorMessage, null);

  // Embedded mode is sent automatically on ready, followed by queued commands
  assert.deepEqual(
    calls.map((c) => c.method),
    ['setEmbeddedMode', 'setLightingMode', 'pulseSiren'],
  );
  assert.deepEqual(calls[0].args, [true]);
  assert.deepEqual(calls[1].args, ['night']);

  // Direct post-ready calls execute immediately
  bridge.setSoundPack('real-cars');
  assert.equal(calls[calls.length - 1].method, 'setSoundPack');
  assert.deepEqual(calls[calls.length - 1].args, ['real-cars']);

  bridge.setQualityMode('tv-low');
  assert.equal(calls[calls.length - 1].method, 'setQualityMode');
  assert.deepEqual(calls[calls.length - 1].args, ['tv-low']);

  bridge.nextScene();
  assert.equal(calls[calls.length - 1].method, 'nextScene');

  // Inbound Godot -> React events parse JSON payloads cleanly
  win.onPlayhouseGodotEvent?.(
    'diagnostics',
    JSON.stringify({
      fps: 59,
      drawCalls: 42,
      triangles: 88000,
      canvasWidth: 1920,
      canvasHeight: 1080,
      simMs: 1.42,
      visMs: 0.55,
      substeps: 2,
      gpuTier: 'ultra',
      cpuBudget: 'web-light',
    }),
  );
  win.onPlayhouseGodotEvent?.(
    'roundFinished',
    JSON.stringify({ sceneId: 's1', sceneName: 'Sky Loop', elapsedSec: 24.5 }),
  );

  assert.ok(events.some((e) => e.type === 'ready' && e.payload.version === '4.4.1'));
  assert.ok(
    events.some(
      (e) =>
        e.type === 'diagnostics' &&
        e.payload.drawCalls === 42 &&
        e.payload.simMs === 1.42 &&
        e.payload.visMs === 0.55 &&
        e.payload.substeps === 2 &&
        e.payload.gpuTier === 'ultra' &&
        e.payload.cpuBudget === 'web-light',
    ),
  );
  assert.ok(events.some((e) => e.type === 'roundFinished' && e.payload.sceneId === 's1'));

  bridge.dispose();
  assert.equal(quitCalled, true);
  assert.equal(win.onPlayhouseGodotEvent, undefined);
});

test('loadGodotWebEngine defaults to ./godot/ when baseUrl is omitted', async () => {
  const probedUrls: string[] = [];
  const win: GodotBridgeWindowLike = {};
  let loadedScriptUrl = '';
  let engineExecutable = '';
  const fakeApi = createNoopApi();

  class FakeGodotEngine {
    async startGame(overrides?: Record<string, unknown>) {
      engineExecutable = String(overrides?.executable ?? '');
      win.PlayhouseGodot = fakeApi;
      win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ engine: 'godot', version: '4.4.1' }));
    }
  }

  const fetchLocal = (async (input: RequestInfo | URL) => {
    probedUrls.push(String(input));
    return {
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'application/javascript; charset=utf-8' }),
    } as Response;
  }) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      deps: {
        fetchFn: fetchLocal,
        windowObj: win,
        loadScript: async (src) => {
          loadedScriptUrl = src;
          win.Engine = FakeGodotEngine;
        },
      },
    },
  );

  await flushAsync();

  assert.deepEqual(probedUrls, ['./godot/playhouse.js']);
  assert.equal(loadedScriptUrl, './godot/playhouse.js');
  assert.equal(engineExecutable, './godot/playhouse');
  assert.equal(bridge.baseUrl, './godot/');
  assert.equal(bridge.mode, 'godot');
  assert.equal(bridge.isReady, true);
  bridge.dispose();
});

test('loadGodotWebEngine mounts playhouse.pck into a clean virtual MEMFS path when Engine exposes init/preloadFile/start', async () => {
  const win: GodotBridgeWindowLike = {};
  let initPath = '';
  let preloadArgs: [string, string | undefined] | null = null;
  let startArgs: unknown = null;
  const fakeApi = createNoopApi();

  class FullGodotEngine {
    async init(basePath?: string) {
      initPath = String(basePath ?? '');
    }
    async preloadFile(file: string, path?: string) {
      preloadArgs = [file, path];
    }
    async start(overrides?: Record<string, unknown>) {
      startArgs = overrides?.args ?? null;
      win.PlayhouseGodot = fakeApi;
      win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ engine: 'godot', version: '4.4.1' }));
    }
    async startGame() {
      throw new Error('startGame should not be called when init/preloadFile/start are available');
    }
  }

  const fetchedUrls: string[] = [];
  const fetchOk = (async (input: RequestInfo | URL) => {
    fetchedUrls.push(String(input));
    return {
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'text/javascript' }),
    } as Response;
  }) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      deps: {
        fetchFn: fetchOk,
        windowObj: win,
        enableChunkedWasm: false,
        loadScript: async () => {
          win.Engine = FullGodotEngine;
        },
      },
    },
  );

  await flushAsync();

  assert.equal(initPath, './godot/playhouse');
  assert.deepEqual(preloadArgs, ['./godot/playhouse.pck', 'playhouse.pck']);
  assert.deepEqual(startArgs, ['--main-pack', 'playhouse.pck']);
  assert.equal(
    fetchedUrls.some((url) => url.includes('.chunks.json')),
    false,
    'Production boot should never probe .chunks.json',
  );
  assert.equal(bridge.mode, 'godot');
  assert.equal(bridge.isReady, true);
  bridge.dispose();
});

test('prefetchChunkedGzipWasm reassembles and decompresses chunked gzip payloads into an application/wasm Response', async () => {
  const payload = new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00, 0xde, 0xad, 0xbe, 0xef]);
  const gzipped = new Uint8Array(gzipSync(payload));
  const requestedUrls: string[] = [];

  const mockFetch = (async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = String(input);
    requestedUrls.push(`${init?.method ?? 'GET'} ${url}`);
    if (url === './godot/playhouse.wasm.chunks.json') {
      return new Response(
        JSON.stringify({
          file: 'playhouse.wasm.gz',
          totalBytes: gzipped.byteLength,
          uncompressedBytes: payload.byteLength,
          chunkSize: 1048576,
          chunks: 1,
        }),
        {
          status: 200,
          headers: { 'content-type': 'application/json; charset=utf-8' },
        },
      );
    }
    const parsed = new URL(url, 'http://localhost');
    const chunkIdx = Number(parsed.searchParams.get('chunk') ?? '0');
    const chunkSize = Number(parsed.searchParams.get('size') ?? String(gzipped.byteLength));
    const start = chunkIdx * chunkSize;
    const slice = gzipped.subarray(start, Math.min(gzipped.byteLength, start + chunkSize));
    return new Response(slice, {
      status: 200,
      headers: { 'content-type': 'application/octet-stream' },
    });
  }) as typeof fetch;

  const progressUpdates: Array<[number, number]> = [];
  const res = await prefetchChunkedGzipWasm('./godot/playhouse.wasm', mockFetch, (loaded, total) => {
    progressUpdates.push([loaded, total]);
  });

  assert.ok(res);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'application/wasm');
  const roundTripped = new Uint8Array(await res.arrayBuffer());
  assert.deepEqual(roundTripped, payload);
  assert.equal(progressUpdates.length, 1);
  assert.deepEqual(progressUpdates[0], [gzipped.byteLength, gzipped.byteLength]);
  assert.equal(requestedUrls[0], 'GET ./godot/playhouse.wasm.chunks.json');
  assert.match(requestedUrls[1], /^GET \.\/godot\/playhouse\.wasm\.gz\?chunk=0&size=/);
});

test('loadGodotWebEngine boots prefetched chunked WASM via win.Godot without mutating globalThis.fetch', async () => {
  // Minimal valid empty WebAssembly module (magic + version 1)
  const minimalWasm = new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]);
  const gzippedWasm = new Uint8Array(gzipSync(minimalWasm));
  const packBytes = new Uint8Array([0x47, 0x44, 0x50, 0x43]);
  const win: GodotBridgeWindowLike = {};
  const fakeApi = createNoopApi();
  let copiedPackPath = '';
  let copiedPackSize = 0;
  let mainArgs: string[] = [];
  let instantiatedInstance: WebAssembly.Instance | null = null;
  let initCalled = false;

  class RealLikeGodotEngine {
    rtenv: GodotRuntimeModule | null = null;
    config = {
      persistentPaths: ['/userfs'],
      getModuleConfig: (loadPath: string) => ({ thisProgram: loadPath }),
      getGodotConfig: () => ({ canvasResizePolicy: 0 }),
    };
    async init() {
      initCalled = true;
    }
    async preloadFile() {}
    async start() {}
    async startGame() {}
  }

  const mockFetch = (async (input: RequestInfo | URL) => {
    const url = String(input);
    if (url === './godot/playhouse.js') {
      return new Response('', {
        status: 200,
        headers: { 'content-type': 'application/javascript' },
      });
    }
    if (url === './godot/playhouse.wasm.chunks.json') {
      return new Response(
        JSON.stringify({
          file: 'playhouse.wasm.gz',
          totalBytes: gzippedWasm.byteLength,
          uncompressedBytes: minimalWasm.byteLength,
          chunkSize: 1048576,
          chunks: 1,
        }),
        { status: 200, headers: { 'content-type': 'application/json' } },
      );
    }
    if (url.startsWith('./godot/playhouse.wasm.gz?chunk=0')) {
      return new Response(gzippedWasm, {
        status: 200,
        headers: { 'content-type': 'application/octet-stream' },
      });
    }
    if (url === './godot/playhouse.pck') {
      return new Response(packBytes, {
        status: 200,
        headers: { 'content-type': 'application/octet-stream' },
      });
    }
    return new Response('not found', { status: 404 });
  }) as typeof fetch;

  // Simulate AI Studio iframe wrapper's getter-only globalThis.fetch
  const origDesc = Object.getOwnPropertyDescriptor(globalThis, 'fetch');
  Object.defineProperty(globalThis, 'fetch', {
    configurable: true,
    get() {
      return mockFetch;
    },
  });

  try {
    const bridge = loadGodotWebEngine(
      { width: 1280, height: 720 },
      {
        deps: {
          windowObj: win,
          enableChunkedWasm: true,
          loadScript: async () => {
            win.Engine = RealLikeGodotEngine;
            win.Godot = async (moduleConfig) => {
              const instantiateWasm = moduleConfig.instantiateWasm as (
                imports: WebAssembly.Imports,
                onSuccess: (inst: WebAssembly.Instance, mod: WebAssembly.Module) => void,
              ) => Record<string, unknown>;
              await new Promise<void>((resolve) => {
                instantiateWasm({}, (inst) => {
                  instantiatedInstance = inst;
                  resolve();
                });
              });
              return {
                initFS: async () => {},
                initConfig: () => {},
                copyToFS: (path, buf) => {
                  copiedPackPath = path;
                  copiedPackSize = buf instanceof ArrayBuffer ? buf.byteLength : buf.byteLength;
                },
                callMain: (args) => {
                  mainArgs = args;
                  win.PlayhouseGodot = fakeApi;
                  win.onPlayhouseGodotEvent?.(
                    'ready',
                    JSON.stringify({ engine: 'godot', version: '4.4.1' }),
                  );
                },
              };
            };
          },
        },
      },
    );

    await flushAsync();

    assert.equal(initCalled, false);
    assert.ok(instantiatedInstance);
    assert.equal(copiedPackPath, 'playhouse.pck');
    assert.equal(copiedPackSize, packBytes.byteLength);
    assert.deepEqual(mainArgs, ['--main-pack', 'playhouse.pck']);
    assert.equal(bridge.mode, 'godot');
    assert.equal(bridge.isReady, true);
    assert.equal(bridge.errorMessage, null);
    bridge.dispose();
  } finally {
    if (origDesc) {
      Object.defineProperty(globalThis, 'fetch', origDesc);
    }
  }
});

test('setDriveMode queues before ready and setDriveInput clamps and dispatches live when ready', async () => {
  const win: GodotBridgeWindowLike = {};
  const calls: Array<{ method: string; args: unknown[] }> = [];
  const fakeApi: PlayhouseGodotWindowApi = {
    ...createNoopApi(),
    setDriveMode: (mode: string) => calls.push({ method: 'setDriveMode', args: [mode] }),
    setDriveInput: (steer: number, throttle: number, brake: boolean, airPitch: number) =>
      calls.push({ method: 'setDriveInput', args: [steer, throttle, brake, airPitch] }),
  };

  class FakeGodotEngine {
    async startGame() {
      win.PlayhouseGodot = fakeApi;
      win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ engine: 'godot', version: '4.4.1' }));
    }
  }

  const fetchOk = (async () =>
    ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'application/javascript' }),
    }) as Response) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      deps: {
        fetchFn: fetchOk,
        windowObj: win,
        loadScript: async () => {
          win.Engine = FakeGodotEngine;
        },
      },
    },
  );

  // Queue drive mode before ready; stale frame input before ready is ignored
  bridge.setDriveMode('expert');
  bridge.setDriveInput(-1, 1, false, 1);

  await flushAsync();

  assert.deepEqual(calls, [{ method: 'setDriveMode', args: ['expert'] }]);

  bridge.setDriveInput(-2.5, 1.8, true, -3.0);
  assert.deepEqual(calls[1], { method: 'setDriveInput', args: [-1, 1, true, -1] });
  bridge.dispose();
});

test('live studio bridge commands (physics, variety, garage showroom, nudgePack, cameraPointer) queue and dispatch cleanly', async () => {
  const win: GodotBridgeWindowLike = {};
  const calls: Array<{ method: string; args: unknown[] }> = [];
  const events: GodotEvent[] = [];
  const fakeApi: PlayhouseGodotWindowApi = {
    ...createNoopApi(),
    setPhysicsConfig: (json: string) => calls.push({ method: 'setPhysicsConfig', args: [json] }),
    setAutoVariety: (enabled: boolean) => calls.push({ method: 'setAutoVariety', args: [enabled] }),
    enterGarage: (carJson: string, viewJson?: string) =>
      calls.push({
        method: 'enterGarage',
        args: viewJson !== undefined ? [carJson, viewJson] : [carJson],
      }),
    updateGarageCar: (carJson: string) => calls.push({ method: 'updateGarageCar', args: [carJson] }),
    setGarageView: (viewJson: string) => calls.push({ method: 'setGarageView', args: [viewJson] }),
    pulseGarageSiren: (sirenKind?: string) =>
      calls.push({
        method: 'pulseGarageSiren',
        args: sirenKind !== undefined ? [sirenKind] : [],
      }),
    exitGarage: () => calls.push({ method: 'exitGarage', args: [] }),
    nudgePack: (kind: string) => calls.push({ method: 'nudgePack', args: [kind] }),
    setCameraPointer: (orbit: number, zoom: number) =>
      calls.push({ method: 'setCameraPointer', args: [orbit, zoom] }),
  };

  class FakeGodotEngine {
    async startGame() {
      win.PlayhouseGodot = fakeApi;
      win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ engine: 'godot', version: '4.4.1' }));
    }
  }

  const fetchOk = (async () =>
    ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'application/javascript' }),
    }) as Response) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      deps: {
        fetchFn: fetchOk,
        windowObj: win,
        loadScript: async () => {
          win.Engine = FakeGodotEngine;
        },
      },
    },
  );
  bridge.subscribeEvents((ev) => events.push(ev));

  const sampleCar = {
    name: 'Chief 7',
    chassis: 'fire-truck' as const,
    paintHex: '#DC2626',
    accentHex: '#FFFFFF',
    livery: 'fire-rescue' as const,
    wheels: 'gold-mesh' as const,
    emergencyGear: 'fire' as const,
    lightbar: 'fire-red' as const,
    sirenKind: 'fire' as const,
  };
  const sampleView = {
    lightingMode: 'night' as const,
    cameraPreset: 'side' as const,
    autoSpin: false,
    lightsActive: true,
    viewportBiasX: 0.22,
    viewportBiasY: 0.02,
  };

  // Queue before ready in FIFO order
  bridge.setPhysicsConfig({ gravity: 15.5, clearTrack: false });
  bridge.setAutoVariety(true);
  bridge.enterGarage(sampleCar, sampleView);
  bridge.setCameraPointer(1.5, 2.0); // ignored before ready

  await flushAsync();

  assert.deepEqual(calls, [
    { method: 'setPhysicsConfig', args: [JSON.stringify({ gravity: 15.5, clearTrack: false })] },
    { method: 'setAutoVariety', args: [true] },
    { method: 'enterGarage', args: [JSON.stringify(sampleCar), JSON.stringify(sampleView)] },
  ]);

  // Direct post-ready Garage commands
  bridge.updateGarageCar({ ...sampleCar, paintHex: '#2563EB' });
  bridge.setGarageView({ lightingMode: 'day', orbitYaw: 1.1, orbitPitch: 0.4, zoomDist: 3.8 });
  bridge.setGarageView({
    lightingMode: 'day',
    transitionDir: 'next',
    transitionNonce: 3.9,
  });
  bridge.setGarageView({
    lightingMode: 'night',
    transitionDir: 'invalid' as 'next',
    transitionNonce: Number.NaN,
  });
  bridge.pulseGarageSiren('fire');
  bridge.pulseGarageSiren();
  bridge.exitGarage();
  bridge.nudgePack('speed-pulse');
  bridge.setCameraPointer(0.75, -2.5);

  assert.deepEqual(calls[3], {
    method: 'updateGarageCar',
    args: [JSON.stringify({ ...sampleCar, paintHex: '#2563EB' })],
  });
  assert.deepEqual(calls[4], {
    method: 'setGarageView',
    args: [JSON.stringify({ lightingMode: 'day', orbitYaw: 1.1, orbitPitch: 0.4, zoomDist: 3.8 })],
  });
  assert.deepEqual(calls[5], {
    method: 'setGarageView',
    args: [JSON.stringify({ lightingMode: 'day', transitionDir: 'next', transitionNonce: 3 })],
  });
  assert.deepEqual(calls[6], {
    method: 'setGarageView',
    args: [JSON.stringify({ lightingMode: 'night' })],
  });
  assert.deepEqual(calls[7], { method: 'pulseGarageSiren', args: ['fire'] });
  assert.deepEqual(calls[8], { method: 'pulseGarageSiren', args: [] });
  assert.deepEqual(calls[9], { method: 'exitGarage', args: [] });
  assert.deepEqual(calls[10], { method: 'nudgePack', args: ['speed-pulse'] });
  assert.deepEqual(calls[11], { method: 'setCameraPointer', args: [0.75, -2.5] });

  // Inbound stateChanged parses inGarage boolean
  win.onPlayhouseGodotEvent?.(
    'stateChanged',
    JSON.stringify({ activeSceneId: 'builtin-tv-rainbow', inGarage: true }),
  );
  const stateEv = events.find((e) => e.type === 'stateChanged');
  assert.ok(stateEv && stateEv.type === 'stateChanged');
  assert.equal(stateEv.payload.inGarage, true);

  bridge.dispose();
});

test('prefetchStaticGzipWasm decompresses gzipped WASM, handles raw WASM, and returns null on 404', async () => {
  const payload = new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00, 0xca, 0xfe]);
  const gzipped = new Uint8Array(gzipSync(payload));
  const requestedUrls: string[] = [];

  const mockGzipFetch = (async (input: RequestInfo | URL) => {
    requestedUrls.push(String(input));
    return new Response(gzipped, {
      status: 200,
      headers: {
        'content-type': 'application/octet-stream',
        'content-length': String(gzipped.byteLength),
      },
    });
  }) as typeof fetch;

  const progressUpdates: Array<[number, number]> = [];
  const resGz = await prefetchStaticGzipWasm('./godot/playhouse.wasm', mockGzipFetch, (loaded, total) => {
    progressUpdates.push([loaded, total]);
  });
  assert.ok(resGz);
  assert.equal(resGz.status, 200);
  assert.equal(resGz.headers.get('content-type'), 'application/wasm');
  assert.deepEqual(new Uint8Array(await resGz.arrayBuffer()), payload);
  assert.deepEqual(requestedUrls, ['./godot/playhouse.wasm.gz']);
  assert.ok(progressUpdates.length >= 1);
  assert.deepEqual(progressUpdates[progressUpdates.length - 1], [gzipped.byteLength, gzipped.byteLength]);

  // Also accepts already-decompressed raw WASM (CDN transparent decompression)
  const mockRawFetch = (async () =>
    new Response(payload, {
      status: 200,
      headers: { 'content-type': 'application/wasm' },
    })) as typeof fetch;
  const resRaw = await prefetchStaticGzipWasm('./godot/playhouse.wasm', mockRawFetch);
  assert.ok(resRaw);
  assert.deepEqual(new Uint8Array(await resRaw.arrayBuffer()), payload);

  // Returns null on 404
  const mock404 = (async () => new Response('missing', { status: 404 })) as typeof fetch;
  const res404 = await prefetchStaticGzipWasm('./godot/playhouse.wasm', mock404);
  assert.equal(res404, null);
});

test('loadGodotWebEngine in production mode boots from static playhouse.wasm.gz and playhouse.pck.gz (with .pck fallback)', async () => {
  const minimalWasm = new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]);
  const gzippedWasm = new Uint8Array(gzipSync(minimalWasm));
  const packBytes = new Uint8Array([0x47, 0x44, 0x50, 0x43, 0x01, 0x02]);
  const gzippedPack = new Uint8Array(gzipSync(packBytes));
  const win: GodotBridgeWindowLike = {};
  const fakeApi = createNoopApi();
  const fetchedUrls: string[] = [];
  let instantiated = false;
  let copiedPackPath = '';
  let copiedPackBytes: Uint8Array = new Uint8Array();

  class RealLikeGodotEngine {
    rtenv: GodotRuntimeModule | null = null;
    config = {
      persistentPaths: ['/userfs'],
      getModuleConfig: (loadPath: string) => ({ thisProgram: loadPath }),
      getGodotConfig: () => ({ canvasResizePolicy: 0 }),
    };
    async init() {
      throw new Error('init() should not be called when static playhouse.wasm.gz succeeds');
    }
    async preloadFile() {}
    async start() {}
    async startGame() {}
  }

  const mockFetch = (async (input: RequestInfo | URL) => {
    const url = String(input);
    fetchedUrls.push(url);
    if (url === './godot/playhouse.js') {
      return new Response('', { status: 200, headers: { 'content-type': 'text/javascript' } });
    }
    if (url === './godot/playhouse.wasm.gz') {
      return new Response(gzippedWasm, {
        status: 200,
        headers: { 'content-type': 'application/octet-stream', 'content-length': String(gzippedWasm.byteLength) },
      });
    }
    if (url === './godot/playhouse.pck.gz') {
      return new Response(gzippedPack, {
        status: 200,
        headers: { 'content-type': 'application/octet-stream' },
      });
    }
    if (url === './godot/playhouse.pck') {
      return new Response(packBytes, { status: 200, headers: { 'content-type': 'application/octet-stream' } });
    }
    return new Response('not found', { status: 404 });
  }) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      deps: {
        fetchFn: mockFetch,
        windowObj: win,
        enableChunkedWasm: false,
        loadScript: async () => {
          win.Engine = RealLikeGodotEngine;
          win.Godot = async (moduleConfig) => {
            const instantiateWasm = moduleConfig.instantiateWasm as (
              imports: WebAssembly.Imports,
              onSuccess: (inst: WebAssembly.Instance, mod: WebAssembly.Module) => void,
            ) => Record<string, unknown>;
            await new Promise<void>((resolve) => {
              instantiateWasm({}, () => {
                instantiated = true;
                resolve();
              });
            });
            return {
              initFS: async () => {},
              initConfig: () => {},
              copyToFS: (path, buf) => {
                copiedPackPath = path;
                copiedPackBytes = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
              },
              callMain: () => {
                win.PlayhouseGodot = fakeApi;
                win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ engine: 'godot', version: '4.4.1' }));
              },
            };
          };
        },
      },
    },
  );

  await flushAsync();

  assert.equal(instantiated, true);
  assert.equal(copiedPackPath, 'playhouse.pck');
  assert.deepEqual(copiedPackBytes, packBytes);
  assert.equal(bridge.mode, 'godot');
  assert.equal(bridge.isReady, true);
  assert.equal(fetchedUrls.some((u) => u.includes('.chunks.json')), false);
  assert.ok(fetchedUrls.includes('./godot/playhouse.wasm.gz'));
  assert.ok(fetchedUrls.includes('./godot/playhouse.pck.gz'));
  assert.equal(fetchedUrls.includes('./godot/playhouse.pck'), false);
  bridge.dispose();
});

test('buildPhysicsKey excludes simSpeed and lightingMode while tracking other physics/visual fields', () => {
  const base = resolveScene(cloneScene(BUILTIN_SCENES[0])).physics;
  const baseKey = buildPhysicsKey(base);

  assert.equal(
    buildPhysicsKey({ ...base, simSpeed: base.simSpeed === 1 ? 0.5 : 1 }),
    baseKey,
    'simSpeed changes must not dirty physicsKey',
  );
  assert.equal(
    buildPhysicsKey({ ...base, lightingMode: base.lightingMode === 'night' ? 'day' : 'night' }),
    baseKey,
    'lightingMode changes must not dirty physicsKey',
  );
  assert.notEqual(
    buildPhysicsKey({ ...base, gravity: base.gravity + 1.5 }),
    baseKey,
    'gravity changes must dirty physicsKey',
  );
  assert.notEqual(
    buildPhysicsKey({ ...base, visualSkyColor: '#123456' }),
    baseKey,
    'visual color changes must dirty physicsKey',
  );
});

test('structural bridge sync keys separate slider geometry from immediate structural fields', () => {
  const base = resolveScene(cloneScene(BUILTIN_SCENES[0]));
  const baseImmediate = buildImmediateStructuralKey(base, 1001, 1);
  const baseSlider = buildSliderStructuralKey(base);

  const sliderChanged = {
    ...base,
    physics: { ...base.physics, railHeight: base.physics.railHeight + 0.25 },
  };
  assert.equal(buildImmediateStructuralKey(sliderChanged, 1001, 1), baseImmediate);
  assert.notEqual(buildSliderStructuralKey(sliderChanged), baseSlider);

  const lanesChanged = {
    ...base,
    physics: { ...base.physics, trackLanes: base.physics.trackLanes === 4 ? 2 : 4 },
  };
  assert.equal(buildImmediateStructuralKey(lanesChanged, 1001, 1), baseImmediate);
  assert.notEqual(buildSliderStructuralKey(lanesChanged), baseSlider);

  const customTrackChanged = {
    ...base,
    customTrack: {
      ...base.customTrack,
      lengthMeters: base.customTrack.lengthMeters + 10,
    },
  };
  assert.equal(buildImmediateStructuralKey(customTrackChanged, 1001, 1), baseImmediate);
  assert.notEqual(buildSliderStructuralKey(customTrackChanged), baseSlider);

  const immediateChanged = {
    ...base,
    carCount: base.carCount === 8 ? 10 : 8,
  };
  assert.notEqual(buildImmediateStructuralKey(immediateChanged, 1001, 1), baseImmediate);
  assert.equal(buildSliderStructuralKey(immediateChanged), baseSlider);

  assert.notEqual(buildImmediateStructuralKey(base, 1002, 1), baseImmediate);
  assert.notEqual(buildImmediateStructuralKey(base, 1001, 2), baseImmediate);

  const customSlots = [
    {
      chassis: 'police-cruiser' as const,
      paintHex: '#112233',
      accentHex: '#FFFFFF',
      livery: 'police' as const,
      emergencyGear: 'police' as const,
    },
  ];

  const nonCustomFleet = { ...base, fleetId: 'rainbow' as const };
  const nonCustomSlotsChanged = { ...nonCustomFleet, customFleetSlots: customSlots };
  assert.equal(
    buildImmediateStructuralKey(nonCustomSlotsChanged, 1001, 1),
    buildImmediateStructuralKey(nonCustomFleet, 1001, 1),
  );

  const customFleet = { ...base, fleetId: 'custom' as const };
  const customSlotsChanged = { ...customFleet, customFleetSlots: customSlots };
  assert.notEqual(
    buildImmediateStructuralKey(customSlotsChanged, 1001, 1),
    buildImmediateStructuralKey(customFleet, 1001, 1),
  );
});

test('buildSceneComboKey isolates scene composition changes from immediate structural reloads', () => {
  const base = resolveScene(cloneScene(BUILTIN_SCENES[0]));
  const baseImmediate = buildImmediateStructuralKey(base, 1001, 1);
  const baseCombo = buildSceneComboKey(base);

  const showMode = {
    ...base,
    event: { id: 'show', ruleConfig: {} },
  };
  assert.equal(buildImmediateStructuralKey(showMode, 1001, 1), baseImmediate);
  assert.notEqual(buildSceneComboKey(showMode), baseCombo);

  const comboChanged = {
    ...base,
    stage: { id: 'over-sea', lighting: 'sunset' as const },
    lightingMode: 'sunset' as const,
    event: { id: 'circuit', ruleConfig: { laps: 3 } },
    finale: { id: 'photoshoot-stop', finaleConfig: { preferAdaptiveRig: true } },
  };
  assert.equal(buildImmediateStructuralKey(comboChanged, 1001, 1), baseImmediate);
  assert.notEqual(buildSceneComboKey(comboChanged), baseCombo);
  assert.deepEqual(extractSceneComboPatch(comboChanged), {
    stageId: 'over-sea',
    lighting: 'sunset',
    eventId: 'circuit',
    finaleId: 'photoshoot-stop',
    ruleConfig: { laps: 3 },
    finaleConfig: { preferAdaptiveRig: true },
  });
});

test('setSceneCombo queues before ready in FIFO order, dispatches post-ready, and stateChanged carries v5 scene fields', async () => {
  const calls: Array<{ method: string; args: unknown[] }> = [];
  const events: GodotEvent[] = [];

  const mockApi: PlayhouseGodotWindowApi = {
    ...createNoopApi(),
    setLightingMode: (mode: string) => calls.push({ method: 'setLightingMode', args: [mode] }),
    setSceneCombo: (json: string) => calls.push({ method: 'setSceneCombo', args: [json] }),
  };

  class FakeEngine {
    async startGame() {
      win.PlayhouseGodot = mockApi;
    }
  }

  const win: GodotBridgeWindowLike = {
    Engine: FakeEngine as unknown as GodotBridgeWindowLike['Engine'],
  };

  const fetchJs = (async () =>
    ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'application/javascript' }),
    }) as Response) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      baseUrl: './godot/',
      deps: {
        fetchFn: fetchJs,
        windowObj: win,
        loadScript: async () => {},
      },
    },
  );
  bridge.subscribeEvents((ev) => events.push(ev));

  // Queue before ready
  bridge.setLightingMode('sunset');
  bridge.setSceneCombo({ stageId: 'over-sea', eventId: 'show', finaleId: 'none' });
  assert.equal(bridge.getQueuedCommandCount(), 2);

  await flushAsync();

  assert.equal(bridge.isReady, true);
  assert.equal(calls.length, 2);
  assert.equal(calls[0].method, 'setLightingMode');
  assert.equal(calls[1].method, 'setSceneCombo');
  assert.deepEqual(JSON.parse(calls[1].args[0] as string), {
    stageId: 'over-sea',
    eventId: 'show',
    finaleId: 'none',
  });

  // Dispatch immediately post-ready
  bridge.setSceneCombo({ eventId: 'race', finaleId: 'water-splash' });
  assert.equal(calls.length, 3);
  assert.deepEqual(JSON.parse(calls[2].args[0] as string), {
    eventId: 'race',
    finaleId: 'water-splash',
  });

  // Emit stateChanged with Schema v5 scene composition fields
  win.onPlayhouseGodotEvent?.(
    'stateChanged',
    JSON.stringify({
      activeSceneId: 'builtin-tv-rainbow',
      stageId: 'over-sea',
      eventId: 'race',
      finaleId: 'water-splash',
      activeFinaleBinding: 'native',
    }),
  );

  const stateEv = events.find((e) => e.type === 'stateChanged');
  assert.ok(stateEv && stateEv.type === 'stateChanged');
  assert.equal(stateEv.payload.activeSceneId, 'builtin-tv-rainbow');
  assert.equal(stateEv.payload.stageId, 'over-sea');
  assert.equal(stateEv.payload.eventId, 'race');
  assert.equal(stateEv.payload.finaleId, 'water-splash');
  assert.equal(stateEv.payload.activeFinaleBinding, 'native');

  bridge.dispose();
});

test('hudTelemetry event parses valid and malformed payloads safely and roundFinished carries optional scoring fields', async () => {
  const events: GodotEvent[] = [];
  const win: GodotBridgeWindowLike = {
    Engine: class FakeEngine {
      async startGame() {
        win.PlayhouseGodot = createNoopApi();
      }
    } as unknown as GodotBridgeWindowLike['Engine'],
  };
  const fetchJs = (async () =>
    ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'application/javascript' }),
    }) as Response) as typeof fetch;

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      baseUrl: './godot/',
      deps: { fetchFn: fetchJs, windowObj: win, loadScript: async () => {} },
    },
  );
  bridge.subscribeEvents((ev) => events.push(ev));
  await flushAsync();

  win.onPlayhouseGodotEvent?.(
    'hudTelemetry',
    JSON.stringify({
      hud: ['lap-counter', 123, 'group-status'],
      eventId: 'circuit',
      lapCurrent: 2,
      lapTotal: 3,
      countdownSec: 0,
      leaderScore: 45.5,
      aliveCount: 4,
      totalCount: 6,
      groupStatus: { 'Team 1': 2, bad: 'ignored' },
    }),
  );

  win.onPlayhouseGodotEvent?.('hudTelemetry', '{not-json');

  win.onPlayhouseGodotEvent?.(
    'roundFinished',
    JSON.stringify({
      courseId: 'c1',
      courseName: 'Loop Arena',
      scoringMode: 'survival',
      standings: [
        {
          id: 'r0',
          name: 'Apex',
          isPlayer: true,
          paintHex: '#FF0000',
          finished: true,
          finishTime: 18.2,
          progress: 1,
          topSpeedKmh: 180,
          score: 120,
          eliminated: false,
          teamId: 'Team 1',
        },
      ],
    }),
  );

  const hudEvents = events.filter((e) => e.type === 'hudTelemetry');
  assert.equal(hudEvents.length, 2);
  assert.deepEqual(hudEvents[0].payload, {
    hud: ['lap-counter', 'group-status'],
    eventId: 'circuit',
    lapCurrent: 2,
    lapTotal: 3,
    countdownSec: 0,
    leaderScore: 45.5,
    aliveCount: 4,
    totalCount: 6,
    groupStatus: { 'Team 1': 2 },
  });
  assert.deepEqual(hudEvents[1].payload.hud, []);
  assert.equal(hudEvents[1].payload.groupStatus, undefined);

  const rf = events.find((e) => e.type === 'roundFinished');
  assert.ok(rf && rf.type === 'roundFinished');
  assert.equal(rf.payload.scoringMode, 'survival');
  assert.equal(rf.payload.standings?.[0]?.score, 120);
  assert.equal(rf.payload.standings?.[0]?.teamId, 'Team 1');

  bridge.dispose();
});

test('setDiagnosticScale clamps bounds and dispatches through bridge queue', async () => {
  const calls: number[] = [];
  const win: GodotBridgeWindowLike = {
    PlayhouseGodot: {
      ...createNoopApi(),
      setDiagnosticScale: (scale) => calls.push(scale),
    },
  };

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      baseUrl: './godot/',
      deps: {
        windowObj: win,
        fetchFn: (async () =>
          ({
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/javascript' }),
          }) as Response) as typeof fetch,
        loadScript: async () => {
          win.Engine = class {
            async startGame() {
              win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ version: '1.0.0' }));
            }
          };
        },
      },
    },
  );

  bridge.setDiagnosticScale(0.1);
  bridge.setDiagnosticScale(3.5);
  bridge.setDiagnosticScale(-0.5);
  bridge.setDiagnosticScale(Number.NaN);
  bridge.setDiagnosticScale(1.25);

  await flushAsync();

  assert.deepEqual(calls, [0.25, 2.0, 0, 0, 1.25]);
  bridge.dispose();
});

test('setFpsCap normalizes values and dispatches with ultra qualityMode support', async () => {
  const capCalls: number[] = [];
  const qualityCalls: string[] = [];
  const win: GodotBridgeWindowLike = {
    PlayhouseGodot: {
      ...createNoopApi(),
      setFpsCap: (cap) => capCalls.push(cap),
      setQualityMode: (q) => qualityCalls.push(q),
    },
  };

  const bridge = loadGodotWebEngine(
    { width: 1280, height: 720 },
    {
      baseUrl: './godot/',
      deps: {
        windowObj: win,
        fetchFn: (async () =>
          ({
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/javascript' }),
          }) as Response) as typeof fetch,
        loadScript: async () => {
          win.Engine = class {
            async startGame() {
              win.onPlayhouseGodotEvent?.('ready', JSON.stringify({ version: '5.0.0' }));
            }
          };
        },
      },
    },
  );

  bridge.setQualityMode('ultra');
  bridge.setFpsCap(60);
  bridge.setFpsCap(30);
  bridge.setFpsCap(0);
  bridge.setFpsCap(-15);
  bridge.setFpsCap(144);
  bridge.setFpsCap(Number.NaN);

  await flushAsync();

  assert.deepEqual(qualityCalls, ['ultra']);
  assert.deepEqual(capCalls, [60, 30, 0, 0, 60, 0]);
  bridge.dispose();
});

