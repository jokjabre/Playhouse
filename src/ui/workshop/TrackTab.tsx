import { Shield } from 'lucide-react';
import {
  findLengthBucket,
  findWidthBucket,
  getLocationMeta,
  getRaceTypeMeta,
  isElevationAllowed,
  SCENE_CATALOG,
} from '../../storage';
import type { ConcreteElevation, ShowPreset } from '../../types';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { TRACK_SLIDERS, type SliderRowDef } from '../controls/physicsLab/sliderDefs';
import { resolveCurrentLocationId, resolveCurrentRaceTypeId } from '../controls/scenePickerHelpers';
import type { LineupRowId } from '../lineup/NowPlayingTab';
import { SeedLockControl } from './SeedLockControl';
import { SliderGroup } from './SliderGroup';

interface TrackTabProps {
  activeShow: ShowPreset;
  currentSeed: number;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onToggleSeedLock: () => void;
  onApplySeed: (seed: number) => void;
  onReplaySeed: () => void;
  onOpenLineupRow?: (rowId: LineupRowId) => void;
}

const CLEAR_PLASTIC_TOGGLES: Array<{
  key: 'transparentTrack' | 'transparentLoops' | 'transparentRails';
  label: string;
}> = [
  { key: 'transparentTrack', label: 'Track Deck' },
  { key: 'transparentLoops', label: 'Loops' },
  { key: 'transparentRails', label: 'Side Rails' },
];

