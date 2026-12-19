import { Moon, Siren, Sun, Sunset, Volume2 } from 'lucide-react';
import { fleetHasEmergencyVehicles } from '../../entities';
import { applyLightingTheme } from '../../storage';
import type {
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  LightingMode,
  ShowPreset,
  SirenMode,
  SoundPackId,
} from '../../types';
import { GraphicsQualityControl } from '../controls/GraphicsQualityControl';
import { VisualsControl } from '../controls/VisualsControl';

const LIGHTING_OPTIONS: Array<{ id: LightingMode; label: string }> = [
  { id: 'day', label: 'Day' },
  { id: 'sunset', label: 'Sunset' },
  { id: 'night', label: 'Night' },
];

const SOUND_PACK_OPTIONS: Array<{ id: SoundPackId; label: string }> = [
  { id: 'plastic-toy', label: 'Plastic Toy' },
  { id: 'diecast-metal', label: 'Die-Cast Metal' },
  { id: 'real-cars', label: 'Real Cars' },
];

const SIREN_OPTIONS: Array<{ id: SirenMode; label: string }> = [
  { id: 'off', label: 'Off' },
  { id: 'smart', label: 'Smart' },
  { id: 'continuous', label: 'Always' },
];

function LightingIcon({ mode }: { mode: LightingMode }) {
  if (mode === 'day') return <Sun className="w-4 h-4 shrink-0" />;
  if (mode === 'sunset') return <Sunset className="w-4 h-4 shrink-0" />;
  return <Moon className="w-4 h-4 shrink-0" />;
}

interface LookAndSoundTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}

export function LookAndSoundTab({
  activeShow,
  onChangeShow,
  graphicsTier,
  graphicsSource,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: LookAndSoundTabProps) {
  const hasEmergencyVehicles = fleetHasEmergencyVehicles(
    activeShow.fleetId,
    activeShow.customFleetSlots,
  );

  return (
    <div className="space-y-4">
      {/* Time of Day */}
      <section className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Time of Day
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {LIGHTING_OPTIONS.map((opt) => {
            const active = activeShow.lightingMode === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                aria-pressed={active}
                data-testid={`studio-lighting-${opt.id}`}
                onClick={() => onChangeShow((prev) => applyLightingTheme(prev, opt.id))}
                className={`min-h-[42px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                <LightingIcon mode={opt.id} />
                <span>{opt.label}</span>
              </button>
            );
          })}
        </div>
      </section>

      {/* Visual Themes, Scene Colors & Lighting/Material Sliders */}
      <VisualsControl
        values={activeShow.physics}
        showQuickPresets
        onChange={(patch) =>
          onChangeShow((prev) => {
            const nextPhysics = { ...prev.physics, ...patch };
            return {
              ...prev,
              lightingMode: nextPhysics.lightingMode,
              physics: nextPhysics,
            };
          })
        }
      />

      {/* Audio & Sirens */}
      <section className="space-y-3 pt-3 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Audio &amp; Sirens
        </div>

        {/* Sound Pack */}
        <div className="space-y-1.5">
          <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400 flex items-center gap-1.5">
            <Volume2 className="w-3.5 h-3.5 text-amber-300 shrink-0" />
            <span>Sound Pack</span>
          </div>
          <div className="grid grid-cols-3 gap-1.5">
            {SOUND_PACK_OPTIONS.map((opt) => {
              const active = (activeShow.soundPack ?? 'plastic-toy') === opt.id;
              return (
                <button
                  key={opt.id}
                  type="button"
                  data-testid={`studio-sound-pack-${opt.id}`}
                  aria-pressed={active}
                  onClick={() => onChangeShow((prev) => ({ ...prev, soundPack: opt.id }))}
                  className={`min-h-[42px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer transition-colors ${
                    active
                      ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                      : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                  }`}
                >
                  {opt.label}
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
            aria-checked={activeShow.emergencyLightsEnabled}
            onClick={() =>
              onChangeShow((prev) => ({
                ...prev,
                emergencyLightsEnabled: !prev.emergencyLightsEnabled,
              }))
            }
            className={`min-w-[64px] min-h-[34px] rounded-lg px-3 text-xs font-display font-bold cursor-pointer border transition-colors ${
              activeShow.emergencyLightsEnabled
                ? 'bg-emerald-600 border-emerald-400 text-white'
                : 'bg-slate-900 border-slate-600 text-slate-400'
            }`}
          >
            {activeShow.emergencyLightsEnabled ? 'ON' : 'OFF'}
          </button>
        </div>

        {/* Siren Mode */}
        <div className="space-y-1.5">
          <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
            Siren Mode
          </div>
          <div className="grid grid-cols-3 gap-1.5">
            {SIREN_OPTIONS.map((opt) => {
              const active = activeShow.sirenMode === opt.id;
              return (
                <button
                  key={opt.id}
                  type="button"
                  data-testid={`studio-siren-${opt.id}`}
                  aria-pressed={active}
                  onClick={() => onChangeShow((prev) => ({ ...prev, sirenMode: opt.id }))}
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
            No emergency vehicles in the current pack — pick a Police, Fire, or Rescue fleet in{' '}
            <span className="text-slate-300 font-semibold">Fleet</span> (or add lightbars/sirens in
            Pack Builder) to see flashing lights and hear sirens.
          </p>
        )}
      </section>

      {/* Graphics Quality */}
      <GraphicsQualityControl
        activeTier={graphicsTier}
        source={graphicsSource}
        onSelectQuality={onSelectGraphicsQuality}
        onAutoDetect={onAutoDetectGraphicsQuality}
      />
    </div>
  );
}
