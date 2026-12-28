import type { ViewportFraming } from '../types';

export type RecordingFormat = 'mp4' | 'webm';
export type RecorderStatus = 'idle' | 'recording' | 'finalizing';

interface FramedRect {
  width: number;
  height: number;
  offsetX: number;
  offsetY: number;
}

interface RecorderEvent {
  type: 'saved' | 'error';
  filename?: string;
  message?: string;
}

interface WebRecorderBridgeApi {
  isSupported: () => boolean;
  isFormatSupported: (format: string) => boolean;
  setFraming: (framing: string) => string;
  getFraming: () => string;
  start: (fileNameBase: string, format: string) => boolean;
  stop: () => void;
  getStateJson: () => string;
  takeEventJson: () => string;
}

interface RecorderHostWindow extends Window {
  __playhouseWebRecorder?: WebRecorderBridgeApi;
}

const MP4_VIDEO_ONLY_MIME_TYPES = ['video/mp4;codecs=avc1', 'video/mp4'] as const;
const WEBM_VIDEO_ONLY_MIME_TYPES = [
  'video/webm;codecs=vp9',
  'video/webm;codecs=vp8',
  'video/webm',
] as const;
const MP4_VIDEO_AUDIO_MIME_TYPES = ['video/mp4;codecs=avc1,mp4a.40.2', 'video/mp4'] as const;
const WEBM_VIDEO_AUDIO_MIME_TYPES = [
  'video/webm;codecs=vp9,opus',
  'video/webm;codecs=vp8,opus',
  'video/webm',
] as const;

const TARGET_FPS = 60;
const VIDEO_BITS_PER_SECOND = 6_000_000;
const TIMESLICE_MS = 250;
const STOP_NUDGE_MS = 1500;
const STOP_TIMEOUT_MS = 4000;
const DOWNLOAD_REVOKE_DELAY_MS = 30_000;
const MAX_DPR = 2;

// Reference-counted AudioNode.prototype.connect tap so Godot's AudioWorklet/ScriptProcessor
// output is mirrored into a MediaStreamDestinationNode without disrupting normal playback.
let audioTapRefCount = 0;
let originalAudioNodeConnect: AudioNode['connect'] | null = null;
let tappedAudioStream: MediaStream | null = null;
let tappedAudioCtx: BaseAudioContext | null = null;
let tappedAudioDest: MediaStreamAudioDestinationNode | null = null;

function ensureAudioTap(): void {
  audioTapRefCount += 1;
  if (audioTapRefCount > 1) return;
  if (typeof AudioNode === 'undefined' || typeof AudioNode.prototype.connect !== 'function') {
    return;
  }

  originalAudioNodeConnect = AudioNode.prototype.connect;
  const orig = originalAudioNodeConnect as (
    this: AudioNode,
    destination: AudioNode | AudioParam,
    outputIndex?: number,
    inputIndex?: number,
  ) => AudioNode | void;

  AudioNode.prototype.connect = function patchedConnect(
    this: AudioNode,
    destination: AudioNode | AudioParam,
    outputIndex?: number,
    inputIndex?: number,
  ): AudioNode | void {
    const result = orig.call(this, destination, outputIndex, inputIndex);
    try {
      const ctx = this.context;
      if (ctx && destination === ctx.destination && ctx instanceof AudioContext) {
        if (tappedAudioCtx !== ctx || !tappedAudioDest) {
          tappedAudioCtx = ctx;
          tappedAudioDest = ctx.createMediaStreamDestination();
          tappedAudioStream = tappedAudioDest.stream;
        }
        orig.call(this, tappedAudioDest, outputIndex ?? 0);
      }
    } catch {
      // Never break Godot's audio graph if tapping fails on a restricted browser.
    }
    return result;
  } as AudioNode['connect'];
}

