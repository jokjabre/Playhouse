import { FlaskConical, RotateCcw, Zap } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { DEFAULT_CUSTOM_CAMERA_RIG, resolveScene, updateSceneToyBox } from '../../storage';
import type {
  CameraAnchor,
  CameraMotion,
  CustomCameraRig,
  PhysicsConfig,
  Scene,
} from '../../types';
import { CameraAxesControl } from '../controls/CameraAxesControl';
import {
  GRIP_SLIDERS,
  PHYSICS_SLIDERS,
  SPEED_SLIDERS,
  TRACK_SLIDERS,
  VISUAL_PBR_SLIDERS,
} from '../controls/physicsLab/sliderDefs';
import { applyPhysicsOverride } from '../controls/scenePickerHelpers';
import { SliderGroup } from './SliderGroup';

const ANCHOR_OPTIONS: ReadonlyArray<{ id: CameraAnchor; label: string }> = [
  { id: 'pack', label: 'Pack' },
  { id: 'lead-car', label: 'Lead Car' },
  { id: 'player-car', label: 'Player' },
  { id: 'track-side', label: 'Track-Side' },
];

const MOTION_OPTIONS: ReadonlyArray<{ id: CameraMotion; label: string }> = [
  { id: 'follow', label: 'Follow' },
  { id: 'orbit', label: 'Orbit' },
  { id: 'pass-by', label: 'Pass-By' },
];

type DevColorKey = 'visualOceanColor' | 'visualSkyColor';
const COLOR_DEBOUNCE_MS = 120;

interface DevLabSectionProps {
  activeScene: Scene;
  onChangeScene: (updater: (prev: Scene) => Scene) => void;
  onNudgePack: (kind: 'drop' | 'rail-kick' | 'speed-pulse') => void;
}

