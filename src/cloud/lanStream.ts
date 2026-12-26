/**
 * Headless WebRTC streaming client (Web Host + Web/Native Receiver).
 * Implements `contracts/stream-protocol.md` (v1) — zero React imports.
 *
 * Supported signaling transports:
 *  1. Direct Native Host HTTP (`http://<host-ip>:9480/api/stream/*`) for watching
 *     the Linux PC native GPU Host directly from any browser.
 *  2. Web Host signaling via Firebase Firestore (`remote_rooms/{code}`) when
 *     configured (static GitHub Pages / cross-device), with local Vite `/__stream/*`
 *     middleware fallback in dev.
 */

import { getFirebaseServices, isFirebaseConfigured } from './firebaseClient';
import {
  decodeFirestoreDocument,
  encodeFirestoreFields,
  type FirestoreDocument,
} from './firestoreRest';
import {
  STREAM_HTTP_PORT,
  STREAM_PRESET_PROFILES,
  type StreamControlMessage,
  type StreamDriveMessage,
  type StreamHostInfo,
  type StreamQualityPreset,
  normalizeStreamQualityPreset,
  parseStreamControlMessage,
  parseStreamDriveMessage,
  parseStreamHostInfo,
  sanitizeStreamDriveMessage,
} from './streamProtocol';

export type LanStreamStatus =
  | 'idle'
  | 'waiting'
  | 'connecting'
  | 'live'
  | 'reconnecting'
  | 'busy'
  | 'replaced'
  | 'error';

export type LanStreamControlAction = 'pause' | 'next' | 'shuffle';

export type WebStreamSignalingKind = 'firestore' | 'vite-lan';
export type StreamViewerTransportKind = WebStreamSignalingKind | 'direct-http';

export interface LanStreamStats {
  fps: number;
  width: number;
  height: number;
  bitrateKbps: number;
  codec: string;
  rttMs: number | null;
  jitterMs: number | null;
  framesDropped: number;
  framesDecoded: number;
  iceState: string;
  candidateType: string;
}

export interface StreamTarget {
  kind: 'direct-http' | 'room-code';
  value: string;
  hostUrl?: string;
  roomCode?: string;
}

export interface LanStreamHostOptions {
  roomCode: string;
  canvas: HTMLCanvasElement;
  audioStream?: MediaStream | null;
  preset?: StreamQualityPreset;
  signaling?: WebStreamSignalingKind;
  fps?: number;
  maxBitrateBps?: number;
  onStatusChange?: (status: LanStreamStatus, message?: string) => void;
  onStats?: (stats: LanStreamStats) => void;
  onTransportReady?: (kind: WebStreamSignalingKind) => void;
  onControlAction?: (action: LanStreamControlAction) => void;
  onPresetChange?: (preset: StreamQualityPreset) => void;
  onDriveInput?: (input: StreamDriveMessage) => void;
}

export interface LanStreamHostHandle {
  roomCode: string;
  setQualityPreset: (preset: StreamQualityPreset) => void;
  stop: () => void;
}

export interface LanStreamViewerOptions {
  /** Accepts either a stream room code (e.g. `K7M4`) or a direct Host IP/URL (e.g. `192.168.0.11:9480`). */
  roomCode?: string;
  /** Explicit direct Native Host HTTP base URL (overrides `roomCode` parsing). */
  hostUrl?: string;
  videoElement: HTMLVideoElement;
  preset?: StreamQualityPreset;
  viewerId?: string;
  viewerName?: string;
  replace?: boolean;
  signaling?: WebStreamSignalingKind;
  onStatusChange?: (status: LanStreamStatus, message?: string) => void;
  onHostInfo?: (info: StreamHostInfo) => void;
  onTransportReady?: (kind: StreamViewerTransportKind) => void;
  onStats?: (stats: LanStreamStats) => void;
}

export interface LanStreamViewerHandle {
  roomCode: string;
  target: string;
  sendControl: (action: LanStreamControlAction) => void;
  setQualityPreset: (preset: StreamQualityPreset) => Promise<void>;
  sendDriveInput: (input: StreamDriveMessage) => void;
  stop: () => void;
}

interface StreamRoomPayload {
  code: string;
  offer: RTCSessionDescriptionInit | null;
  answer: RTCSessionDescriptionInit | null;
  hostIce: RTCIceCandidateInit[];
  viewerIce: RTCIceCandidateInit[];
  preset?: StreamQualityPreset;
  seq: number;
  hostUpdatedAt?: number;
  viewerUpdatedAt?: number;
}

interface NativeOfferResponse {
  sessionToken?: string;
  type?: RTCSdpType;
  sdp?: string;
  preset?: string;
  iceCandidates?: RTCIceCandidateInit[];
  error?: string;
  busy?: boolean;
  canReplace?: boolean;
}

interface WebStreamSignalingAdapter {
  kind: WebStreamSignalingKind;
  getRoom: (code: string) => Promise<StreamRoomPayload | null>;
  postSignal: (
    code: string,
    role: 'host' | 'viewer',
    type: 'offer' | 'answer' | 'ice' | 'reset',
    payload?: unknown,
  ) => Promise<void>;
}

const STREAM_CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const POLL_INTERVAL_MS = 250;
const FIRESTORE_POLL_INTERVAL_MS = 650;
const STATS_INTERVAL_MS = 1000;
const REMOTE_ROOMS_COLLECTION = 'remote_rooms';
const STREAM_ROOM_TTL_MS = 60 * 60 * 1000;
const MAX_ICE_CANDIDATES = 64;
const DEFAULT_ICE_SERVERS: RTCIceServer[] = [{ urls: 'stun:stun.l.google.com:19302' }];

