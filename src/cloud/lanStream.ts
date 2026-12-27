/**
 * Headless WebRTC streaming receiver client (Web Receiver for Native Host & Firestore rooms).
 * Implements `contracts/stream-protocol.md` (v1) — zero React imports.
 *
 * Supported signaling transports:
 *  1. Direct Native Host HTTP (`http://<host-ip>:9480/api/stream/*`) for watching
 *     the Linux PC native GPU Host directly from any browser.
 *  2. Optional Firebase Firestore (`remote_rooms/{code}`) room-code signaling.
 */

import { getFirebaseServices, isFirebaseConfigured } from './firebaseClient';
import {
  decodeFirestoreDocument,
  encodeFirestoreFields,
  type FirestoreDocument,
} from './firestoreRest';
import {
  type FirestoreStreamAnswer,
  type FirestoreStreamHostState,
  type FirestoreStreamIceCandidate,
  STREAM_HTTP_PORT,
  type StreamDriveMessage,
  type StreamHostInfo,
  type StreamQualityPreset,
  isMixedContentHttpTarget,
  parseFirestoreStreamAnswer,
  parseFirestoreStreamHost,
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

export type WebStreamSignalingKind = 'firestore';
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

interface FirestoreStreamOfferPayload {
  offerId: string;
  viewerId: string;
  viewerName: string;
  type: 'offer';
  sdp: string;
  preset: StreamQualityPreset;
  replace: boolean;
  createdAt: number;
}

interface StreamRoomPayload {
  code: string;
  streamHost: FirestoreStreamHostState | null;
  streamAnswer: FirestoreStreamAnswer | null;
  streamViewerIce: FirestoreStreamIceCandidate[];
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
  postOffer: (code: string, offer: FirestoreStreamOfferPayload) => Promise<void>;
  postViewerIce: (code: string, iceList: FirestoreStreamIceCandidate[]) => Promise<void>;
}

const STREAM_CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const FIRESTORE_POLL_INTERVAL_MS = 650;
const ICE_FLUSH_DEBOUNCE_MS = 150;
const STATS_INTERVAL_MS = 1000;
const REMOTE_ROOMS_COLLECTION = 'remote_rooms';
const STREAM_ROOM_TTL_MS = 60 * 60 * 1000;
const MAX_ICE_CANDIDATES = 64;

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

function formatWatchCode(code: string): string {
  if (code.length <= 3) return code;
  return `${code.slice(0, 3)}-${code.slice(3)}`;
}

function generateOfferId(): string {
  return `off-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`;
}

function hostStateToStreamHostInfo(host: FirestoreStreamHostState): StreamHostInfo {
  return {
    ver: 1,
    hostId: host.hostId || 'pc-host',
    name: host.name || 'Playhouse PC',
    lanIps: [],
    httpPort: host.httpPort,
    wsPort: 0,
    busy: host.busy,
    encoder: host.encoder,
    preset: host.preset,
    res: `${host.width}x${host.height}`,
    width: host.width,
    height: host.height,
    fps: host.fps,
    audioCodec: 'opus',
    videoCodec: 'h264',
    presets: ['1080p60', '720p60', 'auto'],
  };
}

function asViewerIceList(raw: unknown): FirestoreStreamIceCandidate[] {
  if (!Array.isArray(raw)) return [];
  const out: FirestoreStreamIceCandidate[] = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const rec = item as Record<string, unknown>;
    const candidate = typeof rec.candidate === 'string' ? rec.candidate.trim() : '';
    if (!candidate) continue;
    out.push({
      offerId: typeof rec.offerId === 'string' ? rec.offerId : undefined,
      candidate,
      sdpMid: typeof rec.sdpMid === 'string' ? rec.sdpMid : '0',
      sdpMLineIndex:
        typeof rec.sdpMLineIndex === 'number' && Number.isFinite(rec.sdpMLineIndex)
          ? Math.trunc(rec.sdpMLineIndex)
          : 0,
    });
  }
  return out;
}

