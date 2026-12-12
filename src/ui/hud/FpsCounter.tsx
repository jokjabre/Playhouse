import { useEffect, useState } from 'react';

interface FpsCounterProps {
  registerListener: (listener: ((fps: number) => void) | null) => void;
}

/**
 * Compact, unobtrusive top-left FPS badge that owns its own React state
 * so 500 ms FPS updates never re-render the parent App tree.
 */
export function FpsCounter({ registerListener }: FpsCounterProps) {
  const [fps, setFps] = useState(60);

  useEffect(() => {
    registerListener(setFps);
    return () => registerListener(null);
  }, [registerListener]);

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