export function normalizeStreamCode(raw: string): string {
  return raw
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .slice(0, 12);
}

export function generateStreamCode(length = 4): string {
  let out = '';
  for (let i = 0; i < length; i++) {
    out += STREAM_CODE_ALPHABET[Math.floor(Math.random() * STREAM_CODE_ALPHABET.length)];
  }
  return out;
}

function isIpv4OrHostWithPort(raw: string): boolean {
  if (/^https?:\/\//i.test(raw)) return true;
  if (/^\d{1,3}(?:\.\d{1,3}){3}(?::\d{1,5})?(?:\/.*)?$/.test(raw)) return true;
  if (/^(?:localhost|\[[0-9a-f:]+\])(?::\d{1,5})?(?:\/.*)?$/i.test(raw)) return true;
  if (/^[a-z0-9-]+(?:\.[a-z0-9-]+)+(?::\d{1,5})?(?:\/.*)?$/i.test(raw)) return true;
  return false;
}

/**
 * Parses a user-entered Host IP, `IP:Port`, or HTTP(S) URL into a normalized base URL
 * matching `contracts/stream-protocol.md` (defaults port to `9480` when omitted).
 * Returns `null` when `raw` looks like a short room code instead of a host address.
 */
export function parseDirectHostTarget(raw: string): string | null {
  const trimmed = raw.trim();
  if (!trimmed || !isIpv4OrHostWithPort(trimmed)) return null;

  const withScheme = /^https?:\/\//i.test(trimmed) ? trimmed : `http://${trimmed}`;
  try {
    const parsed = new URL(withScheme);
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return null;
    if (!parsed.hostname) return null;
    if (!parsed.port && !/^https:\/\//i.test(trimmed)) {
      parsed.port = String(STREAM_HTTP_PORT);
    }
    const cleanPath = parsed.pathname.replace(/\/+$/, '');
    return `${parsed.protocol}//${parsed.host}${cleanPath}`;
  } catch {
    return null;
  }
}

export function resolveStreamTarget(raw: string, explicitHostUrl?: string): StreamTarget | null {
  if (explicitHostUrl && explicitHostUrl.trim()) {
    const normalized = parseDirectHostTarget(explicitHostUrl);
    if (normalized) {
      return { kind: 'direct-http', value: normalized, hostUrl: normalized };
    }
  }
  const trimmed = raw.trim();
  if (!trimmed) return null;

  const directUrl = parseDirectHostTarget(trimmed);
  if (directUrl) {
    return { kind: 'direct-http', value: directUrl, hostUrl: directUrl };
  }

  const code = normalizeStreamCode(trimmed);
  if (!code) return null;
  return { kind: 'room-code', value: code, roomCode: code };
}

export function getPresetEncodingParams(preset: StreamQualityPreset): {
  fps: number;
  maxBitrateBps: number;
} {
  const profile = STREAM_PRESET_PROFILES[preset];
  return {
    fps: profile.fps,
    maxBitrateBps: profile.bitrateKbps * 1000,
  };
}

export async function fetchLanStreamIps(): Promise<string[]> {
  try {
    const res = await fetch('/__stream/info', { cache: 'no-store' });
    if (!res.ok) return [];
    const contentType = res.headers.get('content-type') || '';
    if (!contentType.includes('json')) return [];
    const data = (await res.json()) as { lanIps?: unknown };
    if (!Array.isArray(data.lanIps)) return [];
    return data.lanIps.filter((v): v is string => typeof v === 'string' && v.length > 0);
  } catch {
    return [];
  }
}

export async function fetchNativeHostInfo(hostBaseUrl: string): Promise<StreamHostInfo | null> {
  try {
    const res = await fetch(`${hostBaseUrl}/api/stream/info`, { cache: 'no-store' });
    if (!res.ok) return null;
    const data = await res.json();
    return parseStreamHostInfo(data);
  } catch {
    return null;
  }
}

export async function requestNativeHostPreset(
  hostBaseUrl: string,
  sessionToken: string,
  preset: StreamQualityPreset,
): Promise<boolean> {
  try {
    const res = await fetch(`${hostBaseUrl}/api/stream/preset`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Session-Token': sessionToken,
      },
      body: JSON.stringify({ sessionToken, preset }),
    });
    return res.ok;
  } catch {
    return false;
  }
}

