import assert from 'node:assert/strict';
import test from 'node:test';
import { createMediaRecorderEngine, pickSupportedMimeType } from './mediaRecorderEngine';

interface MockTrack {
  kind: 'video' | 'audio';
  readyState: 'live' | 'ended';
  stopped: boolean;
  stop: () => void;
}

class MockMediaStream {
  private tracks: MockTrack[];
  constructor(tracks: MockTrack[] = []) {
    this.tracks = tracks;
  }
  getTracks(): MockTrack[] {
    return this.tracks;
  }
  getVideoTracks(): MockTrack[] {
    return this.tracks.filter((t) => t.kind === 'video');
  }
  getAudioTracks(): MockTrack[] {
    return this.tracks.filter((t) => t.kind === 'audio');
  }
}

class MockMediaRecorder {
  static supportedTypes = new Set<string>();
  static instances: MockMediaRecorder[] = [];
  static stopBehavior: 'normal' | 'hang' | 'noop-inactive' | 'error-on-stop' = 'normal';

  static isTypeSupported(mime: string): boolean {
    return MockMediaRecorder.supportedTypes.has(mime);
  }

  state: 'inactive' | 'recording' | 'paused' = 'inactive';
  mimeType: string;
  stream: MockMediaStream;
  options: MediaRecorderOptions;
  ondataavailable: ((event: BlobEvent) => void) | null = null;
  onstop: ((event: Event) => void) | null = null;
  onerror: ((event: Event) => void) | null = null;
  startTimeslice: number | undefined;
  stopCalls = 0;

  constructor(stream: MockMediaStream, options: MediaRecorderOptions = {}) {
    this.stream = stream;
    this.options = options;
    this.mimeType = options.mimeType || 'video/webm';
    MockMediaRecorder.instances.push(this);
  }

  start(timeslice?: number): void {
    this.startTimeslice = timeslice;
    this.state = 'recording';
  }

  emitChunk(data: string): void {
    const blob = new Blob([data], { type: this.mimeType });
    this.ondataavailable?.({ data: blob } as BlobEvent);
  }

  emitError(message: string): void {
    this.state = 'inactive';
    const event = {
      type: 'error',
      error: { name: 'EncodingError', message },
    } as unknown as Event;
    this.onerror?.(event);
  }

  stop(): void {
    this.stopCalls += 1;
    if (this.state === 'inactive') {
      // Matches modern W3C MediaRecorder spec: stop() on inactive is a silent no-op.
      return;
    }
    if (MockMediaRecorder.stopBehavior === 'hang') {
      return;
    }
    if (MockMediaRecorder.stopBehavior === 'error-on-stop') {
      this.emitError('Muxer failed on stop');
      return;
    }
    this.state = 'inactive';
    queueMicrotask(() => {
      this.emitChunk('final-frame-data');
      this.onstop?.({ type: 'stop' } as Event);
    });
  }
}

function makeMockCanvas(trackRef?: { track: MockTrack }): HTMLCanvasElement {
  const track: MockTrack = {
    kind: 'video',
    readyState: 'live',
    stopped: false,
    stop() {
      track.stopped = true;
      track.readyState = 'ended';
    },
  };
  if (trackRef) {
    trackRef.track = track;
  }
  return {
    captureStream: () => new MockMediaStream([track]),
  } as unknown as HTMLCanvasElement;
}

function withMockBrowserGlobals(
  supported: string[],
  fn: () => Promise<void> | void,
): Promise<void> {
  const g = globalThis as Record<string, unknown>;
  const prevMR = g.MediaRecorder;
  const prevMS = g.MediaStream;
  const prevCanvas = g.HTMLCanvasElement;

  MockMediaRecorder.supportedTypes = new Set(supported);
  MockMediaRecorder.instances = [];
  MockMediaRecorder.stopBehavior = 'normal';

  g.MediaRecorder = MockMediaRecorder;
  g.MediaStream = MockMediaStream;
  g.HTMLCanvasElement = class {
    captureStream() {
      return new MockMediaStream();
    }
  };

  return Promise.resolve()
    .then(fn)
    .finally(() => {
      if (prevMR === undefined) delete g.MediaRecorder;
      else g.MediaRecorder = prevMR;
      if (prevMS === undefined) delete g.MediaStream;
      else g.MediaStream = prevMS;
      if (prevCanvas === undefined) delete g.HTMLCanvasElement;
      else g.HTMLCanvasElement = prevCanvas;
    });
}

test('pickSupportedMimeType chooses video-only WebM when no audio track is present and avoids audio codecs', async () => {
  await withMockBrowserGlobals(
    [
      'video/mp4;codecs=avc1.42E01E,mp4a.40.2',
      'video/mp4;codecs=avc1',
      'video/webm;codecs=vp8',
      'video/webm;codecs=vp9',
      'video/webm;codecs=vp8,opus',
    ],
    () => {
      assert.equal(pickSupportedMimeType(false), 'video/webm;codecs=vp8');
      assert.equal(pickSupportedMimeType(true), 'video/webm;codecs=vp8,opus');
    },
  );
});

