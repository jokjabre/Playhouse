import type {
  MediaRecorderEngineOptions,
  RecorderStartOptions,
  RecorderStatus,
  RecorderStopResult,
  RecordingFormat,
  VideoRecorderEngine,
} from './types';

const MP4_VIDEO_ONLY_MIME_TYPES = [
  'video/mp4;codecs=avc1',
  'video/mp4',
] as const;

const WEBM_VIDEO_ONLY_MIME_TYPES = [
  'video/webm;codecs=vp8',
  'video/webm;codecs=vp9',
  'video/webm',
] as const;

const MP4_VIDEO_AUDIO_MIME_TYPES = [
  'video/mp4;codecs=avc1,mp4a.40.2',
  'video/mp4',
] as const;

const WEBM_VIDEO_AUDIO_MIME_TYPES = [
  'video/webm;codecs=vp8,opus',
  'video/webm;codecs=vp9,opus',
  'video/webm',
] as const;

const DEFAULT_STOP_NUDGE_MS = 1500;
const DEFAULT_STOP_TIMEOUT_MS = 4000;
const TIMESLICE_MS = 250;
const DOWNLOAD_REVOKE_DELAY_MS = 30_000;

function getFormatCandidates(format: RecordingFormat, hasAudio: boolean): readonly string[] {
  if (format === 'mp4') {
    return hasAudio ? MP4_VIDEO_AUDIO_MIME_TYPES : MP4_VIDEO_ONLY_MIME_TYPES;
  }
  return hasAudio ? WEBM_VIDEO_AUDIO_MIME_TYPES : WEBM_VIDEO_ONLY_MIME_TYPES;
}

export function isRecordingFormatSupported(format: RecordingFormat, hasAudio = false): boolean {
  if (typeof MediaRecorder === 'undefined' || typeof MediaRecorder.isTypeSupported !== 'function') {
    return false;
  }
  return getFormatCandidates(format, hasAudio).some((mime) => MediaRecorder.isTypeSupported(mime));
}

