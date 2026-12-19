import { useEffect, useState } from 'react';
import type { RenderDiagnostics } from '../../types';

interface FpsCounterProps {
  registerListener: (listener: ((diag: RenderDiagnostics) => void) | null) => void;
  debugMode?: boolean;
  hidden?: boolean;
  inline?: boolean;
}

/**
 * Compact, unobtrusive top-left FPS badge that owns its own React state
 * so 500 ms FPS updates never re-render the parent App tree.
 * Supports `inline` mode for side-by-side placement inside RaceHud's top-left cluster.
 * When `?debug=1` is present, displays tier, WebGL version, canvas size, and draw calls.
 */
export function FpsCounter({
  registerListener,
  debugMode = false,
  hidden = false,
  inline = false,
}: FpsCounterProps) {
  const [diag, setDiag] = useState<RenderDiagnostics>({
    fps: 60,
    tier: 'high',
    isWebGl2: true,
    gpuRenderer: '',
    canvasWidth: 0,
    canvasHeight: 0,
    drawCalls: 0,
    triangles: 0,
    maxFps: 0,
  });

  useEffect(() => {
    registerListener(setDiag);
    return () => registerListener(null);
  }, [registerListener]);

  if (hidden) {
    return null;
  }

  const { fps } = diag;
  const toneClass =
    fps >= 50
      ? 'text-emerald-300 border-emerald-400/25'
      : fps >= 30
        ? 'text-amber-300 border-amber-400/25'
        : 'text-rose-300 border-rose-400/30';

  return (
    <div
      className={
        inline
          ? 'relative pointer-events-none select-none inline-flex items-center'
          : 'fixed top-3 left-3 z-40 pointer-events-none select-none flex flex-col items-start gap-1'
      }
      style={
        inline
          ? undefined
          : {
              top: 'max(0.75rem, env(safe-area-inset-top))',
              left: 'max(0.75rem, env(safe-area-inset-left))',
            }
      }
    >
      <div
        data-testid="fps-counter"
        aria-label={`Frames per second: ${fps}`}
        className={`px-2.5 py-1 rounded-full bg-slate-950/80 border text-[11px] font-bold tracking-wider tabular-nums shadow-sm ${toneClass}`}
      >
        {fps} FPS
      </div>
      {debugMode && (
        <div
          data-testid="debug-diagnostics"
          className={`${
            inline ? 'absolute top-full left-0 mt-1.5 z-40 w-max ' : ''
          }px-2.5 py-1.5 rounded-lg bg-slate-950/85 border border-slate-700/60 text-[10px] leading-tight text-slate-200 font-mono tabular-nums shadow-md max-w-[280px]`}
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
    </div>
  );
}

