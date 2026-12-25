import { Monitor, RotateCcw } from 'lucide-react';
import type { GraphicsProfileSource, GraphicsQuality, GraphicsTier } from '../../types';

interface GraphicsQualityControlProps {
  activeTier: GraphicsTier;
  source: GraphicsProfileSource;
  onSelectQuality: (quality: GraphicsQuality) => void;
  onAutoDetect: () => void;
}

const QUALITY_OPTIONS: Array<{ id: GraphicsQuality; label: string }> = [
  { id: 'tv-low', label: 'Low (TV)' },
  { id: 'medium', label: 'Medium' },
  { id: 'high', label: 'High' },
  { id: 'ultra', label: 'Ultra GPU' },
];

export function GraphicsQualityControl({
  activeTier,
  source,
  onSelectQuality,
  onAutoDetect,
}: GraphicsQualityControlProps) {
  const isSoftware = activeTier === 'software';

  const helperText = isSoftware
    ? 'Software WebGL detected — hardware quality tiers unavailable.'
    : source === 'url'
      ? 'Session override from URL — pick a tier to save locally.'
      : 'Saved on this device · Auto-detects on first launch.';

  return (
    <div className="space-y-2 rounded-xl bg-slate-800/60 border border-slate-700/80 p-2.5">
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2 text-xs font-semibold text-slate-100">
          <Monitor className="w-4 h-4 text-sky-400 shrink-0" />
          <span>Graphics Quality</span>
        </div>
        <button
          type="button"
          data-testid="quality-auto"
          disabled={isSoftware}
          onClick={onAutoDetect}
          title="Re-run hardware auto-detection"
          className={`inline-flex items-center gap-1 rounded-lg border px-2.5 py-1 text-[11px] font-display font-bold transition-colors ${
            isSoftware
              ? 'bg-slate-900/60 border-slate-700 text-slate-500 cursor-not-allowed'
              : 'bg-slate-900/80 hover:bg-slate-700 border-slate-600 text-slate-200 cursor-pointer'
          }`}
        >
          <RotateCcw className="w-3 h-3" />
          <span>Auto</span>
        </button>
      </div>

      <div className="grid grid-cols-2 sm:grid-cols-4 gap-1.5">
        {QUALITY_OPTIONS.map((opt) => {
          const active = activeTier === opt.id;
          return (
            <button
              key={opt.id}
              type="button"
              data-testid={`quality-${opt.id}`}
              aria-pressed={active}
              disabled={isSoftware}
              onClick={() => onSelectQuality(opt.id)}
              className={`min-h-[44px] rounded-xl border text-xs font-display font-bold transition-colors ${
                isSoftware
                  ? 'bg-slate-900/60 border-slate-800 text-slate-500 cursor-not-allowed'
                  : active
                    ? 'bg-sky-600 border-sky-400 text-white cursor-pointer'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700 cursor-pointer'
              }`}
            >
              {opt.label}
            </button>
          );
        })}
      </div>

      <p className="text-[11px] text-slate-400 leading-snug">{helperText}</p>
    </div>
  );
}
