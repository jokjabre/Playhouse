/**
 * Canonical constants, types, parsers, and sanitizers matching
 * `contracts/stream-protocol.md` (v1). Headless — zero React imports.
 */

export const STREAM_PROTOCOL_VERSION = 1;
export const STREAM_HTTP_PORT = 9480;
export const STREAM_DISCOVERY_UDP_PORT = 9481;
export const MDNS_SERVICE_TYPE = '_playhouse._tcp';

export const STREAM_QUALITY_PRESETS = ['1080p60', '720p60', 'auto'] as const;
export type StreamQualityPreset = (typeof STREAM_QUALITY_PRESETS)[number];

export interface StreamPresetProfile {
  width: number;
  height: number;
  fps: number;
  bitrateKbps: number;
}

export const STREAM_PRESET_PROFILES: Record<StreamQualityPreset, StreamPresetProfile> = {
  '1080p60': { width: 1920, height: 1080, fps: 60, bitrateKbps: 12000 },
  '720p60': { width: 1280, height: 720, fps: 60, bitrateKbps: 6000 },
  auto: { width: 1280, height: 720, fps: 60, bitrateKbps: 6000 },
};

export interface StreamDiscoveryBeacon {
  type: 'playhouse-host';
  ver: number;
  hostId: string;
  name: string;
  ip: string;
  httpPort: number;
  wsPort: number;
  res: string;
  fps: number;
  busy: boolean;
  encoder?: string;
  preset?: StreamQualityPreset;
}

export interface StreamHostInfo {
  ver: number;
  hostId: string;
  name: string;
  lanIps: string[];
  httpPort: number;
  wsPort: number;
  busy: boolean;
  encoder: string;
  preset: StreamQualityPreset;
  res: string;
  width: number;
  height: number;
  fps: number;
  audioCodec: string;
  videoCodec: string;
  presets: StreamQualityPreset[];
}

export type StreamControlMessage =
  | { action: 'pause' }
  | { action: 'next' }
  | { action: 'shuffle' }
  | { action: 'preset'; preset: StreamQualityPreset };

export interface StreamDriveMessage {
  steer: number;
  throttle: number;
  brake: boolean;
  airPitch: number;
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function safeJsonParse(raw: string): unknown | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  try {
    return JSON.parse(trimmed);
  } catch {
    return null;
  }
}

function clampFinite(value: unknown, min: number, max: number, fallback: number): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) return fallback;
  return Math.max(min, Math.min(max, value));
}

function parsePort(value: unknown, allowZero: boolean, fallback: number): number | null {
  if (typeof value !== 'number' || !Number.isFinite(value)) return fallback;
  const port = Math.trunc(value);
  if (port === 0 && allowZero) return 0;
  if (port < 1 || port > 65535) return null;
  return port;
}

export function normalizeStreamQualityPreset(raw: unknown): StreamQualityPreset | null {
  if (typeof raw !== 'string') return null;
  const clean = raw.trim().toLowerCase();
  if (clean === '1080p60' || clean === '720p60' || clean === 'auto') {
    return clean;
  }
  return null;
}

export function parseStreamDiscoveryBeacon(rawJson: string, fallbackIp = ''): StreamDiscoveryBeacon | null {
  const parsed = safeJsonParse(rawJson);
  if (!isPlainObject(parsed)) return null;

  if (parsed.type !== undefined && parsed.type !== 'playhouse-host') {
    return null;
  }

  const ver = typeof parsed.ver === 'number' && Number.isFinite(parsed.ver) ? Math.trunc(parsed.ver) : 0;
  if (ver < 1) return null;

  const hostId = typeof parsed.hostId === 'string' ? parsed.hostId.trim() : '';
  const name = typeof parsed.name === 'string' ? parsed.name.trim().slice(0, 64) : '';
  if (!hostId || !name) return null;

  const rawIp = typeof parsed.ip === 'string' ? parsed.ip.trim() : '';
  const ip = rawIp || fallbackIp.trim();
  if (!ip) return null;

  const httpPort = parsePort(parsed.httpPort, false, STREAM_HTTP_PORT);
  const wsPort = parsePort(parsed.wsPort, true, 0);
  if (httpPort === null || wsPort === null) return null;

  const res = typeof parsed.res === 'string' && parsed.res.trim() ? parsed.res.trim() : '1920x1080';
  const fps = Math.round(clampFinite(parsed.fps, 1, 120, 60));
  const busy = parsed.busy === true;

  const beacon: StreamDiscoveryBeacon = {
    type: 'playhouse-host',
    ver,
    hostId,
    name,
    ip,
    httpPort,
    wsPort,
    res,
    fps,
    busy,
  };

  if (typeof parsed.encoder === 'string' && parsed.encoder.trim()) {
    beacon.encoder = parsed.encoder.trim();
  }
  const preset = normalizeStreamQualityPreset(parsed.preset);
  if (preset) {
    beacon.preset = preset;
  }
  return beacon;
}

