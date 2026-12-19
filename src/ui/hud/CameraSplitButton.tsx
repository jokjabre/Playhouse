import { Camera, Check, ChevronDown } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import type { CameraMode } from '../../types';
import { isBackKey } from '../navigation/tvNavigation';
import { CAMERA_MODES } from './hudStyles';

interface CameraSplitButtonProps {
  cameraMode: CameraMode;
  hideBar: boolean;
  isDesktop: boolean;
  onSelectCamera: (mode: CameraMode) => void;
  onUserInteract: () => void;
}

export function CameraSplitButton({
  cameraMode,
  hideBar,
  isDesktop,
  onSelectCamera,
  onUserInteract,
}: CameraSplitButtonProps) {
  const [open, setOpen] = useState(false);
  const containerRef = useRef<HTMLDivElement | null>(null);
  const triggerRef = useRef<HTMLButtonElement | null>(null);
  const activeOptionRef = useRef<HTMLButtonElement | null>(null);

  useEffect(() => {
    if (hideBar && open) {
      setOpen(false);
    }
  }, [hideBar, open]);

  useEffect(() => {
    if (!open) return;

    const raf = window.requestAnimationFrame(() => {
      activeOptionRef.current?.focus({ preventScroll: true });
    });

    const handlePointerDown = (e: PointerEvent) => {
      const container = containerRef.current;
      if (container && e.target instanceof Node && !container.contains(e.target)) {
        setOpen(false);
      }
    };
    const handleKeyDown = (e: KeyboardEvent) => {
      if (!isBackKey(e)) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      setOpen(false);
      triggerRef.current?.focus({ preventScroll: true });
    };

    document.addEventListener('pointerdown', handlePointerDown);
    window.addEventListener('keydown', handleKeyDown, { capture: true });
    return () => {
      window.cancelAnimationFrame(raf);
      document.removeEventListener('pointerdown', handlePointerDown);
      window.removeEventListener('keydown', handleKeyDown, { capture: true });
    };
  }, [open]);

  const cycleCamera = () => {
    const idx = CAMERA_MODES.findIndex((m) => m.id === cameraMode);
    onSelectCamera(CAMERA_MODES[(idx + 1) % CAMERA_MODES.length].id);
  };

  const activeCameraShort = CAMERA_MODES.find((m) => m.id === cameraMode)?.shortLabel ?? 'TV';

  return (
    <div ref={containerRef} className="relative flex items-center shrink-0">
      <div className="flex items-center rounded-xl border border-white/10 bg-slate-800/75 overflow-hidden">
        <button
          type="button"
          data-testid={isDesktop ? 'hud-camera-cycle' : undefined}
          aria-label={`Camera: ${activeCameraShort}. Cycle camera`}
          title={`Cycle Camera (${activeCameraShort})`}
          onClick={() => {
            onUserInteract();
            cycleCamera();
          }}
          className="h-9 px-2 lg:px-2.5 flex items-center justify-center gap-1.5 text-xs font-display font-bold text-slate-100 hover:bg-slate-700/90 active:scale-95 cursor-pointer transition-colors whitespace-nowrap"
        >
          <Camera className="w-3.5 h-3.5 shrink-0" />
          <span className="hidden lg:inline">{activeCameraShort}</span>
        </button>

        <div className="w-px h-5 bg-white/10" aria-hidden="true" />

        <button
          ref={triggerRef}
          type="button"
          data-testid="hud-camera-picker-trigger"
          aria-expanded={open}
          aria-haspopup="dialog"
          aria-label="Choose camera mode"
          title="Pick camera mode"
          onClick={() => {
            onUserInteract();
            setOpen((prev) => !prev);
          }}
          className={`h-9 px-1 lg:px-1.5 flex items-center justify-center cursor-pointer transition-colors ${
            open
              ? 'bg-slate-700 text-white'
              : 'text-slate-300 hover:bg-slate-700/90 hover:text-white'
          }`}
        >
          <ChevronDown className={`w-3.5 h-3.5 transition-transform ${open ? 'rotate-180' : ''}`} />
        </button>
      </div>

      {open && !hideBar && (
        <div
          role="dialog"
          aria-label="Camera modes"
          data-testid="hud-camera-popover"
          data-hud-controls="true"
          className="absolute left-1/2 -translate-x-1/2 top-full mt-2 w-44 rounded-2xl bg-slate-900/95 backdrop-blur-md border border-white/15 p-1.5 shadow-2xl z-30 space-y-0.5 text-slate-100"
        >
          <div className="px-2 pt-1 pb-0.5 text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Camera Mode
          </div>
          {CAMERA_MODES.map((mode) => {
            const active = cameraMode === mode.id;
            return (
              <button
                key={mode.id}
                ref={active ? activeOptionRef : undefined}
                type="button"
                aria-pressed={active}
                data-testid={`hud-camera-option-${mode.id}`}
                data-tv-autofocus={active ? 'true' : undefined}
                onClick={() => {
                  onUserInteract();
                  onSelectCamera(mode.id);
                  setOpen(false);
                }}
                className={`w-full min-h-[34px] px-2.5 rounded-xl text-xs font-display font-bold flex items-center justify-between gap-2 cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A]/25 border border-[#FF5A0A]/60 text-white'
                    : 'border border-transparent text-slate-200 hover:bg-slate-800/90'
                }`}
              >
                <span>{mode.shortLabel}</span>
                {active && <Check className="w-3.5 h-3.5 text-[#FF8547] shrink-0" />}
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