export function pickSupportedMimeType(
  hasAudio = false,
  preferredFormat: RecordingFormat = 'mp4',
): string {
  if (typeof MediaRecorder === 'undefined' || typeof MediaRecorder.isTypeSupported !== 'function') {
    return '';
  }
  const fallbackFormat: RecordingFormat = preferredFormat === 'mp4' ? 'webm' : 'mp4';
  const candidates = [
    ...getFormatCandidates(preferredFormat, hasAudio),
    ...getFormatCandidates(fallbackFormat, hasAudio),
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
  const safeBase = fileNameBase.trim().replace(/[^a-zA-Z0-9_-]+/g, '-') || 'playhouse-recording';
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

function extractRecorderError(event: Event): Error {
  const errObj = (event as Event & { error?: { name?: string; message?: string } }).error;
  if (errObj?.message) {
    return new Error(errObj.message);
  }
  if (errObj?.name) {
    return new Error(`MediaRecorder error: ${errObj.name}`);
  }
  return new Error(`MediaRecorder error: ${event.type}`);
}

function createRecorderInstance(
  stream: MediaStream,
  mimeType: string,
  videoBitsPerSecond: number,
): MediaRecorder {
  const attempts: MediaRecorderOptions[] = [];
  if (mimeType) {
    attempts.push({ mimeType, videoBitsPerSecond });
    attempts.push({ mimeType });
  }
  attempts.push({ videoBitsPerSecond });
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

export function triggerVideoDownload(blob: Blob, filename: string): void {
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

export function createMediaRecorderEngine(
  engineOptions: MediaRecorderEngineOptions = {},
): VideoRecorderEngine {
  const stopNudgeMs = engineOptions.stopNudgeMs ?? DEFAULT_STOP_NUDGE_MS;
  const stopTimeoutMs = engineOptions.stopTimeoutMs ?? DEFAULT_STOP_TIMEOUT_MS;

  let status: RecorderStatus = 'idle';
  let recorder: MediaRecorder | null = null;
  let canvasStream: MediaStream | null = null;
  let chunks: Blob[] = [];
  let activeMimeType = 'video/webm';
  let activeFileNameBase = 'playhouse-recording';
  let startedAtMs = 0;
  let finalElapsedSec = 0;
  let lastError: Error | null = null;
  let onUnexpectedStopCb: ((error?: Error) => void) | null = null;

  const stopCanvasTracks = () => {
    if (!canvasStream) return;
    for (const track of canvasStream.getTracks()) {
      try {
        track.stop();
      } catch {
        // Ignore already-ended track errors
      }
    }
    canvasStream = null;
  };

  const resetActiveState = (instance: MediaRecorder | null) => {
    if (instance) {
      instance.ondataavailable = null;
      instance.onstop = null;
      instance.onerror = null;
    }
    recorder = null;
    chunks = [];
    lastError = null;
    onUnexpectedStopCb = null;
    stopCanvasTracks();
    status = 'idle';
  };

  const isSupported = (): boolean =>
    typeof MediaRecorder !== 'undefined' &&
    typeof HTMLCanvasElement !== 'undefined' &&
    typeof HTMLCanvasElement.prototype.captureStream === 'function';

  const getStatus = (): RecorderStatus => status;

  const getElapsedSec = (): number => {
    if (status === 'recording') {
      return Math.max(0, (performance.now() - startedAtMs) / 1000);
    }
    if (status === 'finalizing') {
      return finalElapsedSec;
    }
    return 0;
  };

  const start = async (options: RecorderStartOptions): Promise<void> => {
    if (!isSupported()) {
      throw new Error('MediaRecorder or canvas.captureStream is not supported in this browser.');
    }
    if (status !== 'idle') return;

    const targetFps = options.targetFps ?? 30;
    const videoBitsPerSecond = options.videoBitsPerSecond ?? 4_500_000;
    activeFileNameBase = options.fileNameBase ?? 'playhouse-recording';
    onUnexpectedStopCb = options.onUnexpectedStop ?? null;
    lastError = null;
    chunks = [];

    canvasStream = options.canvas.captureStream(targetFps);
    const combinedTracks: MediaStreamTrack[] = [...canvasStream.getVideoTracks()];
    let hasAudio = false;
    if (options.audioStream) {
      for (const track of options.audioStream.getAudioTracks()) {
        if (track.readyState === 'live') {
          combinedTracks.push(track);
          hasAudio = true;
        }
      }
    }

    if (combinedTracks.length === 0) {
      stopCanvasTracks();
      onUnexpectedStopCb = null;
      throw new Error('Could not capture a video track from the viewport canvas.');
    }

    const combinedStream = new MediaStream(combinedTracks);
    const preferredFormat = options.preferredFormat ?? 'mp4';
    const mimeType = pickSupportedMimeType(hasAudio, preferredFormat);

    let instance: MediaRecorder;
    try {
      instance = createRecorderInstance(combinedStream, mimeType, videoBitsPerSecond);
    } catch (err) {
      stopCanvasTracks();
      onUnexpectedStopCb = null;
      throw err;
    }

    activeMimeType = instance.mimeType || mimeType || 'video/webm';
    instance.ondataavailable = (event: BlobEvent) => {
      if (event.data && event.data.size > 0) {
        chunks.push(event.data);
      }
    };

    // Handle mid-recording failures immediately instead of letting stop() hang on an inactive recorder.
    instance.onerror = (event: Event) => {
      const err = extractRecorderError(event);
      lastError = err;
      if (status !== 'recording') return;
      const notify = onUnexpectedStopCb;
      resetActiveState(instance);
      notify?.(err);
    };

    instance.onstop = () => {
      if (status !== 'recording') return;
      const notify = onUnexpectedStopCb;
      const err = lastError ?? new Error('Recording stopped unexpectedly.');
      resetActiveState(instance);
      notify?.(err);
    };

    recorder = instance;
    startedAtMs = performance.now();
    finalElapsedSec = 0;
    status = 'recording';

    try {
      instance.start(TIMESLICE_MS);
    } catch (err) {
      resetActiveState(instance);
      throw err instanceof Error ? err : new Error('Failed to start MediaRecorder.');
    }
  };

  const stop = async (): Promise<RecorderStopResult> => {
    const activeRecorder = recorder;
    if (!activeRecorder || status !== 'recording') {
      throw new Error('Recorder is not currently recording.');
    }

    finalElapsedSec = Math.max(0, (performance.now() - startedAtMs) / 1000);
    status = 'finalizing';
    onUnexpectedStopCb = null;

    return new Promise<RecorderStopResult>((resolve, reject) => {
      let settled = false;
      let nudgeTimer: ReturnType<typeof setTimeout> | null = null;
      let hardTimer: ReturnType<typeof setTimeout> | null = null;

      const clearTimers = () => {
        if (nudgeTimer !== null) {
          clearTimeout(nudgeTimer);
          nudgeTimer = null;
        }
        if (hardTimer !== null) {
          clearTimeout(hardTimer);
          hardTimer = null;
        }
      };

      const finish = (err?: Error) => {
        if (settled) return;
        settled = true;
        clearTimers();

        const rawMimeType = activeRecorder.mimeType || activeMimeType || 'video/webm';
        const mimeType = normalizeContainerMimeType(rawMimeType);
        const capturedChunks = chunks;
        const blob = new Blob(capturedChunks, { type: mimeType });
        const suggestedFilename = buildSuggestedFilename(activeFileNameBase, mimeType);

        resetActiveState(activeRecorder);

        if (blob.size > 0) {
          resolve({ blob, mimeType, suggestedFilename });
          return;
        }
        reject(err ?? new Error('Recording completed with no video frames captured.'));
      };

      // Per W3C MediaRecorder spec, stop() on an already-inactive recorder is a silent no-op and never fires onstop.
      if (activeRecorder.state === 'inactive') {
        finish(lastError ?? new Error('Recorder stopped before saving.'));
        return;
      }

      activeRecorder.onstop = () => {
        finish();
      };

      activeRecorder.onerror = (event: Event) => {
        finish(extractRecorderError(event));
      };

      // If onstop stalls (e.g., paused canvas stream), ending capture tracks signals EOF to Chromium's muxer.
      nudgeTimer = setTimeout(() => {
        if (!settled) {
          stopCanvasTracks();
        }
      }, stopNudgeMs);

      // Hard safety timeout guarantees the UI can never remain stuck on "Saving...".
      hardTimer = setTimeout(() => {
        finish(new Error('Recording timed out while saving.'));
      }, stopTimeoutMs);

      try {
        activeRecorder.stop();
      } catch (err) {
        finish(err instanceof Error ? err : new Error('Failed to stop MediaRecorder.'));
      }
    });
  };

  const dispose = (): void => {
    const activeRecorder = recorder;
    if (activeRecorder && activeRecorder.state !== 'inactive') {
      activeRecorder.ondataavailable = null;
      activeRecorder.onstop = null;
      activeRecorder.onerror = null;
      try {
        activeRecorder.stop();
      } catch {
        // Ignore teardown stop failures
      }
    }
    resetActiveState(activeRecorder);
  };

  return {
    kind: 'mediarecorder',
    isSupported,
    getStatus,
    getElapsedSec,
    start,
    stop,
    dispose,
  };
}