async function createFirestoreAdapter(): Promise<WebStreamSignalingAdapter | null> {
  const services = await getFirebaseServices();
  if (!services) return null;
  const { firestoreRequest } = services;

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
      return {
        code,
        streamHost: parseFirestoreStreamHost(data.streamHost),
        streamAnswer: parseFirestoreStreamAnswer(data.streamAnswer),
        streamViewerIce: asViewerIceList(data.streamViewerIce),
      };
    },
    async postOffer(code: string, offer: FirestoreStreamOfferPayload): Promise<void> {
      const now = Date.now();
      const expiresAt = now + STREAM_ROOM_TTL_MS;
      const encodedCode = encodeURIComponent(code);
      const mask = ['streamOffer', 'streamViewerIce', 'expiresAt', 'updatedAt']
        .map((f) => `updateMask.fieldPaths=${f}`)
        .join('&');
      await firestoreRequest(`documents/${REMOTE_ROOMS_COLLECTION}/${encodedCode}?${mask}`, {
        method: 'PATCH',
        body: JSON.stringify(
          encodeFirestoreFields({
            streamOffer: offer,
            streamViewerIce: [],
            expiresAt,
            updatedAt: now,
          }),
        ),
      });
    },
    async postViewerIce(code: string, iceList: FirestoreStreamIceCandidate[]): Promise<void> {
      const now = Date.now();
      const expiresAt = now + STREAM_ROOM_TTL_MS;
      const encodedCode = encodeURIComponent(code);
      const mask = ['streamViewerIce', 'expiresAt', 'updatedAt']
        .map((f) => `updateMask.fieldPaths=${f}`)
        .join('&');
      await firestoreRequest(`documents/${REMOTE_ROOMS_COLLECTION}/${encodedCode}?${mask}`, {
        method: 'PATCH',
        body: JSON.stringify(
          encodeFirestoreFields({
            streamViewerIce: iceList.slice(0, MAX_ICE_CANDIDATES),
            expiresAt,
            updatedAt: now,
          }),
        ),
      });
    },
  };
}

