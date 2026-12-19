import { Activity } from 'lucide-react';
import { type DiagnosticsRegistrar, useRenderDiagnostics } from '../hud/useRenderDiagnostics';

export interface DiagnosticsCardProps {
  registerListener: DiagnosticsRegistrar;
}

function getFpsBadgeClass(fps: number): string {
  if (fps >= 50) return 'text-emerald-300 bg-emerald-500/15 border-emerald-400/30';
  if (fps >= 30) return 'text-amber-300 bg-amber-500/15 border-amber-400/30';
  return 'text-rose-300 bg-rose-500/15 border-rose-400/35';
}

export function DiagnosticsCard({ registerListener }: DiagnosticsCardProps) {
  const { fps, diag } = useRenderDiagnostics(registerListener);

  return (
    <div
      data-testid="settings-diagnostics-card"
      className="rounded-xl border border-slate-700/80 bg-slate-800/60 p-3 space-y-2.5"
    >
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2 text-xs font-semibold text-slate-100">
          <Activity className="w-4 h-4 text-emerald-400 shrink-0" />
          <span>Render Diagnostics</span>
        </div>
        <div className="flex items-center gap-1.5">
          {diag.maxFps > 0 && (
            <span className="px-2 py-0.5 rounded-full bg-amber-500/15 border border-amber-400/30 text-[10px] font-telemetry font-bold text-amber-300 tabular-nums">
              cap {diag.maxFps}
            </span>
          )}
          <span
            className={`px-2.5 py-0.5 rounded-full border text-[11px] font-telemetry font-bold tabular-nums ${getFpsBadgeClass(fps)}`}
          >
            {fps} FPS
          </span>
        </div>
      </div>

      <div className="grid grid-cols-2 sm:grid-cols-3 gap-2 text-[11px]">
        <div className="rounded-lg bg-slate-900/70 border border-slate-700/60 px-2.5 py-1.5">
          <div className="text-[10px] text-slate-400">Tier</div>
          <div className="font-mono font-bold text-sky-300 truncate">{diag.tier}</div>
        </div>
        <div className="rounded-lg bg-slate-900/70 border border-slate-700/60 px-2.5 py-1.5">
          <div className="text-[10px] text-slate-400">WebGL</div>
          <div className="font-mono font-semibold text-slate-100">
            {diag.isWebGl2 ? 'WebGL2' : 'WebGL1'}
          </div>
        </div>
        <div className="rounded-lg bg-slate-900/70 border border-slate-700/60 px-2.5 py-1.5">
          <div className="text-[10px] text-slate-400">Canvas</div>
          <div className="font-mono font-semibold text-slate-100 tabular-nums">
            {diag.canvasWidth}×{diag.canvasHeight}
          </div>
        </div>
        <div className="rounded-lg bg-slate-900/70 border border-slate-700/60 px-2.5 py-1.5">
          <div className="text-[10px] text-slate-400">Draw Calls</div>
          <div className="font-mono font-semibold text-slate-100 tabular-nums">
            {diag.drawCalls}
          </div>
        </div>
        <div className="rounded-lg bg-slate-900/70 border border-slate-700/60 px-2.5 py-1.5 sm:col-span-2">
          <div className="text-[10px] text-slate-400">Triangles</div>
          <div className="font-mono font-semibold text-slate-100 tabular-nums">
            {(diag.triangles / 1000).toFixed(1)}k ({diag.triangles.toLocaleString()})
          </div>
        </div>
      </div>

      {diag.gpuRenderer && (
        <div className="text-[10px] font-mono text-slate-400 truncate" title={diag.gpuRenderer}>
          GPU: {diag.gpuRenderer}
        </div>
      )}
    </div>
  );
}
