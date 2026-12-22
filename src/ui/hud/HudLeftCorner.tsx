import { LayoutGrid } from 'lucide-react';
import { toolBtnBase } from './hudStyles';

interface HudLeftCornerProps {
  scenesOpen: boolean;
  hideBar: boolean;
  onOpenScenes: () => void;
  onUserInteract: () => void;
}

export function HudLeftCorner({
  scenesOpen,
  hideBar,
  onOpenScenes,
  onUserInteract,
}: HudLeftCornerProps) {
  return (
    <div
      data-hud-controls="true"
      data-hud-hidden={hideBar ? 'true' : undefined}
      aria-hidden={hideBar ? 'true' : undefined}
      onPointerDown={onUserInteract}
      onFocusCapture={onUserInteract}
      className={`flex items-center gap-2 shrink-0 min-w-0 transition-opacity duration-300 ${
        hideBar ? 'opacity-0 pointer-events-none' : 'opacity-100 pointer-events-auto'
      }`}
    >
      <button
        type="button"
        data-testid="hud-scenes-button"
        aria-label={scenesOpen ? 'Close Scenes' : 'Open Scenes'}
        aria-expanded={scenesOpen}
        title="Scenes"
        onClick={onOpenScenes}
        className={`${toolBtnBase} lg:px-3 lg:gap-1.5 ${
          scenesOpen ? 'ring-2 ring-amber-300/70' : ''
        }`}
      >
        <LayoutGrid className="w-4 h-4 shrink-0" />
        <span className="hidden lg:inline font-display font-bold text-xs tracking-wide whitespace-nowrap">
          Scenes
        </span>
      </button>
    </div>
  );
}
