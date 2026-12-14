import type {
  RecorderStartOptions,
  RecorderStatus,
  RecorderStopResult,
  VideoRecorderEngine,
} from './types';

const PREFERRED_MIME_TYPES = [
  'video/mp4;codecs=avc1.42E01E,mp4a.40.2',
  'video/webm;codecs=vp9,opus',
  'video/webm;codecs=vp8,opus',
  'video/webm',
] as const;

export function pickSupportedMimeType(): string {
  if (typeof MediaRecorder === 'undefined' || typeof MediaRecorder.isTypeSupported !== 'function') {
    return '';
  }
  for (const mime of PREFERRED_MIME_TYPES) {
    if (MediaRecorder.isTypeSupported(mime)) {
      return mime;
    }
  }
  return '';
}

function buildSuggestedFilename(fileNameBase: string, mimeType: string): string {
  const safeBase = fileNameBase.trim().replace(/[^a-zA-Z0-9_-]+/g, '-') || 'playhouse-recording';
  const ext = mimeType.toLowerCase().includes('mp4') ? 'mp4' : 'webm';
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
  }, 5000);
}

export function createMediaRecorderEngine(): VideoRecorderEngine {
  let status: RecorderStatus = 'idle';
  let recorder: MediaRecorder | null = null;
  let canvasStream: MediaStream | null = null;
  let chunks: Blob[] = [];
  let activeMimeType = 'video/webm';
  let activeFileNameBase = 'playhouse-recording';
  let startedAtMs = 0;
  let finalElapsedSec = 0;

  const stopCanvasTracks = () => {
    if (!canvasStream) return;
    for (const track of canvasStream.getTracks()) {
      track.stop();
    }
    canvasStream = null;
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

    const targetFps = options.targetFps ?? 60;
    const videoBitsPerSecond = options.videoBitsPerSecond ?? 12_000_000;
    activeFileNameBase = options.fileNameBase ?? 'playhouse-recording';

    canvasStream = options.canvas.captureStream(targetFps);
    const combinedTracks: MediaStreamTrack[] = [...canvasStream.getVideoTracks()];
    if (options.audioStream) {
      for (const track of options.audioStream.getAudioTracks()) {
        if (track.readyState === 'live') {
          combinedTracks.push(track);
        }
      }
    }

    const combinedStream = new MediaStream(combinedTracks);
    const mimeType = pickSupportedMimeType();
    const recorderOpts: MediaRecorderOptions = { videoBitsPerSecond };
    if (mimeType) {
      recorderOpts.mimeType = mimeType;
    }

    chunks = [];
    const instance = new MediaRecorder(combinedStream, recorderOpts);
    activeMimeType = instance.mimeType || mimeType || 'video/webm';
    instance.ondataavailable = (event: BlobEvent) => {
      if (event.data && event.data.size > 0) {
        chunks.push(event.data);
      }
    };

    recorder = instance;
    startedAtMs = performance.now();
    finalElapsedSec = 0;
    status = 'recording';
    instance.start(1000);
  };

  const stop = async (): Promise<RecorderStopResult> => {
    const activeRecorder = recorder;
    if (!activeRecorder || status !== 'recording') {
      throw new Error('Recorder is not currently recording.');
    }

    finalElapsedSec = Math.max(0, (performance.now() - startedAtMs) / 1000);
    status = 'finalizing';

    return new Promise<RecorderStopResult>((resolve, reject) => {
      activeRecorder.onstop = () => {
        const mimeType = activeRecorder.mimeType || activeMimeType || 'video/webm';
        const blob = new Blob(chunks, { type: mimeType });
        const suggestedFilename = buildSuggestedFilename(activeFileNameBase, mimeType);
        chunks = [];
        recorder = null;
        stopCanvasTracks();
        status = 'idle';
        resolve({ blob, mimeType, suggestedFilename });
      };

      activeRecorder.onerror = (event: Event) => {
        chunks = [];
        recorder = null;
        stopCanvasTracks();
        status = 'idle';
        reject(new Error(`MediaRecorder error: ${event.type}`));
      };

      try {
        activeRecorder.stop();
      } catch (err) {
        chunks = [];
        recorder = null;
        stopCanvasTracks();
        status = 'idle';
        reject(err instanceof Error ? err : new Error('Failed to stop MediaRecorder.'));
      }
    });
  };

  const dispose = (): void => {
    if (recorder && recorder.state !== 'inactive') {
      recorder.onstop = null;
      recorder.onerror = null;
      try {
        recorder.stop();
      } catch {
        // Ignore teardown stop failures
      }
    }
    recorder = null;
    chunks = [];
    stopCanvasTracks();
    status = 'idle';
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
