import {
  Dices,
  Lightbulb,
  Moon,
  Play,
  RotateCw,
  Sun,
  Volume2,
  X,
} from 'lucide-react';
import type { GarageCameraPreset, GarageViewOptions } from '../../types';
import { CAMERA_PRESET_OPTIONS } from './garageOptions';

export interface GarageTopBarProps {
  fleetName: string;
  isBuiltInFleet: boolean;
  garageView: GarageViewOptions;
  hasActiveSiren: boolean;
  isRandomizedSlot: boolean;
  onChangeView: (patch: Partial<GarageViewOptions>) => void;
  onTestSiren: () => void;
  onPreviewRoll: () => void;
  onClose: () => void;
  onCancel: () => void;
}

export function GarageTopBar({
  fleetName,
  isBuiltInFleet,
  garageView,
  hasActiveSiren,
  isRandomizedSlot,
  onChangeView,
  onTestSiren,
  onPreviewRoll,
  onClose,
  onCancel,
}: GarageTopBarProps) {
  const lightingMode = garageView.lightingMode === 'night' ? 'night' : 'day';
  const autoSpin = garageView.autoSpin ?? true;
  const lightsActive = garageView.lightsActive ?? true;
  const activeCam: GarageCameraPreset | undefined = garageView.cameraPreset;

  return (
    <div className="pointer-events-auto flex flex-wrap items-center justify-between gap-2 px-3 pt-3">
      <div className="flex items-center gap-2 flex-wrap">
        <button
          type="button"
          data-testid="garage-done-race"
          data-start="true"
          data-tv-autofocus="true"
          onClick={onClose}
          className="min-h-[42px] inline-flex items-center gap-2 rounded-xl bg-[#FF5A0A] hover:bg-[#EA4C00] px-4 py-2 text-white font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap transition-colors"
        >
          <Play className="w-4 h-4 fill-current" />
          <span>Done &amp; Race</span>
        </button>

        <button
          type="button"
          data-testid="garage-cancel"
          onClick={onCancel}
          title="Leave Garage without saving changes"
          className="min-h-[42px] inline-flex items-center gap-1.5 rounded-xl bg-slate-900/90 hover:bg-slate-800 border border-white/15 px-3.5 py-2 text-slate-200 hover:text-white font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap transition-colors"
        >
          <X className="w-4 h-4" />
          <span>Cancel</span>
        </button>

        <div className="hidden sm:inline-flex items-center gap-2 rounded-xl bg-slate-900/90 backdrop-blur-md border border-white/15 px-3 py-2 text-xs text-slate-200 shadow-lg">
          <span className="font-display font-bold tracking-wide text-white">
            {isBuiltInFleet ? fleetName : 'Custom Pack'}
          </span>
          {isBuiltInFleet && <span className="text-slate-400">· Edit to customize</span>}
        </div>
      </div>

      <div className="flex items-center gap-1.5 flex-wrap">
        <div
          role="group"
          aria-label="Garage camera presets"
          className="inline-flex items-center rounded-xl bg-slate-900/90 backdrop-blur-md border border-white/15 p-1 shadow-lg"
        >
          {CAMERA_PRESET_OPTIONS.map((cam) => {
            const selected = activeCam === cam.id;
            return (
              <button
                key={cam.id}
                type="button"
                data-testid={`garage-cam-${cam.id}`}
                aria-pressed={selected}
                onClick={() =>
                  onChangeView({
                    cameraPreset: cam.id,
                    orbitYaw: undefined,
                    orbitPitch: undefined,
                    zoomDist: undefined,
                  })
                }
                className={`min-h-[32px] px-2.5 rounded-lg text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
                  selected
                    ? 'bg-white text-slate-900'
                    : 'text-slate-300 hover:text-white hover:bg-white/10'
                }`}
              >
                {cam.label}
              </button>
            );
          })}
        </div>

        <button
          type="button"
          data-testid="garage-lighting-toggle"
          aria-pressed={lightingMode === 'night'}
          title={
            lightingMode === 'night'
              ? 'Switch showroom to Day lighting'
              : 'Switch showroom to Night lighting'
          }
          onClick={() =>
            onChangeView({ lightingMode: lightingMode === 'night' ? 'day' : 'night' })
          }
          className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg cursor-pointer transition-colors whitespace-nowrap ${
            lightingMode === 'night'
              ? 'bg-indigo-950/90 border-indigo-400/45 text-indigo-100 hover:bg-indigo-900/90'
              : 'bg-slate-900/90 border-white/15 text-amber-200 hover:bg-slate-800/90'
          }`}
        >
          {lightingMode === 'night' ? (
            <Moon className="w-3.5 h-3.5" />
          ) : (
            <Sun className="w-3.5 h-3.5" />
          )}
          <span className="hidden md:inline">{lightingMode === 'night' ? 'Night' : 'Day'}</span>
        </button>

        <button
          type="button"
          data-testid="garage-spin-toggle"
          aria-pressed={autoSpin}
          title="Toggle turntable auto-spin"
          onClick={() => onChangeView({ autoSpin: !autoSpin })}
          className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg cursor-pointer transition-colors whitespace-nowrap ${
            autoSpin
              ? 'bg-slate-800/95 border-[#FF5A0A]/60 text-white'
              : 'bg-slate-900/90 border-white/15 text-slate-400 hover:text-slate-200'
          }`}
        >
          <RotateCw className={`w-3.5 h-3.5 ${autoSpin ? 'text-[#FF5A0A]' : ''}`} />
          <span className="hidden lg:inline">Spin</span>
        </button>

        <button
          type="button"
          data-testid="garage-lights-toggle"
          aria-pressed={lightsActive}
          title="Toggle roof lightbars and headlights"
          onClick={() => onChangeView({ lightsActive: !lightsActive })}
          className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg cursor-pointer transition-colors whitespace-nowrap ${
            lightsActive
              ? 'bg-sky-950/90 border-sky-400/50 text-sky-100'
              : 'bg-slate-900/90 border-white/15 text-slate-400 hover:text-slate-200'
          }`}
        >
          <Lightbulb className={`w-3.5 h-3.5 ${lightsActive ? 'text-sky-300' : ''}`} />
          <span className="hidden lg:inline">Lights</span>
        </button>

        <button
          type="button"
          data-testid="garage-test-siren"
          disabled={!hasActiveSiren}
          title={hasActiveSiren ? 'Test previewed car siren' : 'Select Emergency Gear with siren'}
          onClick={onTestSiren}
          className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg transition-colors whitespace-nowrap ${
            hasActiveSiren
              ? 'bg-slate-900/90 border-white/15 text-slate-100 hover:bg-slate-800 cursor-pointer'
              : 'bg-slate-900/60 border-white/10 text-slate-500 cursor-not-allowed'
          }`}
        >
          <Volume2 className="w-3.5 h-3.5 text-rose-400" />
          <span className="hidden sm:inline">Test Siren</span>
        </button>

        <button
          type="button"
          data-testid="garage-preview-roll"
          title="Re-roll randomized slot preview on the turntable"
          onClick={onPreviewRoll}
          className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg cursor-pointer transition-colors whitespace-nowrap ${
            isRandomizedSlot
              ? 'bg-slate-950/90 border-amber-400/75 text-amber-200 hover:bg-slate-900'
              : 'bg-slate-950/90 border-white/20 text-slate-100 hover:bg-slate-900'
          }`}
        >
          <Dices
            className={`w-3.5 h-3.5 ${isRandomizedSlot ? 'text-amber-300' : 'text-slate-400'}`}
          />
          <span>Preview Roll</span>
        </button>
      </div>
    </div>
  );
}
