import { type DiagnosticsRegistrar, useRenderDiagnostics } from './useRenderDiagnostics';

export interface PinnedFpsBadgeProps {
  registerListener: DiagnosticsRegistrar;
  pinFps: boolean;
  debugMode?: boolean;
  hidden?: boolean;
}

function getFpsToneClass(fps: number): string {
  if (fps >= 50) return 'text-emerald-300 border-emerald-400/25';
  if (fps >= 30) return 'text-amber-300 border-amber-400/25';
  return 'text-rose-300 border-rose-400/30';
}

/**
 * Optional bottom-left FPS pill (forced on when `?debug=1`), plus the debug diagnostics
 * readout above it in debug mode. Owns its own hook state so App never re-renders at 500 ms.
 */
export function PinnedFpsBadge({
  registerListener,
  pinFps,
  debugMode = false,
  hidden = false,
}: PinnedFpsBadgeProps) {
  const visible = !hidden && (pinFps || debugMode);
  const { fps, diag } = useRenderDiagnostics(registerListener, visible);

  if (!visible) {
    return null;
  }

  return (
    <div
      className="fixed bottom-3 left-3 z-20 pointer-events-none select-none flex flex-col items-start gap-1"
      style={{
        bottom: 'max(0.75rem, env(safe-area-inset-bottom))',
        left: 'max(0.75rem, env(safe-area-inset-left))',
      }}
    >
      {debugMode && (
        <div
          data-testid="debug-diagnostics"
          className="px-2.5 py-1.5 rounded-lg bg-slate-950/85 border border-slate-700/60 text-[10px] leading-tight text-slate-200 font-mono tabular-nums shadow-md max-w-[280px]"
        >
          <div className="flex items-center gap-2">
            <span className="text-sky-300 font-bold">{diag.tier}</span>
            <span>{diag.isWebGl2 ? 'WebGL2' : 'WebGL1'}</span>
            <span>
              {diag.canvasWidth}×{diag.canvasHeight}
            </span>
            {diag.maxFps > 0 && <span className="text-amber-300">cap {diag.maxFps}</span>}
          </div>
          <div className="text-slate-300">
            {diag.drawCalls} calls · {(diag.triangles / 1000).toFixed(1)}k tris
          </div>
          {diag.gpuRenderer && (
            <div className="text-slate-400 truncate" title={diag.gpuRenderer}>
              {diag.gpuRenderer}
            </div>
          )}
        </div>
      )}

      <div
        data-testid="fps-pinned-badge"
        aria-label={`Frames per second: ${fps}`}
        className={`px-2.5 py-1 rounded-full bg-slate-950/80 border text-[11px] font-bold tracking-wider font-telemetry tabular-nums shadow-sm ${getFpsToneClass(fps)}`}
      >
        {fps} FPS
      </div>
    </div>
  );
}
