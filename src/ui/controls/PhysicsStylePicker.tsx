import { Gauge } from 'lucide-react';
import { SCENE_CATALOG } from '../../storage';

interface PhysicsStylePickerProps {
  selectedProfileId: string;
  simSpeed: number;
  onSelectProfile: (profileId: string) => void;
  onChangeSimSpeed: (speed: number) => void;
}

const PACE_LABELS: ReadonlyArray<{ speed: number; label: string }> = [
  { speed: 0.25, label: 'Toddler' },
  { speed: 0.5, label: 'Slow' },
  { speed: 0.75, label: 'Chill' },
  { speed: 1.0, label: 'Normal' },
  { speed: 1.25, label: 'Fast' },
  { speed: 1.5, label: 'Turbo' },
];

function formatPaceLabel(speed: number): string {
  let nearest = PACE_LABELS[3];
  let bestDiff = Math.abs(speed - nearest.speed);
  for (const item of PACE_LABELS) {
    const diff = Math.abs(speed - item.speed);
    if (diff < bestDiff) {
      bestDiff = diff;
      nearest = item;
    }
  }
  return `${speed.toFixed(2)}× · ${nearest.label}`;
}

export function PhysicsStylePicker({
  selectedProfileId,
  simSpeed,
  onSelectProfile,
  onChangeSimSpeed,
}: PhysicsStylePickerProps) {
  return (
    <div className="space-y-4">
      {/* 5 Named Physics Profiles */}
      <div className="space-y-1.5">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Physics Feel
        </div>
        <div className="grid grid-cols-1 gap-1.5" role="group" aria-label="Physics Feel">
          {SCENE_CATALOG.physicsProfiles.map((profile) => {
            const active = selectedProfileId === profile.id;
            return (
              <button
                key={profile.id}
                type="button"
                data-testid={`studio-physics-profile-${profile.id}`}
                aria-pressed={active}
                onClick={() => onSelectProfile(profile.id)}
                className={`min-h-[48px] rounded-xl border px-3 py-2 text-left cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white'
                    : 'bg-slate-800/80 hover:bg-slate-700 border-slate-700 text-slate-200'
                }`}
              >
                <div className="font-display font-bold text-xs">{profile.name}</div>
                <div
                  className={`text-[10px] leading-snug mt-0.5 ${
                    active ? 'text-orange-100/90' : 'text-slate-400'
                  }`}
                >
                  {profile.description}
                </div>
              </button>
            );
          })}
        </div>
      </div>

      {/* Playback Speed (0.25x–1.5x) */}
      <div className="rounded-xl bg-slate-900/75 border border-slate-700/80 p-3 space-y-2.5">
        <div className="flex items-center justify-between gap-2">
          <label
            htmlFor="workshop-sim-speed"
            className="text-xs font-semibold text-slate-100 inline-flex items-center gap-1.5"
          >
            <Gauge className="w-3.5 h-3.5 text-amber-300 shrink-0" />
            <span>Playback Speed</span>
          </label>
          <span
            data-testid="workshop-sim-speed-readout"
            className="text-xs font-telemetry font-bold text-[#FACC15]"
          >
            {formatPaceLabel(simSpeed)}
          </span>
        </div>

        <input
          id="workshop-sim-speed"
          data-testid="workshop-sim-speed"
          type="range"
          min={0.25}
          max={1.5}
          step={0.05}
          value={Math.max(0.25, Math.min(1.5, simSpeed))}
          onChange={(e) => onChangeSimSpeed(Number(e.target.value))}
          className="sim-slider w-full cursor-pointer"
        />

        <div className="grid grid-cols-6 gap-1">
          {PACE_LABELS.map((item) => {
            const active = Math.abs(simSpeed - item.speed) < 0.03;
            return (
              <button
                key={item.speed}
                type="button"
                aria-pressed={active}
                onClick={() => onChangeSimSpeed(item.speed)}
                className={`min-h-[30px] rounded-lg border text-[10px] font-display font-bold cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                }`}
              >
                {item.label}
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
}