export function TrackTab({
  activeShow,
  currentSeed,
  onChangeShow,
  onToggleSeedLock,
  onApplySeed,
  onReplaySeed,
  onOpenLineupRow,
}: TrackTabProps) {
  const eventMeta = getRaceTypeMeta(resolveCurrentRaceTypeId(activeShow));
  const stageMeta = getLocationMeta(resolveCurrentLocationId(activeShow));
  const activeLengthBucket = findLengthBucket(activeShow.customTrack.lengthMeters, SCENE_CATALOG);
  const activeWidthBucket = findWidthBucket(activeShow.physics.trackLanes, SCENE_CATALOG);
  const currentElevation = activeShow.customTrack.elevationProfile ?? 'any';

  const updatePhysicsField = (key: SliderRowDef['key'], value: number) => {
    onChangeShow((prev) => ({
      ...prev,
      physics: { ...prev.physics, [key]: value },
    }));
  };

  const setLengthMeters = (lengthMeters: number) => {
    const clamped = Math.max(120, Math.min(1000, Math.round(lengthMeters)));
    onChangeShow((prev) => ({
      ...prev,
      customTrack: { ...prev.customTrack, lengthMeters: clamped },
    }));
  };

  const setTrackLanes = (trackLanes: number) => {
    const clamped = Math.max(1, Math.min(10, Math.round(trackLanes)));
    onChangeShow((prev) => ({
      ...prev,
      physics: { ...prev.physics, trackLanes: clamped },
    }));
  };

  const setElevation = (elevationProfile: 'any' | ConcreteElevation) => {
    onChangeShow((prev) => ({
      ...prev,
      customTrack: { ...prev.customTrack, elevationProfile },
    }));
  };

  const togglePlastic = (key: 'transparentTrack' | 'transparentLoops' | 'transparentRails') => {
    onChangeShow((prev) => ({
      ...prev,
      physics: { ...prev.physics, [key]: !prev.physics[key] },
    }));
  };

  return (
    <div className="space-y-4">
      {/* Track Seed & Replay */}
      <SeedLockControl
        currentSeed={currentSeed}
        lockedSeed={activeShow.lockedSeed}
        onToggleLock={onToggleSeedLock}
        onApplySeed={onApplySeed}
        onReplaySeed={onReplaySeed}
      />

      {/* Length Buckets + Continuous 120-1000m Slider */}
      <section className="space-y-2 rounded-xl bg-slate-800/60 border border-slate-700/80 p-3">
        <div className="flex items-center justify-between text-[11px]">
          <span className="font-semibold text-slate-200">Track Length</span>
          <span
            data-testid="workshop-track-length-value"
            className="font-telemetry font-bold text-sky-300"
          >
            {activeShow.customTrack.lengthMeters}m
          </span>
        </div>
        <div className="grid grid-cols-4 gap-1.5">
          {SCENE_CATALOG.lengthBuckets.map((bucket) => {
            const active = activeLengthBucket?.id === bucket.id;
            return (
              <button
                key={bucket.id}
                type="button"
                data-testid={`workshop-length-${bucket.id}`}
                aria-pressed={active}
                onClick={() => setLengthMeters(bucket.defaultMeters)}
                className={`min-h-[34px] rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                    : 'bg-slate-900/70 border-slate-700 text-slate-300 hover:bg-slate-700'
                }`}
              >
                {bucket.name}
              </button>
            );
          })}
        </div>
        <input
          type="range"
          aria-label="Track length in meters"
          data-testid="workshop-track-length-slider"
          min={120}
          max={1000}
          step={20}
          value={Math.max(120, Math.min(1000, activeShow.customTrack.lengthMeters))}
          onChange={(e) => setLengthMeters(Number(e.target.value))}
          className="sim-slider w-full cursor-pointer"
        />
      </section>

      {/* Width Buckets (synced with trackLanes 1-10) */}
      <section className="space-y-2 rounded-xl bg-slate-800/60 border border-slate-700/80 p-3">
        <div className="flex items-center justify-between text-[11px]">
          <span className="font-semibold text-slate-200">Track Width</span>
          <span className="font-telemetry font-bold text-sky-300">
            {activeShow.physics.trackLanes} {activeShow.physics.trackLanes === 1 ? 'lane' : 'lanes'}
          </span>
        </div>
        <div className="grid grid-cols-4 gap-1.5">
          {SCENE_CATALOG.widthBuckets.map((bucket) => {
            const active = activeWidthBucket?.id === bucket.id;
            return (
              <button
                key={bucket.id}
                type="button"
                data-testid={`workshop-width-${bucket.id}`}
                aria-pressed={active}
                onClick={() => setTrackLanes(bucket.defaultLanes)}
                className={`min-h-[34px] rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                  active
                    ? 'bg-sky-600/35 border-sky-400 text-white'
                    : 'bg-slate-900/70 border-slate-700 text-slate-300 hover:bg-slate-700'
                }`}
              >
                {bucket.name}
              </button>
            );
          })}
        </div>
      </section>

      {/* Elevation Profile Selector */}
      <section className="space-y-2 rounded-xl bg-slate-800/60 border border-slate-700/80 p-3">
        <div className="flex items-center justify-between text-[11px]">
          <span className="font-semibold text-slate-200">Elevation Profile</span>
          <span className="text-[10px] text-slate-400 capitalize">
            {currentElevation === 'any' ? 'Event default' : currentElevation}
          </span>
        </div>
        <div className="grid grid-cols-4 gap-1.5">
          <button
            type="button"
            data-testid="workshop-elevation-any"
            aria-pressed={currentElevation === 'any'}
            onClick={() => setElevation('any')}
            className={`min-h-[34px] rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
              currentElevation === 'any'
                ? 'bg-emerald-600/30 border-emerald-400 text-white'
                : 'bg-slate-900/70 border-slate-700 text-slate-300 hover:bg-slate-700'
            }`}
          >
            Auto
          </button>
          {SCENE_CATALOG.elevations.map((elev) => {
            const elevId = elev.id as ConcreteElevation;
            const allowed = isElevationAllowed(elevId, eventMeta, stageMeta);
            const active = currentElevation === elevId;
            return (
              <button
                key={elev.id}
                type="button"
                data-testid={`workshop-elevation-${elev.id}`}
                aria-pressed={active}
                disabled={!allowed}
                title={allowed ? elev.description : `Not available for ${eventMeta?.name ?? 'this event'}`}
                onClick={() => setElevation(elevId)}
                className={`min-h-[34px] rounded-lg border text-[11px] font-display font-bold transition-colors ${
                  active
                    ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white cursor-pointer'
                    : allowed
                      ? 'bg-slate-900/70 border-slate-700 text-slate-300 hover:bg-slate-700 cursor-pointer'
                      : 'bg-slate-950/60 border-slate-800 text-slate-600 cursor-not-allowed'
                }`}
              >
                {elev.name}
              </button>
            );
          })}
        </div>
      </section>

      {/* Custom Track Elements */}
      {activeShow.trackStyleId === 'custom' ? (
        <CustomTrackSliders
          config={activeShow.customTrack}
          onChange={(customTrack) => onChangeShow((prev) => ({ ...prev, customTrack }))}
        />
      ) : (
        <div
          data-testid="workshop-track-custom-hint"
          className="rounded-xl bg-slate-800/75 border border-slate-700 px-3 py-2.5 flex items-center justify-between gap-2.5"
        >
          <p className="text-[11px] text-slate-300 leading-snug">
            Pick &apos;Custom&apos; style in Scene to edit elements
          </p>
          {onOpenLineupRow && (
            <button
              type="button"
              data-testid="workshop-track-pick-custom"
              onClick={() => onOpenLineupRow('track')}
              className="min-h-[34px] px-2.5 rounded-lg bg-slate-700 hover:bg-slate-600 border border-slate-500 text-[11px] font-display font-bold text-white whitespace-nowrap shrink-0 cursor-pointer transition-colors"
            >
              Pick in Scene
            </button>
          )}
        </div>
      )}

      {/* Track Geometry */}
      <SliderGroup
        title="Track Geometry"
        sliders={TRACK_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />

      {/* Prevent Fall Off Track */}
      <div className="flex items-center justify-between gap-2 rounded-xl bg-slate-800/75 border border-slate-700 px-3 py-2">
        <div className="flex items-start gap-2 min-w-0">
          <Shield className="w-4 h-4 text-sky-400 shrink-0 mt-0.5" />
          <div className="min-w-0">
            <div className="text-xs font-semibold text-slate-100">Prevent Fall Off Track</div>
            <div className="text-[10px] text-slate-400 leading-snug">
              Side safety barriers everywhere except jump gaps
            </div>
          </div>
        </div>
        <button
          type="button"
          role="switch"
          data-testid="studio-prevent-fall-off-toggle"
          aria-checked={activeShow.physics.preventFallOffTrack}
          onClick={() =>
            onChangeShow((prev) => ({
              ...prev,
              physics: {
                ...prev.physics,
                preventFallOffTrack: !prev.physics.preventFallOffTrack,
              },
            }))
          }
          className={`min-w-[64px] min-h-[34px] rounded-lg px-3 text-xs font-display font-bold cursor-pointer border transition-colors shrink-0 ${
            activeShow.physics.preventFallOffTrack
              ? 'bg-emerald-600 border-emerald-400 text-white'
              : 'bg-slate-900 border-slate-600 text-slate-400'
          }`}
        >
          {activeShow.physics.preventFallOffTrack ? 'ON' : 'OFF'}
        </button>
      </div>

      {/* Clear Translucent Plastic */}
      <section className="space-y-2 pt-2.5 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Clear Translucent Plastic
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {CLEAR_PLASTIC_TOGGLES.map(({ key, label }) => {
            const active = activeShow.physics[key];
            return (
              <button
                key={key}
                type="button"
                aria-pressed={active}
                onClick={() => togglePlastic(key)}
                className={`min-h-[40px] rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                  active
                    ? 'bg-sky-600 border-sky-400 text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                }`}
              >
                {label}
              </button>
            );
          })}
        </div>
      </section>
    </div>
  );
}
