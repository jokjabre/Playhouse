import {
  ChevronDown,
  ChevronUp,
  Play,
  Shuffle,
  Sliders,
  Tv,
  Wrench,
} from 'lucide-react';
import { useState } from 'react';
import { COURSE_PRESETS } from '../../track';
import type { CarCountSetting, CarCustomization, CustomTrackConfig, SimPace, StartMode } from '../../types';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { PWAInstallButton } from '../controls/PWAInstallButton';
import { RaceSettingsRow } from '../controls/RaceSettingsRow';

interface TitleOverlayProps {
  selectedCourseId: string;
  customTrack: CustomTrackConfig;
  carCount: CarCountSetting;
  startMode: StartMode;
  trackLanes: number;
  simPace: SimPace;
  playerCar: CarCustomization;
  hasCustomRacePhysics: boolean;
  onSelectCourse: (id: string) => void;
  onChangeCustomTrack: (next: CustomTrackConfig) => void;
  onSelectCarCount: (count: CarCountSetting) => void;
  onSelectStartMode: (mode: StartMode) => void;
  onSelectTrackLanes: (lanes: number) => void;
  onSelectPace: (pace: SimPace) => void;
  onShuffleSeed: () => void;
  onStartRace: () => void;
  onStartTvMode: () => void;
  onStartDemoLab: () => void;
  onOpenGarage: () => void;
}

