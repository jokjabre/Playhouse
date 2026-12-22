import { sanitizeScene } from '../storage/sceneIo';
import type { RemoteCommand, RemoteRoomState } from '../types';
import { getFirebaseServices } from './firebaseClient';
import {
  decodeFirestoreDocument,
  encodeFirestoreFields,
  type FirestoreDocument,
} from './firestoreRest';

export const ROOM_CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
export const ROOM_CODE_LENGTH = 6;
export const REMOTE_ROOM_TTL_MS = 86_400_000;
const REMOTE_ROOMS_COLLECTION = 'remote_rooms';

export type RemoteCommandPayload = RemoteCommand extends infer C
  ? C extends RemoteCommand
    ? Omit<C, 'id'>
    : never
  : never;

export interface RemoteRoomSnapshot {
  state?: RemoteRoomState;
  lastCommand?: RemoteCommand;
  expiresAt?: number;
}

export interface RemoteTransport {
  setRoomState(code: string, state: RemoteRoomState, expiresAt: number): Promise<void>;
  pushCommand(code: string, cmd: RemoteCommand): Promise<void>;
  subscribeRoom(code: string, onRoomUpdate: (data: RemoteRoomSnapshot | null) => void): () => void;
}

export interface TvRemoteRoomHandle {
  roomCode: string;
  updateState: (next: RemoteRoomState) => Promise<void>;
  disconnect: () => void;
}

export interface RemoteControllerHandle {
  roomCode: string;
  disconnect: () => void;
}

let commandSequence = 0;

export function generateRoomCode(rng: () => number = Math.random): string {
  let code = '';
  for (let i = 0; i < ROOM_CODE_LENGTH; i += 1) {
    const raw = rng();
    const clamped = Number.isFinite(raw) ? Math.min(0.999999, Math.max(0, raw)) : 0;
    const index = Math.floor(clamped * ROOM_CODE_ALPHABET.length);
    code += ROOM_CODE_ALPHABET[index];
  }
  return code;
}

export function normalizeRoomCode(raw: string): string {
  return raw
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .slice(0, ROOM_CODE_LENGTH);
}

function createCommandId(): string {
  commandSequence += 1;
  const rand = Math.random().toString(36).slice(2, 8);
  return `cmd-${Date.now()}-${commandSequence}-${rand}`;
}

function stripUndefinedDeep<T>(value: T): T {
  if (Array.isArray(value)) {
    return value.map((item) => stripUndefinedDeep(item)) as unknown as T;
  }
  if (value !== null && typeof value === 'object') {
    const clean: Record<string, unknown> = {};
    for (const [key, val] of Object.entries(value as Record<string, unknown>)) {
      if (val !== undefined) {
        clean[key] = stripUndefinedDeep(val);
      }
    }
    return clean as T;
  }
  return value;
}

function sanitizeIncomingCommand(cmd: RemoteCommand): RemoteCommand {
  if (cmd.type === 'load-scene') {
    return {
      id: cmd.id,
      type: 'load-scene',
      scene: sanitizeScene(cmd.scene),
    };
  }
  return cmd;
}

const ACTIVE_POLL_MS = 900;
const IDLE_POLL_MS = 3000;
const HIDDEN_POLL_MS = 5000;
const IDLE_BACKOFF_AFTER_MS = 10_000;