function createViteLanAdapter(): WebStreamSignalingAdapter {
  return {
    kind: 'vite-lan',
    async getRoom(code: string): Promise<StreamRoomPayload | null> {
      const res = await fetch(`/__stream/room/${encodeURIComponent(code)}`, {
        cache: 'no-store',
      });
      if (!res.ok) return null;
      return (await res.json()) as StreamRoomPayload;
    },
    async postSignal(code, role, type, payload): Promise<void> {
      await fetch(`/__stream/room/${encodeURIComponent(code)}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ role, type, payload }),
      });
    },
  };
}

function asCandidateList(raw: unknown): RTCIceCandidateInit[] {
  if (!Array.isArray(raw)) return [];
  return raw.filter((item): item is RTCIceCandidateInit => Boolean(item && typeof item === 'object'));
}

function asSdpInit(raw: unknown): RTCSessionDescriptionInit | null {
  if (!raw || typeof raw !== 'object') return null;
  const rec = raw as { type?: unknown; sdp?: unknown };
  if (typeof rec.sdp !== 'string' || !rec.sdp) return null;
  const type = rec.type === 'offer' || rec.type === 'answer' ? rec.type : undefined;
  if (!type) return null;
  return { type, sdp: rec.sdp };
}

async function createFirestoreAdapter(): Promise<WebStreamSignalingAdapter | null> {
  const services = await getFirebaseServices();
  if (!services) return null;
  const { firestoreRequest } = services;

  // Keep per-side ICE caches so host & viewer writes stay isolated on distinct fields.
  const hostIceCache = new Map<string, RTCIceCandidateInit[]>();
  const viewerIceCache = new Map<string, RTCIceCandidateInit[]>();

  return {
    kind: 'firestore',
    async getRoom(code: string): Promise<StreamRoomPayload | null> {
      const res = await firestoreRequest(
        `documents/${REMOTE_ROOMS_COLLECTION}/${encodeURIComponent(code)}`,
        { method: 'GET' },
      );
      if (res.status === 404 || !res.ok) return null;
      const doc = (await res.json()) as FirestoreDocument;
      const data = decodeFirestoreDocument(doc);
      const offer = asSdpInit(data.streamOffer);
      const answer = asSdpInit(data.streamAnswer);
      const hostIce = asCandidateList(data.streamHostIce);
      const viewerIce = asCandidateList(data.streamViewerIce);
      const meta =
        data.streamMeta && typeof data.streamMeta === 'object'
          ? (data.streamMeta as Record<string, unknown>)
          : {};
      return {
        code,
        offer,
        answer,
        hostIce,
        viewerIce,
        preset: normalizeStreamQualityPreset(meta.preset) ?? undefined,
        seq: typeof meta.seq === 'number' ? meta.seq : 0,
        hostUpdatedAt: typeof meta.hostUpdatedAt === 'number' ? meta.hostUpdatedAt : 0,
        viewerUpdatedAt: typeof meta.viewerUpdatedAt === 'number' ? meta.viewerUpdatedAt : 0,
      };
    },
    async postSignal(code, role, type, payload): Promise<void> {
      const now = Date.now();
      const expiresAt = now + STREAM_ROOM_TTL_MS;
      const encodedCode = encodeURIComponent(code);

      if (type === 'reset') {
        hostIceCache.set(code, []);
        viewerIceCache.set(code, []);
        const mask = [
          'streamOffer',
          'streamAnswer',
          'streamHostIce',
          'streamViewerIce',
          'streamMeta',
          'expiresAt',
          'updatedAt',
        ]
          .map((f) => `updateMask.fieldPaths=${f}`)
          .join('&');
        await firestoreRequest(`documents/${REMOTE_ROOMS_COLLECTION}/${encodedCode}?${mask}`, {
          method: 'PATCH',
          body: JSON.stringify(
            encodeFirestoreFields({
              streamOffer: null,
              streamAnswer: null,
              streamHostIce: [],
              streamViewerIce: [],
              streamMeta: { hostUpdatedAt: now, viewerUpdatedAt: 0, seq: 1 },
              expiresAt,
              updatedAt: now,
            }),
          ),
        });
        return;
      }

      if (type === 'offer') {
        hostIceCache.set(code, []);
        const offerObj = asSdpInit(payload);
        const mask = [
          'streamOffer',
          'streamAnswer',
          'streamHostIce',
          'streamViewerIce',
          'streamMeta',
          'expiresAt',
          'updatedAt',
        ]
          .map((f) => `updateMask.fieldPaths=${f}`)
          .join('&');
        await firestoreRequest(`documents/${REMOTE_ROOMS_COLLECTION}/${encodedCode}?${mask}`, {
          method: 'PATCH',
          body: JSON.stringify(
            encodeFirestoreFields({
              streamOffer: offerObj,
              streamAnswer: null,
              streamHostIce: [],
              streamViewerIce: [],
              streamMeta: { hostUpdatedAt: now, seq: now },
              expiresAt,
              updatedAt: now,
            }),
          ),
        });
        return;
      }

      if (type === 'answer') {
        viewerIceCache.set(code, []);
        const answerObj = asSdpInit(payload);
        const mask = ['streamAnswer', 'streamViewerIce', 'expiresAt', 'updatedAt']
          .map((f) => `updateMask.fieldPaths=${f}`)
          .join('&');
        await firestoreRequest(`documents/${REMOTE_ROOMS_COLLECTION}/${encodedCode}?${mask}`, {
          method: 'PATCH',
          body: JSON.stringify(
            encodeFirestoreFields({
              streamAnswer: answerObj,
              streamViewerIce: [],
              expiresAt,
              updatedAt: now,
            }),
          ),
        });
        return;
      }

      if (type === 'ice' && payload && typeof payload === 'object') {
        const cache = role === 'host' ? hostIceCache : viewerIceCache;
        const fieldName = role === 'host' ? 'streamHostIce' : 'streamViewerIce';
        const list = cache.get(code) ?? [];
        if (list.length >= MAX_ICE_CANDIDATES) return;
        list.push(payload as RTCIceCandidateInit);
        cache.set(code, list);
        const mask = [fieldName, 'expiresAt', 'updatedAt']
          .map((f) => `updateMask.fieldPaths=${f}`)
          .join('&');
        await firestoreRequest(`documents/${REMOTE_ROOMS_COLLECTION}/${encodedCode}?${mask}`, {
          method: 'PATCH',
          body: JSON.stringify(
            encodeFirestoreFields({
              [fieldName]: list,
              expiresAt,
              updatedAt: now,
            }),
          ),
        });
      }
    },
  };
}

function isLikelyStaticCloudHost(): boolean {
  if (typeof window === 'undefined') return false;
  const host = window.location.hostname.toLowerCase();
  return host.endsWith('.github.io');
}

async function resolveWebSignalingAdapter(
  preferred?: WebStreamSignalingKind,
): Promise<WebStreamSignalingAdapter> {
  if (preferred === 'vite-lan') {
    return createViteLanAdapter();
  }
  if (preferred === 'firestore') {
    const fsAdapter = await createFirestoreAdapter();
    return fsAdapter ?? createViteLanAdapter();
  }

  // On static GitHub Pages, prefer Firestore when configured.
  if (isLikelyStaticCloudHost() && isFirebaseConfigured()) {
    const fsAdapter = await createFirestoreAdapter();
    if (fsAdapter) return fsAdapter;
  }

  // In local dev / LAN preview, probe `/__stream/info` first for zero-quota LAN signaling.
  const lanIps = await fetchLanStreamIps();
  if (lanIps.length > 0) {
    return createViteLanAdapter();
  }

  if (isFirebaseConfigured()) {
    const fsAdapter = await createFirestoreAdapter();
    if (fsAdapter) return fsAdapter;
  }

  return createViteLanAdapter();
}

export function preferH264Codec(transceiver: RTCRtpTransceiver): void {
  if (typeof RTCRtpSender === 'undefined' || typeof RTCRtpSender.getCapabilities !== 'function') {
    return;
  }
  if (typeof transceiver.setCodecPreferences !== 'function') return;
  const caps = RTCRtpSender.getCapabilities('video');
  if (!caps?.codecs?.length) return;
  const h264: RTCRtpCodec[] = [];
  const rest: RTCRtpCodec[] = [];
  for (const codec of caps.codecs) {
    if (codec.mimeType.toLowerCase() === 'video/h264') {
      h264.push(codec);
    } else {
      rest.push(codec);
    }
  }
  if (h264.length > 0) {
    try {
      transceiver.setCodecPreferences([...h264, ...rest]);
    } catch {
      // Ignore if the browser rejects reordering.
    }
  }
}

function emptyStats(): LanStreamStats {
  return {
    fps: 0,
    width: 0,
    height: 0,
    bitrateKbps: 0,
    codec: '',
    rttMs: null,
    jitterMs: null,
    framesDropped: 0,
    framesDecoded: 0,
    iceState: 'new',
    candidateType: '',
  };
}

function extractCodecName(report: RTCStatsReport, codecId: unknown): string {
  if (typeof codecId !== 'string') return '';
  const entry = report.get(codecId) as { mimeType?: string } | undefined;
  const mime = entry?.mimeType ?? '';
  return mime.includes('/') ? mime.split('/')[1].toUpperCase() : mime.toUpperCase();
}

function extractSelectedPairInfo(
  report: RTCStatsReport,
  role: 'host' | 'viewer',
): { rttMs: number | null; candidateType: string } {
  let selectedPair: Record<string, unknown> | undefined;
  report.forEach((stat) => {
    const rec = stat as unknown as Record<string, unknown>;
    if (rec.type === 'transport' && typeof rec.selectedCandidatePairId === 'string') {
      const pair = report.get(rec.selectedCandidatePairId) as unknown as
        | Record<string, unknown>
        | undefined;
      if (pair) selectedPair = pair;
    }
  });
  if (!selectedPair) {
    report.forEach((stat) => {
      const rec = stat as unknown as Record<string, unknown>;
      if (rec.type === 'candidate-pair' && rec.state === 'succeeded' && rec.nominated) {
        selectedPair = rec;
      }
    });
  }
  if (!selectedPair) return { rttMs: null, candidateType: '' };
  const rttSec =
    typeof selectedPair.currentRoundTripTime === 'number' ? selectedPair.currentRoundTripTime : null;
  const candId = role === 'host' ? selectedPair.localCandidateId : selectedPair.remoteCandidateId;
  const cand =
    typeof candId === 'string'
      ? (report.get(candId) as unknown as Record<string, unknown> | undefined)
      : undefined;
  return {
    rttMs: rttSec !== null ? Math.round(rttSec * 1000) : null,
    candidateType: typeof cand?.candidateType === 'string' ? cand.candidateType : '',
  };
}

async function applySenderEncoding(
  sender: RTCRtpSender | null,
  fps: number,
  maxBitrateBps: number,
): Promise<void> {
  if (!sender) return;
  try {
    const params = sender.getParameters();
    if (!params.encodings || params.encodings.length === 0) {
      params.encodings = [{}];
    }
    params.encodings[0].maxBitrate = maxBitrateBps;
    params.encodings[0].maxFramerate = fps;
    (params as unknown as { degradationPreference?: string }).degradationPreference =
      'maintain-framerate';
    await sender.setParameters(params);
  } catch {
    // Optional bitrate/fps hints may not be supported everywhere.
  }
}

function defaultViewerId(): string {
  try {
    const key = 'playhouse_stream_viewer_id';
    const existing = window.localStorage.getItem(key);
    if (existing) return existing;
    const generated = `rx-web-${Math.random().toString(36).slice(2, 10)}`;
    window.localStorage.setItem(key, generated);
    return generated;
  } catch {
    return `rx-web-${Math.random().toString(36).slice(2, 10)}`;
  }
}

export function createLanStreamHost(opts: LanStreamHostOptions): LanStreamHostHandle {
  const code = normalizeStreamCode(opts.roomCode) || generateStreamCode();
  let currentPreset: StreamQualityPreset = opts.preset ?? '1080p60';
  const initialEncoding = getPresetEncodingParams(currentPreset);
  let targetFps = Math.max(15, Math.min(60, opts.fps ?? initialEncoding.fps));
  let maxBitrateBps = Math.max(1_000_000, opts.maxBitrateBps ?? initialEncoding.maxBitrateBps);

  let stopped = false;
  let stream: MediaStream | null = null;
  let videoSender: RTCRtpSender | null = null;
  let pc: RTCPeerConnection | null = null;
  let controlChannel: RTCDataChannel | null = null;
  let driveChannel: RTCDataChannel | null = null;
  let adapter: WebStreamSignalingAdapter | null = null;
  let pollTimer: number | null = null;
  let statsTimer: number | null = null;
  let appliedAnswerSdp = '';
  let appliedViewerIceCount = 0;
  let lastBytesSent = 0;
  let lastStatsAt = 0;

  const emitStatus = (status: LanStreamStatus, message?: string) => {
    if (!stopped) opts.onStatusChange?.(status, message);
  };

  const cleanupPeer = () => {
    if (statsTimer !== null) {
      window.clearInterval(statsTimer);
      statsTimer = null;
    }
    try {
      controlChannel?.close();
    } catch {
      // Ignore close error.
    }
    controlChannel = null;
    try {
      driveChannel?.close();
    } catch {
      // Ignore close error.
    }
    driveChannel = null;
    videoSender = null;
    try {
      pc?.close();
    } catch {
      // Ignore close error.
    }
    pc = null;
    appliedAnswerSdp = '';
    appliedViewerIceCount = 0;
    lastBytesSent = 0;
    lastStatsAt = 0;
  };

  const handleControlMessage = (rawData: unknown) => {
    const msg: StreamControlMessage | null = parseStreamControlMessage(String(rawData));
    if (!msg) return;
    if (msg.action === 'preset') {
      applyPreset(msg.preset);
      opts.onPresetChange?.(msg.preset);
      return;
    }
    opts.onControlAction?.(msg.action);
  };

  const applyPreset = (nextPreset: StreamQualityPreset) => {
    currentPreset = nextPreset;
    const enc = getPresetEncodingParams(nextPreset);
    targetFps = enc.fps;
    maxBitrateBps = enc.maxBitrateBps;
    void applySenderEncoding(videoSender, targetFps, maxBitrateBps);
  };

  const sampleStats = async () => {
    if (!pc || stopped) return;
    try {
      const report = await pc.getStats();
      const next = emptyStats();
      next.iceState = pc.iceConnectionState;
      const pair = extractSelectedPairInfo(report, 'host');
      next.rttMs = pair.rttMs;
      next.candidateType = pair.candidateType;
      const now = performance.now();
      report.forEach((stat) => {
        const rec = stat as unknown as Record<string, unknown>;
        if (rec.type === 'outbound-rtp' && rec.kind === 'video') {
          next.fps = typeof rec.framesPerSecond === 'number' ? Math.round(rec.framesPerSecond) : 0;
          next.width = typeof rec.frameWidth === 'number' ? rec.frameWidth : 0;
          next.height = typeof rec.frameHeight === 'number' ? rec.frameHeight : 0;
          next.codec = extractCodecName(report, rec.codecId);
          const bytes = typeof rec.bytesSent === 'number' ? rec.bytesSent : 0;
          if (lastStatsAt > 0 && bytes >= lastBytesSent) {
            const dtSec = Math.max(0.1, (now - lastStatsAt) / 1000);
            next.bitrateKbps = Math.round(((bytes - lastBytesSent) * 8) / dtSec / 1000);
          }
          lastBytesSent = bytes;
          lastStatsAt = now;
        }
      });
      opts.onStats?.(next);
    } catch {
      // Ignore transient getStats failure.
    }
  };

  const startPeerOffer = async () => {
    if (stopped || !adapter) return;
    cleanupPeer();
    emitStatus('waiting', 'Waiting for viewer…');

    try {
      await adapter.postSignal(code, 'host', 'reset');
      if (!stream) {
        stream = opts.canvas.captureStream(targetFps);
      }
      const nextPc = new RTCPeerConnection({ iceServers: DEFAULT_ICE_SERVERS });
      pc = nextPc;

      const videoTrack = stream.getVideoTracks()[0];
      if (!videoTrack) {
        emitStatus('error', 'No video track from canvas.captureStream()');
        return;
      }
      const sender = nextPc.addTrack(videoTrack, stream);
      videoSender = sender;
      const transceiver = nextPc.getTransceivers().find((t) => t.sender === sender);
      if (transceiver) preferH264Codec(transceiver);
      await applySenderEncoding(sender, targetFps, maxBitrateBps);

      // Attach optional audio track when user opts in to audio capture.
      if (opts.audioStream) {
        for (const audioTrack of opts.audioStream.getAudioTracks()) {
          nextPc.addTrack(audioTrack, opts.audioStream);
        }
      }

      // `control` channel: ordered, reliable per contracts/stream-protocol.md §5.1.
      const ctrl = nextPc.createDataChannel('control', { ordered: true });
      controlChannel = ctrl;
      ctrl.onmessage = (ev) => handleControlMessage(ev.data);

      // `drive` channel: unordered, zero retransmits per contracts/stream-protocol.md §5.2.
      const drv = nextPc.createDataChannel('drive', { ordered: false, maxRetransmits: 0 });
      driveChannel = drv;
      drv.onmessage = (ev) => {
        const input = parseStreamDriveMessage(String(ev.data));
        if (input) opts.onDriveInput?.(input);
      };

      nextPc.onicecandidate = (ev) => {
        if (ev.candidate && !stopped && adapter) {
          void adapter.postSignal(code, 'host', 'ice', ev.candidate.toJSON());
        }
      };

      nextPc.oniceconnectionstatechange = () => {
        if (stopped || pc !== nextPc) return;
        const st = nextPc.iceConnectionState;
        if (st === 'connected' || st === 'completed') {
          emitStatus('live');
        } else if (st === 'checking') {
          emitStatus('connecting');
        } else if (st === 'disconnected') {
          emitStatus('reconnecting');
        } else if (st === 'failed' || st === 'closed') {
          void startPeerOffer();
        }
      };

      const offer = await nextPc.createOffer();
      await nextPc.setLocalDescription(offer);
      await adapter.postSignal(code, 'host', 'offer', offer);
      statsTimer = window.setInterval(() => void sampleStats(), STATS_INTERVAL_MS);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Failed to start WebRTC stream';
      emitStatus('error', msg);
    }
  };

  const poll = async () => {
    if (stopped || !pc || !adapter) return;
    try {
      const room = await adapter.getRoom(code);
      if (!room || stopped || !pc) return;

      if (room.answer?.sdp && room.answer.sdp !== appliedAnswerSdp) {
        if (appliedAnswerSdp !== '') {
          await startPeerOffer();
          return;
        }
        appliedAnswerSdp = room.answer.sdp;
        emitStatus('connecting');
        await pc.setRemoteDescription(new RTCSessionDescription(room.answer));
      }

      if (appliedAnswerSdp && room.viewerIce.length > appliedViewerIceCount) {
        for (let i = appliedViewerIceCount; i < room.viewerIce.length; i++) {
          const cand = room.viewerIce[i];
          if (cand) {
            await pc.addIceCandidate(new RTCIceCandidate(cand)).catch(() => {});
          }
        }
        appliedViewerIceCount = room.viewerIce.length;
      }
    } catch {
      // Transient signaling poll error; retry next tick.
    }
  };

  void resolveWebSignalingAdapter(opts.signaling).then((resolved) => {
    if (stopped) return;
    adapter = resolved;
    opts.onTransportReady?.(resolved.kind);
    void startPeerOffer();
    const intervalMs =
      resolved.kind === 'firestore' ? FIRESTORE_POLL_INTERVAL_MS : POLL_INTERVAL_MS;
    pollTimer = window.setInterval(() => void poll(), intervalMs);
  });

  return {
    roomCode: code,
    setQualityPreset: (nextPreset: StreamQualityPreset) => {
      applyPreset(nextPreset);
      opts.onPresetChange?.(nextPreset);
    },
    stop: () => {
      stopped = true;
      if (pollTimer !== null) {
        window.clearInterval(pollTimer);
        pollTimer = null;
      }
      cleanupPeer();
      if (stream) {
        for (const track of stream.getTracks()) track.stop();
        stream = null;
      }
      emitStatus('idle');
    },
  };
}

function attachViewerMediaHandlers(
  pc: RTCPeerConnection,
  videoElement: HTMLVideoElement,
  isStopped: () => boolean,
): void {
  const remoteStream = new MediaStream();
  pc.ontrack = (ev) => {
    if (isStopped()) return;
    if (ev.streams && ev.streams[0]) {
      videoElement.srcObject = ev.streams[0];
    } else {
      remoteStream.addTrack(ev.track);
      videoElement.srcObject = remoteStream;
    }
    void videoElement.play().catch(() => {});
  };
}

function sampleViewerStats(
  pc: RTCPeerConnection | null,
  videoElement: HTMLVideoElement,
  prev: { bytes: number; at: number },
  onStats?: (stats: LanStreamStats) => void,
): Promise<void> {
  if (!pc) return Promise.resolve();
  return pc
    .getStats()
    .then((report) => {
      const next = emptyStats();
      next.iceState = pc.iceConnectionState;
      const pair = extractSelectedPairInfo(report, 'viewer');
      next.rttMs = pair.rttMs;
      next.candidateType = pair.candidateType;
      const now = performance.now();
      report.forEach((stat) => {
        const rec = stat as unknown as Record<string, unknown>;
        if (rec.type === 'inbound-rtp' && rec.kind === 'video') {
          next.fps = typeof rec.framesPerSecond === 'number' ? Math.round(rec.framesPerSecond) : 0;
          next.width = typeof rec.frameWidth === 'number' ? rec.frameWidth : 0;
          next.height = typeof rec.frameHeight === 'number' ? rec.frameHeight : 0;
          next.framesDropped = typeof rec.framesDropped === 'number' ? rec.framesDropped : 0;
          next.framesDecoded = typeof rec.framesDecoded === 'number' ? rec.framesDecoded : 0;
          next.jitterMs =
            typeof rec.jitter === 'number' ? Math.round(rec.jitter * 1000 * 10) / 10 : null;
          next.codec = extractCodecName(report, rec.codecId);
          const bytes = typeof rec.bytesReceived === 'number' ? rec.bytesReceived : 0;
          if (prev.at > 0 && bytes >= prev.bytes) {
            const dtSec = Math.max(0.1, (now - prev.at) / 1000);
            next.bitrateKbps = Math.round(((bytes - prev.bytes) * 8) / dtSec / 1000);
          }
          prev.bytes = bytes;
          prev.at = now;
        }
      });
      if (next.width === 0 && videoElement.videoWidth > 0) {
        next.width = videoElement.videoWidth;
        next.height = videoElement.videoHeight;
      }
      onStats?.(next);
    })
    .catch(() => {
      // Ignore transient getStats failure.
    });
}

function createDirectNativeViewer(
  hostBaseUrl: string,
  opts: LanStreamViewerOptions,
): LanStreamViewerHandle {
  let stopped = false;
  let pc: RTCPeerConnection | null = null;
  let controlChannel: RTCDataChannel | null = null;
  let driveChannel: RTCDataChannel | null = null;
  let statsTimer: number | null = null;
  let sessionToken = '';
  const statsPrev = { bytes: 0, at: 0 };

  const emitStatus = (status: LanStreamStatus, message?: string) => {
    if (!stopped) opts.onStatusChange?.(status, message);
  };

  const cleanupPeer = () => {
    if (statsTimer !== null) {
      window.clearInterval(statsTimer);
      statsTimer = null;
    }
    try {
      controlChannel?.close();
    } catch {
      // Ignore close error.
    }
    controlChannel = null;
    try {
      driveChannel?.close();
    } catch {
      // Ignore close error.
    }
    driveChannel = null;
    try {
      pc?.close();
    } catch {
      // Ignore close error.
    }
    pc = null;
    statsPrev.bytes = 0;
    statsPrev.at = 0;
  };

  const connect = async () => {
    if (stopped) return;
    cleanupPeer();
    opts.onTransportReady?.('direct-http');
    emitStatus('connecting', `Connecting to ${hostBaseUrl}…`);

    const info = await fetchNativeHostInfo(hostBaseUrl);
    if (stopped) return;
    if (info) {
      opts.onHostInfo?.(info);
    }

    try {
      const nextPc = new RTCPeerConnection({ iceServers: [] });
      pc = nextPc;
      nextPc.addTransceiver('video', { direction: 'recvonly' });
      nextPc.addTransceiver('audio', { direction: 'recvonly' });
      attachViewerMediaHandlers(nextPc, opts.videoElement, () => stopped);

      controlChannel = nextPc.createDataChannel('control', { ordered: true });
      driveChannel = nextPc.createDataChannel('drive', { ordered: false, maxRetransmits: 0 });
      nextPc.ondatachannel = (ev) => {
        if (ev.channel.label === 'control') controlChannel = ev.channel;
        else if (ev.channel.label === 'drive') driveChannel = ev.channel;
      };

      const queuedCandidates: RTCIceCandidateInit[] = [];
      nextPc.onicecandidate = (ev) => {
        if (!ev.candidate || stopped) return;
        const json = ev.candidate.toJSON();
        if (!sessionToken) {
          queuedCandidates.push(json);
          return;
        }
        void fetch(`${hostBaseUrl}/api/stream/ice`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Session-Token': sessionToken,
          },
          body: JSON.stringify({
            sessionToken,
            candidate: json.candidate,
            sdpMid: json.sdpMid,
            sdpMLineIndex: json.sdpMLineIndex,
          }),
        })
          .then((res) => {
            if (res.status === 409 && !stopped) {
              cleanupPeer();
              emitStatus('replaced', 'Replaced by another viewer');
            }
          })
          .catch(() => {});
      };

      nextPc.oniceconnectionstatechange = () => {
        if (stopped || pc !== nextPc) return;
        const st = nextPc.iceConnectionState;
        if (st === 'connected' || st === 'completed') emitStatus('live');
        else if (st === 'checking') emitStatus('connecting');
        else if (st === 'disconnected') emitStatus('reconnecting');
        else if (st === 'failed') emitStatus('error', 'WebRTC ICE connection failed');
      };

      const offer = await nextPc.createOffer();
      await nextPc.setLocalDescription(offer);

      const res = await fetch(`${hostBaseUrl}/api/stream/offer`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          viewerId: opts.viewerId || defaultViewerId(),
          viewerName: opts.viewerName || 'Web Receiver',
          type: 'offer',
          sdp: offer.sdp,
          preset: opts.preset ?? '1080p60',
          replace: Boolean(opts.replace),
        }),
      });

      const body = (await res.json().catch(() => ({}))) as NativeOfferResponse;
      if (stopped) return;

      if (res.status === 409) {
        cleanupPeer();
        if (body.error === 'replaced') {
          emitStatus('replaced', 'Replaced by another viewer');
        } else {
          emitStatus('busy', 'Host already has an active viewer');
        }
        return;
      }

      if (!res.ok || !body.sdp) {
        cleanupPeer();
        emitStatus('error', body.error || `Signaling failed (HTTP ${res.status})`);
        return;
      }

      sessionToken = body.sessionToken ?? '';
      await nextPc.setRemoteDescription(
        new RTCSessionDescription({ type: 'answer', sdp: body.sdp }),
      );

      if (Array.isArray(body.iceCandidates)) {
        for (const cand of body.iceCandidates) {
          if (cand?.candidate) {
            await nextPc.addIceCandidate(new RTCIceCandidate(cand)).catch(() => {});
          }
        }
      }

      if (sessionToken && queuedCandidates.length > 0) {
        for (const cand of queuedCandidates.splice(0)) {
          void fetch(`${hostBaseUrl}/api/stream/ice`, {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'X-Session-Token': sessionToken,
            },
            body: JSON.stringify({
              sessionToken,
              candidate: cand.candidate,
              sdpMid: cand.sdpMid,
              sdpMLineIndex: cand.sdpMLineIndex,
            }),
          }).catch(() => {});
        }
      }

      statsTimer = window.setInterval(
        () => void sampleViewerStats(pc, opts.videoElement, statsPrev, opts.onStats),
        STATS_INTERVAL_MS,
      );
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Unable to reach PC Host';
      emitStatus('error', msg);
    }
  };

  void connect();

  return {
    roomCode: '',
    target: hostBaseUrl,
    sendControl: (action) => {
      if (controlChannel && controlChannel.readyState === 'open') {
        controlChannel.send(JSON.stringify({ action }));
      }
    },
    setQualityPreset: async (preset) => {
      if (controlChannel && controlChannel.readyState === 'open') {
        controlChannel.send(JSON.stringify({ action: 'preset', preset }));
      }
      if (sessionToken) {
        await requestNativeHostPreset(hostBaseUrl, sessionToken, preset);
      }
    },
    sendDriveInput: (input) => {
      if (driveChannel && driveChannel.readyState === 'open') {
        driveChannel.send(JSON.stringify(sanitizeStreamDriveMessage(input)));
      }
    },
    stop: () => {
      stopped = true;
      cleanupPeer();
      opts.videoElement.srcObject = null;
    },
  };
}

function createRoomCodeViewer(
  code: string,
  opts: LanStreamViewerOptions,
): LanStreamViewerHandle {
  let stopped = false;
  let pc: RTCPeerConnection | null = null;
  let controlChannel: RTCDataChannel | null = null;
  let driveChannel: RTCDataChannel | null = null;
  let adapter: WebStreamSignalingAdapter | null = null;
  let pollTimer: number | null = null;
  let statsTimer: number | null = null;
  let appliedOfferSdp = '';
  let appliedHostIceCount = 0;
  const statsPrev = { bytes: 0, at: 0 };

  const emitStatus = (status: LanStreamStatus, message?: string) => {
    if (!stopped) opts.onStatusChange?.(status, message);
  };

  const cleanupPeer = () => {
    if (statsTimer !== null) {
      window.clearInterval(statsTimer);
      statsTimer = null;
    }
    try {
      controlChannel?.close();
    } catch {
      // Ignore close error.
    }
    controlChannel = null;
    try {
      driveChannel?.close();
    } catch {
      // Ignore close error.
    }
    driveChannel = null;
    try {
      pc?.close();
    } catch {
      // Ignore close error.
    }
    pc = null;
    appliedHostIceCount = 0;
    statsPrev.bytes = 0;
    statsPrev.at = 0;
  };

  const handleOffer = async (offer: RTCSessionDescriptionInit) => {
    if (!adapter) return;
    cleanupPeer();
    appliedOfferSdp = offer.sdp ?? '';
    emitStatus('connecting');

    const nextPc = new RTCPeerConnection({ iceServers: DEFAULT_ICE_SERVERS });
    pc = nextPc;
    attachViewerMediaHandlers(nextPc, opts.videoElement, () => stopped);

    nextPc.ondatachannel = (ev) => {
      if (ev.channel.label === 'control') controlChannel = ev.channel;
      else if (ev.channel.label === 'drive') driveChannel = ev.channel;
    };

    nextPc.onicecandidate = (ev) => {
      if (ev.candidate && !stopped && adapter) {
        void adapter.postSignal(code, 'viewer', 'ice', ev.candidate.toJSON());
      }
    };

    nextPc.oniceconnectionstatechange = () => {
      if (stopped || pc !== nextPc) return;
      const st = nextPc.iceConnectionState;
      if (st === 'connected' || st === 'completed') emitStatus('live');
      else if (st === 'checking') emitStatus('connecting');
      else if (st === 'disconnected') emitStatus('reconnecting');
      else if (st === 'failed') emitStatus('error', 'WebRTC ICE failed');
    };

    try {
      await nextPc.setRemoteDescription(new RTCSessionDescription(offer));
      const answer = await nextPc.createAnswer();
      await nextPc.setLocalDescription(answer);
      await adapter.postSignal(code, 'viewer', 'answer', answer);
      statsTimer = window.setInterval(
        () => void sampleViewerStats(pc, opts.videoElement, statsPrev, opts.onStats),
        STATS_INTERVAL_MS,
      );
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Failed to answer stream offer';
      emitStatus('error', msg);
    }
  };

  const poll = async () => {
    if (stopped || !code || !adapter) return;
    try {
      const room = await adapter.getRoom(code);
      if (!room || stopped) return;

      if (room.offer?.sdp && room.offer.sdp !== appliedOfferSdp) {
        await handleOffer(room.offer);
      }

      if (pc && appliedOfferSdp && room.hostIce.length > appliedHostIceCount) {
        for (let i = appliedHostIceCount; i < room.hostIce.length; i++) {
          const cand = room.hostIce[i];
          if (cand) {
            await pc.addIceCandidate(new RTCIceCandidate(cand)).catch(() => {});
          }
        }
        appliedHostIceCount = room.hostIce.length;
      }
    } catch {
      // Transient signaling poll error; retry next tick.
    }
  };

  emitStatus('waiting', `Waiting for host ${code}…`);
  void resolveWebSignalingAdapter(opts.signaling).then((resolved) => {
    if (stopped) return;
    adapter = resolved;
    opts.onTransportReady?.(resolved.kind);
    void poll();
    const intervalMs =
      resolved.kind === 'firestore' ? FIRESTORE_POLL_INTERVAL_MS : POLL_INTERVAL_MS;
    pollTimer = window.setInterval(() => void poll(), intervalMs);
  });

  return {
    roomCode: code,
    target: code,
    sendControl: (action) => {
      if (controlChannel && controlChannel.readyState === 'open') {
        controlChannel.send(JSON.stringify({ action }));
      }
    },
    setQualityPreset: async (preset) => {
      if (controlChannel && controlChannel.readyState === 'open') {
        controlChannel.send(JSON.stringify({ action: 'preset', preset }));
      }
    },
    sendDriveInput: (input) => {
      if (driveChannel && driveChannel.readyState === 'open') {
        driveChannel.send(JSON.stringify(sanitizeStreamDriveMessage(input)));
      }
    },
    stop: () => {
      stopped = true;
      if (pollTimer !== null) {
        window.clearInterval(pollTimer);
        pollTimer = null;
      }
      cleanupPeer();
      opts.videoElement.srcObject = null;
    },
  };
}

export function createLanStreamViewer(opts: LanStreamViewerOptions): LanStreamViewerHandle {
  const target = resolveStreamTarget(opts.roomCode ?? '', opts.hostUrl);
  if (!target) {
    opts.onStatusChange?.('idle', 'Enter Host IP or stream code');
    return {
      roomCode: '',
      target: '',
      sendControl: () => {},
      setQualityPreset: async () => {},
      sendDriveInput: () => {},
      stop: () => {},
    };
  }

  if (target.kind === 'direct-http' && target.hostUrl) {
    return createDirectNativeViewer(target.hostUrl, opts);
  }
  return createRoomCodeViewer(target.roomCode ?? '', opts);
}
