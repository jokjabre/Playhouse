import {
  ArrowLeft,
  ArrowRight,
  Gamepad2,
  Maximize2,
  Pause,
  RefreshCw,
  Shuffle,
  SkipForward,
  Tv,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { type FormEvent, useCallback, useEffect, useRef, useState } from 'react';
import {
  createLanStreamViewer,
  type LanStreamControlAction,
  type LanStreamStats,
  type LanStreamStatus,
  type LanStreamViewerHandle,
  STREAM_QUALITY_PRESETS,
  type StreamDriveMessage,
  type StreamHostInfo,
  type StreamQualityPreset,
  type StreamViewerTransportKind,
  getDefaultStreamPresetForViewport,
  resolveStreamTarget,
} from '../../cloud';

export interface StreamReceiverViewProps {
  initialRoomCode: string;
}

const PRESET_LABELS: Record<StreamQualityPreset, string> = {
  '1080p60': '1080p60',
  '720p60': '720p60',
  auto: 'Auto',
};

function getStatusBadgeClass(status: LanStreamStatus): string {
  if (status === 'live') return 'bg-emerald-500/20 text-emerald-300 border-emerald-400/40';
  if (status === 'error' || status === 'replaced') {
    return 'bg-rose-500/20 text-rose-300 border-rose-400/40';
  }
  return 'bg-amber-500/20 text-amber-300 border-amber-400/40';
}

function getTransportLabel(kind: StreamViewerTransportKind | null): string {
  if (kind === 'direct-http') return 'Native Host';
  if (kind === 'firestore') return 'HTTPS · LAN WebRTC';
  return '';
}

export function StreamReceiverView({ initialRoomCode }: StreamReceiverViewProps) {
  const [targetDraft, setTargetDraft] = useState(() => initialRoomCode.trim());
  const [activeTarget, setActiveTarget] = useState(() => {
    const parsed = resolveStreamTarget(initialRoomCode);
    return parsed ? initialRoomCode.trim() : '';
  });
  const [preset, setPreset] = useState<StreamQualityPreset>(() => {
    if (typeof window === 'undefined' || !window.screen) return '1080p60';
    return getDefaultStreamPresetForViewport(
      window.screen.width,
      window.screen.height,
      window.devicePixelRatio,
    );
  });
  const [status, setStatus] = useState<LanStreamStatus>('idle');
  const [statusMsg, setStatusMsg] = useState('');
  const [stats, setStats] = useState<LanStreamStats | null>(null);
  const [hostInfo, setHostInfo] = useState<StreamHostInfo | null>(null);
  const [transport, setTransport] = useState<StreamViewerTransportKind | null>(null);
  const [hudVisible, setHudVisible] = useState(true);
  const [muted, setMuted] = useState(true);
  const [driveMode, setDriveMode] = useState(false);
  const [replaceFlag, setReplaceFlag] = useState(false);
  const [connectAttempt, setConnectAttempt] = useState(0);

  const videoRef = useRef<HTMLVideoElement | null>(null);
  const viewerRef = useRef<LanStreamViewerHandle | null>(null);
  const driveStateRef = useRef<StreamDriveMessage>({
    steer: 0,
    throttle: 0,
    brake: false,
    airPitch: 0,
  });

  useEffect(() => {
    const videoEl = videoRef.current;
    if (!videoEl || !activeTarget) {
      setStatus('idle');
      setStatusMsg('Enter Host IP or stream code');
      setHostInfo(null);
      setTransport(null);
      return;
    }

    const handle = createLanStreamViewer({
      roomCode: activeTarget,
      videoElement: videoEl,
      preset,
      replace: replaceFlag,
      onTransportReady: (kind) => setTransport(kind),
      onHostInfo: (info) => setHostInfo(info),
      onStatusChange: (nextStatus, msg) => {
        setStatus(nextStatus);
        setStatusMsg(msg ?? '');
      },
      onStats: (nextStats) => {
        setStats(nextStats);
      },
    });
    viewerRef.current = handle;

    return () => {
      handle.stop();
      viewerRef.current = null;
    };
    // Reconnect intentionally only on target/replace/manual retry changes.
    // Preset switches are applied live via DataChannel + POST /api/stream/preset.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [activeTarget, replaceFlag, connectAttempt]);

  useEffect(() => {
    if (!videoRef.current) return;
    videoRef.current.muted = muted;
  }, [muted]);

  // Keyboard & 30 Hz drive DataChannel loop when Drive Mode is active.
  useEffect(() => {
    if (!driveMode) {
      driveStateRef.current = { steer: 0, throttle: 0, brake: false, airPitch: 0 };
      viewerRef.current?.sendDriveInput(driveStateRef.current);
      return;
    }

    const pressed = new Set<string>();
    const syncDrive = () => {
      const left = pressed.has('ArrowLeft') || pressed.has('KeyA');
      const right = pressed.has('ArrowRight') || pressed.has('KeyD');
      const up = pressed.has('ArrowUp') || pressed.has('KeyW');
      const down = pressed.has('ArrowDown') || pressed.has('KeyS') || pressed.has('Space');
      const pitchUp = pressed.has('KeyE');
      const pitchDown = pressed.has('KeyQ');
      driveStateRef.current = {
        steer: (right ? 1 : 0) - (left ? 1 : 0),
        throttle: up ? 1 : 0,
        brake: down,
        airPitch: (pitchUp ? 1 : 0) - (pitchDown ? 1 : 0),
      };
    };

    const onKeyDown = (e: KeyboardEvent) => {
      if (['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Space'].includes(e.code)) {
        e.preventDefault();
      }
      pressed.add(e.code);
      syncDrive();
    };
    const onKeyUp = (e: KeyboardEvent) => {
      pressed.delete(e.code);
      syncDrive();
    };

    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('keyup', onKeyUp);
    const interval = window.setInterval(() => {
      viewerRef.current?.sendDriveInput(driveStateRef.current);
    }, 33);

    return () => {
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
      window.clearInterval(interval);
      viewerRef.current?.sendDriveInput({ steer: 0, throttle: 0, brake: false, airPitch: 0 });
    };
  }, [driveMode]);

  const sendControl = (action: LanStreamControlAction) => {
    viewerRef.current?.sendControl(action);
  };

  const handleSelectPreset = (nextPreset: StreamQualityPreset) => {
    setPreset(nextPreset);
    void viewerRef.current?.setQualityPreset(nextPreset);
  };

  const handleFullscreen = () => {
    const doc = document.documentElement;
    if (!document.fullscreenElement) {
      void doc.requestFullscreen?.().catch(() => {});
    } else {
      void document.exitFullscreen?.().catch(() => {});
    }
  };

  const handleConnect = (e: FormEvent) => {
    e.preventDefault();
    const cleaned = targetDraft.trim();
    if (!resolveStreamTarget(cleaned)) return;
    setReplaceFlag(false);
    setActiveTarget(cleaned);
    setConnectAttempt((n) => n + 1);
  };

  const handleSwitchHost = () => {
    setDriveMode(false);
    setReplaceFlag(false);
    setActiveTarget('');
    setStats(null);
    setHostInfo(null);
    setTransport(null);
  };

  const setTouchDriveField = useCallback(
    (patch: Partial<StreamDriveMessage>) => {
      driveStateRef.current = { ...driveStateRef.current, ...patch };
      viewerRef.current?.sendDriveInput(driveStateRef.current);
    },
    [],
  );

  const bitrateMbps = stats ? (stats.bitrateKbps / 1000).toFixed(1) : '0.0';
  const transportLabel = getTransportLabel(transport);

  return (
    <div
      className="fixed inset-0 bg-black text-white select-none overflow-hidden"
      onClick={() => setHudVisible((v) => !v)}
    >
      <video
        ref={videoRef}
        autoPlay
        playsInline
        muted={muted}
        className="w-full h-full object-contain bg-black"
      />

      {!activeTarget && (
        <div
          className="absolute inset-0 flex items-center justify-center p-4 bg-slate-950/90"
          onClick={(e) => e.stopPropagation()}
        >
          <form
            onSubmit={handleConnect}
            className="w-full max-w-sm rounded-2xl border border-slate-700 bg-slate-900 p-5 space-y-3"
          >
            <div className="flex items-center gap-2 text-base font-display font-bold">
              <Tv className="w-5 h-5 text-sky-400" />
              <span>Playhouse Web Receiver</span>
            </div>
            <p className="text-xs text-slate-400 leading-snug">
              Enter the 6-character Watch Code from your PC Host (<span className="font-mono text-slate-200">K7M-9P2</span>) for HTTPS browsers, or a direct LAN address (<span className="font-mono text-slate-200">192.168.0.11:9480</span>) on HTTP/local.
            </p>
            <input
              type="text"
              value={targetDraft}
              onChange={(e) => setTargetDraft(e.target.value)}
              placeholder="K7M-9P2 or 192.168.0.11:9480"
              className="w-full rounded-xl border border-slate-600 bg-slate-800 px-3 py-2.5 text-center font-mono text-sm tracking-wide focus:outline-none focus:ring-2 focus:ring-sky-500"
            />
            <div className="flex items-center justify-center gap-1.5" role="group" aria-label="Preferred quality">
              {STREAM_QUALITY_PRESETS.map((p) => (
                <button
                  key={p}
                  type="button"
                  onClick={() => setPreset(p)}
                  className={`px-2.5 py-1 rounded-lg border text-xs font-mono font-bold cursor-pointer ${
                    preset === p
                      ? 'bg-sky-500/25 border-sky-400 text-sky-200'
                      : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                  }`}
                >
                  {PRESET_LABELS[p]}
                </button>
              ))}
            </div>
            <button
              type="submit"
              className="w-full rounded-xl bg-sky-600 hover:bg-sky-500 py-2.5 text-sm font-display font-bold cursor-pointer"
            >
              Connect Stream
            </button>
          </form>
        </div>
      )}

      {/* Busy / Replace Overlay */}
      {activeTarget && status === 'busy' && (
        <div
          className="absolute inset-0 flex items-center justify-center p-4 bg-slate-950/85"
          onClick={(e) => e.stopPropagation()}
        >
          <div className="w-full max-w-sm rounded-2xl border border-amber-500/40 bg-slate-900 p-5 space-y-3 text-center">
            <h2 className="text-base font-display font-bold text-amber-300">Host Is Busy</h2>
            <p className="text-xs text-slate-300">
              Another receiver is currently watching {hostInfo?.name || activeTarget}. You can take over the stream cleanly.
            </p>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={handleSwitchHost}
                className="flex-1 rounded-xl border border-slate-600 bg-slate-800 hover:bg-slate-700 py-2 text-xs font-semibold cursor-pointer"
              >
                Switch Host
              </button>
              <button
                type="button"
                onClick={() => {
                  setReplaceFlag(true);
                  setConnectAttempt((n) => n + 1);
                }}
                className="flex-1 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 py-2 text-xs font-display font-bold cursor-pointer"
              >
                Replace Viewer
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Replaced Banner */}
      {activeTarget && status === 'replaced' && (
        <div
          className="absolute inset-0 flex items-center justify-center p-4 bg-slate-950/85"
          onClick={(e) => e.stopPropagation()}
        >
          <div className="w-full max-w-sm rounded-2xl border border-rose-500/40 bg-slate-900 p-5 space-y-3 text-center">
            <h2 className="text-base font-display font-bold text-rose-300">
              Replaced by Another Viewer
            </h2>
            <p className="text-xs text-slate-300">
              Another screen connected to {hostInfo?.name || activeTarget}.
            </p>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={handleSwitchHost}
                className="flex-1 rounded-xl border border-slate-600 bg-slate-800 hover:bg-slate-700 py-2 text-xs font-semibold cursor-pointer"
              >
                Switch Host
              </button>
              <button
                type="button"
                onClick={() => {
                  setReplaceFlag(true);
                  setConnectAttempt((n) => n + 1);
                }}
                className="flex-1 rounded-xl bg-sky-600 hover:bg-sky-500 text-white py-2 text-xs font-display font-bold inline-flex items-center justify-center gap-1.5 cursor-pointer"
              >
                <RefreshCw className="w-3.5 h-3.5" />
                <span>Reconnect</span>
              </button>
            </div>
          </div>
        </div>
      )}

      {(hudVisible || status !== 'live') && activeTarget && status !== 'busy' && status !== 'replaced' && (
        <div
          className="absolute top-3 left-3 right-3 flex flex-wrap items-start justify-between gap-2 pointer-events-none"
          onClick={(e) => e.stopPropagation()}
        >
          <div className="pointer-events-auto rounded-xl border border-slate-700/80 bg-slate-950/80 backdrop-blur px-3 py-2 space-y-1">
            <div className="flex flex-wrap items-center gap-2">
              <span
                className={`px-2 py-0.5 rounded-full border text-[10px] font-mono font-bold uppercase ${getStatusBadgeClass(status)}`}
              >
                {status}
              </span>
              <span className="text-xs font-mono font-bold text-slate-200">
                {hostInfo?.name || activeTarget}
              </span>
              {transportLabel && (
                <span className="text-[10px] font-mono text-slate-400">{transportLabel}</span>
              )}
              {statusMsg && status !== 'live' && (
                <span className="text-[11px] text-slate-400">{statusMsg}</span>
              )}
            </div>
            <div
              data-testid="stream-viewer-stats"
              className="text-[11px] font-mono text-slate-200 tabular-nums"
            >
              {stats
                ? `${stats.width}×${stats.height} @ ${stats.fps} FPS · ${stats.codec || '—'} · ${bitrateMbps} Mbps · ${stats.framesDropped} drop${
                    stats.rttMs !== null ? ` · ${stats.rttMs} ms RTT` : ''
                  } · ICE ${stats.iceState}${stats.candidateType ? ` (${stats.candidateType})` : ''}`
                : 'Waiting for WebRTC stats…'}
            </div>
          </div>

          <div className="pointer-events-auto flex flex-wrap items-center gap-1.5">
            <button
              type="button"
              onClick={() => sendControl('pause')}
              className="rounded-lg border border-slate-700 bg-slate-950/80 px-2.5 py-1.5 text-[11px] font-semibold hover:bg-slate-800 flex items-center gap-1 cursor-pointer"
            >
              <Pause className="w-3.5 h-3.5" />
              <span>Pause</span>
            </button>
            <button
              type="button"
              onClick={() => sendControl('next')}
              className="rounded-lg border border-slate-700 bg-slate-950/80 px-2.5 py-1.5 text-[11px] font-semibold hover:bg-slate-800 flex items-center gap-1 cursor-pointer"
            >
              <SkipForward className="w-3.5 h-3.5" />
              <span>Next</span>
            </button>
            <button
              type="button"
              onClick={() => sendControl('shuffle')}
              className="rounded-lg border border-slate-700 bg-slate-950/80 px-2.5 py-1.5 text-[11px] font-semibold hover:bg-slate-800 flex items-center gap-1 cursor-pointer"
            >
              <Shuffle className="w-3.5 h-3.5" />
              <span>Shuffle</span>
            </button>
            <select
              aria-label="Quality preset"
              value={preset}
              onChange={(e) => handleSelectPreset(e.target.value as StreamQualityPreset)}
              className="rounded-lg border border-slate-700 bg-slate-950/90 px-2 py-1.5 text-[11px] font-mono font-bold text-slate-200 cursor-pointer"
            >
              {STREAM_QUALITY_PRESETS.map((p) => (
                <option key={p} value={p}>
                  {PRESET_LABELS[p]}
                </option>
              ))}
            </select>
            <button
              type="button"
              onClick={() => setMuted((m) => !m)}
              className="rounded-lg border border-slate-700 bg-slate-950/80 px-2.5 py-1.5 text-[11px] font-semibold hover:bg-slate-800 flex items-center gap-1 cursor-pointer"
            >
              {muted ? <VolumeX className="w-3.5 h-3.5" /> : <Volume2 className="w-3.5 h-3.5" />}
              <span>{muted ? 'Unmute' : 'Audio'}</span>
            </button>
            <button
              type="button"
              onClick={() => setDriveMode((d) => !d)}
              className={`rounded-lg border px-2.5 py-1.5 text-[11px] font-semibold flex items-center gap-1 cursor-pointer ${
                driveMode
                  ? 'border-amber-400 bg-amber-500/25 text-amber-200'
                  : 'border-slate-700 bg-slate-950/80 hover:bg-slate-800'
              }`}
            >
              <Gamepad2 className="w-3.5 h-3.5" />
              <span>Drive</span>
            </button>
            <button
              type="button"
              onClick={handleSwitchHost}
              className="rounded-lg border border-slate-700 bg-slate-950/80 px-2.5 py-1.5 text-[11px] font-semibold hover:bg-slate-800 cursor-pointer"
            >
              Switch
            </button>
            <button
              type="button"
              onClick={handleFullscreen}
              className="rounded-lg border border-slate-700 bg-slate-950/80 px-2.5 py-1.5 text-[11px] font-semibold hover:bg-slate-800 flex items-center gap-1 cursor-pointer"
            >
              <Maximize2 className="w-3.5 h-3.5" />
              <span>Full</span>
            </button>
          </div>
        </div>
      )}

      {/* Optional Touch Drive Controls */}
      {driveMode && activeTarget && status === 'live' && (
        <div
          className="absolute bottom-4 left-4 right-4 flex items-end justify-between pointer-events-none"
          onClick={(e) => e.stopPropagation()}
        >
          <div className="pointer-events-auto flex items-center gap-2">
            <button
              type="button"
              onPointerDown={() => setTouchDriveField({ steer: -1 })}
              onPointerUp={() => setTouchDriveField({ steer: 0 })}
              onPointerLeave={() => setTouchDriveField({ steer: 0 })}
              className="w-14 h-14 rounded-xl border border-slate-600 bg-slate-900/80 active:bg-sky-500/50 flex items-center justify-center"
              aria-label="Steer Left"
            >
              <ArrowLeft className="w-6 h-6" />
            </button>
            <button
              type="button"
              onPointerDown={() => setTouchDriveField({ steer: 1 })}
              onPointerUp={() => setTouchDriveField({ steer: 0 })}
              onPointerLeave={() => setTouchDriveField({ steer: 0 })}
              className="w-14 h-14 rounded-xl border border-slate-600 bg-slate-900/80 active:bg-sky-500/50 flex items-center justify-center"
              aria-label="Steer Right"
            >
              <ArrowRight className="w-6 h-6" />
            </button>
          </div>
          <div className="pointer-events-auto flex items-center gap-2">
            <button
              type="button"
              onPointerDown={() => setTouchDriveField({ brake: true })}
              onPointerUp={() => setTouchDriveField({ brake: false })}
              onPointerLeave={() => setTouchDriveField({ brake: false })}
              className="px-4 h-14 rounded-xl border border-rose-500/60 bg-rose-950/75 active:bg-rose-500/60 text-xs font-display font-bold uppercase"
            >
              Brake
            </button>
            <button
              type="button"
              onPointerDown={() => setTouchDriveField({ throttle: 1 })}
              onPointerUp={() => setTouchDriveField({ throttle: 0 })}
              onPointerLeave={() => setTouchDriveField({ throttle: 0 })}
              className="px-5 h-14 rounded-xl border border-emerald-400/60 bg-emerald-950/75 active:bg-emerald-500/60 text-xs font-display font-bold uppercase"
            >
              Gas
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
