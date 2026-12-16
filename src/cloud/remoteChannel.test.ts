import assert from 'node:assert/strict';
import test from 'node:test';
import type { RemoteCommand, RemoteRoomState, ShowPreset } from '../types';
import { getFactoryShowPreset } from '../storage/showPresets';
import {
  createTvRemoteRoom,
  generateRoomCode,
  joinRemoteRoom,
  normalizeRoomCode,
  sendRemoteCommand,
  type RemoteRoomSnapshot,
  type RemoteTransport,
} from './remoteChannel';
import {
  clearSavedTvRoomCode,
  getSavedTvRoomCode,
  saveTvRoomCode,
  TV_ROOM_CODE_STORAGE_KEY,
} from './remoteSession';

function createMockRoomState(roomCode = ''): RemoteRoomState {
  return {
    roomCode,
    activePresetName: 'Rainbow Ocean Splash',
    activePresetId: 'builtin-tv-rainbow',
    fleetId: 'rainbow',
    cameraMode: 'tv',
    sirenMode: 'smart',
    emergencyLightsEnabled: true,
    lightingMode: 'day',
    simSpeed: 0.78,
    autoVariety: false,
    isPaused: false,
    updatedAt: Date.now(),
  };
}

function createInMemoryRemoteTransport(): RemoteTransport & {
  replaySnapshot(code: string): void;
  getExpiresAt(code: string): number | undefined;
} {
  const rooms = new Map<string, RemoteRoomSnapshot>();
  const listeners = new Map<string, Set<(data: RemoteRoomSnapshot | null) => void>>();

  function emit(code: string): void {
    const snap = rooms.get(code) ?? null;
    const set = listeners.get(code);
    if (!set) return;
    for (const cb of set) {
      cb(snap ? { ...snap } : null);
    }
  }

  return {
    async setRoomState(code, state, expiresAt) {
      const existing = rooms.get(code) ?? {};
      rooms.set(code, { ...existing, state, expiresAt });
      emit(code);
    },
    async pushCommand(code, cmd) {
      const existing = rooms.get(code) ?? {};
      rooms.set(code, { ...existing, lastCommand: cmd });
      emit(code);
    },
    subscribeRoom(code, onRoomUpdate) {
      let set = listeners.get(code);
      if (!set) {
        set = new Set();
        listeners.set(code, set);
      }
      set.add(onRoomUpdate);
      onRoomUpdate(rooms.get(code) ?? null);
      return () => {
        set?.delete(onRoomUpdate);
      };
    },
    replaySnapshot(code: string) {
      emit(code);
    },
    getExpiresAt(code: string) {
      return rooms.get(code)?.expiresAt;
    },
  };
}

test('generateRoomCode never emits ambiguous chars (0, O, 1, I) and normalizeRoomCode cleans input', () => {
  const forbidden = /[0O1I]/;
  for (let i = 0; i < 500; i += 1) {
    const code = generateRoomCode();
    assert.equal(code.length, 6);
    assert.equal(forbidden.test(code), false, `Found forbidden char in ${code}`);
  }

  assert.equal(normalizeRoomCode(' k7m-9p2! '), 'K7M9P2');
  assert.equal(normalizeRoomCode('ab34cd999'), 'AB34CD');
});

test('createTvRemoteRoom deduplicates repeated snapshots of the same command.id', async () => {
  const transport = createInMemoryRemoteTransport();
  const received: RemoteCommand[] = [];

  const host = await createTvRemoteRoom(
    createMockRoomState(),
    (cmd) => received.push(cmd),
    transport,
  );
  assert.ok(host);
  assert.equal(host.roomCode.length, 6);

  const expiresAt = transport.getExpiresAt(host.roomCode);
  assert.ok(expiresAt && expiresAt > Date.now() + 80_000_000);

  await transport.pushCommand(host.roomCode, { id: 'dup-1', type: 'pulse-siren' });
  transport.replaySnapshot(host.roomCode);
  transport.replaySnapshot(host.roomCode);

  assert.equal(received.length, 1);
  assert.equal(received[0].type, 'pulse-siren');

  host.disconnect();
});

