/**
 * Headless WebRTC LAN video streaming client (host + viewer).
 * Uses same-origin `/__stream/*` signaling middleware (zero React imports).
 */

export type LanStreamStatus =
  | 'idle'
  | 'waiting'
  | 'connecting'
  | 'live'
  | 'reconnecting'
  | 'error';

export type LanStreamControlAction = 'pause' | 'next' | 'shuffle';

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

export interface LanStreamHostOptions {
  roomCode: string;
  canvas: HTMLCanvasElement;
  fps?: number;
  maxBitrateBps?: number;
  onStatusChange?: (status: LanStreamStatus, message?: string) => void;
  onStats?: (stats: LanStreamStats) => void;
  onControlAction?: (action: LanStreamControlAction) => void;
}

export interface LanStreamHostHandle {
  roomCode: string;
  stop: () => void;
}

export interface LanStreamViewerOptions {
  roomCode: string;
  videoElement: HTMLVideoElement;
  onStatusChange?: (status: LanStreamStatus, message?: string) => void;
  onStats?: (stats: LanStreamStats) => void;
}

export interface LanStreamViewerHandle {
  roomCode: string;
  sendControl: (action: LanStreamControlAction) => void;
  stop: () => void;
}

interface StreamRoomPayload {
  code: string;
  offer: RTCSessionDescriptionInit | null;
  answer: RTCSessionDescriptionInit | null;
  hostIce: RTCIceCandidateInit[];
  viewerIce: RTCIceCandidateInit[];
  seq: number;
  hostUpdatedAt?: number;
  viewerUpdatedAt?: number;
}

const STREAM_CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const POLL_INTERVAL_MS = 250;
const STATS_INTERVAL_MS = 1000;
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

export async function fetchLanStreamIps(): Promise<string[]> {
  try {
    const res = await fetch('/__stream/info', { cache: 'no-store' });
    if (!res.ok) return [];
    const data = (await res.json()) as { lanIps?: unknown };
    if (!Array.isArray(data.lanIps)) return [];
    return data.lanIps.filter((v): v is string => typeof v === 'string' && v.length > 0);
  } catch {
    return [];
  }
}

