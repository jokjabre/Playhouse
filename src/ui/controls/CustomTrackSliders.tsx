import { Shield, ShieldOff } from 'lucide-react';
import { getAllowedElevations, getEventMeta, getStageMeta, SCENE_CATALOG } from '../../storage';
import type { CustomTrackConfig, ElevationProfile } from '../../types';

interface CustomTrackSlidersProps {
  customTrack: CustomTrackConfig;
  trackLanes: number;
  preventFallOffTrack: boolean;
  stageId: string;
  eventId: string;
  showFeatureChips?: boolean;
  onChangeCustomTrack: (patch: Partial<CustomTrackConfig>, forceCustom?: boolean) => void;
  onChangeLanes: (lanes: number) => void;
  onChangeGuardrails: (safe: boolean) => void;
}

type FeatureKey = 'hills' | 'jumps' | 'loops' | 'turns' | 'helixes';
type StepLevel = 'off' | 'some' | 'lots';

const FEATURE_ROWS: ReadonlyArray<{ key: FeatureKey; label: string }> = [
  { key: 'hills', label: 'Hills' },
  { key: 'jumps', label: 'Jumps' },
  { key: 'loops', label: 'Loops' },
  { key: 'turns', label: 'Curves' },
  { key: 'helixes', label: 'Helixes' },
];

const STEP_LEVELS: ReadonlyArray<{ id: StepLevel; label: string; value: number }> = [
  { id: 'off', label: 'Off', value: 0 },
  { id: 'some', label: 'Some', value: 4 },
  { id: 'lots', label: 'Lots', value: 9 },
];

const ELEVATION_OPTIONS: ReadonlyArray<{ id: ElevationProfile; label: string }> = [
  { id: 'any', label: 'Auto' },
  { id: 'downhill', label: 'Downhill' },
  { id: 'rolling', label: 'Rolling' },
  { id: 'flat', label: 'Flat' },
];

type HazardKey = 'narrowings' | 'holes' | 'brokenTrack';
type HazardBand = 'off' | 'some' | 'more' | 'lots';

const HAZARD_ROWS: ReadonlyArray<{ key: HazardKey; label: string }> = [
  { key: 'narrowings', label: 'Narrowings' },
  { key: 'holes', label: 'Holes' },
  { key: 'brokenTrack', label: 'Broken Track' },
];

const HAZARD_BANDS: ReadonlyArray<{ id: HazardBand; label: string; value: number }> = [
  { id: 'off', label: 'Off', value: 0 },
  { id: 'some', label: 'Some', value: 3 },
  { id: 'more', label: 'More', value: 6 },
  { id: 'lots', label: 'Lots', value: 10 },
];

function valueToStepLevel(val: number): StepLevel {
  if (val <= 0) return 'off';
  if (val <= 6) return 'some';
  return 'lots';
}

function valueToHazardBand(val: number): HazardBand {
  if (val <= 0) return 'off';
  if (val <= 4) return 'some';
  if (val <= 8) return 'more';
  return 'lots';
}