async function createFirestoreRemoteTransport(): Promise<RemoteTransport | null> {
  const services = await getFirebaseServices();
  if (!services) return null;

  const { firestoreRequest } = services;

  return {
    async setRoomState(code: string, state: RemoteRoomState, expiresAt: number): Promise<void> {
      const subPath =
        `documents/${REMOTE_ROOMS_COLLECTION}/${encodeURIComponent(code)}` +
        '?updateMask.fieldPaths=state&updateMask.fieldPaths=expiresAt&updateMask.fieldPaths=updatedAt';
      const res = await firestoreRequest(subPath, {
        method: 'PATCH',
        body: JSON.stringify(
          encodeFirestoreFields({
            state: stripUndefinedDeep(state),
            expiresAt: Math.round(expiresAt),
            updatedAt: Date.now(),
          }),
        ),
      });
      if (!res.ok) {
        throw new Error(`setRoomState failed (${res.status})`);
      }
    },

    async pushCommand(code: string, cmd: RemoteCommand): Promise<void> {
      const subPath =
        `documents/${REMOTE_ROOMS_COLLECTION}/${encodeURIComponent(code)}` +
        '?updateMask.fieldPaths=lastCommand&updateMask.fieldPaths=updatedAt';
      const res = await firestoreRequest(subPath, {
        method: 'PATCH',
        body: JSON.stringify(
          encodeFirestoreFields({
            lastCommand: stripUndefinedDeep(cmd),
            updatedAt: Date.now(),
          }),
        ),
      });
      if (!res.ok) {
        throw new Error(`pushCommand failed (${res.status})`);
      }
    },

    subscribeRoom(
      code: string,
      onRoomUpdate: (data: RemoteRoomSnapshot | null) => void,
    ): () => void {
      let stopped = false;
      let timerId: ReturnType<typeof setTimeout> | null = null;
      let inFlight = false;
      let lastUpdateTime: string | null = null;
      let lastChangedAt = Date.now();
      let lastWasNull = false;

      const docPath = `documents/${REMOTE_ROOMS_COLLECTION}/${encodeURIComponent(code)}`;

      const clearTimer = () => {
        if (timerId !== null) {
          clearTimeout(timerId);
          timerId = null;
        }
      };

      const nextIntervalMs = () => {
        if (typeof document !== 'undefined' && document.visibilityState === 'hidden') {
          return HIDDEN_POLL_MS;
        }
        return Date.now() - lastChangedAt >= IDLE_BACKOFF_AFTER_MS ? IDLE_POLL_MS : ACTIVE_POLL_MS;
      };

      const scheduleNext = () => {
        if (stopped) return;
        clearTimer();
        timerId = setTimeout(() => {
          void poll();
        }, nextIntervalMs());
      };

      const emitNullOnce = () => {
        if (!lastWasNull) {
          lastWasNull = true;
          lastUpdateTime = null;
          onRoomUpdate(null);
        }
      };

      const poll = async () => {
        if (stopped || inFlight) return;
        inFlight = true;
        try {
          const res = await firestoreRequest(docPath, { method: 'GET' });
          if (stopped) return;
          if (res.status === 404) {
            emitNullOnce();
            return;
          }
          if (!res.ok) {
            emitNullOnce();
            return;
          }
          const doc = (await res.json()) as FirestoreDocument;
          if (stopped) return;

          const updateTime = typeof doc.updateTime === 'string' ? doc.updateTime : null;
          if (updateTime && updateTime === lastUpdateTime && !lastWasNull) {
            return;
          }

          const raw = decodeFirestoreDocument(doc) as RemoteRoomSnapshot;
          if (typeof raw.expiresAt === 'number' && raw.expiresAt < Date.now()) {
            emitNullOnce();
            return;
          }

          lastUpdateTime = updateTime;
          lastChangedAt = Date.now();
          lastWasNull = false;
          onRoomUpdate({
            state: raw.state,
            lastCommand: raw.lastCommand,
            expiresAt: raw.expiresAt,
          });
        } catch {
          if (!stopped) {
            emitNullOnce();
          }
        } finally {
          inFlight = false;
          scheduleNext();
        }
      };

      const handleVisibilityChange = () => {
        if (stopped) return;
        if (typeof document !== 'undefined' && document.visibilityState === 'visible') {
          lastChangedAt = Date.now();
          clearTimer();
          void poll();
        }
      };

      if (typeof document !== 'undefined') {
        document.addEventListener('visibilitychange', handleVisibilityChange);
      }

      void poll();

      return () => {
        stopped = true;
        clearTimer();
        if (typeof document !== 'undefined') {
          document.removeEventListener('visibilitychange', handleVisibilityChange);
        }
      };
    },
  };
}

