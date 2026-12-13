import {
  Bot,
  Camera,
  ChevronDown,
  ChevronUp,
  EyeOff,
  Home,
  Palette,
  Play,
  RotateCcw,
  Shuffle,
  SlidersHorizontal,
  Volume2,
  VolumeX,
  Wrench,
} from 'lucide-react';
import { useState } from 'react';
import { COURSE_PRESETS } from '../../track';
import type {
  CameraMode,
  CarCountSetting,
  CustomTrackConfig,
  PhysicsConfig,
  SimPace,
  StartMode,
} from '../../types';
import { CameraAxesControl, type CameraAxesValues } from '../controls/CameraAxesControl';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { VisualsControl, type VisualsPatch } from '../controls/VisualsControl';

interface PauseModalProps {
  courseId: string;
  customTrack: CustomTrackConfig;
  carCount: CarCountSetting;
  startMode: StartMode;
  simPace: SimPace;
  autoPilot: boolean;
  muted: boolean;
  cleanTvView: boolean;
  cameraMode: CameraMode;
  cameraAxes: CameraAxesValues;
  factoryCameraAxes: CameraAxesValues;
  visualConfig: PhysicsConfig;
  factoryVisualConfig: PhysicsConfig;
  onSelectCourse: (id: string) => void;
  onChangeCustomTrack: (next: CustomTrackConfig) => void;
  onSelectCarCount: (count: CarCountSetting) => void;
  onSelectStartMode: (mode: StartMode) => void;
  onSelectPace: (pace: SimPace) => void;
  onToggleAutoPilot: () => void;
  onToggleMute: () => void;
  onToggleCleanTv: () => void;
  onCycleCamera: () => void;
  onChangeCameraAxes: (patch: Partial<CameraAxesValues>) => void;
  onChangeVisuals: (patch: VisualsPatch) => void;
  onShuffleTrack: () => void;
  onResume: () => void;
  onRestart: () => void;
  onOpenGarage: () => void;
  onTitle: () => void;
}

const CAR_CHOICES: CarCountSetting[] = [1, 3, 6, 8, 12, 16];
const PACE_CHOICES: SimPace[] = ['chill', 'gentle', 'smooth'];

const CAMERA_SHORT_LABEL: Record<CameraMode, string> = {
  tv: 'TV',
  chase: 'Chase',
  hood: 'Hood',
  broadcast: 'Wide',
  orbit: 'Orbit',
};

