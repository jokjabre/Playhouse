import type { ReactNode } from 'react';

const INACTIVE_BG = '#1E293B';
const SEAM_BG = '#0F172A';
const WHITE_BG = '#F1F5F9';
const BLUE_BG = '#0E72ED';
const ORANGE_BG = '#FF5A0A';

interface DiagonalToggle2Props {
  activeLeft: boolean;
  onClick: () => void;
  ariaLabel?: string;
  title?: string;
  isSwitch?: boolean;
  className?: string;
  children: ReactNode;
}

/**
 * Two-state toggle button with a diagonal split:
 * Left half blue when activeLeft is true; right half orange when false.
 */
export function DiagonalToggle2({
  activeLeft,
  onClick,
  ariaLabel,
  title,
  isSwitch = true,
  className = '',
  children,
}: DiagonalToggle2Props) {
  const left = activeLeft ? BLUE_BG : INACTIVE_BG;
  const right = activeLeft ? INACTIVE_BG : ORANGE_BG;
  const background = `linear-gradient(115deg, ${left} 0%, ${left} 48.5%, ${SEAM_BG} 49.5%, ${SEAM_BG} 50.5%, ${right} 51.5%, ${right} 100%)`;

  return (
    <button
      type="button"
      role={isSwitch ? 'switch' : undefined}
      aria-checked={isSwitch ? activeLeft : undefined}
      aria-label={ariaLabel}
      title={title}
      onClick={onClick}
      style={{ background }}
      className={`rounded-lg border text-white font-display font-semibold cursor-pointer transition-all hover:brightness-110 active:scale-[0.99] ${
        activeLeft ? 'border-sky-400/75' : 'border-[#FF8547]/75'
      } ${className}`}
    >
      <span className="relative z-10 flex items-center justify-center gap-1.5 drop-shadow-[0_1px_2px_rgba(0,0,0,0.85)]">
        {children}
      </span>
    </button>
  );
}

interface DiagonalToggle3Props {
  activeIndex: 0 | 1 | 2;
  onClick: () => void;
  ariaLabel?: string;
  title?: string;
  className?: string;
  children: ReactNode;
}

/**
 * Three-state cycling toggle button with three diagonal bands:
 * Left = White (0), Middle = Blue (1), Right = Orange (2).
 */
export function DiagonalToggle3({
  activeIndex,
  onClick,
  ariaLabel,
  title,
  className = '',
  children,
}: DiagonalToggle3Props) {
  const c0 = activeIndex === 0 ? WHITE_BG : INACTIVE_BG;
  const c1 = activeIndex === 1 ? BLUE_BG : INACTIVE_BG;
  const c2 = activeIndex === 2 ? ORANGE_BG : INACTIVE_BG;
  const background = `linear-gradient(115deg, ${c0} 0%, ${c0} 32%, ${SEAM_BG} 33%, ${SEAM_BG} 34%, ${c1} 35%, ${c1} 65%, ${SEAM_BG} 66%, ${SEAM_BG} 67%, ${c2} 68%, ${c2} 100%)`;

  const borderClass =
    activeIndex === 0
      ? 'border-white/80'
      : activeIndex === 1
        ? 'border-sky-400/75'
        : 'border-[#FF8547]/75';

  return (
    <button
      type="button"
      aria-label={ariaLabel}
      title={title}
      onClick={onClick}
      style={{ background }}
      className={`rounded-lg border text-white font-display font-semibold cursor-pointer transition-all hover:brightness-110 active:scale-[0.99] ${borderClass} ${className}`}
    >
      <span className="relative z-10 px-1.5 py-0.5 rounded bg-slate-950/65 flex items-center justify-center gap-1.5">
        {children}
      </span>
    </button>
  );
}