function releaseAudioTap(): void {
  if (audioTapRefCount <= 0) return;
  audioTapRefCount -= 1;
  if (audioTapRefCount > 0) return;

  if (originalAudioNodeConnect && typeof AudioNode !== 'undefined') {
    AudioNode.prototype.connect = originalAudioNodeConnect;
  }
  originalAudioNodeConnect = null;
  tappedAudioCtx = null;
  tappedAudioDest = null;
  tappedAudioStream = null;
}

function normalizeFraming(raw: string): ViewportFraming {
  const clean = raw.trim().toLowerCase();
  if (clean === '16:9') return '16:9';
  if (clean === '9:16') return '9:16';
  return 'fill';
}

function normalizeFormat(raw: string): RecordingFormat {
  return raw.trim().toLowerCase() === 'webm' ? 'webm' : 'mp4';
}

function toEvenPixels(value: number): number {
  const rounded = Math.max(2, Math.floor(value));
  return rounded - (rounded % 2);
}

function computeFramedRect(containerW: number, containerH: number, framing: ViewportFraming): FramedRect {
  const safeW = Math.max(2, containerW);
  const safeH = Math.max(2, containerH);
  if (framing === 'fill') {
    return { width: safeW, height: safeH, offsetX: 0, offsetY: 0 };
  }
  const targetAspect = framing === '16:9' ? 16 / 9 : 9 / 16;
  const containerAspect = safeW / safeH;
  if (containerAspect > targetAspect) {
    const height = safeH;
    const width = Math.min(safeW, height * targetAspect);
    return { width, height, offsetX: (safeW - width) * 0.5, offsetY: 0 };
  }
  const width = safeW;
  const height = Math.min(safeH, width / targetAspect);
  return { width, height, offsetX: 0, offsetY: (safeH - height) * 0.5 };
}

function getFormatCandidates(format: RecordingFormat, hasAudio: boolean): readonly string[] {
  if (format === 'mp4') {
    return hasAudio ? MP4_VIDEO_AUDIO_MIME_TYPES : MP4_VIDEO_ONLY_MIME_TYPES;
  }
  return hasAudio ? WEBM_VIDEO_AUDIO_MIME_TYPES : WEBM_VIDEO_ONLY_MIME_TYPES;
}

function isMediaRecorderSupported(): boolean {
  return (
    typeof MediaRecorder !== 'undefined' &&
    typeof HTMLCanvasElement !== 'undefined' &&
    typeof HTMLCanvasElement.prototype.captureStream === 'function'
  );
}

function isFormatSupportedInternal(format: RecordingFormat, hasAudio = false): boolean {
  if (!isMediaRecorderSupported() || typeof MediaRecorder.isTypeSupported !== 'function') {
    return false;
  }
  return getFormatCandidates(format, hasAudio).some((mime) => MediaRecorder.isTypeSupported(mime));
}

function pickSupportedMimeType(hasAudio: boolean, preferred: RecordingFormat): string {
  if (typeof MediaRecorder === 'undefined' || typeof MediaRecorder.isTypeSupported !== 'function') {
    return '';
  }
  const fallback: RecordingFormat = preferred === 'mp4' ? 'webm' : 'mp4';
  const candidates = [
    ...getFormatCandidates(preferred, hasAudio),
    ...getFormatCandidates(fallback, hasAudio),
  ];
  for (const mime of candidates) {
    if (MediaRecorder.isTypeSupported(mime)) {
      return mime;
    }
  }
  return '';
}

function normalizeContainerMimeType(mimeType: string): string {
  const base = mimeType.split(';', 1)[0]?.trim().toLowerCase() ?? '';
  if (base === 'video/mp4') return 'video/mp4';
  if (base === 'video/webm') return 'video/webm';
  return mimeType.toLowerCase().includes('mp4') ? 'video/mp4' : 'video/webm';
}