export function PauseModal({
  courseId,
  customTrack,
  carCount,
  startMode,
  simPace,
  autoPilot,
  muted,
  cleanTvView,
  cameraMode,
  cameraAxes,
  factoryCameraAxes,
  visualConfig,
  factoryVisualConfig,
  onSelectCourse,
  onChangeCustomTrack,
  onSelectCarCount,
  onSelectStartMode,
  onSelectPace,
  onToggleAutoPilot,
  onToggleMute,
  onToggleCleanTv,
  onCycleCamera,
  onChangeCameraAxes,
  onChangeVisuals,
  onShuffleTrack,
  onResume,
  onRestart,
  onOpenGarage,
  onTitle,
}: PauseModalProps) {
  const [cameraOpen, setCameraOpen] = useState(false);
  const [visualsOpen, setVisualsOpen] = useState(false);
  const [trackOpen, setTrackOpen] = useState(false);

  return (
    <div
      className="fixed inset-0 z-30 flex items-center justify-center safe-area-inset"
      style={{ backgroundColor: 'rgba(15, 23, 42, 0.76)' }}
      role="dialog"
      aria-modal="true"
      aria-label="Paused"
    >
      <div
        className="w-full max-w-md rounded-xl border border-white/15 p-4 sm:p-5 text-white shadow-2xl max-h-[calc(100dvh-24px)] sm:max-h-[90dvh] overflow-y-auto space-y-3.5"
        style={{ backgroundColor: '#0F172A' }}
      >
        <h2 className="font-display font-bold text-2xl tracking-wide">Paused</h2>

        {/* Primary Resume + New Track / Restart */}
        <div className="space-y-2">
          <button
            type="button"
            data-tv-autofocus="true"
            onClick={onResume}
            className="w-full min-h-[48px] flex items-center justify-center gap-2 px-4 py-3 rounded-lg bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm sm:text-base tracking-wide cursor-pointer shadow-lg"
          >
            <Play className="w-5 h-5 fill-current" />
            <span>Resume</span>
          </button>

          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={onShuffleTrack}
              className="min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-sky-300 font-display font-semibold text-xs sm:text-sm cursor-pointer"
            >
              <Shuffle className="w-4 h-4" />
              <span>New Track</span>
            </button>

            <button
              type="button"
              onClick={onRestart}
              className="min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-white font-display font-semibold text-xs sm:text-sm cursor-pointer"
            >
              <RotateCcw className="w-4 h-4" />
              <span>Restart</span>
            </button>
          </div>
        </div>

        {/* Quick Toggles 2x2 */}
        <div className="grid grid-cols-2 gap-2">
          <button
            type="button"
            onClick={onToggleAutoPilot}
            className={`min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg border font-display font-semibold text-xs sm:text-sm cursor-pointer ${
              autoPilot
                ? 'bg-[#0E72ED] border-sky-400 text-white'
                : 'bg-slate-800 hover:bg-slate-700 border-slate-700 text-slate-200'
            }`}
          >
            <Bot className="w-4 h-4 shrink-0" />
            <span>{autoPilot ? 'Watch Auto' : 'Drive'}</span>
          </button>

          <button
            type="button"
            onClick={onToggleMute}
            className="min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 font-display font-semibold text-xs sm:text-sm cursor-pointer"
          >
            {muted ? (
              <VolumeX className="w-4 h-4 text-slate-400 shrink-0" />
            ) : (
              <Volume2 className="w-4 h-4 text-sky-300 shrink-0" />
            )}
            <span>{muted ? 'Muted' : 'Sound On'}</span>
          </button>

          <button
            type="button"
            onClick={onCycleCamera}
            className="min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 font-display font-semibold text-xs sm:text-sm cursor-pointer"
          >
            <Camera className="w-4 h-4 text-sky-300 shrink-0" />
            <span>Cam: {CAMERA_SHORT_LABEL[cameraMode]}</span>
          </button>

          <button
            type="button"
            onClick={onToggleCleanTv}
            className={`min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg border font-display font-semibold text-xs sm:text-sm cursor-pointer ${
              cleanTvView
                ? 'bg-[#0E72ED] border-sky-400 text-white'
                : 'bg-slate-800 hover:bg-slate-700 border-slate-700 text-slate-200'
            }`}
          >
            <EyeOff className="w-4 h-4 shrink-0" />
            <span>Auto-Hide UI</span>
          </button>
        </div>

        {/* Pace */}
        <div>
          <div className="text-xs uppercase tracking-wider text-slate-400 font-semibold mb-1.5">
            Pace
          </div>
          <div className="grid grid-cols-3 gap-1.5">
            {PACE_CHOICES.map((p) => {
              const active = simPace === p;
              return (
                <button
                  key={p}
                  type="button"
                  onClick={() => onSelectPace(p)}
                  className={`min-h-[44px] py-2 rounded-lg text-xs sm:text-sm font-display font-semibold border cursor-pointer capitalize ${
                    active
                      ? 'bg-slate-100 border-white text-slate-900'
                      : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                  }`}
                >
                  {p}
                </button>
              );
            })}
          </div>
        </div>

        {/* Cars */}
        <div>
          <div className="text-xs uppercase tracking-wider text-slate-400 font-semibold mb-1.5">
            Cars
          </div>
          <div className="grid grid-cols-6 gap-1.5">
            {CAR_CHOICES.map((val) => {
              const active = carCount === val;
              return (
                <button
                  key={val}
                  type="button"
                  onClick={() => onSelectCarCount(val)}
                  className={`min-h-[44px] py-2 rounded-lg text-xs sm:text-sm font-display font-bold border cursor-pointer ${
                    active
                      ? 'bg-[#0E72ED] border-sky-400 text-white'
                      : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                  }`}
                >
                  {val}
                </button>
              );
            })}
          </div>
        </div>

        {/* Start Mode */}
        <div>
          <div className="flex items-center justify-between mb-1.5">
            <span className="text-xs uppercase tracking-wider text-slate-400 font-semibold">
              Start Mode
            </span>
            <span className="text-[11px] text-slate-400">
              {startMode === 'show' ? 'One by one' : 'All at once'}
            </span>
          </div>
          <div className="grid grid-cols-2 gap-1.5" role="radiogroup" aria-label="Start Mode">
            {(
              [
                { value: 'race' as const, label: 'Race', activeClass: 'bg-[#FF5A0A] border-[#FF8547] text-white' },
                { value: 'show' as const, label: 'Show', activeClass: 'bg-[#0E72ED] border-sky-400 text-white' },
              ]
            ).map((opt) => {
              const active = startMode === opt.value;
              return (
                <button
                  key={opt.value}
                  type="button"
                  role="radio"
                  aria-checked={active}
                  onClick={() => onSelectStartMode(opt.value)}
                  className={`min-h-[44px] py-2 rounded-lg text-xs sm:text-sm font-display font-bold border cursor-pointer ${
                    active
                      ? opt.activeClass
                      : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                  }`}
                >
                  {opt.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Collapsible Camera Position */}
        <div className="border-t border-slate-800 pt-2.5">
          <button
            type="button"
            aria-expanded={cameraOpen}
            onClick={() => setCameraOpen((v) => !v)}
            className="w-full min-h-[44px] px-3 py-2 rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-slate-700 flex items-center justify-between text-xs sm:text-sm font-display font-semibold text-slate-100 cursor-pointer"
          >
            <span className="flex items-center gap-2">
              <SlidersHorizontal className="w-4 h-4 text-[#FF5A0A]" />
              <span>Camera Position</span>
            </span>
            {cameraOpen ? (
              <ChevronUp className="w-4 h-4 text-slate-400" />
            ) : (
              <ChevronDown className="w-4 h-4 text-slate-400" />
            )}
          </button>
          {cameraOpen && (
            <div className="mt-2.5 p-3 rounded-lg bg-slate-900/80 border border-slate-800">
              <CameraAxesControl
                compact
                values={cameraAxes}
                defaultValues={factoryCameraAxes}
                onChange={onChangeCameraAxes}
              />
            </div>
          )}
        </div>

        {/* Collapsible Colors & Visuals */}
        <div>
          <button
            type="button"
            aria-expanded={visualsOpen}
            onClick={() => setVisualsOpen((v) => !v)}
            className="w-full min-h-[44px] px-3 py-2 rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-slate-700 flex items-center justify-between text-xs sm:text-sm font-display font-semibold text-slate-100 cursor-pointer"
          >
            <span className="flex items-center gap-2">
              <Palette className="w-4 h-4 text-sky-300" />
              <span>Colors & Visuals</span>
            </span>
            {visualsOpen ? (
              <ChevronUp className="w-4 h-4 text-slate-400" />
            ) : (
              <ChevronDown className="w-4 h-4 text-slate-400" />
            )}
          </button>
          {visualsOpen && (
            <div className="mt-2.5 p-3 rounded-lg bg-slate-900/80 border border-slate-800">
              <VisualsControl
                compact
                showQuickPresets
                values={visualConfig}
                defaultValues={factoryVisualConfig}
                onChange={onChangeVisuals}
              />
            </div>
          )}
        </div>

        {/* Collapsible Track Style */}
        <div>
          <button
            type="button"
            aria-expanded={trackOpen}
            onClick={() => setTrackOpen((v) => !v)}
            className="w-full min-h-[44px] px-3 py-2 rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-slate-700 flex items-center justify-between text-xs sm:text-sm font-display font-semibold text-slate-100 cursor-pointer"
          >
            <span>Track Style</span>
            {trackOpen ? (
              <ChevronUp className="w-4 h-4 text-slate-400" />
            ) : (
              <ChevronDown className="w-4 h-4 text-slate-400" />
            )}
          </button>
          {trackOpen && (
            <div className="mt-2.5 space-y-2">
              <div className="grid grid-cols-2 gap-1.5">
                {COURSE_PRESETS.map((preset) => {
                  const active = courseId === preset.id;
                  return (
                    <button
                      key={preset.id}
                      type="button"
                      onClick={() => onSelectCourse(preset.id)}
                      className={`min-h-[44px] py-2 px-2.5 rounded-lg text-left text-xs font-display font-bold border cursor-pointer truncate ${
                        active
                          ? preset.id === 'endless-no-finish'
                            ? 'bg-[#0E72ED] border-sky-400 text-white'
                            : 'bg-[#FF5A0A] border-[#FF8547] text-white'
                          : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                      }`}
                    >
                      {preset.name}
                    </button>
                  );
                })}
              </div>
              {courseId === 'custom' && (
                <CustomTrackSliders config={customTrack} onChange={onChangeCustomTrack} compact />
              )}
            </div>
          )}
        </div>

        {/* Bottom Garage & Main Menu */}
        <div className="grid grid-cols-2 gap-2 pt-1">
          <button
            type="button"
            onClick={onOpenGarage}
            className="min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-white font-display font-semibold text-xs sm:text-sm cursor-pointer"
          >
            <Wrench className="w-4 h-4 text-sky-300" />
            <span>Garage</span>
          </button>

          <button
            type="button"
            onClick={onTitle}
            className="min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg bg-slate-900 hover:bg-slate-800 border border-slate-700 text-slate-300 font-display font-semibold text-xs sm:text-sm cursor-pointer"
          >
            <Home className="w-4 h-4" />
            <span>Main Menu</span>
          </button>
        </div>
      </div>
    </div>
  );
}
