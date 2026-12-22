import { Siren, Volume2 } from 'lucide-react';
import { fleetHasEmergencyVehicles } from '../../entities';
import { resolveScene, SCENE_CATALOG, updateSceneToyBox } from '../../storage';
import type { Scene, SirenMode, SoundPackId } from '../../types';

const SIREN_OPTIONS: ReadonlyArray<{ id: SirenMode; label: string }> = [
  { id: 'off', label: 'Off' },
  { id: 'smart', label: 'Smart' },
  { id: 'continuous', label: 'Always' },
];

interface AudioSirensControlProps {
  activeScene: Scene;
  onChangeScene: (updater: (prev: Scene) => Scene) => void;
  showHeader?: boolean;
}

export function AudioSirensControl({
  activeScene,
  onChangeScene,
  showHeader = true,
}: AudioSirensControlProps) {
  const resolved = resolveScene(activeScene);
  const hasEmergencyVehicles = fleetHasEmergencyVehicles(
    resolved.fleetId,
    resolved.customFleetSlots,
  );

  return (
    <div className="space-y-3">
      {showHeader && (
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Sound &amp; Lights
        </div>
      )}

      {/* Sound Pack */}
      <div className="space-y-1.5">
        <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400 flex items-center gap-1.5">
          <Volume2 className="w-3.5 h-3.5 text-amber-300 shrink-0" />
          <span>Sound Pack</span>
        </div>
        <div className="grid grid-cols-3 gap-1.5" role="group" aria-label="Sound Pack">
          {SCENE_CATALOG.soundPacks.map((pack) => {
            const active = resolved.soundPackId === pack.id;
            return (
              <button
                key={pack.id}
                type="button"
                data-testid={`studio-sound-pack-${pack.id}`}
                aria-pressed={active}
                onClick={() =>
                  onChangeScene((prev) =>
                    updateSceneToyBox(prev, { soundPackId: pack.id as SoundPackId }),
                  )
                }
                className={`min-h-[42px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {pack.name}
              </button>
            );
          })}
        </div>
      </div>

      {/* Emergency Lights Switch */}
      <div className="flex items-center justify-between gap-2 rounded-xl bg-slate-800/75 border border-slate-700 px-3 py-2">
        <div className="flex items-center gap-2 text-xs font-semibold text-slate-100">
          <Siren className="w-4 h-4 text-red-400 shrink-0" />
          <span>Emergency Lights</span>
        </div>
        <button
          type="button"
          role="switch"
          data-testid="studio-emergency-lights-toggle"
          aria-checked={resolved.emergencyLightsEnabled}
          onClick={() =>
            onChangeScene((prev) => {
              const curr = resolveScene(prev).emergencyLightsEnabled;
              return updateSceneToyBox(prev, { emergencyLightsEnabled: !curr });
            })
          }
          className={`min-w-[64px] min-h-[34px] rounded-lg px-3 text-xs font-display font-bold cursor-pointer border transition-colors ${
            resolved.emergencyLightsEnabled
              ? 'bg-emerald-600 border-emerald-400 text-white'
              : 'bg-slate-900 border-slate-600 text-slate-400'
          }`}
        >
          {resolved.emergencyLightsEnabled ? 'ON' : 'OFF'}
        </button>
      </div>

      {/* Siren Mode */}
      <div className="space-y-1.5">
        <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
          Siren Mode
        </div>
        <div className="grid grid-cols-3 gap-1.5" role="group" aria-label="Siren Mode">
          {SIREN_OPTIONS.map((opt) => {
            const active = resolved.sirenMode === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                data-testid={`studio-siren-${opt.id}`}
                aria-pressed={active}
                onClick={() =>
                  onChangeScene((prev) => updateSceneToyBox(prev, { sirenMode: opt.id }))
                }
                className={`min-h-[40px] rounded-xl border text-xs font-display font-bold cursor-pointer transition-colors ${
                  active
                    ? 'bg-red-600 border-red-400 text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>
      </div>

      {!hasEmergencyVehicles && (
        <p className="text-[11px] text-slate-400 leading-snug">
          No emergency vehicles in this pack — pick Police Chase or Fire &amp; Rescue (or add
          emergency gear in 3D Garage) to see flashing lightbars and hear sirens.
        </p>
      )}
    </div>
  );
}
