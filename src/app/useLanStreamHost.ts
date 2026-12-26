import { useCallback, useEffect, useRef, useState } from 'react';
import {
  createLanStreamHost,
  fetchLanStreamIps,
  generateStreamCode,
  type LanStreamControlAction,
  type LanStreamHostHandle,
  type LanStreamStats,
  type LanStreamStatus,
  normalizeStreamCode,
} from '../cloud';

export interface UseLanStreamHostOptions {
  getCanvas: () => HTMLCanvasElement | null | undefined;
  onControlAction?: (action: LanStreamControlAction) => void;
  autoStartCode?: string | null;
}

export interface LanStreamHostState {
  active: boolean;
  roomCode: string;
  status: LanStreamStatus;
  statusMessage: string;
  stats: LanStreamStats | null;
  lanUrls: string[];
  toggleStream: (forcedCode?: string) => void;
  stopStream: () => void;
}

export function useLanStreamHost(opts: UseLanStreamHostOptions): LanStreamHostState {
  const [active, setActive] = useState(false);
  const [roomCode, setRoomCode] = useState('');
  const [status, setStatus] = useState<LanStreamStatus>('idle');
  const [statusMessage, setStatusMessage] = useState('');
  const [stats, setStats] = useState<LanStreamStats | null>(null);
  const [lanUrls, setLanUrls] = useState<string[]>([]);

  const handleRef = useRef<LanStreamHostHandle | null>(null);
  const onControlRef = useRef(opts.onControlAction);
  onControlRef.current = opts.onControlAction;

  const stopStream = useCallback(() => {
    handleRef.current?.stop();
    handleRef.current = null;
    setActive(false);
    setStatus('idle');
    setStatusMessage('');
    setStats(null);
    setLanUrls([]);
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
      const code = normalizeStreamCode(forcedCode || '') || generateStreamCode();
      setRoomCode(code);
      setActive(true);
      setStatus('waiting');
      setStatusMessage('Waiting for viewer…');
      setStats(null);

      void fetchLanStreamIps().then((ips) => {
        const port = window.location.port ? `:${window.location.port}` : '';
        const proto = window.location.protocol;
        const urls =
          ips.length > 0
            ? ips.map((ip) => `${proto}//${ip}${port}/?watch=${code}`)
            : [`${window.location.origin}/?watch=${code}`];
        setLanUrls(urls);
      });

      handleRef.current = createLanStreamHost({
        roomCode: code,
        canvas,
        fps: 60,
        maxBitrateBps: 10_000_000,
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
      });
    },
    [opts],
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
    };
  }, []);

  return {
    active,
    roomCode,
    status,
    statusMessage,
    stats,
    lanUrls,
    toggleStream,
    stopStream,
  };
}
