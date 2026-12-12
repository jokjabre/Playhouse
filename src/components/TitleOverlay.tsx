import { Play, Shuffle, Sliders, Tv, Wrench } from 'lucide-react';
import { COURSE_PRESETS } from '../sim/tracks';
import type { CarCountSetting, CarCustomization, CustomTrackConfig, SimPace } from '../sim/types';
import { CustomTrackSliders } from './CustomTrackSliders';

interface TitleOverlayProps {
  selectedCourseId: string;
  customTrack: CustomTrackConfig;
  carCount: CarCountSetting;
  trackLanes: number;
  simPace: SimPace;
  proceduralSeed: number;
  activeCourseLength: number;
  activeCourseLoops: number;
  activeCourseJumps: number;
  personalBests: Record<string, number>;
  playerCar: CarCustomization;
  hasCustomRacePhysics: boolean;
  onSelectCourse: (id: string) => void;
  onChangeCustomTrack: (next: CustomTrackConfig) => void;
  onSelectCarCount: (count: CarCountSetting) => void;
  onSelectTrackLanes: (lanes: number) => void;
  onSelectPace: (pace: SimPace) => void;
  onShuffleSeed: () => void;
  onStartRace: () => void;
  onStartTvMode: () => void;
  onStartDemoLab: () => void;
  onOpenGarage: () => void;
}

const CAR_COUNT_OPTIONS: CarCountSetting[] = [1, 3, 6, 8, 12];

const PACE_OPTIONS: Array<{ value: SimPace; label: string }> = [
  { value: 'chill', label: 'Chill' },
  { value: 'gentle', label: 'Gentle' },
  { value: 'smooth', label: 'Smooth' },
];

