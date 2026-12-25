export type RecorderStatus = 'idle' | 'recording' | 'finalizing';
export type RecorderEngineKind = 'mediarecorder' | 'webcodecs';
export type RecordingFormat = 'mp4' | 'webm';

export interface RecorderStartOptions {
  canvas: HTMLCanvasElement;
  audioStream?: MediaStream | null;
  targetFps?: number;
  videoBitsPerSecond?: number;
  fileNameBase?: string;
  preferredFormat?: RecordingFormat;
  onUnexpectedStop?: (error?: Error) => void;
}

export interface MediaRecorderEngineOptions {
  /** Delay before ending capture tracks to nudge a stalled MediaRecorder.stop() into flushing. */
  stopNudgeMs?: number;
  /** Hard ceiling before stop() resolves with buffered chunks or rejects so UI never hangs. */
  stopTimeoutMs?: number;
}

export interface RecorderStopResult {
  blob: Blob;
  mimeType: string;
  suggestedFilename: string;
}

export interface VideoRecorderEngine {
  readonly kind: RecorderEngineKind;
  isSupported: () => boolean;
  getStatus: () => RecorderStatus;
  getElapsedSec: () => number;
  start: (options: RecorderStartOptions) => Promise<void>;
  stop: () => Promise<RecorderStopResult>;
  dispose: () => void;
}