export function CustomTrackSliders({
  customTrack,
  trackLanes,
  preventFallOffTrack,
  stageId,
  eventId,
  showFeatureChips = true,
  onChangeCustomTrack,
  onChangeLanes,
  onChangeGuardrails,
}: CustomTrackSlidersProps) {
  const stageMeta = getStageMeta(stageId);
  const eventMeta = getEventMeta(eventId);
  const allowedElevations = getAllowedElevations(eventMeta, stageMeta, SCENE_CATALOG);
  const currentElevation: ElevationProfile = customTrack.elevationProfile ?? 'any';

  return (
    <div className="space-y-4">
      {/* 3-Step Custom Track Feature Chips (Off / Some / Lots) */}
      {showFeatureChips && (
        <div className="space-y-2">
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Track Pieces
          </div>
          <div className="space-y-1.5">
            {FEATURE_ROWS.map((row) => {
              const currentLevel = valueToStepLevel(customTrack[row.key]);
              return (
                <div
                  key={row.key}
                  className="flex items-center justify-between gap-2 rounded-xl bg-slate-900/70 border border-slate-800 px-3 py-1.5"
                >
                  <span className="text-xs font-semibold text-slate-200">{row.label}</span>
                  <div className="grid grid-cols-3 gap-1" role="group" aria-label={row.label}>
                    {STEP_LEVELS.map((step) => {
                      const active = currentLevel === step.id;
                      return (
                        <button
                          key={step.id}
                          type="button"
                          data-testid={`custom-track-${row.key}-${step.id}`}
                          aria-pressed={active}
                          onClick={() => onChangeCustomTrack({ [row.key]: step.value }, true)}
                          className={`min-h-[30px] min-w-[50px] px-2 rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                            active
                              ? step.id === 'off'
                                ? 'bg-slate-700 border-slate-500 text-white'
                                : 'bg-[#FF5A0A] border-[#FF8547] text-white'
                              : 'bg-slate-800/80 border-slate-700 text-slate-400 hover:text-white hover:bg-slate-700'
                          }`}
                        >
                          {step.label}
                        </button>
                      );
                    })}
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}

      {/* Track Length (120–1000m) */}
      <div className="space-y-1">
        <div className="flex items-baseline justify-between text-xs">
          <label htmlFor="workshop-track-length" className="font-semibold text-slate-200">
            Track Length
          </label>
          <span className="font-telemetry font-bold text-[#FACC15]">
            {Math.round(customTrack.lengthMeters)}m
          </span>
        </div>
        <input
          id="workshop-track-length"
          data-testid="workshop-track-length"
          type="range"
          min={120}
          max={1000}
          step={20}
          value={Math.max(120, Math.min(1000, customTrack.lengthMeters))}
          onChange={(e) => onChangeCustomTrack({ lengthMeters: Number(e.target.value) }, false)}
          className="sim-slider w-full cursor-pointer"
        />
      </div>

      {/* Single Track Width Slider (1–10 lanes) */}
      <div className="space-y-1">
        <div className="flex items-baseline justify-between text-xs">
          <label htmlFor="workshop-track-lanes" className="font-semibold text-slate-200">
            Track Width
          </label>
          <span className="font-telemetry font-bold text-[#FACC15]">
            {Math.round(trackLanes)} {Math.round(trackLanes) === 1 ? 'lane' : 'lanes'}
          </span>
        </div>
        <input
          id="workshop-track-lanes"
          data-testid="workshop-track-lanes"
          type="range"
          min={1}
          max={10}
          step={1}
          value={Math.max(1, Math.min(10, Math.round(trackLanes)))}
          onChange={(e) => onChangeLanes(Number(e.target.value))}
          className="sim-slider w-full cursor-pointer"
        />
      </div>

      {/* 4-Step Road Hazard Chips (Off / Some / More / Lots) */}
      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Road Hazards
        </div>
        <div className="space-y-1.5">
          {HAZARD_ROWS.map((row) => {
            const currentBand = valueToHazardBand(customTrack[row.key] ?? 4);
            return (
              <div
                key={row.key}
                className="flex items-center justify-between gap-2 rounded-xl bg-slate-900/70 border border-slate-800 px-3 py-1.5"
              >
                <span className="text-xs font-semibold text-slate-200">{row.label}</span>
                <div className="grid grid-cols-4 gap-1" role="group" aria-label={row.label}>
                  {HAZARD_BANDS.map((band) => {
                    const active = currentBand === band.id;
                    return (
                      <button
                        key={band.id}
                        type="button"
                        data-testid={`workshop-hazard-${row.key}-${band.id}`}
                        aria-pressed={active}
                        onClick={() => onChangeCustomTrack({ [row.key]: band.value }, false)}
                        className={`min-h-[30px] min-w-[42px] px-1.5 rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                          active
                            ? band.id === 'off'
                              ? 'bg-slate-700 border-slate-500 text-white'
                              : 'bg-[#FF5A0A] border-[#FF8547] text-white'
                            : 'bg-slate-800/80 border-slate-700 text-slate-400 hover:text-white hover:bg-slate-700'
                        }`}
                      >
                        {band.label}
                      </button>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>
      </div>

      {/* Elevation Profile */}
      <div className="space-y-1.5">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Elevation
        </div>
        <div className="grid grid-cols-4 gap-1.5" role="group" aria-label="Elevation profile">
          {ELEVATION_OPTIONS.map((opt) => {
            const active = currentElevation === opt.id;
            const allowed = opt.id === 'any' || allowedElevations.includes(opt.id);
            return (
              <button
                key={opt.id}
                type="button"
                data-testid={`workshop-elevation-${opt.id}`}
                aria-pressed={active}
                disabled={!allowed}
                onClick={() => onChangeCustomTrack({ elevationProfile: opt.id }, false)}
                className={`min-h-[36px] rounded-xl border text-xs font-display font-bold transition-colors ${
                  active
                    ? 'bg-sky-600 border-sky-400 text-white cursor-pointer'
                    : allowed
                      ? 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700 cursor-pointer'
                      : 'bg-slate-900/50 border-slate-800 text-slate-600 cursor-not-allowed'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>
      </div>

      {/* Guardrails (Safe / Open) */}
      <div className="space-y-1.5">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Guardrails
        </div>
        <div className="grid grid-cols-2 gap-1.5" role="group" aria-label="Guardrails">
          <button
            type="button"
            data-testid="workshop-guardrails-safe"
            aria-pressed={preventFallOffTrack}
            onClick={() => onChangeGuardrails(true)}
            className={`min-h-[40px] rounded-xl border text-xs font-display font-bold inline-flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              preventFallOffTrack
                ? 'bg-emerald-600 border-emerald-400 text-white'
                : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
            }`}
          >
            <Shield className="w-3.5 h-3.5 shrink-0" />
            <span>Safe Walls</span>
          </button>
          <button
            type="button"
            data-testid="workshop-guardrails-open"
            aria-pressed={!preventFallOffTrack}
            onClick={() => onChangeGuardrails(false)}
            className={`min-h-[40px] rounded-xl border text-xs font-display font-bold inline-flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              !preventFallOffTrack
                ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
            }`}
          >
            <ShieldOff className="w-3.5 h-3.5 shrink-0" />
            <span>Open Vaults</span>
          </button>
        </div>
      </div>
    </div>
  );
}