export function parseStreamHostInfo(raw: unknown): StreamHostInfo | null {
  const obj = typeof raw === 'string' ? safeJsonParse(raw) : raw;
  if (!isPlainObject(obj)) return null;

  const ver = typeof obj.ver === 'number' && Number.isFinite(obj.ver) ? Math.trunc(obj.ver) : 0;
  if (ver < 1) return null;

  const hostId = typeof obj.hostId === 'string' ? obj.hostId.trim() : '';
  const name = typeof obj.name === 'string' ? obj.name.trim() : '';
  if (!hostId || !name) return null;

  const lanIps = Array.isArray(obj.lanIps)
    ? obj.lanIps.filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
    : [];
  const httpPort = parsePort(obj.httpPort, false, STREAM_HTTP_PORT) ?? STREAM_HTTP_PORT;
  const wsPort = parsePort(obj.wsPort, true, 0) ?? 0;
  const preset = normalizeStreamQualityPreset(obj.preset) ?? '1080p60';
  const width = Math.round(clampFinite(obj.width, 160, 7680, STREAM_PRESET_PROFILES[preset].width));
  const height = Math.round(clampFinite(obj.height, 90, 4320, STREAM_PRESET_PROFILES[preset].height));
  const fps = Math.round(clampFinite(obj.fps, 1, 120, 60));
  const res = typeof obj.res === 'string' && obj.res.trim() ? obj.res.trim() : `${width}x${height}`;

  const presets = Array.isArray(obj.presets)
    ? obj.presets
        .map((p) => normalizeStreamQualityPreset(p))
        .filter((p): p is StreamQualityPreset => p !== null)
    : [...STREAM_QUALITY_PRESETS];

  return {
    ver,
    hostId,
    name,
    lanIps,
    httpPort,
    wsPort,
    busy: obj.busy === true,
    encoder: typeof obj.encoder === 'string' ? obj.encoder : '',
    preset,
    res,
    width,
    height,
    fps,
    audioCodec: typeof obj.audioCodec === 'string' ? obj.audioCodec : 'opus',
    videoCodec: typeof obj.videoCodec === 'string' ? obj.videoCodec : 'h264',
    presets: presets.length > 0 ? presets : [...STREAM_QUALITY_PRESETS],
  };
}

export function parseStreamControlMessage(rawJson: string): StreamControlMessage | null {
  const parsed = safeJsonParse(rawJson);
  if (!isPlainObject(parsed)) return null;

  const action = parsed.action;
  if (action === 'pause' || action === 'next' || action === 'shuffle') {
    return { action };
  }
  if (action === 'preset') {
    const preset = normalizeStreamQualityPreset(parsed.preset);
    if (!preset) return null;
    return { action: 'preset', preset };
  }
  return null;
}

export function parseStreamDriveMessage(rawJson: string): StreamDriveMessage | null {
  const parsed = safeJsonParse(rawJson);
  if (!isPlainObject(parsed)) return null;

  const steer = clampFinite(parsed.steer, -1, 1, Number.NaN);
  if (!Number.isFinite(steer)) return null;

  const throttle = clampFinite(parsed.throttle, 0, 1, 0);
  let brake = false;
  if (typeof parsed.brake === 'boolean') {
    brake = parsed.brake;
  } else if (typeof parsed.brake === 'number' && Number.isFinite(parsed.brake)) {
    brake = parsed.brake >= 0.5;
  }
  const airPitch = clampFinite(parsed.airPitch, -1, 1, 0);

  return { steer, throttle, brake, airPitch };
}

export function sanitizeStreamDriveMessage(input: StreamDriveMessage): StreamDriveMessage {
  return {
    steer: clampFinite(input.steer, -1, 1, 0),
    throttle: clampFinite(input.throttle, 0, 1, 0),
    brake: Boolean(input.brake),
    airPitch: clampFinite(input.airPitch, -1, 1, 0),
  };
}

export interface FirestoreStreamIceCandidate {
  offerId?: string;
  candidate: string;
  sdpMid: string;
  sdpMLineIndex: number;
}

export interface FirestoreStreamHostState {
  active: boolean;
  hostId: string;
  name: string;
  encoder: string;
  preset: StreamQualityPreset;
  width: number;
  height: number;
  fps: number;
  busy: boolean;
  httpPort: number;
  updatedAt: number;
}