async function postSignal(
  code: string,
  role: 'host' | 'viewer',
  type: 'offer' | 'answer' | 'ice' | 'reset',
  payload?: unknown,
): Promise<void> {
  await fetch(`/__stream/room/${encodeURIComponent(code)}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ role, type, payload }),
  });
}

async function getRoom(code: string): Promise<StreamRoomPayload | null> {
  const res = await fetch(`/__stream/room/${encodeURIComponent(code)}`, { cache: 'no-store' });
  if (!res.ok) return null;
  return (await res.json()) as StreamRoomPayload;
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

function parseControlAction(raw: unknown): LanStreamControlAction | null {
  if (raw === 'pause' || raw === 'next' || raw === 'shuffle') return raw;
  return null;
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
      const pair = report.get(rec.selectedCandidatePairId) as unknown as Record<string, unknown> | undefined;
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
  const rttSec = typeof selectedPair.currentRoundTripTime === 'number' ? selectedPair.currentRoundTripTime : null;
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

export function createLanStreamHost(opts: LanStreamHostOptions): LanStreamHostHandle {
  const code = normalizeStreamCode(opts.roomCode) || generateStreamCode();
  const targetFps = Math.max(15, Math.min(60, opts.fps ?? 60));
  const maxBitrateBps = Math.max(1_000_000, opts.maxBitrateBps ?? 10_000_000);

  let stopped = false;
  let stream: MediaStream | null = null;
  let pc: RTCPeerConnection | null = null;
  let controlChannel: RTCDataChannel | null = null;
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
    if (stopped) return;
    cleanupPeer();
    emitStatus('waiting', 'Waiting for viewer…');

    try {
      await postSignal(code, 'host', 'reset');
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
      const transceiver = nextPc.getTransceivers().find((t) => t.sender === sender);
      if (transceiver) preferH264Codec(transceiver);

      try {
        const params = sender.getParameters();
        if (!params.encodings || params.encodings.length === 0) {
          params.encodings = [{}];
        }
        params.encodings[0].maxBitrate = maxBitrateBps;
        params.encodings[0].maxFramerate = targetFps;
        (params as unknown as { degradationPreference?: string }).degradationPreference =
          'maintain-framerate';
        await sender.setParameters(params);
      } catch {
        // Optional bitrate/fps hints may not be supported everywhere.
      }

      const dc = nextPc.createDataChannel('control', { ordered: false, maxRetransmits: 0 });
      controlChannel = dc;
      dc.onmessage = (ev) => {
        try {
          const parsed = JSON.parse(String(ev.data)) as { action?: unknown };
          const action = parseControlAction(parsed.action);
          if (action) opts.onControlAction?.(action);
        } catch {
          // Ignore malformed control payload.
        }
      };

      nextPc.onicecandidate = (ev) => {
        if (ev.candidate && !stopped) {
          void postSignal(code, 'host', 'ice', ev.candidate.toJSON());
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
      await postSignal(code, 'host', 'offer', offer);
      statsTimer = window.setInterval(() => void sampleStats(), STATS_INTERVAL_MS);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Failed to start WebRTC stream';
      emitStatus('error', msg);
    }
  };

  const poll = async () => {
    if (stopped || !pc) return;
    try {
      const room = await getRoom(code);
      if (!room || stopped || !pc) return;

      if (room.answer?.sdp && room.answer.sdp !== appliedAnswerSdp) {
        if (appliedAnswerSdp !== '') {
          // A fresh viewer reloaded and answered; re-offer cleanly.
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
      // Transient LAN poll error; retry next tick.
    }
  };

  void startPeerOffer();
  pollTimer = window.setInterval(() => void poll(), POLL_INTERVAL_MS);

  return {
    roomCode: code,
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

export function createLanStreamViewer(opts: LanStreamViewerOptions): LanStreamViewerHandle {
  const code = normalizeStreamCode(opts.roomCode);
  let stopped = false;
  let pc: RTCPeerConnection | null = null;
  let controlChannel: RTCDataChannel | null = null;
  let pollTimer: number | null = null;
  let statsTimer: number | null = null;
  let appliedOfferSdp = '';
  let appliedHostIceCount = 0;
  let lastBytesReceived = 0;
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
      pc?.close();
    } catch {
      // Ignore close error.
    }
    pc = null;
    appliedHostIceCount = 0;
    lastBytesReceived = 0;
    lastStatsAt = 0;
  };

  const sampleStats = async () => {
    if (!pc || stopped) return;
    try {
      const report = await pc.getStats();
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
          if (lastStatsAt > 0 && bytes >= lastBytesReceived) {
            const dtSec = Math.max(0.1, (now - lastStatsAt) / 1000);
            next.bitrateKbps = Math.round(((bytes - lastBytesReceived) * 8) / dtSec / 1000);
          }
          lastBytesReceived = bytes;
          lastStatsAt = now;
        }
      });
      if (next.width === 0 && opts.videoElement.videoWidth > 0) {
        next.width = opts.videoElement.videoWidth;
        next.height = opts.videoElement.videoHeight;
      }
      opts.onStats?.(next);
    } catch {
      // Ignore transient getStats failure.
    }
  };

  const handleOffer = async (offer: RTCSessionDescriptionInit) => {
    cleanupPeer();
    appliedOfferSdp = offer.sdp ?? '';
    emitStatus('connecting');

    const nextPc = new RTCPeerConnection({ iceServers: DEFAULT_ICE_SERVERS });
    pc = nextPc;

    nextPc.ontrack = (ev) => {
      if (stopped) return;
      const [remoteStream] = ev.streams;
      if (remoteStream) {
        opts.videoElement.srcObject = remoteStream;
      } else {
        opts.videoElement.srcObject = new MediaStream([ev.track]);
      }
      void opts.videoElement.play().catch(() => {});
    };

    nextPc.ondatachannel = (ev) => {
      if (ev.channel.label === 'control') {
        controlChannel = ev.channel;
      }
    };

    nextPc.onicecandidate = (ev) => {
      if (ev.candidate && !stopped) {
        void postSignal(code, 'viewer', 'ice', ev.candidate.toJSON());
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
      } else if (st === 'failed') {
        emitStatus('error', 'WebRTC ICE failed');
      }
    };

    try {
      await nextPc.setRemoteDescription(new RTCSessionDescription(offer));
      const answer = await nextPc.createAnswer();
      await nextPc.setLocalDescription(answer);
      await postSignal(code, 'viewer', 'answer', answer);
      statsTimer = window.setInterval(() => void sampleStats(), STATS_INTERVAL_MS);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Failed to answer stream offer';
      emitStatus('error', msg);
    }
  };

  const poll = async () => {
    if (stopped || !code) return;
    try {
      const room = await getRoom(code);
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
      // Transient LAN poll error; retry next tick.
    }
  };

  emitStatus(code ? 'waiting' : 'idle', code ? `Waiting for host ${code}…` : 'Enter stream code');
  if (code) {
    void poll();
    pollTimer = window.setInterval(() => void poll(), POLL_INTERVAL_MS);
  }

  return {
    roomCode: code,
    sendControl: (action) => {
      if (controlChannel && controlChannel.readyState === 'open') {
        controlChannel.send(JSON.stringify({ action }));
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