test('pickSupportedMimeType falls back to MP4 when WebM is unavailable (Safari)', async () => {
  await withMockBrowserGlobals(['video/mp4;codecs=avc1', 'video/mp4'], () => {
    assert.equal(pickSupportedMimeType(false), 'video/mp4;codecs=avc1');
  });
});

test('mediaRecorderEngine records, saves non-empty blob, stops tracks, and returns to idle', async () => {
  await withMockBrowserGlobals(['video/webm;codecs=vp8'], async () => {
    const engine = createMediaRecorderEngine({ stopNudgeMs: 25, stopTimeoutMs: 80 });
    const trackHolder = {} as { track: MockTrack };
    const canvas = makeMockCanvas(trackHolder);

    await engine.start({ canvas, fileNameBase: 'Turbo Show' });
    assert.equal(engine.getStatus(), 'recording');
    assert.equal(MockMediaRecorder.instances.length, 1);
    assert.equal(MockMediaRecorder.instances[0].mimeType, 'video/webm;codecs=vp8');

    MockMediaRecorder.instances[0].emitChunk('chunk-1');
    const result = await engine.stop();

    assert.equal(engine.getStatus(), 'idle');
    assert.equal(trackHolder.track.stopped, true);
    assert.ok(result.blob.size > 0);
    assert.match(result.suggestedFilename, /^Turbo-Show-\d{8}-\d{6}\.webm$/);
  });
});

test('mediaRecorderEngine does not hang on Saving if recorder is already inactive when stop() is called', async () => {
  await withMockBrowserGlobals(['video/webm;codecs=vp8'], async () => {
    const engine = createMediaRecorderEngine({ stopNudgeMs: 25, stopTimeoutMs: 80 });
    const canvas = makeMockCanvas();

    await engine.start({ canvas });
    const instance = MockMediaRecorder.instances[0];
    instance.emitChunk('partial-video-data');
    // Simulate browser transitioning recorder to inactive silently without calling onstop
    instance.state = 'inactive';

    const result = await engine.stop();
    assert.equal(engine.getStatus(), 'idle');
    assert.ok(result.blob.size > 0);
    assert.equal(instance.stopCalls, 0);
  });
});

test('mediaRecorderEngine recovers via nudge and timeout if MediaRecorder.stop() hangs without firing onstop', async () => {
  await withMockBrowserGlobals(['video/webm;codecs=vp8'], async () => {
    MockMediaRecorder.stopBehavior = 'hang';
    const engine = createMediaRecorderEngine({ stopNudgeMs: 15, stopTimeoutMs: 45 });
    const trackHolder = {} as { track: MockTrack };
    const canvas = makeMockCanvas(trackHolder);

    await engine.start({ canvas, fileNameBase: 'Hang Test' });
    MockMediaRecorder.instances[0].emitChunk('buffered-frames');

    const result = await engine.stop();
    assert.equal(engine.getStatus(), 'idle');
    assert.equal(trackHolder.track.stopped, true);
    assert.ok(result.blob.size > 0);
    assert.match(result.suggestedFilename, /^Hang-Test-\d{8}-\d{6}\.webm$/);
  });
});

test('mediaRecorderEngine rejects cleanly and resets to idle when stop() hangs with zero captured bytes', async () => {
  await withMockBrowserGlobals(['video/webm;codecs=vp8'], async () => {
    MockMediaRecorder.stopBehavior = 'hang';
    const engine = createMediaRecorderEngine({ stopNudgeMs: 10, stopTimeoutMs: 35 });
    const canvas = makeMockCanvas();

    await engine.start({ canvas });
    await assert.rejects(() => engine.stop(), /timed out/i);
    assert.equal(engine.getStatus(), 'idle');
  });
});

test('mediaRecorderEngine handles mid-recording error by resetting to idle and notifying onUnexpectedStop', async () => {
  await withMockBrowserGlobals(['video/webm;codecs=vp8'], async () => {
    const engine = createMediaRecorderEngine();
    const trackHolder = {} as { track: MockTrack };
    const canvas = makeMockCanvas(trackHolder);
    let unexpectedError: Error | undefined;

    await engine.start({
      canvas,
      onUnexpectedStop: (err) => {
        unexpectedError = err;
      },
    });

    MockMediaRecorder.instances[0].emitError('Encoder crashed');
    assert.equal(engine.getStatus(), 'idle');
    assert.equal(trackHolder.track.stopped, true);
    assert.match(unexpectedError?.message ?? '', /Encoder crashed/);
  });
});