test('sendRemoteCommand delivers sanitized load-preset and set-siren to TV host and joinRemoteRoom syncs state', async () => {
  const transport = createInMemoryRemoteTransport();
  const receivedCommands: RemoteCommand[] = [];
  const observedStates: Array<RemoteRoomState | null> = [];

  const host = await createTvRemoteRoom(
    createMockRoomState('K7M9P2'),
    (cmd) => receivedCommands.push(cmd),
    transport,
  );
  assert.ok(host);
  assert.equal(host.roomCode, 'K7M9P2');

  const controller = await joinRemoteRoom(
    'k7m-9p2',
    (state) => observedStates.push(state),
    transport,
  );
  assert.ok(controller);
  assert.equal(observedStates.at(-1)?.activePresetName, 'Rainbow Ocean Splash');

  const dirtyPreset = {
    ...getFactoryShowPreset(),
    name: 'Police Night',
    carCount: 42,
    simSpeed: 5.0,
  } as ShowPreset;

  await sendRemoteCommand('k7m9p2', { type: 'load-preset', preset: dirtyPreset }, transport);
  await sendRemoteCommand(
    'K7M9P2',
    { type: 'set-siren', sirenMode: 'continuous', emergencyLightsEnabled: true },
    transport,
  );

  assert.equal(receivedCommands.length, 2);
  assert.equal(receivedCommands[0].type, 'load-preset');
  if (receivedCommands[0].type === 'load-preset') {
    assert.equal(receivedCommands[0].preset.carCount, 16);
    assert.equal(receivedCommands[0].preset.simSpeed, 1.4);
  }
  assert.equal(receivedCommands[1].type, 'set-siren');
  if (receivedCommands[1].type === 'set-siren') {
    assert.equal(receivedCommands[1].sirenMode, 'continuous');
    assert.equal(receivedCommands[1].emergencyLightsEnabled, true);
  }

  await host.updateState({
    ...createMockRoomState('K7M9P2'),
    activePresetName: 'Police Night',
    isPaused: true,
  });
  assert.equal(observedStates.at(-1)?.activePresetName, 'Police Night');
  assert.equal(observedStates.at(-1)?.isPaused, true);

  controller.disconnect();
  host.disconnect();
});

function assertNoUndefinedDeep(value: unknown, path = 'root'): void {
  assert.notEqual(value, undefined, `Unexpected undefined at ${path}`);
  if (Array.isArray(value)) {
    value.forEach((item, idx) => assertNoUndefinedDeep(item, `${path}[${idx}]`));
    return;
  }
  if (value !== null && typeof value === 'object') {
    for (const [key, val] of Object.entries(value as Record<string, unknown>)) {
      assertNoUndefinedDeep(val, `${path}.${key}`);
    }
  }
}

test('sendRemoteCommand strips undefined fields recursively from built-in show presets for Firestore compatibility', async () => {
  const pushed: RemoteCommand[] = [];
  const transport: RemoteTransport = {
    async setRoomState() {},
    async pushCommand(_code, cmd) {
      pushed.push(cmd);
    },
    subscribeRoom() {
      return () => {};
    },
  };

  const factoryWithUndefined = {
    ...getFactoryShowPreset(),
    createdAt: undefined,
    description: undefined,
    tags: undefined,
  } as ShowPreset;

  await sendRemoteCommand('K7M9P2', { type: 'load-preset', preset: factoryWithUndefined }, transport);

  assert.equal(pushed.length, 1);
  assertNoUndefinedDeep(pushed[0]);
});

test('sendRemoteCommand delivers next-show and set-quality commands to TV host', async () => {
  const transport = createInMemoryRemoteTransport();
  const received: RemoteCommand[] = [];

  const host = await createTvRemoteRoom(
    createMockRoomState('N4X8Q2'),
    (cmd) => received.push(cmd),
    transport,
  );
  assert.ok(host);

  await sendRemoteCommand('n4x-8q2', { type: 'next-show' }, transport);
  await sendRemoteCommand('n4x-8q2', { type: 'set-quality', quality: 'tv-low' }, transport);
  await sendRemoteCommand('n4x-8q2', { type: 'set-quality', quality: 'auto' }, transport);

  assert.equal(received.length, 3);
  assert.equal(received[0].type, 'next-show');
  assert.ok(typeof received[0].id === 'string' && received[0].id.length > 0);
  assert.equal(received[1].type, 'set-quality');
  if (received[1].type === 'set-quality') {
    assert.equal(received[1].quality, 'tv-low');
  }
  assert.equal(received[2].type, 'set-quality');
  if (received[2].type === 'set-quality') {
    assert.equal(received[2].quality, 'auto');
  }

  host.disconnect();
});

test('remoteSession saves, reads, normalizes, and clears TV room codes safely', () => {
  const store = new Map<string, string>();
  const mockStorage: Storage = {
    get length() {
      return store.size;
    },
    clear() {
      store.clear();
    },
    getItem(key: string) {
      return store.get(key) ?? null;
    },
    key(index: number) {
      return Array.from(store.keys())[index] ?? null;
    },
    removeItem(key: string) {
      store.delete(key);
    },
    setItem(key: string, value: string) {
      store.set(key, value);
    },
  };

  const prevDescriptor = Object.getOwnPropertyDescriptor(globalThis, 'localStorage');
  Object.defineProperty(globalThis, 'localStorage', {
    value: mockStorage,
    configurable: true,
    writable: true,
  });

  try {
    assert.equal(getSavedTvRoomCode(), null);
    assert.equal(saveTvRoomCode('abc'), null);
    assert.equal(getSavedTvRoomCode(), null);

    const saved = saveTvRoomCode(' k7m-9p2 ');
    assert.equal(saved, 'K7M9P2');
    assert.equal(store.get(TV_ROOM_CODE_STORAGE_KEY), 'K7M9P2');
    assert.equal(getSavedTvRoomCode(), 'K7M9P2');

    clearSavedTvRoomCode();
    assert.equal(getSavedTvRoomCode(), null);
  } finally {
    if (prevDescriptor) {
      Object.defineProperty(globalThis, 'localStorage', prevDescriptor);
    } else {
      Reflect.deleteProperty(globalThis, 'localStorage');
    }
  }
});
