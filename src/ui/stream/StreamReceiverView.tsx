import { Maximize2, Pause, Shuffle, SkipForward, Tv } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import {
  createLanStreamViewer,
  type LanStreamControlAction,
  type LanStreamStats,
  type LanStreamStatus,
  type LanStreamViewerHandle,
  normalizeStreamCode,
} from '../../cloud';

export interface StreamReceiverViewProps {
  initialRoomCode: string;
}

function getStatusBadgeClass(status: LanStreamStatus): string {
  if (status === 'live') return 'bg-emerald-500/20 text-emerald-300 border-emerald-400/40';
  if (status === 'error') return 'bg-rose-500/20 text-rose-300 border-rose-400/40';
  return 'bg-amber-500/20 text-amber-300 border-amber-400/40';
}

export function StreamReceiverView({ initialRoomCode }: StreamReceiverViewProps) {
  const [roomCode, setRoomCode] = useState(() => normalizeStreamCode(initialRoomCode));
  const [codeDraft, setCodeDraft] = useState(() => normalizeStreamCode(initialRoomCode));
  const [status, setStatus] = useState<LanStreamStatus>('waiting');
  const [statusMsg, setStatusMsg] = useState('');
  const [stats, setStats] = useState<LanStreamStats | null>(null);
  const [hudVisible, setHudVisible] = useState(true);

  const videoRef = useRef<HTMLVideoElement | null>(null);
  const viewerRef = useRef<LanStreamViewerHandle | null>(null);

  useEffect(() => {
    const videoEl = videoRef.current;
    if (!videoEl || !roomCode) {
      setStatus('idle');
      setStatusMsg('Enter stream code');
      return;
    }

    const handle = createLanStreamViewer({
      roomCode,
      videoElement: videoEl,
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
  }, [roomCode]);

  const sendControl = (action: LanStreamControlAction) => {
    viewerRef.current?.sendControl(action);
  };

  const handleFullscreen = () => {
    const doc = document.documentElement;
    if (!document.fullscreenElement) {
      void doc.requestFullscreen?.().catch(() => {});
    } else {
      void document.exitFullscreen?.().catch(() => {});
    }
  };

  const handleConnect = (e: React.FormEvent) => {
    e.preventDefault();
    const clean = normalizeStreamCode(codeDraft);
    if (clean) setRoomCode(clean);
  };

  const bitrateMbps = stats ? (stats.bitrateKbps / 1000).toFixed(1) : '0.0';

  return (
    <div
      className="fixed inset-0 bg-black text-white select-none overflow-hidden"
      onClick={() => setHudVisible((v) => !v)}
    >
      <video
        ref={videoRef}
        autoPlay
        playsInline
        muted
        className="w-full h-full object-contain bg-black"
      />

      {!roomCode && (
        <div
          className="absolute inset-0 flex items-center justify-center p-4 bg-slate-950/90"
          onClick={(e) => e.stopPropagation()}
        >
          <form
            onSubmit={handleConnect}
            className="w-full max-w-xs rounded-2xl border border-slate-700 bg-slate-900 p-5 space-y-3"
          >
            <div className="flex items-center gap-2 text-base font-display font-bold">
              <Tv className="w-5 h-5 text-sky-400" />
              <span>Playhouse LAN Receiver</span>
            </div>
            <p className="text-xs text-slate-400">
              Enter the stream code shown on your PC Settings → Devices panel.
            </p>
            <input
              type="text"
              value={codeDraft}
              onChange={(e) => setCodeDraft(normalizeStreamCode(e.target.value))}
              placeholder="e.g. K7M4"
              className="w-full rounded-xl border border-slate-600 bg-slate-800 px-3 py-2 text-center font-mono text-lg tracking-widest uppercase focus:outline-none focus:ring-2 focus:ring-sky-500"
            />
            <button
              type="submit"
              className="w-full rounded-xl bg-sky-600 hover:bg-sky-500 py-2 text-sm font-display font-bold cursor-pointer"
            >
              Connect Stream
            </button>
          </form>
        </div>
      )}

      {(hudVisible || status !== 'live') && roomCode && (
        <div
          className="absolute top-3 left-3 right-3 flex flex-wrap items-start justify-between gap-2 pointer-events-none"
          onClick={(e) => e.stopPropagation()}
        >
          <div className="pointer-events-auto rounded-xl border border-slate-700/80 bg-slate-950/80 backdrop-blur px-3 py-2 space-y-1">
            <div className="flex items-center gap-2">
              <span
                className={`px-2 py-0.5 rounded-full border text-[10px] font-mono font-bold uppercase ${getStatusBadgeClass(status)}`}
              >
                {status}
              </span>
              <span className="text-xs font-mono font-bold text-slate-200">{roomCode}</span>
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

          <div className="pointer-events-auto flex items-center gap-1.5">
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
    </div>
  );
}