export interface FirestoreStreamAnswer {
  offerId: string;
  ok: boolean;
  sessionToken: string;
  type: 'answer';
  sdp: string;
  preset: StreamQualityPreset;
  busy: boolean;
  canReplace: boolean;
  error: string;
  hostIce: FirestoreStreamIceCandidate[];
  answeredAt: number;
}

export function parseFirestoreStreamHost(raw: unknown): FirestoreStreamHostState | null {
  if (!isPlainObject(raw)) return null;
  const preset = normalizeStreamQualityPreset(raw.preset) ?? '1080p60';
  const width = Math.round(clampFinite(raw.width, 160, 7680, STREAM_PRESET_PROFILES[preset].width));
  const height = Math.round(clampFinite(raw.height, 90, 4320, STREAM_PRESET_PROFILES[preset].height));
  const fps = Math.round(clampFinite(raw.fps, 1, 120, 60));
  const httpPort = parsePort(raw.httpPort, false, STREAM_HTTP_PORT) ?? STREAM_HTTP_PORT;
  return {
    active: raw.active === true,
    hostId: typeof raw.hostId === 'string' ? raw.hostId.trim() : '',
    name: typeof raw.name === 'string' && raw.name.trim() ? raw.name.trim() : 'Playhouse PC',
    encoder: typeof raw.encoder === 'string' ? raw.encoder : '',
    preset,
    width,
    height,
    fps,
    busy: raw.busy === true,
    httpPort,
    updatedAt: typeof raw.updatedAt === 'number' && Number.isFinite(raw.updatedAt) ? raw.updatedAt : 0,
  };
}

export function parseFirestoreStreamAnswer(raw: unknown): FirestoreStreamAnswer | null {
  if (!isPlainObject(raw)) return null;
  const offerId = typeof raw.offerId === 'string' ? raw.offerId.trim() : '';
  if (!offerId) return null;
  const preset = normalizeStreamQualityPreset(raw.preset) ?? '1080p60';
  const hostIce: FirestoreStreamIceCandidate[] = [];
  if (Array.isArray(raw.hostIce)) {
    for (const item of raw.hostIce) {
      if (!isPlainObject(item)) continue;
      const candidate = typeof item.candidate === 'string' ? item.candidate.trim() : '';
      if (!candidate) continue;
      hostIce.push({
        candidate,
        sdpMid: typeof item.sdpMid === 'string' ? item.sdpMid : '0',
        sdpMLineIndex:
          typeof item.sdpMLineIndex === 'number' && Number.isFinite(item.sdpMLineIndex)
            ? Math.trunc(item.sdpMLineIndex)
            : 0,
      });
    }
  }
  return {
    offerId,
    ok: raw.ok === true,
    sessionToken: typeof raw.sessionToken === 'string' ? raw.sessionToken : '',
    type: 'answer',
    sdp: typeof raw.sdp === 'string' ? raw.sdp : '',
    preset,
    busy: raw.busy === true,
    canReplace: raw.canReplace !== false,
    error: typeof raw.error === 'string' ? raw.error : '',
    hostIce,
    answeredAt:
      typeof raw.answeredAt === 'number' && Number.isFinite(raw.answeredAt) ? raw.answeredAt : 0,
  };
}

function isLoopbackHostname(hostname: string): boolean {
  const clean = hostname.toLowerCase();
  return clean === 'localhost' || clean === '127.0.0.1' || clean === '[::1]' || clean === '::1';
}

export function isMixedContentHttpTarget(targetUrl: string, pageProtocol: string): boolean {
  if (pageProtocol.toLowerCase() !== 'https:') return false;
  try {
    const parsed = new URL(targetUrl);
    if (parsed.protocol !== 'http:') return false;
    return !isLoopbackHostname(parsed.hostname);
  } catch {
    return false;
  }
}

export function getDefaultStreamPresetForViewport(
  screenWidth: number,
  screenHeight: number,
  devicePixelRatio = 1,
): StreamQualityPreset {
  if (!Number.isFinite(screenWidth) || !Number.isFinite(screenHeight) || screenWidth <= 0 || screenHeight <= 0) {
    return '1080p60';
  }
  const dpr = Number.isFinite(devicePixelRatio) && devicePixelRatio > 1 ? devicePixelRatio : 1;
  const maxPhysicalDim = Math.max(screenWidth, screenHeight) * dpr;
  return maxPhysicalDim < 1440 ? '720p60' : '1080p60';
}
