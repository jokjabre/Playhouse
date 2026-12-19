import { useEffect, useRef, useState } from 'react';
import type { RenderDiagnostics } from '../../types';

export type DiagnosticsListener = (diag: RenderDiagnostics) => void;
export type DiagnosticsRegistrar = (listener: DiagnosticsListener) => () => void;

const DEFAULT_DIAGNOSTICS: RenderDiagnostics = {
  fps: 60,
  tier: 'high',
  isWebGl2: true,
  gpuRenderer: '',
  canvasWidth: 0,
  canvasHeight: 0,
  drawCalls: 0,
  triangles: 0,
  maxFps: 0,
};

const THROTTLE_MS = 500;

/**
 * Subscribes to Godot render diagnostics without storing FPS state in App.
 * Enforces a 500 ms max update cadence so parent trees never re-render at frame rate.
 */
export function useRenderDiagnostics(
  registerListener: DiagnosticsRegistrar,
  enabled = true,
): { fps: number; diag: RenderDiagnostics } {
  const [diag, setDiag] = useState<RenderDiagnostics>(DEFAULT_DIAGNOSTICS);
  const lastCommittedAtRef = useRef<number>(0);
  const hasCommittedRef = useRef<boolean>(false);
  const pendingDiagRef = useRef<RenderDiagnostics | null>(null);
  const timerRef = useRef<number | null>(null);

  useEffect(() => {
    if (!enabled) return;

    const commit = (nextDiag: RenderDiagnostics) => {
      hasCommittedRef.current = true;
      lastCommittedAtRef.current = performance.now();
      pendingDiagRef.current = null;
      setDiag(nextDiag);
    };

    const handleDiag = (nextDiag: RenderDiagnostics) => {
      const elapsed = performance.now() - lastCommittedAtRef.current;
      if (!hasCommittedRef.current || elapsed >= THROTTLE_MS) {
        if (timerRef.current !== null) {
          window.clearTimeout(timerRef.current);
          timerRef.current = null;
        }
        commit(nextDiag);
        return;
      }

      pendingDiagRef.current = nextDiag;
      if (timerRef.current === null) {
        timerRef.current = window.setTimeout(() => {
          timerRef.current = null;
          if (pendingDiagRef.current) {
            commit(pendingDiagRef.current);
          }
        }, Math.max(0, THROTTLE_MS - elapsed));
      }
    };

    const unsubscribe = registerListener(handleDiag);
    return () => {
      unsubscribe();
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
        timerRef.current = null;
      }
      pendingDiagRef.current = null;
      hasCommittedRef.current = false;
    };
  }, [registerListener, enabled]);

  return { fps: diag.fps, diag };
}
