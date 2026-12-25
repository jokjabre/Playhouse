import { Activity } from 'lucide-react';
import { type DiagnosticsRegistrar, useRenderDiagnostics } from '../hud/useRenderDiagnostics';

export interface DiagnosticsCardProps {
  registerListener: DiagnosticsRegistrar;
  diagnosticScale?: number;
  onSelectDiagnosticScale?: (scale: number) => void;
}

const SCALE_PRESETS: readonly { value: number; label: string }[] = [
  { value: 0, label: 'Auto' },
  { value: 0.75, label: '0.75×' },
  { value: 0.85, label: '0.85×' },
  { value: 1.0, label: '1.0×' },
  { value: 1.25, label: '1.25×' },
  { value: 1.5, label: '1.5×' },
];

function getFpsBadgeClass(fps: number): string {
  if (fps >= 50) return 'text-emerald-300 bg-emerald-500/15 border-emerald-400/30';
  if (fps >= 30) return 'text-amber-300 bg-amber-500/15 border-amber-400/30';
  return 'text-rose-300 bg-rose-500/15 border-rose-400/35';
}

export function DiagnosticsCard({
  registerListener,
  diagnosticScale = 0,
  onSelectDiagnosticScale,
}: DiagnosticsCardProps) {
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
        <div
          data-testid="diagnostics-cpu-timing"
          className="rounded-lg bg-slate-900/70 border border-slate-700/60 px-2.5 py-1.5 sm:col-span-2"
        >
          <div className="text-[10px] text-slate-400">CPU Sim / Visual</div>
          <div className="font-mono font-semibold text-slate-100 tabular-nums">
            {diag.simMs !== undefined && diag.visMs !== undefined
              ? `${diag.simMs.toFixed(2)} ms / ${diag.visMs.toFixed(2)} ms${
                  diag.substeps ? ` (${diag.substeps} sub)` : ''
                }`
              : '—'}
          </div>
        </div>
        <div
          data-testid="diagnostics-cpu-budget"
          className="rounded-lg bg-slate-900/70 border border-slate-700/60 px-2.5 py-1.5"
        >
          <div className="text-[10px] text-slate-400">CPU Budget</div>
          <div className="font-mono font-semibold text-amber-300 truncate">
            {diag.cpuBudget === 'web-light'
              ? 'Web-Light'
              : diag.cpuBudget === 'native-full'
                ? 'Native'
                : '—'}
          </div>
        </div>
      </div>

      {onSelectDiagnosticScale && (
        <div className="space-y-1.5 pt-0.5">
          <div className="flex items-center justify-between text-[10px] text-slate-400">
            <span>Live 3D Scale</span>
            <span className="font-mono text-slate-300 tabular-nums">
              {diagnosticScale > 0 ? `${diagnosticScale.toFixed(2).replace(/\.00$/, '.0')}×` : 'Tier default'}
            </span>
          </div>
          <div className="grid grid-cols-6 gap-1">
            {SCALE_PRESETS.map((opt) => {
              const isActive = Math.abs(diagnosticScale - opt.value) < 0.01;
              return (
                <button
                  key={opt.label}
                  type="button"
                  data-testid={`settings-scale-${opt.value === 0 ? 'auto' : String(opt.value)}`}
                  aria-pressed={isActive}
                  onClick={() => onSelectDiagnosticScale(opt.value)}
                  className={`rounded-lg border px-1.5 py-1 text-[10px] font-mono font-semibold transition-colors cursor-pointer ${
                    isActive
                      ? 'border-emerald-400/70 bg-emerald-500/20 text-emerald-200'
                      : 'border-slate-700/80 bg-slate-900/70 text-slate-300 hover:border-slate-500 hover:text-white'
                  }`}
                >
                  {opt.label}
                </button>
              );
            })}
          </div>
        </div>
      )}

      {diag.gpuRenderer && (
        <div className="text-[10px] font-mono text-slate-400 truncate" title={diag.gpuRenderer}>
          GPU: {diag.gpuRenderer}
        </div>
      )}
    </div>
  );
}