export function TitleOverlay({
  selectedCourseId,
  customTrack,
  carCount,
  startMode,
  trackLanes,
  simPace,
  playerCar,
  hasCustomRacePhysics,
  onSelectCourse,
  onChangeCustomTrack,
  onSelectCarCount,
  onSelectStartMode,
  onSelectTrackLanes,
  onSelectPace,
  onShuffleSeed,
  onStartRace,
  onStartTvMode,
  onStartDemoLab,
  onOpenGarage,
}: TitleOverlayProps) {
  const [optionsOpen, setOptionsOpen] = useState(false);

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-center md:justify-start items-center md:items-start safe-area-inset">
      <div className="w-full max-w-[430px] pointer-events-auto max-h-[calc(100dvh-24px)] sm:max-h-[calc(100dvh-40px)] overflow-y-auto rounded-xl p-4 sm:p-5 border border-white/15 shadow-2xl" style={{ backgroundColor: 'rgba(15, 23, 42, 0.92)' }}>
        {/* Compact Crest & Title */}
        <svg
          viewBox="0 0 360 66"
          className="w-full max-w-[270px] h-auto mb-3.5"
          role="img"
          aria-label="Apex Die-Cast"
        >
          <g transform="translate(6, 4)">
            <path
              d="M 4 46 L 24 46 C 42 46 53 34 53 21 C 53 8 42 2 31 2 C 18 2 11 12 13 23 C 15 35 28 46 50 46 L 66 46"
              fill="none"
              stroke="#FF5A0A"
              strokeWidth="7.5"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
            <path
              d="M 10 46 L 24 46 C 40 46 49 35 49 22 C 49 11 40 6 31 6 C 21 6 16 14 17 23 C 19 33 29 46 50 46 L 62 46"
              fill="none"
              stroke="#FDE047"
              strokeWidth="2"
              strokeDasharray="6 6"
            />
          </g>
          <text
            x="84"
            y="34"
            fill="#FFFFFF"
            fontFamily="Chakra Petch, sans-serif"
            fontWeight="700"
            fontStyle="italic"
            fontSize="32"
            letterSpacing="-0.5"
          >
            APEX DIE-CAST
          </text>
          <rect x="84" y="42" width="236" height="3" fill="#FF5A0A" />
        </svg>

        {/* Primary Actions */}
        <div className="flex flex-col gap-2.5 mb-4">
          <button
            type="button"
            data-tv-mode="true"
            data-tv-autofocus="true"
            onClick={onStartTvMode}
            className="w-full min-h-[48px] flex items-center justify-center gap-2.5 px-4 py-3 rounded-lg bg-[#0E72ED] hover:bg-[#0B5EC7] text-white font-display font-bold text-sm sm:text-base tracking-wide transition-colors cursor-pointer shadow-lg"
          >
            <Tv className="w-5 h-5 shrink-0" />
            <span>Watch TV Mode</span>
          </button>

          <button
            type="button"
            data-start="true"
            onClick={onStartRace}
            className="w-full min-h-[48px] flex items-center justify-center gap-2.5 px-4 py-3 rounded-lg bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm sm:text-base tracking-wide transition-colors cursor-pointer shadow-lg"
          >
            <Play className="w-5 h-5 fill-current shrink-0" />
            <span>
              {selectedCourseId === 'endless-no-finish' ? 'Start Endless Drive' : 'Drive / Play'}
            </span>
          </button>
        </div>

        {/* Track Style */}
        <div className="mb-3.5">
          <div className="flex items-center justify-between mb-1.5">
            <span className="text-xs font-semibold tracking-wider text-slate-400 uppercase">
              Track Style
            </span>
            <button
              type="button"
              aria-label="Roll Fresh Track"
              onClick={onShuffleSeed}
              className="min-h-[36px] px-3 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-semibold text-sky-300 flex items-center gap-1.5 transition-colors cursor-pointer"
            >
              <Shuffle className="w-3.5 h-3.5" />
              <span>Shuffle</span>
            </button>
          </div>
          <div className="grid grid-cols-2 gap-1.5" role="radiogroup" aria-label="Track Style">
            {COURSE_PRESETS.map((c) => {
              const active = c.id === selectedCourseId;
              return (
                <button
                  key={c.id}
                  type="button"
                  role="radio"
                  aria-checked={active}
                  onClick={() => onSelectCourse(c.id)}
                  className={`min-h-[44px] text-left px-3 py-2 rounded-lg border transition-colors cursor-pointer flex items-center ${
                    active
                      ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                      : 'bg-slate-800/90 border-slate-700 text-slate-200 hover:bg-slate-700/90'
                  }`}
                >
                  <span className="font-display font-bold text-xs sm:text-sm tracking-wide truncate">
                    {c.name}
                  </span>
                </button>
              );
            })}
          </div>
          {selectedCourseId === 'custom' && (
            <CustomTrackSliders config={customTrack} onChange={onChangeCustomTrack} />
          )}
        </div>

        {/* Pace, Start Mode, Car Count, Track Lanes */}
        <div className="mb-4">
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
        </div>

        {/* Bottom Utility Row: Garage + Collapsible Options */}
        <div className="grid grid-cols-2 gap-2">
          <button
            type="button"
            onClick={onOpenGarage}
            className="min-h-[44px] px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-slate-100 font-display font-bold text-xs sm:text-sm flex items-center justify-center gap-2 cursor-pointer"
          >
            <span
              className="w-3.5 h-3.5 rounded-xs border border-white/40 shrink-0"
              style={{ backgroundColor: playerCar.paintHex }}
              aria-hidden="true"
            />
            <Wrench className="w-4 h-4 text-sky-300 shrink-0" />
            <span className="truncate">Garage</span>
          </button>

          <button
            type="button"
            aria-expanded={optionsOpen}
            onClick={() => setOptionsOpen((v) => !v)}
            className="min-h-[44px] px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-slate-100 font-display font-bold text-xs sm:text-sm flex items-center justify-center gap-1.5 cursor-pointer"
          >
            <span>Options</span>
            {optionsOpen ? (
              <ChevronUp className="w-4 h-4 text-slate-300" />
            ) : (
              <ChevronDown className="w-4 h-4 text-slate-300" />
            )}
          </button>
        </div>

        {/* Collapsible Options Drawer */}
        {optionsOpen && (
          <div className="mt-3 pt-3 border-t border-slate-700/80 space-y-3.5">
            {/* Physics Lab */}
            <button
              type="button"
              data-demo-lab="true"
              onClick={onStartDemoLab}
              className="w-full min-h-[44px] flex items-center justify-between gap-2 px-3.5 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-slate-100 font-display font-bold text-xs sm:text-sm tracking-wide transition-colors cursor-pointer"
            >
              <span className="flex items-center gap-2">
                <Sliders className="w-4 h-4 text-[#FACC15]" />
                <span>Physics Lab</span>
              </span>
              {hasCustomRacePhysics && (
                <span className="text-[11px] font-sans font-semibold text-emerald-300">
                  Custom
                </span>
              )}
            </button>
          </div>
        )}
        <div className="mt-2.5">
          <PWAInstallButton />
        </div>
      </div>
    </div>
  );
}
