import { ChevronLeft, ChevronRight } from 'lucide-react';
import { useEffect, useRef } from 'react';

export interface GarageNavOverlayProps {
  activeIndex: number;
  totalCount: number;
  onPrev: () => void;
  onNext: () => void;
  carLabel?: string;
}

function isEditableTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) {
    return false;
  }
  const tag = target.tagName;
  if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') {
    return true;
  }
  return target.isContentEditable || target.closest('[contenteditable=""], [contenteditable="true"]') !== null;
}

/**
 * Translucent left/right vehicle-stepping controls and car counter pill
 * flanking the 3D showroom turntable, with ArrowLeft/ArrowRight keyboard support.
 */
export function GarageNavOverlay({
  activeIndex,
  totalCount,
  onPrev,
  onNext,
  carLabel,
}: GarageNavOverlayProps) {
  const onPrevRef = useRef(onPrev);
  const onNextRef = useRef(onNext);
  onPrevRef.current = onPrev;
  onNextRef.current = onNext;

  const isDisabled = totalCount <= 1;

  useEffect(() => {
    if (isDisabled) {
      return;
    }

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.metaKey || event.ctrlKey || event.altKey) {
        return;
      }
      if (isEditableTarget(event.target)) {
        return;
      }
      if (event.key === 'ArrowLeft') {
        event.preventDefault();
        onPrevRef.current();
      } else if (event.key === 'ArrowRight') {
        event.preventDefault();
        onNextRef.current();
      }
    };

    window.addEventListener('keydown', handleKeyDown);
    return () => {
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [isDisabled]);

  if (isDisabled) {
    return null;
  }

  const displayIndex = Math.min(Math.max(activeIndex, 0), totalCount - 1) + 1;
  const trimmedLabel = carLabel?.trim();

  return (
    <div
      data-testid="garage-nav-overlay"
      className="pointer-events-none fixed inset-x-0 top-28 bottom-[48dvh] md:bottom-4 md:right-[406px] z-20 flex items-center justify-between px-3 sm:px-5"
    >
      <button
        type="button"
        data-testid="garage-prev-car"
        aria-label="Previous car"
        title="Previous car (Left Arrow)"
        onClick={onPrev}
        className="pointer-events-auto w-11 h-11 sm:w-12 sm:h-12 rounded-full inline-flex items-center justify-center bg-slate-900/70 hover:bg-slate-900/90 backdrop-blur-md border border-white/15 hover:border-[#FF5A0A]/60 text-slate-100 hover:text-white shadow-lg transition-all cursor-pointer active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#FF5A0A]"
      >
        <ChevronLeft className="w-5 h-5 sm:w-6 sm:h-6" aria-hidden="true" />
      </button>

      <div
        data-testid="garage-car-counter"
        aria-live="polite"
        className="pointer-events-none absolute bottom-2 left-1/2 -translate-x-1/2 inline-flex items-center gap-2 rounded-full bg-slate-900/75 backdrop-blur-md border border-white/15 px-3 py-1 shadow-lg max-w-[calc(100%-6rem)]"
      >
        <span className="font-telemetry text-xs font-semibold tabular-nums text-slate-100 whitespace-nowrap">
          {displayIndex} / {totalCount}
        </span>
        {trimmedLabel && (
          <>
            <span className="w-1 h-1 rounded-full bg-white/30 shrink-0" aria-hidden="true" />
            <span className="text-xs font-medium text-slate-300 truncate">{trimmedLabel}</span>
          </>
        )}
      </div>

      <button
        type="button"
        data-testid="garage-next-car"
        aria-label="Next car"
        title="Next car (Right Arrow)"
        onClick={onNext}
        className="pointer-events-auto w-11 h-11 sm:w-12 sm:h-12 rounded-full inline-flex items-center justify-center bg-slate-900/70 hover:bg-slate-900/90 backdrop-blur-md border border-white/15 hover:border-[#FF5A0A]/60 text-slate-100 hover:text-white shadow-lg transition-all cursor-pointer active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#FF5A0A]"
      >
        <ChevronRight className="w-5 h-5 sm:w-6 sm:h-6" aria-hidden="true" />
      </button>
    </div>
  );
}
