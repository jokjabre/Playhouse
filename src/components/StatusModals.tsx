import {
  ArrowRight,
  Home,
  Play,
  RotateCcw,
  Shuffle,
  Trophy,
  Wrench,
} from 'lucide-react';
import { COURSE_PRESETS } from '../sim/tracks';
import type { CarCountSetting, CustomTrackConfig, RaceSnapshot, SimPace } from '../sim/types';
import { CustomTrackSliders } from './CustomTrackSliders';

interface PauseModalProps {
  courseId: string;
  courseName: string;
  customTrack: CustomTrackConfig;
  carCount: CarCountSetting;
  simPace: SimPace;
  onSelectCourse: (id: string) => void;
  onChangeCustomTrack: (next: CustomTrackConfig) => void;
  onSelectCarCount: (count: CarCountSetting) => void;
  onSelectPace: (pace: SimPace) => void;
  onShuffleTrack: () => void;
  onResume: () => void;
  onRestart: () => void;
  onOpenGarage: () => void;
  onTitle: () => void;
}

const CAR_CHOICES: CarCountSetting[] = [1, 3, 6, 8, 12];
const PACE_CHOICES: SimPace[] = ['chill', 'gentle', 'smooth'];

export function PauseModal({
  courseId,
  courseName,
  customTrack,
  carCount,
  simPace,
  onSelectCourse,
  onChangeCustomTrack,
  onSelectCarCount,
  onSelectPace,
  onShuffleTrack,
  onResume,
  onRestart,
  onOpenGarage,
  onTitle,
}: PauseModalProps) {
  return (
    <div
      className="fixed inset-0 z-30 flex items-center justify-center p-4"
      style={{ backgroundColor: 'rgba(15, 23, 42, 0.72)' }}
      role="dialog"
      aria-modal="true"
      aria-label="Ride Paused"
    >
      <div
        className="w-full max-w-sm rounded-lg border border-white/15 p-5 text-white shadow-2xl max-h-[90vh] overflow-y-auto"
        style={{ backgroundColor: '#0F172A' }}
      >
        <div className="text-xs font-semibold uppercase tracking-wider text-[#FF5A0A] mb-0.5 truncate">
          {courseName}
        </div>
        <h2 className="font-display font-bold text-2xl tracking-wide mb-3">Coaster Paused</h2>

        {/* Quick Track Mode switcher (including Endless Track with No Finish!) */}
        <div className="mb-3">
          <div className="text-[11px] uppercase tracking-wider text-slate-400 font-semibold mb-1.5">
            Track Mode
          </div>
          <div className="grid grid-cols-2 gap-1">
            {COURSE_PRESETS.map((preset) => {
              const active = courseId === preset.id;
              return (
                <button
                  key={preset.id}
                  type="button"
                  onClick={() => onSelectCourse(preset.id)}
                  className={`py-1.5 px-2 rounded text-left text-[11px] font-display font-bold border cursor-pointer truncate ${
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

        {/* Quick Car Count adjustment */}
        <div className="mb-3">
          <div className="text-[11px] uppercase tracking-wider text-slate-400 font-semibold mb-1.5">
            Cars on Track
          </div>
          <div className="grid grid-cols-5 gap-1">
            {CAR_CHOICES.map((val) => {
              const active = carCount === val;
              return (
                <button
                  key={val}
                  type="button"
                  onClick={() => onSelectCarCount(val)}
                  className={`py-1.5 rounded text-xs font-display font-bold border cursor-pointer ${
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

        <div className="mb-4">
          <div className="text-[11px] uppercase tracking-wider text-slate-400 font-semibold mb-1.5">
            Simulation Pace
          </div>
          <div className="grid grid-cols-3 gap-1.5">
            {PACE_CHOICES.map((p) => {
              const active = simPace === p;
              return (
                <button
                  key={p}
                  type="button"
                  onClick={() => onSelectPace(p)}
                  className={`py-1.5 rounded text-xs font-display font-semibold border cursor-pointer capitalize ${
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

        <div className="flex flex-col gap-2">
          <button
            type="button"
            onClick={onResume}
            className="w-full flex items-center justify-center gap-2 px-4 py-2.5 rounded-md bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm tracking-wide cursor-pointer"
          >
            <Play className="w-4 h-4 fill-current" />
            <span>Resume</span>
          </button>

          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={onShuffleTrack}
              className="flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-sky-300 font-display font-semibold text-xs cursor-pointer"
            >
              <Shuffle className="w-3.5 h-3.5" />
              <span>New Track</span>
            </button>

            <button
              type="button"
              onClick={onRestart}
              className="flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-white font-display font-semibold text-xs cursor-pointer"
            >
              <RotateCcw className="w-3.5 h-3.5" />
              <span>Restart</span>
            </button>
          </div>

          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={onOpenGarage}
              className="flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-white font-display font-semibold text-xs cursor-pointer"
            >
              <Wrench className="w-3.5 h-3.5" />
              <span>Garage</span>
            </button>

            <button
              type="button"
              onClick={onTitle}
              className="flex items-center justify-center gap-1.5 px-3 py-2 rounded-md bg-transparent hover:bg-slate-800 border border-slate-800 text-slate-300 font-display font-semibold text-xs cursor-pointer"
            >
              <Home className="w-3.5 h-3.5" />
              <span>Main Menu</span>
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}

interface ResultsModalProps {
  snapshot: RaceSnapshot;
  hasNextCourse: boolean;
  onRaceAgain: () => void;
  onNextCourse: () => void;
  onOpenGarage: () => void;
  onTitle: () => void;
}

function ordinal(n: number): string {
  if (n === 1) return '1st';
  if (n === 2) return '2nd';
  if (n === 3) return '3rd';
  return `${n}th`;
}

export function ResultsModal({
  snapshot,
  hasNextCourse,
  onRaceAgain,
  onNextCourse,
  onOpenGarage,
  onTitle,
}: ResultsModalProps) {
  const podium = snapshot.playerRank <= 3;

  return (
    <div
      className="fixed inset-0 z-30 flex items-center justify-center p-4"
      style={{ backgroundColor: 'rgba(15, 23, 42, 0.78)' }}
      role="dialog"
      aria-modal="true"
      aria-label="Splashdown Results"
    >
      <div
        className="w-full max-w-lg rounded-lg border border-white/15 p-6 text-white shadow-2xl"
        style={{ backgroundColor: '#0F172A' }}
      >
        {/* Header */}
        <div className="flex items-start justify-between gap-4 mb-5">
          <div>
            <div className="text-xs font-semibold uppercase tracking-wider text-sky-400">
              {snapshot.courseName} · Splashdown Complete
            </div>
            <h2 className="font-display font-bold text-3xl tracking-wide mt-0.5 flex items-center gap-2.5">
              <span className={podium ? 'text-[#FACC15]' : 'text-[#FF5A0A]'}>
                {snapshot.totalRacers === 1 ? 'Ocean Splashdown!' : `${ordinal(snapshot.playerRank)} In Ocean`}
              </span>
              {snapshot.playerRank === 1 && <Trophy className="w-6 h-6 text-[#FACC15]" />}
            </h2>
          </div>
          {snapshot.isNewBest && (
            <span className="text-xs font-display font-bold uppercase tracking-wider text-[#FACC15] pt-1">
              New Best Time
            </span>
          )}
        </div>

        {/* 3 Mastery Stat Tiles */}
        <div className="grid grid-cols-3 gap-3 mb-5">
          <div className="rounded-md bg-slate-800/90 border border-slate-700 p-3">
            <div className="text-[11px] uppercase tracking-wider text-slate-400">Ride Time</div>
            <div className="font-telemetry font-bold text-xl text-white mt-0.5">
              {snapshot.playerFinishTime.toFixed(2)}s
            </div>
            {snapshot.personalBestTime !== null && (
              <div className="font-telemetry text-[11px] text-slate-400 mt-0.5">
                Best {snapshot.personalBestTime.toFixed(2)}s
              </div>
            )}
          </div>

          <div className="rounded-md bg-slate-800/90 border border-slate-700 p-3">
            <div className="text-[11px] uppercase tracking-wider text-slate-400">Top Speed</div>
            <div className="font-telemetry font-bold text-xl text-white mt-0.5">
              {snapshot.topSpeedKmh}
            </div>
            <div className="text-[11px] text-slate-400 mt-0.5">Scale km/h</div>
          </div>

          <div className="rounded-md bg-slate-800/90 border border-slate-700 p-3">
            <div className="text-[11px] uppercase tracking-wider text-slate-400">Peak Loop G</div>
            <div className="font-telemetry font-bold text-xl text-[#FACC15] mt-0.5">
              {snapshot.peakGForce.toFixed(1)} G
            </div>
            <div className="text-[11px] text-slate-400 mt-0.5">Normal Force</div>
          </div>
        </div>

        {/* Pack Splashdown Order Table (scrollable cleanly for 8-12 cars!) */}
        <div className="mb-5 border-t border-slate-700/80 pt-3">
          <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-2">
            Ocean Splashdown Order ({snapshot.totalRacers} {snapshot.totalRacers === 1 ? 'Car' : 'Cars'})
          </div>
          <div className="space-y-1 max-h-[190px] overflow-y-auto pr-1">
            {snapshot.standings.map((row, idx) => (
              <div
                key={row.id}
                className={`flex items-center justify-between text-xs px-2.5 py-1.5 rounded ${
                  row.isPlayer
                    ? 'bg-[#FF5A0A]/20 border border-[#FF5A0A]/60 text-white font-semibold'
                    : 'bg-slate-800/60 text-slate-300'
                }`}
              >
                <div className="flex items-center gap-2.5 min-w-0">
                  <span className="font-telemetry w-5 text-slate-400">#{idx + 1}</span>
                  <span
                    className="w-3 h-3 rounded-xs shrink-0"
                    style={{ backgroundColor: row.paintHex }}
                    aria-hidden="true"
                  />
                  <span className="truncate">{row.name}</span>
                  {row.isPlayer && <span className="text-[11px] text-[#FF8547]">(You)</span>}
                </div>
                <div className="flex items-center gap-4 font-telemetry shrink-0">
                  <span className="text-slate-400">{row.topSpeedKmh} km/h</span>
                  <span className="w-14 text-right text-white">
                    {row.finished ? `${row.finishTime.toFixed(2)}s` : `${Math.round(row.progress * 100)}%`}
                  </span>
                </div>
              </div>
            ))}
          </div>
        </div>

        {/* Actions */}
        <div className="flex flex-wrap items-center gap-2.5">
          <button
            type="button"
            data-start="true"
            onClick={onRaceAgain}
            className="flex-1 flex items-center justify-center gap-2 px-4 py-3 rounded-md bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm tracking-wide cursor-pointer whitespace-nowrap"
          >
            <RotateCcw className="w-4 h-4" />
            <span>Ride Again</span>
          </button>

          {hasNextCourse && (
            <button
              type="button"
              onClick={onNextCourse}
              className="flex-1 flex items-center justify-center gap-2 px-4 py-3 rounded-md bg-[#0E72ED] hover:bg-[#0B5EC7] text-white font-display font-bold text-sm tracking-wide cursor-pointer whitespace-nowrap"
            >
              <span>Next Track</span>
              <ArrowRight className="w-4 h-4" />
            </button>
          )}

          <button
            type="button"
            onClick={onOpenGarage}
            className="px-3.5 py-3 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-white text-sm font-display font-semibold cursor-pointer whitespace-nowrap flex items-center gap-1.5"
          >
            <Wrench className="w-4 h-4" />
            <span>Garage</span>
          </button>

          <button
            type="button"
            onClick={onTitle}
            aria-label="Main Menu"
            className="px-3.5 py-3 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-300 hover:text-white cursor-pointer"
          >
            <Home className="w-4 h-4" />
          </button>
        </div>
      </div>
    </div>
  );
}
