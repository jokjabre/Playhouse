/**
 * Canonical constants, types, parsers, and sanitizers matching
 * `contracts/stream-protocol.md` (v1). Headless — zero React imports.
 */

export const STREAM_PROTOCOL_VERSION = 1;
export const STREAM_HTTP_PORT = 9480;
export const STREAM_DISCOVERY_UDP_PORT = 9481;
export const STREAM_WS_BRIDGE_PORT = 9482;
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

export interface WsCommandEnvelope {
  id?: string | number;
  method: string;
  args: unknown[];
}

export interface WsEventEnvelope {
  event: string;
  payload: Record<string, unknown>;
}

export interface WsAckEnvelope {
  id: string | number;
  ok: boolean;
  error?: string;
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
  const wsPort = parsePort(parsed.wsPort, true, STREAM_WS_BRIDGE_PORT);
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
  const wsPort = parsePort(obj.wsPort, true, STREAM_WS_BRIDGE_PORT) ?? STREAM_WS_BRIDGE_PORT;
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

export function encodeWsCommandEnvelope(
  method: string,
  args: unknown[] = [],
  id?: string | number,
): string {
  const envelope: Record<string, unknown> = { method, args };
  if (id !== undefined) envelope.id = id;
  return JSON.stringify(envelope);
}

export function parseWsCommandEnvelope(rawJson: string): WsCommandEnvelope | null {
  const parsed = safeJsonParse(rawJson);
  if (!isPlainObject(parsed)) return null;

  const method = typeof parsed.method === 'string' ? parsed.method.trim() : '';
  if (!method) return null;

  const args = Array.isArray(parsed.args) ? parsed.args : [];
  if (parsed.args !== undefined && !Array.isArray(parsed.args)) {
    return null;
  }

  const out: WsCommandEnvelope = { method, args };
  if (typeof parsed.id === 'string' || (typeof parsed.id === 'number' && Number.isFinite(parsed.id))) {
    out.id = parsed.id;
  }
  return out;
}

export function parseWsEventEnvelope(rawJson: string): WsEventEnvelope | null {
  const parsed = safeJsonParse(rawJson);
  if (!isPlainObject(parsed)) return null;

  const event = typeof parsed.event === 'string' ? parsed.event.trim() : '';
  if (!event) return null;

  if (!isPlainObject(parsed.payload)) return null;
  return { event, payload: parsed.payload };
}

export function parseWsAckEnvelope(rawJson: string): WsAckEnvelope | null {
  const parsed = safeJsonParse(rawJson);
  if (!isPlainObject(parsed)) return null;

  const hasId =
    typeof parsed.id === 'string' || (typeof parsed.id === 'number' && Number.isFinite(parsed.id));
  if (!hasId || typeof parsed.ok !== 'boolean') return null;

  const ack: WsAckEnvelope = { id: parsed.id as string | number, ok: parsed.ok };
  if (typeof parsed.error === 'string' && parsed.error.length > 0) {
    ack.error = parsed.error;
  }
  return ack;
}
