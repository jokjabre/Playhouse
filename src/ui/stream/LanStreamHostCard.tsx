import { Cast, Radio, Square, Volume2, VolumeX } from 'lucide-react';
import {
  type LanStreamStats,
  type LanStreamStatus,
  STREAM_QUALITY_PRESETS,
  type StreamQualityPreset,
  type WebStreamSignalingKind,
} from '../../cloud';

export interface LanStreamHostCardProps {
  active: boolean;
  roomCode: string;
  status: LanStreamStatus;
  statusMessage?: string;
  stats: LanStreamStats | null;
  lanUrls: string[];
  preset: StreamQualityPreset;
  includeAudio: boolean;
  transport: WebStreamSignalingKind | null;
  onSelectPreset: (preset: StreamQualityPreset) => void;
  onToggleIncludeAudio: (include: boolean) => void;
  onToggleStream: () => void;
}

const PRESET_LABELS: Record<StreamQualityPreset, string> = {
  '1080p60': '1080p60',
  '720p60': '720p60',
  auto: 'Auto',
};

export function LanStreamHostCard({
  active,
  roomCode,
  status,
  statusMessage,
  stats,
  lanUrls,
  preset,
  includeAudio,
  transport,
  onSelectPreset,
  onToggleIncludeAudio,
  onToggleStream,
}: LanStreamHostCardProps) {
  const bitrateMbps = stats ? (stats.bitrateKbps / 1000).toFixed(1) : '0.0';

  return (
    <div
      data-testid="lan-stream-host-card"
      className="rounded-xl border border-emerald-500/30 bg-slate-800/60 p-3 space-y-2.5"
    >
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2 text-xs font-semibold text-white">
          <Cast className="w-4 h-4 text-emerald-400 shrink-0" />
          <span>Stream from Browser (Web Host)</span>
        </div>
        {active ? (
          <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-mono font-bold uppercase bg-emerald-500/20 text-emerald-300 border border-emerald-500/30">
            <Radio className="w-2.5 h-2.5 animate-pulse" />
            {status}
          </span>
        ) : (
          <span className="text-[10px] text-slate-400">Off</span>
        )}
      </div>

      <p className="text-[11px] text-slate-300 leading-snug">
        Stream this browser&apos;s live Godot canvas over WebRTC to any phone, tablet, or TV
        running the Web Receiver (<span className="font-mono text-slate-200">/?watch</span>) or
        native Android Receiver. Uses Firestore when configured or local LAN dev signaling.
      </p>

      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex items-center gap-1" role="group" aria-label="Stream quality preset">
          {STREAM_QUALITY_PRESETS.map((p) => {
            const selected = preset === p;
            return (
              <button
                key={p}
                type="button"
                data-testid={`lan-stream-preset-${p}`}
                aria-pressed={selected}
                onClick={() => onSelectPreset(p)}
                className={`px-2 py-1 rounded-md text-[11px] font-mono font-bold border transition-colors cursor-pointer ${
                  selected
                    ? 'bg-emerald-500/25 border-emerald-400 text-emerald-200'
                    : 'bg-slate-900/60 border-slate-700 text-slate-300 hover:bg-slate-700/70'
                }`}
              >
                {PRESET_LABELS[p]}
              </button>
            );
          })}
        </div>

        <button
          type="button"
          disabled={active}
          onClick={() => onToggleIncludeAudio(!includeAudio)}
          title={active ? 'Stop stream to change audio tap' : 'Optional tab/system audio capture'}
          className={`inline-flex items-center gap-1 px-2 py-1 rounded-md text-[11px] font-semibold border transition-colors ${
            active ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'
          } ${
            includeAudio
              ? 'bg-sky-500/20 border-sky-400/60 text-sky-200'
              : 'bg-slate-900/60 border-slate-700 text-slate-400 hover:text-slate-200'
          }`}
        >
          {includeAudio ? (
            <Volume2 className="w-3.5 h-3.5 shrink-0" />
          ) : (
            <VolumeX className="w-3.5 h-3.5 shrink-0" />
          )}
          <span>{includeAudio ? 'Audio On' : 'Video Only'}</span>
        </button>
      </div>

      <button
        type="button"
        data-testid="lan-stream-toggle"
        onClick={onToggleStream}
        className={`w-full min-h-[38px] rounded-lg text-xs font-display font-bold flex items-center justify-center gap-1.5 transition-colors cursor-pointer ${
          active
            ? 'bg-rose-600 hover:bg-rose-500 text-white'
            : 'bg-emerald-600 hover:bg-emerald-500 text-white'
        }`}
      >
        {active ? (
          <>
            <Square className="w-3.5 h-3.5 fill-current" />
            <span>Stop Stream ({roomCode})</span>
          </>
        ) : (
          <>
            <Cast className="w-3.5 h-3.5" />
            <span>Start Web Stream</span>
          </>
        )}
      </button>

      {active && (
        <div className="space-y-1.5 rounded-lg bg-slate-900/80 border border-slate-700/70 p-2.5 text-[11px]">
          <div className="flex items-center justify-between gap-2">
            <span className="text-slate-400">Code</span>
            <div className="flex items-center gap-2">
              {transport && (
                <span className="text-[10px] font-mono text-slate-400">
                  {transport === 'firestore' ? 'Firestore' : 'LAN Dev'}
                </span>
              )}
              <span data-testid="lan-stream-code" className="font-mono font-bold text-emerald-300">
                {roomCode}
              </span>
            </div>
          </div>
          {lanUrls.length > 0 && (
            <div className="space-y-0.5">
              <div className="text-[10px] text-slate-400">Open on TV / tablet browser:</div>
              {lanUrls.map((url) => (
                <div
                  key={url}
                  data-testid="lan-stream-url"
                  className="font-mono text-[10px] text-sky-300 break-all select-all"
                >
                  {url}
                </div>
              ))}
            </div>
          )}
          <div
            data-testid="lan-stream-host-stats"
            className="text-[10px] font-mono text-slate-200 tabular-nums pt-0.5"
          >
            {stats
              ? `${stats.width}×${stats.height} @ ${stats.fps} FPS · ${stats.codec || '—'} · ${bitrateMbps} Mbps · ICE ${stats.iceState}`
              : statusMessage || 'Waiting for viewer…'}
          </div>
        </div>
      )}
    </div>
  );
}