function buildSuggestedFilename(fileNameBase: string, mimeType: string): string {
  const safeBase =
    fileNameBase
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9_-]+/g, '-')
      .replace(/^-+|-+$/g, '') || 'playhouse';
  const ext = normalizeContainerMimeType(mimeType) === 'video/mp4' ? 'mp4' : 'webm';
  const now = new Date();
  const stamp = [
    now.getFullYear(),
    String(now.getMonth() + 1).padStart(2, '0'),
    String(now.getDate()).padStart(2, '0'),
    '-',
    String(now.getHours()).padStart(2, '0'),
    String(now.getMinutes()).padStart(2, '0'),
    String(now.getSeconds()).padStart(2, '0'),
  ].join('');
  return `${safeBase}-${stamp}.${ext}`;
}

function triggerVideoDownload(blob: Blob, filename: string): void {
  if (typeof document === 'undefined' || typeof URL === 'undefined') return;
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  link.style.display = 'none';
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  window.setTimeout(() => {
    URL.revokeObjectURL(url);
  }, DOWNLOAD_REVOKE_DELAY_MS);
}

function createRecorderInstance(stream: MediaStream, mimeType: string): MediaRecorder {
  const attempts: MediaRecorderOptions[] = [];
  if (mimeType) {
    attempts.push({ mimeType, videoBitsPerSecond: VIDEO_BITS_PER_SECOND });
    attempts.push({ mimeType });
  }
  attempts.push({ videoBitsPerSecond: VIDEO_BITS_PER_SECOND });
  attempts.push({});

  let lastErr: unknown = null;
  for (const opts of attempts) {
    try {
      return new MediaRecorder(stream, opts);
    } catch (err) {
      lastErr = err;
    }
  }
  throw lastErr instanceof Error ? lastErr : new Error('Failed to initialize MediaRecorder.');
}

function extractRecorderErrorMessage(event: Event): string {
  const errObj = (event as Event & { error?: { name?: string; message?: string } }).error;
  if (errObj?.message) return errObj.message;
  if (errObj?.name) return `MediaRecorder error: ${errObj.name}`;
  return `MediaRecorder error: ${event.type}`;
}

/**
 * Installs the Web canvas framing manager, WebAudio master tap, and MediaRecorder bridge
 * on `window.__playhouseWebRecorder` for the unified Godot 4.4 Web Host (`/?play`).
 * Call before loading `playhouse.js` so initial canvas sizing and audio tapping are active.
 */
