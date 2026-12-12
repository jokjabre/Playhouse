import { useEffect, useRef } from 'react';

export type NavDirection = 'up' | 'down' | 'left' | 'right';

export interface RectLike {
  left: number;
  top: number;
  right: number;
  bottom: number;
  width: number;
  height: number;
}

/**
 * Pure geometric 2D nearest-neighbor spatial navigation algorithm.
 * Filters candidates strictly in `direction`, computes primary edge-to-edge distance
 * and secondary perpendicular gap, and prefers candidates overlapping on the cross axis.
 */
export function findNextFocusable<T>(
  currentRect: RectLike,
  candidates: Array<{ item: T; rect: RectLike }>,
  direction: NavDirection,
): T | null {
  const curCx = currentRect.left + currentRect.width / 2;
  const curCy = currentRect.top + currentRect.height / 2;

  const alignedMatches: Array<{ item: T; score: number }> = [];
  const fallbackMatches: Array<{ item: T; score: number }> = [];

  for (const cand of candidates) {
    const r = cand.rect;
    if (r.width <= 0 || r.height <= 0) continue;

    const candCx = r.left + r.width / 2;
    const candCy = r.top + r.height / 2;

    let centerDelta = 0;
    let primaryDist = 0;
    let secondaryDist = 0;
    let crossCenterDelta = 0;

    if (direction === 'left') {
      centerDelta = curCx - candCx;
      if (centerDelta <= 2) continue;
      primaryDist = currentRect.left - r.right;
      if (primaryDist < 0) primaryDist = centerDelta;
      secondaryDist = Math.max(0, r.top - currentRect.bottom, currentRect.top - r.bottom);
      crossCenterDelta = Math.abs(candCy - curCy);
    } else if (direction === 'right') {
      centerDelta = candCx - curCx;
      if (centerDelta <= 2) continue;
      primaryDist = r.left - currentRect.right;
      if (primaryDist < 0) primaryDist = centerDelta;
      secondaryDist = Math.max(0, r.top - currentRect.bottom, currentRect.top - r.bottom);
      crossCenterDelta = Math.abs(candCy - curCy);
    } else if (direction === 'up') {
      centerDelta = curCy - candCy;
      if (centerDelta <= 2) continue;
      primaryDist = currentRect.top - r.bottom;
      if (primaryDist < 0) primaryDist = centerDelta;
      secondaryDist = Math.max(0, r.left - currentRect.right, currentRect.left - r.right);
      crossCenterDelta = Math.abs(candCx - curCx);
    } else {
      centerDelta = candCy - curCy;
      if (centerDelta <= 2) continue;
      primaryDist = r.top - currentRect.bottom;
      if (primaryDist < 0) primaryDist = centerDelta;
      secondaryDist = Math.max(0, r.left - currentRect.right, currentRect.left - r.right);
      crossCenterDelta = Math.abs(candCx - curCx);
    }

    const score = primaryDist + secondaryDist * 2.8 + crossCenterDelta * 0.15;
    if (secondaryDist === 0) {
      alignedMatches.push({ item: cand.item, score });
    } else {
      fallbackMatches.push({ item: cand.item, score });
    }
  }

  const pool = alignedMatches.length > 0 ? alignedMatches : fallbackMatches;
  if (pool.length === 0) return null;

  pool.sort((a, b) => a.score - b.score);
  return pool[0].item;
}

const TEXT_INPUT_TYPES = new Set(['text', 'search', 'email', 'password', 'url', 'tel', 'number']);

export function isTextInputElement(el: Element | null): boolean {
  if (!el) return false;
  const tag = el.tagName;
  if (tag === 'TEXTAREA') return true;
  if (tag === 'INPUT') {
    const type = ((el as HTMLInputElement).type || 'text').toLowerCase();
    return TEXT_INPUT_TYPES.has(type);
  }
  return false;
}

export function isBackKey(e: KeyboardEvent): boolean {
  if (
    e.code === 'Escape' ||
    e.key === 'BrowserBack' ||
    e.key === 'GoBack' ||
    e.key === 'XF86Back' ||
    e.keyCode === 4 ||
    e.keyCode === 27 ||
    e.keyCode === 461 ||
    e.keyCode === 10009
  ) {
    return true;
  }
  if (e.code === 'Backspace') {
    return !isTextInputElement(e.target as Element | null);
  }
  return false;
}

export function isSelectKey(e: KeyboardEvent): boolean {
  return (
    e.code === 'Enter' ||
    e.code === 'NumpadEnter' ||
    e.key === 'Select' ||
    e.keyCode === 23
  );
}

const FOCUSABLE_SELECTOR = [
  'button:not([disabled])',
  '[role="button"]:not([aria-disabled="true"])',
  '[role="radio"]:not([aria-disabled="true"])',
  '[role="switch"]:not([aria-disabled="true"])',
  'input:not([disabled]):not([type="hidden"])',
  'select:not([disabled])',
  'a[href]',
  '[data-tv-focusable="true"]',
].join(', ');