async function resolveWebSignalingAdapter(): Promise<WebStreamSignalingAdapter | null> {
  if (!isFirebaseConfigured()) {
    return null;
  }
  return createFirestoreAdapter();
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

    if (
      typeof window !== 'undefined' &&
      isMixedContentHttpTarget(hostBaseUrl, window.location.protocol)
    ) {
      emitStatus(
        'error',
        'This browser blocks HTTP LAN requests from HTTPS. Enter the 6-character Watch Code from the PC Host instead.',
      );
      return;
    }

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
  let iceFlushTimer: number | null = null;
  let statsTimer: number | null = null;
  let sentOfferId = '';
  let appliedAnswer = false;
  let offerInFlight = false;
  let viewerIceBuffer: FirestoreStreamIceCandidate[] = [];
  const statsPrev = { bytes: 0, at: 0 };

  const emitStatus = (status: LanStreamStatus, message?: string) => {
    if (!stopped) opts.onStatusChange?.(status, message);
  };

  const stopPolling = () => {
    if (pollTimer !== null) {
      window.clearInterval(pollTimer);
      pollTimer = null;
    }
  };

  const stopIceFlush = () => {
    if (iceFlushTimer !== null) {
      window.clearTimeout(iceFlushTimer);
      iceFlushTimer = null;
    }
  };

  const cleanupPeer = () => {
    stopIceFlush();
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

  const flushViewerIce = () => {
    iceFlushTimer = null;
    if (stopped || !adapter || !sentOfferId || viewerIceBuffer.length === 0) return;
    void adapter.postViewerIce(code, viewerIceBuffer.slice(0, MAX_ICE_CANDIDATES)).catch(() => {});
  };

  const scheduleViewerIceFlush = () => {
    if (iceFlushTimer !== null || stopped) return;
    iceFlushTimer = window.setTimeout(flushViewerIce, ICE_FLUSH_DEBOUNCE_MS);
  };

  const verifyDisconnectReason = async (iceState: RTCIceConnectionState) => {
    if (stopped || !adapter || !sentOfferId) return;
    const room = await adapter.getRoom(code).catch(() => null);
    if (stopped) return;
    if (room?.streamAnswer && room.streamAnswer.offerId !== sentOfferId) {
      cleanupPeer();
      stopPolling();
      emitStatus('replaced', 'Replaced by another viewer');
      return;
    }
    if (room?.streamHost && !room.streamHost.active) {
      cleanupPeer();
      stopPolling();
      emitStatus('error', 'PC Host stopped streaming');
      return;
    }
    if (iceState === 'failed') {
      emitStatus(
        'error',
        'WebRTC ICE failed — ensure this device is on the same Wi-Fi/LAN as the PC Host.',
      );
    } else {
      emitStatus('reconnecting');
    }
  };

  const sendOffer = async () => {
    if (stopped || !adapter || offerInFlight || sentOfferId) return;
    offerInFlight = true;
    emitStatus('connecting', `Negotiating stream ${formatWatchCode(code)}…`);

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

      const offerId = generateOfferId();
      sentOfferId = offerId;
      appliedAnswer = false;
      viewerIceBuffer = [];

      nextPc.onicecandidate = (ev) => {
        if (!ev.candidate || stopped || viewerIceBuffer.length >= MAX_ICE_CANDIDATES) return;
        const json = ev.candidate.toJSON();
        if (!json.candidate) return;
        viewerIceBuffer.push({
          offerId,
          candidate: json.candidate,
          sdpMid: json.sdpMid ?? '0',
          sdpMLineIndex: typeof json.sdpMLineIndex === 'number' ? json.sdpMLineIndex : 0,
        });
        scheduleViewerIceFlush();
      };

      nextPc.oniceconnectionstatechange = () => {
        if (stopped || pc !== nextPc) return;
        const st = nextPc.iceConnectionState;
        if (st === 'connected' || st === 'completed') {
          stopPolling();
          emitStatus('live');
        } else if (st === 'checking') {
          emitStatus('connecting');
        } else if (st === 'disconnected' || st === 'failed') {
          void verifyDisconnectReason(st);
        }
      };

      const offer = await nextPc.createOffer();
      await nextPc.setLocalDescription(offer);
      if (!offer.sdp || stopped) return;

      await adapter.postOffer(code, {
        offerId,
        viewerId: opts.viewerId || defaultViewerId(),
        viewerName: opts.viewerName || 'Web Receiver',
        type: 'offer',
        sdp: offer.sdp,
        preset: opts.preset ?? '1080p60',
        replace: Boolean(opts.replace),
        createdAt: Date.now(),
      });
      if (viewerIceBuffer.length > 0) {
        scheduleViewerIceFlush();
      }
    } catch (err) {
      cleanupPeer();
      sentOfferId = '';
      const msg = err instanceof Error ? err.message : 'Failed to send stream offer';
      emitStatus('error', msg);
    } finally {
      offerInFlight = false;
    }
  };

  const applyAnswer = async (answer: FirestoreStreamAnswer) => {
    if (!pc || stopped || appliedAnswer) return;
    appliedAnswer = true;

    if (answer.busy) {
      cleanupPeer();
      stopPolling();
      emitStatus('busy', 'Host already has an active viewer');
      return;
    }
    if (!answer.ok || !answer.sdp) {
      cleanupPeer();
      stopPolling();
      emitStatus('error', answer.error || 'PC Host rejected stream offer');
      return;
    }

    try {
      await pc.setRemoteDescription(new RTCSessionDescription({ type: 'answer', sdp: answer.sdp }));
      for (const cand of answer.hostIce) {
        if (cand.candidate) {
          await pc
            .addIceCandidate(
              new RTCIceCandidate({
                candidate: cand.candidate,
                sdpMid: cand.sdpMid,
                sdpMLineIndex: cand.sdpMLineIndex,
              }),
            )
            .catch(() => {});
        }
      }
      statsTimer = window.setInterval(
        () => void sampleViewerStats(pc, opts.videoElement, statsPrev, opts.onStats),
        STATS_INTERVAL_MS,
      );
    } catch (err) {
      cleanupPeer();
      stopPolling();
      const msg = err instanceof Error ? err.message : 'Failed to apply host SDP answer';
      emitStatus('error', msg);
    }
  };

  const poll = async () => {
    if (stopped || !code || !adapter) return;
    try {
      const room = await adapter.getRoom(code);
      if (stopped) return;

      if (room?.streamHost) {
        opts.onHostInfo?.(hostStateToStreamHostInfo(room.streamHost));
      }

      if (!sentOfferId) {
        if (!room?.streamHost?.active) {
          emitStatus('waiting', `Waiting for PC Host (${formatWatchCode(code)}) to start streaming…`);
          return;
        }
        await sendOffer();
        return;
      }

      if (!appliedAnswer && room?.streamAnswer && room.streamAnswer.offerId === sentOfferId) {
        await applyAnswer(room.streamAnswer);
      }
    } catch {
      // Transient signaling poll error; retry next tick.
    }
  };

  if (code.length !== 6) {
    emitStatus(
      'error',
      'Watch Code must be 6 characters (for example K7M-9P2), or enter a Native Host IP:port.',
    );
    return {
      roomCode: code,
      target: code,
      sendControl: () => {},
      setQualityPreset: async () => {},
      sendDriveInput: () => {},
      stop: () => {},
    };
  }

  emitStatus('waiting', `Waiting for PC Host (${formatWatchCode(code)}) to start streaming…`);
  void resolveWebSignalingAdapter().then((resolved) => {
    if (stopped) return;
    if (!resolved) {
      emitStatus(
        'error',
        'Watch-code signaling requires Firebase configuration, or enter a Native Host IP:port.',
      );
      return;
    }
    adapter = resolved;
    opts.onTransportReady?.(resolved.kind);
    void poll();
    pollTimer = window.setInterval(() => void poll(), FIRESTORE_POLL_INTERVAL_MS);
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
      stopPolling();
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
