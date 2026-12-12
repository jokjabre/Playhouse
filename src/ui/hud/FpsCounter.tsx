interface FpsCounterProps {
  fps: number;
}

/**
 * Compact, unobtrusive top-left FPS badge for monitoring rendering performance
 * across desktop, mobile, and Smart TV browsers.
 */
export function FpsCounter({ fps }: FpsCounterProps) {
  const toneClass =
    fps >= 50
      ? 'text-emerald-300 border-emerald-400/25'
      : fps >= 30
        ? 'text-amber-300 border-amber-400/25'
        : 'text-rose-300 border-rose-400/30';

  return (
    <div
      data-testid="fps-counter"
      aria-label={`Frames per second: ${fps}`}
      className={`fixed top-3 left-3 z-40 pointer-events-none select-none px-2.5 py-1 rounded-full bg-slate-950/65 backdrop-blur-md border text-[11px] font-bold tracking-wider tabular-nums shadow-sm ${toneClass}`}
      style={{
        top: 'max(0.75rem, env(safe-area-inset-top))',
        left: 'max(0.75rem, env(safe-area-inset-left))',
      }}
    >
      {fps} FPS
    </div>
  );
}
