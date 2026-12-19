import { useEffect, useRef, useState } from 'react';
import type { RenderDiagnostics } from '../../types';
import type { DiagnosticsRegistrar } from './useRenderDiagnostics';

const LOW_FPS_THRESHOLD = 30;
const LOW_FPS_HOLD_MS = 3000;
const RECOVER_FPS_THRESHOLD = 35;
const RECOVER_HOLD_MS = 2000;

/**
 * Tracks sustained low-FPS state without re-rendering App on every diagnostics tick.
 * Triggers true when FPS stays below 30 for >= 3 s, and clears after FPS stays >= 35 for >= 2 s.
 */
export function useLowFpsWarning(registerListener: DiagnosticsRegistrar): boolean {
  const [perfWarning, setPerfWarning] = useState(false);
  const warningRef = useRef(false);
  const lowSinceRef = useRef<number | null>(null);
  const recoverSinceRef = useRef<number | null>(null);

  useEffect(() => {
    const resetHolds = () => {
      lowSinceRef.current = null;
      recoverSinceRef.current = null;
    };

    const handleVisibilityChange = () => {
      if (typeof document !== 'undefined' && document.hidden) {
        resetHolds();
      }
    };

    const handleDiag = (diag: RenderDiagnostics) => {
      if (typeof document !== 'undefined' && document.hidden) return;
      const { fps } = diag;
      if (!Number.isFinite(fps) || fps <= 0) return;

      const now = performance.now();

      if (!warningRef.current) {
        if (fps < LOW_FPS_THRESHOLD) {
          if (lowSinceRef.current === null) {
            lowSinceRef.current = now;
          } else if (now - lowSinceRef.current >= LOW_FPS_HOLD_MS) {
            warningRef.current = true;
            resetHolds();
            setPerfWarning(true);
          }
        } else {
          lowSinceRef.current = null;
        }
        return;
      }

      if (fps >= RECOVER_FPS_THRESHOLD) {
        if (recoverSinceRef.current === null) {
          recoverSinceRef.current = now;
        } else if (now - recoverSinceRef.current >= RECOVER_HOLD_MS) {
          warningRef.current = false;
          resetHolds();
          setPerfWarning(false);
        }
      } else {
        recoverSinceRef.current = null;
      }
    };

    if (typeof document !== 'undefined') {
      document.addEventListener('visibilitychange', handleVisibilityChange);
    }
    const unsubscribe = registerListener(handleDiag);

    return () => {
      unsubscribe();
      if (typeof document !== 'undefined') {
        document.removeEventListener('visibilitychange', handleVisibilityChange);
      }
      resetHolds();
    };
  }, [registerListener]);

  return perfWarning;
}