export function DevLabSection({
  activeScene,
  onChangeScene,
  onNudgePack,
}: DevLabSectionProps) {
  const resolved = resolveScene(activeScene);
  const [previewColors, setPreviewColors] = useState<Partial<Record<DevColorKey, string>>>({});
  const timersRef = useRef<Partial<Record<DevColorKey, ReturnType<typeof setTimeout>>>>({});
  const pendingRef = useRef<Partial<Record<DevColorKey, string>>>({});
  const onChangeRef = useRef(onChangeScene);
  onChangeRef.current = onChangeScene;

  useEffect(() => {
    return () => {
      for (const t of Object.values(timersRef.current)) {
        if (t !== undefined) clearTimeout(t);
      }
    };
  }, []);

  const flushColor = (key: DevColorKey) => {
    const t = timersRef.current[key];
    if (t !== undefined) {
      clearTimeout(t);
      delete timersRef.current[key];
    }
    const hex = pendingRef.current[key];
    if (hex !== undefined) {
      delete pendingRef.current[key];
      setPreviewColors((prev) => {
        const next = { ...prev };
        delete next[key];
        return next;
      });
      onChangeRef.current((prev) => applyPhysicsOverride(prev, { [key]: hex }));
    }
  };

  const scheduleColor = (key: DevColorKey, rawHex: string) => {
    const hex = rawHex.toUpperCase();
    pendingRef.current[key] = hex;
    setPreviewColors((prev) => ({ ...prev, [key]: hex }));
    const existing = timersRef.current[key];
    if (existing !== undefined) clearTimeout(existing);
    timersRef.current[key] = setTimeout(() => flushColor(key), COLOR_DEBOUNCE_MS);
  };

  const handleFieldChange = (key: keyof PhysicsConfig, value: number) => {
    onChangeScene((prev) => applyPhysicsOverride(prev, { [key]: value }));
  };

  const patchCustomCamera = (patch: Partial<CustomCameraRig>) => {
    onChangeScene((prev) => {
      const current = resolveScene(prev).customCamera;
      const next = updateSceneToyBox(prev, { cameraMode: 'custom' });
      return {
        ...next,
        overrides: {
          ...(next.overrides ?? {}),
          customCamera: { ...current, ...patch },
        },
      };
    });
  };

  const resetCustomCamera = () => {
    onChangeScene((prev) => ({
      ...prev,
      overrides: {
        ...(prev.overrides ?? {}),
        customCamera: { ...DEFAULT_CUSTOM_CAMERA_RIG },
      },
    }));
  };

  const oceanHex = (previewColors.visualOceanColor ?? resolved.physics.visualOceanColor).toUpperCase();
  const skyHex = (previewColors.visualSkyColor ?? resolved.physics.visualSkyColor).toUpperCase();

  return (
    <div data-testid="workshop-dev-lab" className="space-y-4">
      <div className="rounded-xl bg-amber-500/10 border border-amber-400/35 px-3 py-2 flex items-center gap-2 text-[11px] text-amber-200">
        <FlaskConical className="w-4 h-4 shrink-0 text-amber-300" />
        <span>Dev Lab (?dev=1) — raw physics, PBR shader, and custom camera rig tuning.</span>
      </div>

      {/* Pack Nudge Actions */}
      <section className="space-y-1.5">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400 flex items-center gap-1">
          <Zap className="w-3 h-3 text-amber-300" />
          <span>Pack Nudges</span>
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {(
            [
              { id: 'drop', label: 'Drop' },
              { id: 'rail-kick', label: 'Rail Kick' },
              { id: 'speed-pulse', label: 'Speed Pulse' },
            ] as const
          ).map((btn) => (
            <button
              key={btn.id}
              type="button"
              onClick={() => onNudgePack(btn.id)}
              className="min-h-[36px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-100 cursor-pointer"
            >
              {btn.label}
            </button>
          ))}
        </div>
      </section>

      {/* Clear Plastic Track + Environment Colors */}
      <section className="space-y-2.5 pt-2.5 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Environment &amp; Track Material
        </div>
        <div className="flex items-center justify-between gap-2 rounded-xl bg-slate-900/75 border border-slate-700 px-3 py-2">
          <span className="text-xs font-semibold text-slate-100">Clear Plastic Track</span>
          <button
            type="button"
            role="switch"
            aria-checked={resolved.physics.clearTrack}
            onClick={() =>
              onChangeScene((prev) =>
                applyPhysicsOverride(prev, { clearTrack: !resolveScene(prev).physics.clearTrack }),
              )
            }
            className={`min-w-[60px] min-h-[32px] rounded-lg px-2.5 text-xs font-display font-bold cursor-pointer border ${
              resolved.physics.clearTrack
                ? 'bg-sky-600 border-sky-400 text-white'
                : 'bg-slate-800 border-slate-600 text-slate-400'
            }`}
          >
            {resolved.physics.clearTrack ? 'ON' : 'OFF'}
          </button>
        </div>

        <div className="grid grid-cols-2 gap-2">
          <label className="rounded-xl bg-slate-900/75 border border-slate-700 px-3 py-2 flex items-center justify-between gap-2 cursor-pointer">
            <span className="text-xs font-semibold text-slate-200">Ocean</span>
            <span className="inline-flex items-center gap-1.5">
              <span className="text-[10px] font-telemetry text-slate-400">{oceanHex}</span>
              <input
                type="color"
                aria-label="Ocean color"
                value={oceanHex}
                onChange={(e) => scheduleColor('visualOceanColor', e.target.value)}
                onBlur={() => flushColor('visualOceanColor')}
                className="w-6 h-5 rounded border border-slate-600 bg-transparent cursor-pointer p-0"
              />
            </span>
          </label>

          <label className="rounded-xl bg-slate-900/75 border border-slate-700 px-3 py-2 flex items-center justify-between gap-2 cursor-pointer">
            <span className="text-xs font-semibold text-slate-200">Sky</span>
            <span className="inline-flex items-center gap-1.5">
              <span className="text-[10px] font-telemetry text-slate-400">{skyHex}</span>
              <input
                type="color"
                aria-label="Sky color"
                value={skyHex}
                onChange={(e) => scheduleColor('visualSkyColor', e.target.value)}
                onBlur={() => flushColor('visualSkyColor')}
                className="w-6 h-5 rounded border border-slate-600 bg-transparent cursor-pointer p-0"
              />
            </span>
          </label>
        </div>
      </section>

      {/* Raw Physics & PBR Sliders */}
      <SliderGroup
        title="Speed & Gravity"
        sliders={SPEED_SLIDERS}
        physics={resolved.physics}
        onChangeField={handleFieldChange}
      />
      <SliderGroup
        title="Mass & Bounce"
        sliders={PHYSICS_SLIDERS}
        physics={resolved.physics}
        onChangeField={handleFieldChange}
      />
      <SliderGroup
        title="Grip & Stability"
        sliders={GRIP_SLIDERS}
        physics={resolved.physics}
        onChangeField={handleFieldChange}
      />
      <SliderGroup
        title="Rail Tuning"
        sliders={TRACK_SLIDERS}
        physics={resolved.physics}
        onChangeField={handleFieldChange}
      />
      <SliderGroup
        title="PBR & Lighting"
        sliders={VISUAL_PBR_SLIDERS}
        physics={resolved.physics}
        onChangeField={handleFieldChange}
      />

      {/* Custom Camera Rig */}
      <section className="rounded-xl bg-slate-900/75 border border-slate-700/80 p-3 space-y-3">
        <div className="flex items-center justify-between gap-2">
          <div className="text-[11px] font-display font-bold uppercase tracking-wider text-white">
            Custom Camera Rig
          </div>
          <button
            type="button"
            onClick={resetCustomCamera}
            className="min-h-[30px] px-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-[11px] font-display font-bold text-slate-200 inline-flex items-center gap-1 cursor-pointer"
          >
            <RotateCcw className="w-3 h-3" />
            <span>Reset</span>
          </button>
        </div>

        <div className="grid grid-cols-2 gap-1.5">
          {ANCHOR_OPTIONS.map((opt) => (
            <button
              key={opt.id}
              type="button"
              aria-pressed={resolved.customCamera.anchor === opt.id}
              onClick={() => patchCustomCamera({ anchor: opt.id })}
              className={`min-h-[34px] rounded-lg border text-[11px] font-display font-bold cursor-pointer ${
                resolved.customCamera.anchor === opt.id
                  ? 'bg-sky-600 border-sky-400 text-white'
                  : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
              }`}
            >
              {opt.label}
            </button>
          ))}
        </div>

        <div className="grid grid-cols-3 gap-1.5">
          {MOTION_OPTIONS.map((opt) => (
            <button
              key={opt.id}
              type="button"
              aria-pressed={resolved.customCamera.motion === opt.id}
              onClick={() => patchCustomCamera({ motion: opt.id })}
              className={`min-h-[34px] rounded-lg border text-[11px] font-display font-bold cursor-pointer ${
                resolved.customCamera.motion === opt.id
                  ? 'bg-sky-600 border-sky-400 text-white'
                  : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
              }`}
            >
              {opt.label}
            </button>
          ))}
        </div>

        <CameraAxesControl
          compact
          showQuickAngles
          values={{
            side: resolved.customCamera.side,
            height: resolved.customCamera.height,
            back: resolved.customCamera.back,
          }}
          onChange={(axes) => patchCustomCamera(axes)}
        />

        <div className="space-y-2.5 pt-2 border-t border-slate-700/80">
          <div className="space-y-1">
            <div className="flex justify-between text-xs">
              <label htmlFor="dev-cam-fov" className="font-semibold text-slate-100">
                FOV
              </label>
              <span className="font-telemetry font-bold text-[#FACC15]">
                {Math.round(resolved.customCamera.fov)}°
              </span>
            </div>
            <input
              id="dev-cam-fov"
              type="range"
              min={28}
              max={78}
              step={1}
              value={resolved.customCamera.fov}
              onChange={(e) => patchCustomCamera({ fov: Number(e.target.value) })}
              className="sim-slider w-full cursor-pointer"
            />
          </div>

          <div className="space-y-1">
            <div className="flex justify-between text-xs">
              <label htmlFor="dev-cam-lookahead" className="font-semibold text-slate-100">
                Look-Ahead
              </label>
              <span className="font-telemetry font-bold text-[#FACC15]">
                {resolved.customCamera.lookAhead.toFixed(1)}m
              </span>
            </div>
            <input
              id="dev-cam-lookahead"
              type="range"
              min={0}
              max={18}
              step={0.5}
              value={resolved.customCamera.lookAhead}
              onChange={(e) => patchCustomCamera({ lookAhead: Number(e.target.value) })}
              className="sim-slider w-full cursor-pointer"
            />
          </div>

          {resolved.customCamera.motion === 'orbit' && (
            <div className="space-y-1">
              <div className="flex justify-between text-xs">
                <label htmlFor="dev-cam-orbit" className="font-semibold text-slate-100">
                  Orbit Speed
                </label>
                <span className="font-telemetry font-bold text-[#FACC15]">
                  {resolved.customCamera.orbitSpeed.toFixed(2)} rad/s
                </span>
              </div>
              <input
                id="dev-cam-orbit"
                type="range"
                min={-2}
                max={2}
                step={0.05}
                value={resolved.customCamera.orbitSpeed}
                onChange={(e) => patchCustomCamera({ orbitSpeed: Number(e.target.value) })}
                className="sim-slider w-full cursor-pointer"
              />
            </div>
          )}
        </div>
      </section>
    </div>
  );
}
