import { useEffect, useState } from 'react';
import type { TouchDriveInput } from '../../rendering/inputController';
import type { DriveMode } from '../../types';

const TOP_HUD_WAKE_PX = 76;
const QUICK_TAP_MAX_MS = 240;
const QUICK_TAP_MAX_DRAG_PX = 18;

function isTouchInsideUiControl(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  return Boolean(
    target.closest('[data-hud-controls="true"], [role="dialog"], button, input, select, a'),
  );
}

interface UseTouchSteeringOptions {
  cleanRecordingMode: boolean;
  driveMode: DriveMode;
  touchInputRef?: { current: TouchDriveInput };
  onTouchDriveChange?: () => void;
  onUnlockAudio?: () => void;
  onUserInteract: () => void;
}

export function useTouchSteering({
  cleanRecordingMode,
  driveMode,
  touchInputRef,
  onTouchDriveChange,
  onUnlockAudio,
  onUserInteract,
}: UseTouchSteeringOptions): -1 | 0 | 1 {
  const [activeTouchSteer, setActiveTouchSteer] = useState<-1 | 0 | 1>(0);

  // Full-screen left/right half touch steering on touch devices (no small corner buttons,
  // and non-passive touchstart + contextmenu prevention eliminates long-press haptics/right-click).
  useEffect(() => {
    if (cleanRecordingMode || driveMode === 'auto') {
      if (touchInputRef) {
        touchInputRef.current.steer = 0;
        touchInputRef.current.throttle = 0;
        touchInputRef.current.brake = false;
        touchInputRef.current.airPitch = 0;
      }
      setActiveTouchSteer(0);
      onTouchDriveChange?.();
      return;
    }

    const activeFingers = new Map<number, -1 | 1>();
    let tapFingerId: number | null = null;
    let tapStartTime = 0;
    let tapStartX = 0;
    let tapStartY = 0;
    let tapMoved = false;

    const resolveHalf = (clientX: number): -1 | 1 => {
      const halfW = (typeof window !== 'undefined' ? window.innerWidth : 1) * 0.5;
      return clientX < halfW ? -1 : 1;
    };

    const syncTouchSteer = () => {
      let sum = 0;
      for (const dir of activeFingers.values()) {
        sum += dir;
      }
      const nextSteer: -1 | 0 | 1 = sum < 0 ? -1 : sum > 0 ? 1 : 0;
      if (touchInputRef) {
        touchInputRef.current.steer = nextSteer;
        touchInputRef.current.throttle = 0;
        touchInputRef.current.brake = false;
        touchInputRef.current.airPitch = 0;
      }
      setActiveTouchSteer(nextSteer);
      onTouchDriveChange?.();
    };

    const clearAllTouches = () => {
      activeFingers.clear();
      tapFingerId = null;
      tapMoved = false;
      syncTouchSteer();
    };

    const handleTouchStart = (e: TouchEvent) => {
      if (isTouchInsideUiControl(e.target)) return;
      e.preventDefault();
      onUnlockAudio?.();

      for (let i = 0; i < e.changedTouches.length; i++) {
        const t = e.changedTouches[i];
        activeFingers.set(t.identifier, resolveHalf(t.clientX));
        if (tapFingerId === null) {
          tapFingerId = t.identifier;
          tapStartTime = performance.now();
          tapStartX = t.clientX;
          tapStartY = t.clientY;
          tapMoved = false;
        }
      }
      syncTouchSteer();
    };

    const handleTouchMove = (e: TouchEvent) => {
      if (activeFingers.size === 0) return;
      e.preventDefault();
      let changed = false;
      for (let i = 0; i < e.changedTouches.length; i++) {
        const t = e.changedTouches[i];
        if (!activeFingers.has(t.identifier)) continue;
        const nextDir = resolveHalf(t.clientX);
        if (activeFingers.get(t.identifier) !== nextDir) {
          activeFingers.set(t.identifier, nextDir);
          changed = true;
        }
        if (
          t.identifier === tapFingerId &&
          Math.hypot(t.clientX - tapStartX, t.clientY - tapStartY) > QUICK_TAP_MAX_DRAG_PX
        ) {
          tapMoved = true;
        }
      }
      if (changed) {
        syncTouchSteer();
      }
    };

    const handleTouchEnd = (e: TouchEvent) => {
      if (activeFingers.size === 0) return;
      for (let i = 0; i < e.changedTouches.length; i++) {
        const t = e.changedTouches[i];
        activeFingers.delete(t.identifier);
        if (t.identifier === tapFingerId) {
          const elapsed = performance.now() - tapStartTime;
          if (
            !tapMoved &&
            elapsed <= QUICK_TAP_MAX_MS &&
            tapStartY <= TOP_HUD_WAKE_PX &&
            t.clientY <= TOP_HUD_WAKE_PX
          ) {
            onUserInteract();
          }
          tapFingerId = null;
        }
      }
      syncTouchSteer();
    };

    const handleContextMenu = (e: Event) => {
      if (isTouchInsideUiControl(e.target)) return;
      e.preventDefault();
    };

    window.addEventListener('touchstart', handleTouchStart, { passive: false });
    window.addEventListener('touchmove', handleTouchMove, { passive: false });
    window.addEventListener('touchend', handleTouchEnd, { passive: true });
    window.addEventListener('touchcancel', clearAllTouches, { passive: true });
    window.addEventListener('contextmenu', handleContextMenu);
    window.addEventListener('blur', clearAllTouches);

    return () => {
      window.removeEventListener('touchstart', handleTouchStart);
      window.removeEventListener('touchmove', handleTouchMove);
      window.removeEventListener('touchend', handleTouchEnd);
      window.removeEventListener('touchcancel', clearAllTouches);
      window.removeEventListener('contextmenu', handleContextMenu);
      window.removeEventListener('blur', clearAllTouches);
      if (touchInputRef) {
        touchInputRef.current.steer = 0;
        touchInputRef.current.throttle = 0;
        touchInputRef.current.brake = false;
        touchInputRef.current.airPitch = 0;
      }
      setActiveTouchSteer(0);
      onTouchDriveChange?.();
    };
  }, [cleanRecordingMode, driveMode, touchInputRef, onTouchDriveChange, onUnlockAudio, onUserInteract]);

  return activeTouchSteer;
}