export function installWebRecorderHost(
  container: HTMLElement,
  canvas: HTMLCanvasElement,
): () => void {
  ensureAudioTap();

  let framing: ViewportFraming = 'fill';
  let status: RecorderStatus = 'idle';
  let recorder: MediaRecorder | null = null;
  let canvasStream: MediaStream | null = null;
  let chunks: Blob[] = [];
  let activeMimeType = 'video/webm';
  let activeFileNameBase = 'playhouse';
  let startedAtMs = 0;
  let finalElapsedSec = 0;
  let lastErrorMsg = '';
  let nudgeTimer: ReturnType<typeof setTimeout> | null = null;
  let hardTimer: ReturnType<typeof setTimeout> | null = null;
  let disposed = false;
  const events: RecorderEvent[] = [];

  const pushEvent = (ev: RecorderEvent) => {
    events.push(ev);
    if (events.length > 16) events.shift();
  };

  const clearStopTimers = () => {
    if (nudgeTimer !== null) {
      clearTimeout(nudgeTimer);
      nudgeTimer = null;
    }
    if (hardTimer !== null) {
      clearTimeout(hardTimer);
      hardTimer = null;
    }
  };

  const stopCanvasTracks = () => {
    if (!canvasStream) return;
    for (const track of canvasStream.getTracks()) {
      try {
        track.stop();
      } catch {
        // Ignore already-stopped track errors.
      }
    }
    canvasStream = null;
  };

  const resetActiveState = (instance: MediaRecorder | null) => {
    clearStopTimers();
    if (instance) {
      instance.ondataavailable = null;
      instance.onstop = null;
      instance.onerror = null;
    }
    recorder = null;
    chunks = [];
    lastErrorMsg = '';
    stopCanvasTracks();
    status = 'idle';
  };

  const applyFramingLayout = () => {
    if (disposed) return;
    const isCanvasFullscreen = document.fullscreenElement === canvas;
    const containerW = isCanvasFullscreen
      ? window.innerWidth
      : container.clientWidth || window.innerWidth;
    const containerH = Math.max(
      1,
      isCanvasFullscreen ? window.innerHeight : container.clientHeight || window.innerHeight,
    );
    const rect = computeFramedRect(containerW, containerH, framing);
    const dpr = Math.min(MAX_DPR, Math.max(1, window.devicePixelRatio || 1));
    const nextWidth = toEvenPixels(rect.width * dpr);
    const nextHeight = toEvenPixels(rect.height * dpr);

    canvas.style.position = 'absolute';
    canvas.style.left = `${rect.offsetX}px`;
    canvas.style.top = `${rect.offsetY}px`;
    canvas.style.width = `${rect.width}px`;
    canvas.style.height = `${rect.height}px`;
    if (canvas.width !== nextWidth) {
      canvas.width = nextWidth;
    }
    if (canvas.height !== nextHeight) {
      canvas.height = nextHeight;
    }
  };

  const getElapsedSec = (): number => {
    if (status === 'recording') {
      return Math.max(0, (performance.now() - startedAtMs) / 1000);
    }
    if (status === 'finalizing') {
      return finalElapsedSec;
    }
    return 0;
  };

  const finalizeRecording = (instance: MediaRecorder, errMessage?: string) => {
    if (recorder !== instance) return;
    const mime = normalizeContainerMimeType(instance.mimeType || activeMimeType);
    const blobChunks = chunks;
    const nameBase = activeFileNameBase;
    resetActiveState(instance);

    if (errMessage) {
      pushEvent({ type: 'error', message: errMessage });
      return;
    }
    if (blobChunks.length === 0) {
      pushEvent({ type: 'error', message: 'Recording produced no video data.' });
      return;
    }
    try {
      const blob = new Blob(blobChunks, { type: mime });
      const filename = buildSuggestedFilename(nameBase, mime);
      triggerVideoDownload(blob, filename);
      pushEvent({ type: 'saved', filename });
    } catch (err) {
      pushEvent({
        type: 'error',
        message: err instanceof Error ? err.message : 'Failed to save recording.',
      });
    }
  };

  const startRecording = (fileNameBase: string, rawFormat: string): boolean => {
    if (!isMediaRecorderSupported()) {
      pushEvent({
        type: 'error',
        message: 'Video recording is not supported in this browser.',
      });
      return false;
    }
    if (status !== 'idle') return false;

    const preferredFormat = normalizeFormat(rawFormat);
    activeFileNameBase = fileNameBase || 'playhouse';
    lastErrorMsg = '';
    chunks = [];

    try {
      canvasStream = canvas.captureStream(TARGET_FPS);
      const tracks: MediaStreamTrack[] = [...canvasStream.getVideoTracks()];
      let hasAudio = false;
      if (tappedAudioStream) {
        for (const audioTrack of tappedAudioStream.getAudioTracks()) {
          if (audioTrack.readyState === 'live') {
            tracks.push(audioTrack);
            hasAudio = true;
          }
        }
      }
      if (tracks.length === 0) {
        stopCanvasTracks();
        pushEvent({ type: 'error', message: 'Could not capture video from canvas.' });
        return false;
      }

      const combinedStream = new MediaStream(tracks);
      const mimeType = pickSupportedMimeType(hasAudio, preferredFormat);
      const instance = createRecorderInstance(combinedStream, mimeType);
      activeMimeType = instance.mimeType || mimeType || 'video/webm';

      instance.ondataavailable = (event: BlobEvent) => {
        if (event.data && event.data.size > 0) {
          chunks.push(event.data);
        }
      };

      instance.onerror = (event: Event) => {
        const msg = extractRecorderErrorMessage(event);
        lastErrorMsg = msg;
        if (status === 'recording') {
          resetActiveState(instance);
          pushEvent({ type: 'error', message: msg });
        } else if (status === 'finalizing') {
          finalizeRecording(instance, msg);
        }
      };

      instance.onstop = () => {
        if (status === 'recording') {
          const msg = lastErrorMsg || 'Recording stopped unexpectedly.';
          resetActiveState(instance);
          pushEvent({ type: 'error', message: msg });
          return;
        }
        if (status === 'finalizing') {
          finalizeRecording(instance, lastErrorMsg || undefined);
        }
      };

      recorder = instance;
      startedAtMs = performance.now();
      finalElapsedSec = 0;
      status = 'recording';
      instance.start(TIMESLICE_MS);
      return true;
    } catch (err) {
      resetActiveState(recorder);
      pushEvent({
        type: 'error',
        message: err instanceof Error ? err.message : 'Failed to start recording.',
      });
      return false;
    }
  };

  const stopRecording = (): void => {
    const instance = recorder;
    if (!instance || status !== 'recording') return;

    finalElapsedSec = Math.max(0, (performance.now() - startedAtMs) / 1000);
    status = 'finalizing';

    nudgeTimer = setTimeout(() => {
      if (recorder === instance && instance.state === 'recording') {
        try {
          instance.requestData();
        } catch {
          // Ignore requestData failures during finalize.
        }
      }
    }, STOP_NUDGE_MS);

    hardTimer = setTimeout(() => {
      if (recorder === instance) {
        finalizeRecording(instance, lastErrorMsg || undefined);
      }
    }, STOP_TIMEOUT_MS);

    try {
      instance.stop();
    } catch (err) {
      finalizeRecording(
        instance,
        err instanceof Error ? err.message : 'Failed to stop MediaRecorder.',
      );
    }
  };

  const api: WebRecorderBridgeApi = {
    isSupported: () => isMediaRecorderSupported(),
    isFormatSupported: (fmt: string) => isFormatSupportedInternal(normalizeFormat(fmt), false),
    setFraming: (next: string) => {
      framing = normalizeFraming(next);
      applyFramingLayout();
      return framing;
    },
    getFraming: () => framing,
    start: startRecording,
    stop: stopRecording,
    getStateJson: () =>
      JSON.stringify({
        status,
        elapsedSec: getElapsedSec(),
        framing,
        mp4Supported: isFormatSupportedInternal('mp4', false),
        webmSupported: isFormatSupportedInternal('webm', false),
      }),
    takeEventJson: () => {
      const next = events.shift();
      return next ? JSON.stringify(next) : '';
    },
  };

  const win = window as RecorderHostWindow;
  win.__playhouseWebRecorder = api;

  applyFramingLayout();

  const resizeObserver =
    typeof ResizeObserver === 'function' ? new ResizeObserver(() => applyFramingLayout()) : null;
  resizeObserver?.observe(container);
  window.addEventListener('resize', applyFramingLayout);
  document.addEventListener('fullscreenchange', applyFramingLayout);

  return () => {
    disposed = true;
    resizeObserver?.disconnect();
    window.removeEventListener('resize', applyFramingLayout);
    document.removeEventListener('fullscreenchange', applyFramingLayout);

    const active = recorder;
    if (active && active.state !== 'inactive') {
      active.ondataavailable = null;
      active.onstop = null;
      active.onerror = null;
      try {
        active.stop();
      } catch {
        // Ignore teardown stop failures.
      }
    }
    resetActiveState(active);

    if (win.__playhouseWebRecorder === api) {
      delete win.__playhouseWebRecorder;
    }
    releaseAudioTap();
  };
}