export function TitleOverlay({
  selectedCourseId,
  customTrack,
  carCount,
  trackLanes,
  simPace,
  proceduralSeed,
  activeCourseLength,
  activeCourseLoops,
  activeCourseJumps,
  playerCar,
  hasCustomRacePhysics,
  onSelectCourse,
  onChangeCustomTrack,
  onSelectCarCount,
  onSelectTrackLanes,
  onSelectPace,
  onShuffleSeed,
  onStartRace,
  onStartTvMode,
  onStartDemoLab,
  onOpenGarage,
}: TitleOverlayProps) {
  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between p-4 sm:p-5">
      {/* Left-third negative-space motorsport card leaving right 65% sunlit sky coaster unobstructed */}
      <div className="flex flex-col items-start max-w-[420px] w-full pointer-events-auto max-h-[calc(100vh-72px)] overflow-y-auto">
        <div
          className="w-full rounded-lg p-4 border border-white/15 shadow-2xl"
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.91)' }}
        >
          {/* Compact Inline SVG Crest & Display Title Lockup */}
          <svg
            viewBox="0 0 360 74"
            className="w-full max-w-[295px] h-auto mb-2"
            role="img"
            aria-label="Apex Die-Cast: Sky Coaster Studio"
          >
            <g transform="translate(6, 6)">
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
              y="35"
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
            <text
              x="85"
              y="60"
              fill="#7DD3FC"
              fontFamily="Chakra Petch, sans-serif"
              fontWeight="600"
              fontSize="13"
              letterSpacing="2.8"
            >
              SKY COASTER &amp; SPLASH
            </text>
          </svg>

          {/* Unscripted Procedural Track Style Selector */}
          <div className="mb-3">
            <div className="flex items-center justify-between mb-1">
              <span className="text-[11px] font-semibold tracking-wider text-slate-400 uppercase">
                Procedural Generator
              </span>
              <span className="text-[11px] font-telemetry text-slate-400">
                {selectedCourseId === 'endless-no-finish'
                  ? `#${proceduralSeed % 10000} · ∞ No Finish`
                  : `#${proceduralSeed % 10000} · ${Math.round(activeCourseLength)}m · ${activeCourseLoops}L · ${activeCourseJumps}J`}
              </span>
            </div>
            <div className="grid grid-cols-2 gap-1.5" role="radiogroup" aria-label="Track Generator Style">
              {COURSE_PRESETS.map((c) => {
                const active = c.id === selectedCourseId;
                return (
                  <button
                    key={c.id}
                    type="button"
                    role="radio"
                    aria-checked={active}
                    onClick={() => onSelectCourse(c.id)}
                    className={`text-left px-2.5 py-1.5 rounded-md border transition-colors cursor-pointer ${
                      active
                        ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                        : 'bg-slate-800/90 border-slate-700 text-slate-200 hover:bg-slate-700/90'
                    }`}
                  >
                    <div className="font-display font-bold text-xs tracking-wide truncate">
                      {c.name}
                    </div>
                    <div
                      className={`text-[10px] truncate ${
                        active ? 'text-orange-100' : 'text-slate-400'
                      }`}
                    >
                      {c.badge}
                    </div>
                  </button>
                );
              })}
            </div>
            {selectedCourseId === 'custom' && (
              <CustomTrackSliders config={customTrack} onChange={onChangeCustomTrack} />
            )}
            <button
              type="button"
              onClick={onShuffleSeed}
              className="mt-1.5 w-full flex items-center justify-center gap-1.5 px-3 py-1.5 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-semibold text-sky-300 transition-colors cursor-pointer"
            >
              <Shuffle className="w-3.5 h-3.5" />
              <span>Roll Fresh Track From Scratch</span>
            </button>
          </div>

          {/* Car Count Selector (1, 3, 6, 8, 12 cars!) */}
          <div className="mb-3">
            <div className="flex items-center justify-between mb-1">
              <span className="text-[11px] font-semibold tracking-wider text-slate-400 uppercase">
                Cars on Track
              </span>
              <span className="text-[11px] text-slate-400">
                {carCount === 1 ? 'Solo Showcase' : `${carCount} Colorful Cars`}
              </span>
            </div>
            <div className="grid grid-cols-5 gap-1" role="radiogroup" aria-label="Car Count">
              {CAR_COUNT_OPTIONS.map((count) => {
                const active = carCount === count;
                return (
                  <button
                    key={count}
                    type="button"
                    role="radio"
                    aria-checked={active}
                    onClick={() => onSelectCarCount(count)}
                    className={`py-1.5 px-1 rounded-md border text-xs font-display font-bold transition-colors cursor-pointer ${
                      active
                        ? 'bg-[#0E72ED] border-sky-400 text-white'
                        : 'bg-slate-800/90 border-slate-700 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    {count}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Track Width in Lanes (1..10) */}
          <div className="mb-3">
            <div className="flex items-center justify-between mb-1">
              <label
                htmlFor="title-track-lanes"
                className="text-[11px] font-semibold tracking-wider text-slate-400 uppercase"
              >
                Track Width
              </label>
              <span className="text-[11px] font-telemetry font-bold text-[#FACC15]">
                {trackLanes} {trackLanes === 1 ? 'Lane' : 'Lanes'}
              </span>
            </div>
            <div className="flex items-center gap-2">
              <input
                id="title-track-lanes"
                type="range"
                min={1}
                max={10}
                step={1}
                value={trackLanes}
                onChange={(e) => onSelectTrackLanes(Number(e.target.value))}
                className="flex-1 h-1.5 accent-[#FF5A0A] cursor-pointer"
              />
              <div className="flex items-center gap-1">
                {[1, 2, 4, 6, 10].map((presetLane) => (
                  <button
                    key={presetLane}
                    type="button"
                    onClick={() => onSelectTrackLanes(presetLane)}
                    className={`w-6 h-5 rounded text-[10px] font-display font-bold border cursor-pointer ${
                      trackLanes === presetLane
                        ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                        : 'bg-slate-800 border-slate-700 text-slate-400 hover:text-white'
                    }`}
                  >
                    {presetLane}
                  </button>
                ))}
              </div>
            </div>
          </div>

          {/* Calm Simulation Pace Selector (Chill 0.5x, Gentle 0.72x, Smooth 0.98x) */}
          <div className="mb-3">
            <div className="flex items-center justify-between mb-1">
              <span className="text-[11px] font-semibold tracking-wider text-slate-400 uppercase">
                Simulation Pace
              </span>
              <span className="text-[11px] text-slate-400">
                {simPace === 'chill'
                  ? 'Ultra-Slow & Serene'
                  : simPace === 'gentle'
                    ? 'Calm & Easy on Eyes'
                    : 'Natural Real-Time'}
              </span>
            </div>
            <div className="grid grid-cols-3 gap-1.5" role="radiogroup" aria-label="Simulation Pace">
              {PACE_OPTIONS.map((opt) => {
                const active = simPace === opt.value;
                return (
                  <button
                    key={opt.value}
                    type="button"
                    role="radio"
                    aria-checked={active}
                    onClick={() => onSelectPace(opt.value)}
                    className={`py-1.5 px-2 rounded-md border text-xs font-display font-semibold transition-colors cursor-pointer ${
                      active
                        ? 'bg-slate-100 border-white text-slate-900'
                        : 'bg-slate-800/90 border-slate-700 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    {opt.label}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Active Car Summary Line */}
          <div className="flex items-center justify-between text-xs text-slate-300 mb-3 pb-2.5 border-b border-slate-700/80">
            <div className="flex items-center gap-2 min-w-0">
              <span
                className="w-3.5 h-3.5 rounded-sm border border-white/40 shrink-0"
                style={{ backgroundColor: playerCar.paintHex }}
                aria-hidden="true"
              />
              <span className="font-semibold text-white truncate">{playerCar.name}</span>
              <span className="text-slate-500" aria-hidden="true">·</span>
              <span className="text-slate-400 capitalize whitespace-nowrap">
                {playerCar.chassis.replace('-', ' ')}
              </span>
            </div>
            <button
              type="button"
              onClick={onOpenGarage}
              className="flex items-center gap-1 text-sky-300 hover:text-sky-200 font-semibold cursor-pointer whitespace-nowrap"
            >
              <Wrench className="w-3.5 h-3.5" />
              <span>Garage</span>
            </button>
          </div>

          {/* Primary Actions: TV Cartoon Show Mode + Launch Run + Endless Physics Lab */}
          <div className="flex flex-col gap-2">
            <button
              type="button"
              data-tv-mode="true"
              onClick={onStartTvMode}
              className="w-full flex items-center justify-center gap-2 px-4 py-2.5 rounded-md bg-[#0E72ED] hover:bg-[#0B5EC7] text-white font-display font-bold text-sm tracking-wide transition-colors cursor-pointer whitespace-nowrap shadow-lg"
            >
              <Tv className="w-4 h-4" />
              <span>TV Cartoon Mode (Endless Watch)</span>
            </button>

            <button
              type="button"
              data-start="true"
              onClick={onStartRace}
              className="w-full flex items-center justify-center gap-2 px-4 py-2.5 rounded-md bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm tracking-wide transition-colors cursor-pointer whitespace-nowrap shadow-lg"
            >
              <Play className="w-4 h-4 fill-current" />
              <span>
                {selectedCourseId === 'endless-no-finish'
                  ? 'Start Endless Track'
                  : 'Launch Fresh Coaster'}
              </span>
            </button>

            <button
              type="button"
              data-demo-lab="true"
              onClick={onStartDemoLab}
              className="w-full flex items-center justify-between gap-2 px-3.5 py-2 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-600 text-slate-100 font-display font-bold text-xs tracking-wide transition-colors cursor-pointer whitespace-nowrap"
            >
              <span className="flex items-center gap-2">
                <Sliders className="w-3.5 h-3.5 text-[#FACC15]" />
                <span>Physics Lab (Endless Demo Track)</span>
              </span>
              {hasCustomRacePhysics && (
                <span className="text-[10px] font-sans font-semibold text-emerald-300">
                  Custom Default
                </span>
              )}
            </button>
          </div>
        </div>
      </div>

      {/* Bottom Safe-Margin Single Flat Control Hint Line */}
      <div className="w-full flex justify-center">
        <p
          className="text-xs font-medium tracking-wide text-slate-900 px-4 py-1.5 rounded-md"
          style={{ backgroundColor: 'rgba(255, 255, 255, 0.88)' }}
        >
          A / D Steer · W Aero Tuck · C Camera · H Clean TV View · N New Track · P Pause
        </p>
      </div>
    </div>
  );
}
