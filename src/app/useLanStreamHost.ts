import { useCallback, useEffect, useRef, useState } from 'react';
import {
  createLanStreamHost,
  fetchLanStreamIps,
  generateStreamCode,
  getPresetEncodingParams,
  type LanStreamControlAction,
  type LanStreamHostHandle,
  type LanStreamStats,
  type LanStreamStatus,
  normalizeStreamCode,
  type StreamDriveMessage,
  type StreamQualityPreset,
  type WebStreamSignalingKind,
} from '../cloud';

export interface UseLanStreamHostOptions {
  getCanvas: () => HTMLCanvasElement | null | undefined;
  onControlAction?: (action: LanStreamControlAction) => void;
  onDriveInput?: (input: StreamDriveMessage) => void;
  autoStartCode?: string | null;
}

export interface LanStreamHostState {
  active: boolean;
  roomCode: string;
  status: LanStreamStatus;
  statusMessage: string;
  stats: LanStreamStats | null;
  lanUrls: string[];
  preset: StreamQualityPreset;
  includeAudio: boolean;
  transport: WebStreamSignalingKind | null;
  setPreset: (preset: StreamQualityPreset) => void;
  setIncludeAudio: (include: boolean) => void;
  toggleStream: (forcedCode?: string) => void;
  stopStream: () => void;
}

async function captureOptionalDisplayAudio(): Promise<MediaStream | null> {
  if (typeof navigator === 'undefined' || !navigator.mediaDevices?.getDisplayMedia) {
    return null;
  }
  try {
    const media = await navigator.mediaDevices.getDisplayMedia({
      video: true,
      audio: {
        echoCancellation: false,
        noiseSuppression: false,
        autoGainControl: false,
      },
    });
    // Only keep audio tracks; video comes from canvas.captureStream().
    for (const vt of media.getVideoTracks()) {
      vt.stop();
      media.removeTrack(vt);
    }
    return media.getAudioTracks().length > 0 ? media : null;
  } catch {
    return null;
  }
}

export function useLanStreamHost(opts: UseLanStreamHostOptions): LanStreamHostState {
  const [active, setActive] = useState(false);
  const [roomCode, setRoomCode] = useState('');
  const [status, setStatus] = useState<LanStreamStatus>('idle');
  const [statusMessage, setStatusMessage] = useState('');
  const [stats, setStats] = useState<LanStreamStats | null>(null);
  const [lanUrls, setLanUrls] = useState<string[]>([]);
  const [preset, setPresetState] = useState<StreamQualityPreset>('1080p60');
  const [includeAudio, setIncludeAudio] = useState(false);
  const [transport, setTransport] = useState<WebStreamSignalingKind | null>(null);

  const handleRef = useRef<LanStreamHostHandle | null>(null);
  const audioStreamRef = useRef<MediaStream | null>(null);
  const onControlRef = useRef(opts.onControlAction);
  const onDriveRef = useRef(opts.onDriveInput);
  onControlRef.current = opts.onControlAction;
  onDriveRef.current = opts.onDriveInput;

  const stopAudioStream = useCallback(() => {
    if (audioStreamRef.current) {
      for (const track of audioStreamRef.current.getTracks()) track.stop();
      audioStreamRef.current = null;
    }
  }, []);

  const stopStream = useCallback(() => {
    handleRef.current?.stop();
    handleRef.current = null;
    stopAudioStream();
    setActive(false);
    setStatus('idle');
    setStatusMessage('');
    setStats(null);
    setLanUrls([]);
    setTransport(null);
  }, [stopAudioStream]);

  const setPreset = useCallback((nextPreset: StreamQualityPreset) => {
    setPresetState(nextPreset);
    handleRef.current?.setQualityPreset(nextPreset);
  }, []);

  const startStream = useCallback(
    (forcedCode?: string) => {
      const canvas = opts.getCanvas();
      if (!canvas) {
        setStatus('error');
        setStatusMessage('Godot canvas not ready yet');
        return;
      }

      handleRef.current?.stop();
      stopAudioStream();
      const code = normalizeStreamCode(forcedCode || '') || generateStreamCode();
      setRoomCode(code);
      setActive(true);
      setStatus('waiting');
      setStatusMessage('Waiting for viewer…');
      setStats(null);
      setTransport(null);

      void fetchLanStreamIps().then((ips) => {
        const port = window.location.port ? `:${window.location.port}` : '';
        const proto = window.location.protocol;
        const urls =
          ips.length > 0
            ? ips.map((ip) => `${proto}//${ip}${port}/?watch=${code}`)
            : [`${window.location.origin}/?watch=${code}`];
        setLanUrls(urls);
      });

      const bootHost = (audioStream: MediaStream | null) => {
        audioStreamRef.current = audioStream;
        const enc = getPresetEncodingParams(preset);
        handleRef.current = createLanStreamHost({
          roomCode: code,
          canvas,
          audioStream,
          preset,
          fps: enc.fps,
          maxBitrateBps: enc.maxBitrateBps,
          onTransportReady: (kind) => setTransport(kind),
          onStatusChange: (nextStatus, msg) => {
            setStatus(nextStatus);
            setStatusMessage(msg ?? '');
          },
          onStats: (nextStats) => {
            setStats(nextStats);
          },
          onControlAction: (action) => {
            onControlRef.current?.(action);
          },
          onPresetChange: (nextPreset) => {
            setPresetState(nextPreset);
          },
          onDriveInput: (input) => {
            onDriveRef.current?.(input);
          },
        });
      };

      if (includeAudio) {
        void captureOptionalDisplayAudio().then((audioStream) => {
          bootHost(audioStream);
        });
      } else {
        bootHost(null);
      }
    },
    [opts, preset, includeAudio, stopAudioStream],
  );

  const toggleStream = useCallback(
    (forcedCode?: string) => {
      if (active) {
        stopStream();
      } else {
        startStream(forcedCode);
      }
    },
    [active, startStream, stopStream],
  );

  useEffect(() => {
    return () => {
      handleRef.current?.stop();
      handleRef.current = null;
      stopAudioStream();
    };
  }, [stopAudioStream]);

  return {
    active,
    roomCode,
    status,
    statusMessage,
    stats,
    lanUrls,
    preset,
    includeAudio,
    transport,
    setPreset,
    setIncludeAudio,
    toggleStream,
    stopStream,
  };
}