export function getVisibleFocusables(root: ParentNode): HTMLElement[] {
  const nodes = Array.from(root.querySelectorAll<HTMLElement>(FOCUSABLE_SELECTOR));
  return nodes.filter((el) => {
    if (el.tabIndex < 0) return false;
    if (el.closest('[aria-hidden="true"], [data-hud-hidden="true"]')) return false;
    const style = window.getComputedStyle(el);
    if (style.display === 'none' || style.visibility === 'hidden' || style.pointerEvents === 'none') {
      return false;
    }
    const rect = el.getBoundingClientRect();
    return rect.width > 0 && rect.height > 0;
  });
}

function getActiveScopeRoot(): HTMLElement {
  const dialogs = Array.from(document.querySelectorAll<HTMLElement>('[role="dialog"]')).filter((d) => {
    const style = window.getComputedStyle(d);
    if (style.display === 'none' || style.visibility === 'hidden') return false;
    const rect = d.getBoundingClientRect();
    return rect.width > 0 && rect.height > 0;
  });
  return dialogs.length > 0 ? dialogs[dialogs.length - 1] : document.body;
}

function focusInitialInScope(): void {
  const scope = getActiveScopeRoot();
  const focusables = getVisibleFocusables(scope);
  if (focusables.length === 0) return;
  const preferred = focusables.find((el) => el.dataset.tvAutofocus === 'true') ?? focusables[0];
  preferred.focus({ preventScroll: true });
}

export interface UseTvSpatialNavigationOptions {
  focusScopeKey: string;
  disabled?: boolean;
  onWakeHiddenHud?: () => boolean;
}

const DIRECTION_MAP: Record<string, NavDirection> = {
  ArrowUp: 'up',
  ArrowDown: 'down',
  ArrowLeft: 'left',
  ArrowRight: 'right',
};

export function useTvSpatialNavigation({
  focusScopeKey,
  disabled = false,
  onWakeHiddenHud,
}: UseTvSpatialNavigationOptions): void {
  const optsRef = useRef({ disabled, onWakeHiddenHud });
  optsRef.current = { disabled, onWakeHiddenHud };

  // Auto-focus when entering a new UI scope (title, garage, paused, gameover)
  useEffect(() => {
    const raf = window.requestAnimationFrame(() => {
      if (optsRef.current.disabled) return;
      const scope = getActiveScopeRoot();
      const active = document.activeElement as HTMLElement | null;
      if (active && scope.contains(active) && active !== document.body) {
        return;
      }
      focusInitialInScope();
    });
    return () => window.cancelAnimationFrame(raf);
  }, [focusScopeKey]);

  useEffect(() => {
    const setInputMode = (mode: 'remote' | 'pointer') => {
      if (document.documentElement.dataset.inputMode !== mode) {
        document.documentElement.dataset.inputMode = mode;
      }
    };

    const handlePointer = () => {
      setInputMode('pointer');
    };

    const handleKeyDown = (e: KeyboardEvent) => {
      const dir = DIRECTION_MAP[e.key] ?? DIRECTION_MAP[e.code];
      const selectKey = isSelectKey(e);
      const backKey = isBackKey(e);

      if (dir || e.code === 'Tab' || selectKey || backKey) {
        setInputMode('remote');
      }

      const active = document.activeElement as HTMLElement | null;
      const insideHudControls = Boolean(active?.closest('[data-hud-controls="true"]'));

      if (optsRef.current.disabled && !insideHudControls) {
        return;
      }

      if ((dir || selectKey) && optsRef.current.onWakeHiddenHud?.()) {
        e.preventDefault();
        e.stopPropagation();
        window.requestAnimationFrame(() => {
          focusInitialInScope();
        });
        return;
      }

      if (dir) {
        if (
          active instanceof HTMLInputElement &&
          active.type === 'range' &&
          (dir === 'left' || dir === 'right')
        ) {
          return;
        }
        if (isTextInputElement(active) && (dir === 'left' || dir === 'right')) {
          return;
        }

        const scope = getActiveScopeRoot();
        const focusables = getVisibleFocusables(scope);
        if (focusables.length === 0) return;

        if (!active || !scope.contains(active) || !focusables.includes(active)) {
          e.preventDefault();
          focusInitialInScope();
          return;
        }

        const currentRect = active.getBoundingClientRect();
        const candidates = focusables
          .filter((el) => el !== active)
          .map((el) => ({ item: el, rect: el.getBoundingClientRect() }));

        const next = findNextFocusable(currentRect, candidates, dir);
        if (next) {
          e.preventDefault();
          next.focus({ preventScroll: true });
          next.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: 'smooth' });
        }
        return;
      }

      // Android TV DPAD_CENTER / Select activation
      if ((e.keyCode === 23 || e.key === 'Select') && active && active !== document.body) {
        e.preventDefault();
        active.click();
      }
    };

    window.addEventListener('pointerdown', handlePointer, { passive: true });
    window.addEventListener('touchstart', handlePointer, { passive: true });
    window.addEventListener('keydown', handleKeyDown, true);

    return () => {
      window.removeEventListener('pointerdown', handlePointer);
      window.removeEventListener('touchstart', handlePointer);
      window.removeEventListener('keydown', handleKeyDown, true);
    };
  }, []);
}
