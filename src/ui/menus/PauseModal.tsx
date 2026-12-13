import {
  Bot,
  Camera,
  ChevronDown,
  ChevronUp,
  Eye,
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
import { DiagonalToggle2 } from '../controls/DiagonalToggle';
import { RaceSettingsRow } from '../controls/RaceSettingsRow';
import { VisualsControl, type VisualsPatch } from '../controls/VisualsControl';

interface PauseModalProps {
  courseId: string;
  customTrack: CustomTrackConfig;
  carCount: CarCountSetting;
  trackLanes: number;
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
  onSelectTrackLanes: (lanes: number) => void;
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

type PauseSection = 'camera' | 'visuals' | 'track' | null;

const CAMERA_SHORT_LABEL: Record<CameraMode, string> = {
  tv: 'TV',
  action: 'Action',
  spin: 'Spin',
  flyby: 'Flyby',
  chase: 'Chase',
  hood: 'Hood',
  broadcast: 'Wide',
  orbit: 'Orbit',
};

export function PauseModal({
  courseId,
  customTrack,
  carCount,
  trackLanes,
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
  onSelectTrackLanes,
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
  const [openSection, setOpenSection] = useState<PauseSection>(null);
  const toggleSection = (section: Exclude<PauseSection, null>) =>
    setOpenSection((prev) => (prev === section ? null : section));

  const cameraOpen = openSection === 'camera';
  const visualsOpen = openSection === 'visuals';
  const trackOpen = openSection === 'track';
  const previewCourse = cameraOpen || visualsOpen;

  return (
    <div
      className="fixed inset-0 z-30 flex items-center justify-center safe-area-inset transition-colors duration-200"
      style={{ backgroundColor: previewCourse ? 'transparent' : 'rgba(15, 23, 42, 0.76)' }}
      role="dialog"
      aria-modal="true"
      aria-label="Paused"
    >
      <div
        className="w-full max-w-md rounded-xl border border-white/15 p-4 sm:p-5 text-white shadow-2xl max-h-[calc(100dvh-24px)] sm:max-h-[90dvh] overflow-y-auto space-y-3.5 transition-colors duration-200"
        style={{ backgroundColor: previewCourse ? 'rgba(15, 23, 42, 0.42)' : '#0F172A' }}
      >
        <h2 className="font-display font-bold text-2xl tracking-wide">Paused</h2>

        {/* Row 1: Resume (3/4) + Restart icon (1/4) */}
        <div className="grid grid-cols-4 gap-2">
          <button
            type="button"
            data-tv-autofocus="true"
            onClick={onResume}
            className="col-span-3 min-h-[48px] flex items-center justify-center gap-2 px-4 py-3 rounded-lg bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm sm:text-base tracking-wide cursor-pointer shadow-lg"
          >
            <Play className="w-5 h-5 fill-current" />
            <span>Resume</span>
          </button>

          <button
            type="button"
            aria-label="Restart"
            title="Restart"
            onClick={onRestart}
            className="col-span-1 min-h-[48px] flex items-center justify-center rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-white cursor-pointer"
          >
            <RotateCcw className="w-5 h-5" />
          </button>
        </div>

        {/* Row 2: New Track + Sound On/Off */}
        <div className="grid grid-cols-2 gap-2">
          <button
            type="button"
            onClick={onShuffleTrack}
            className="min-h-[44px] flex items-center justify-center gap-1.5 px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-sky-300 font-display font-semibold text-xs sm:text-sm cursor-pointer"
          >
            <Shuffle className="w-4 h-4 shrink-0" />
            <span>New Track</span>
          </button>

          <DiagonalToggle2
            activeLeft={!muted}
            onClick={onToggleMute}
            ariaLabel={muted ? 'Sound Muted, click to unmute' : 'Sound On, click to mute'}
            className="min-h-[44px] px-3 py-2 text-xs sm:text-sm"
          >
            {muted ? (
              <VolumeX className="w-4 h-4 shrink-0" />
            ) : (
              <Volume2 className="w-4 h-4 shrink-0" />
            )}
            <span>{muted ? 'Muted' : 'Sound On'}</span>
          </DiagonalToggle2>
        </div>

        {/* Row 3: Watch/Drive + Auto-Hide UI */}
        <div className="grid grid-cols-2 gap-2">
          <DiagonalToggle2
            activeLeft={autoPilot}
            onClick={onToggleAutoPilot}
            ariaLabel={autoPilot ? 'Watch Auto, click to switch to Drive' : 'Drive, click to switch to Watch Auto'}
            className="min-h-[44px] px-3 py-2 text-xs sm:text-sm"
          >
            <Bot className="w-4 h-4 shrink-0" />
            <span>{autoPilot ? 'Watch Auto' : 'Drive'}</span>
          </DiagonalToggle2>

          <DiagonalToggle2
            activeLeft={cleanTvView}
            onClick={onToggleCleanTv}
            ariaLabel={cleanTvView ? 'Auto-Hide UI active, click to always show UI' : 'Show UI active, click to auto-hide UI'}
            className="min-h-[44px] px-3 py-2 text-xs sm:text-sm"
          >
            {cleanTvView ? (
              <EyeOff className="w-4 h-4 shrink-0" />
            ) : (
              <Eye className="w-4 h-4 shrink-0" />
            )}
            <span>{cleanTvView ? 'Auto-Hide UI' : 'Show UI'}</span>
          </DiagonalToggle2>
        </div>

        {/* Pace, Start Mode, Car Count, Track Lanes */}
        <RaceSettingsRow
          simPace={simPace}
          startMode={startMode}
          carCount={carCount}
          trackLanes={trackLanes}
          onSelectPace={onSelectPace}
          onSelectStartMode={onSelectStartMode}
          onSelectCarCount={onSelectCarCount}
          onSelectTrackLanes={onSelectTrackLanes}
        />

        {/* Collapsible Camera Position */}
        <div className="border-t border-slate-800 pt-2.5">
          <button
            type="button"
            aria-expanded={cameraOpen}
            onClick={() => toggleSection('camera')}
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
            <div className="mt-2.5 p-3 rounded-lg bg-slate-900/55 border border-slate-800/80 space-y-3">
              <button
                type="button"
                onClick={onCycleCamera}
                className="w-full min-h-[40px] flex items-center justify-between gap-2 px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-100 font-display font-semibold text-xs sm:text-sm cursor-pointer"
              >
                <span className="flex items-center gap-2">
                  <Camera className="w-4 h-4 text-sky-300 shrink-0" />
                  <span>Camera Mode</span>
                </span>
                <span className="text-sky-300">{CAMERA_SHORT_LABEL[cameraMode]}</span>
              </button>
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
            onClick={() => toggleSection('visuals')}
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
            <div className="mt-2.5 p-3 rounded-lg bg-slate-900/55 border border-slate-800/80">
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
            onClick={() => toggleSection('track')}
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