async function resolveRemoteTransport(
  transport?: RemoteTransport | null,
): Promise<RemoteTransport | null> {
  if (transport !== undefined) {
    return transport;
  }
  return createFirestoreRemoteTransport();
}

export async function createTvRemoteRoom(
  initialState: RemoteRoomState,
  onCommand: (cmd: RemoteCommand) => void,
  transport?: RemoteTransport | null,
): Promise<TvRemoteRoomHandle | null> {
  const activeTransport = await resolveRemoteTransport(transport);
  if (!activeTransport) return null;

  const candidateCode = normalizeRoomCode(initialState.roomCode || '');
  const roomCode = candidateCode.length === ROOM_CODE_LENGTH ? candidateCode : generateRoomCode();
  const expiresAt = Date.now() + REMOTE_ROOM_TTL_MS;

  const normalizedInitial: RemoteRoomState = {
    ...initialState,
    roomCode,
    updatedAt: Date.now(),
  };

  await activeTransport.setRoomState(roomCode, normalizedInitial, expiresAt);

  const seenCommandIds = new Set<string>();
  const unsubscribe = activeTransport.subscribeRoom(roomCode, (data) => {
    const cmd = data?.lastCommand;
    if (
      !cmd ||
      typeof cmd.id !== 'string' ||
      !cmd.id ||
      typeof cmd.type !== 'string' ||
      !cmd.type
    ) {
      return;
    }
    if (seenCommandIds.has(cmd.id)) return;
    seenCommandIds.add(cmd.id);
    if (seenCommandIds.size > 200) {
      const oldest = seenCommandIds.values().next().value;
      if (oldest) seenCommandIds.delete(oldest);
    }
    onCommand(sanitizeIncomingCommand(cmd));
  });

  return {
    roomCode,
    async updateState(next: RemoteRoomState): Promise<void> {
      await activeTransport.setRoomState(
        roomCode,
        {
          ...next,
          roomCode,
          updatedAt: Date.now(),
        },
        Date.now() + REMOTE_ROOM_TTL_MS,
      );
    },
    disconnect(): void {
      unsubscribe();
    },
  };
}

export async function joinRemoteRoom(
  rawCode: string,
  onStateChange: (state: RemoteRoomState | null) => void,
  transport?: RemoteTransport | null,
): Promise<RemoteControllerHandle | null> {
  const roomCode = normalizeRoomCode(rawCode);
  if (roomCode.length !== ROOM_CODE_LENGTH) {
    onStateChange(null);
    return null;
  }

  const activeTransport = await resolveRemoteTransport(transport);
  if (!activeTransport) {
    onStateChange(null);
    return null;
  }

  const unsubscribe = activeTransport.subscribeRoom(roomCode, (data) => {
    onStateChange(data?.state ?? null);
  });

  return {
    roomCode,
    disconnect(): void {
      unsubscribe();
    },
  };
}

export async function sendRemoteCommand(
  rawCode: string,
  cmdPayload: RemoteCommandPayload,
  transport?: RemoteTransport | null,
): Promise<void> {
  const roomCode = normalizeRoomCode(rawCode);
  if (roomCode.length !== ROOM_CODE_LENGTH) return;

  const activeTransport = await resolveRemoteTransport(transport);
  if (!activeTransport) return;

  const command: RemoteCommand =
    cmdPayload.type === 'load-scene'
      ? {
          id: createCommandId(),
          type: 'load-scene',
          scene: stripUndefinedDeep(sanitizeScene(cmdPayload.scene)),
        }
      : stripUndefinedDeep({
          ...cmdPayload,
          id: createCommandId(),
        } as RemoteCommand);

  await activeTransport.pushCommand(roomCode, command);
}
