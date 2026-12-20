import { ArrowLeft, Pipette, Play, Shuffle } from 'lucide-react';
import { useState } from 'react';
import { ACCENT_PALETTE, computeCarPhysicsSpec, PAINT_PALETTE, randomizeFullCar, WINDOW_TINT_PALETTE } from '../../entities';
import type { CarCustomization, ChassisId, LightbarKind, LiveryId, SirenKind, WheelId } from '../../types';

interface GarageDrawerProps {
  car: CarCustomization;
  onChange: (next: CarCustomization) => void;
  onBack: () => void;
  onRace: () => void;
}

interface ChassisOption {
  id: ChassisId;
  label: string;
  note: string;
}

const RACER_CHASSIS_OPTIONS: ChassisOption[] = [
  { id: 'apex-proto', label: 'Apex Proto', note: 'Low drag' },
  { id: 'twin-mill', label: 'Twin-Mill', note: 'Momentum' },
  { id: 'baja-gt', label: 'Baja GT', note: 'High grip' },
];

const SPECIALTY_CHASSIS_OPTIONS: ChassisOption[] = [
  { id: 'police-cruiser', label: 'Police Cruiser', note: 'Fast pursuit' },
  { id: 'fire-truck', label: 'Fire Truck', note: 'Heavy rescue' },
  { id: 'ambulance', label: 'Ambulance', note: 'Steady EMS' },
  { id: 'monster-truck', label: 'Monster Truck', note: 'Max grip' },
  { id: 'santa-camper', label: 'Santa Camper', note: 'Holiday van' },
];

const EMERGENCY_CHASSIS_DEFAULTS: Partial<
  Record<ChassisId, { lightbar: LightbarKind; sirenKind: SirenKind }>
> = {
  'police-cruiser': { lightbar: 'police-rb', sirenKind: 'police' },
  'fire-truck': { lightbar: 'fire-red', sirenKind: 'fire' },
  ambulance: { lightbar: 'ambulance-rbw', sirenKind: 'ambulance' },
};

const LIVERY_OPTIONS: Array<{ id: LiveryId; label: string }> = [
  { id: 'clean', label: 'Clean' },
  { id: 'rally-stripes', label: 'Rally' },
  { id: 'flames', label: 'Flames' },
  { id: 'checkered', label: 'Checkered' },
  { id: 'police', label: 'Police' },
  { id: 'fire-rescue', label: 'Fire Rescue' },
  { id: 'ambulance', label: 'Ambulance' },
];

const WHEEL_OPTIONS: Array<{ id: WheelId; label: string }> = [
  { id: 'chrome-5spoke', label: '5-Spoke' },
  { id: 'redline', label: 'Redline' },
  { id: 'aero-disc', label: 'Aero Disc' },
  { id: 'gold-mesh', label: 'Gold Mesh' },
];

const LIGHTBAR_OPTIONS: Array<{ id: LightbarKind; label: string }> = [
  { id: 'none', label: 'Off' },
  { id: 'police-rb', label: 'Police R/B' },
  { id: 'fire-red', label: 'Fire Red' },
  { id: 'ambulance-rbw', label: 'EMS R/B/W' },
  { id: 'amber-hazard', label: 'Hazard' },
];

const SIREN_OPTIONS: Array<{ id: SirenKind; label: string }> = [
  { id: 'none', label: 'Off' },
  { id: 'police', label: 'Police' },
  { id: 'fire', label: 'Fire' },
  { id: 'ambulance', label: 'EMS' },
];

function applyChassisSelection(car: CarCustomization, chassisId: ChassisId): CarCustomization {
  if (car.chassis === chassisId) return car;
  const emergencyDefaults = EMERGENCY_CHASSIS_DEFAULTS[chassisId];
  if (!emergencyDefaults) {
    return { ...car, chassis: chassisId };
  }
  const currentLightbar = car.lightbar ?? 'none';
  const currentSiren = car.sirenKind ?? 'none';
  return {
    ...car,
    chassis: chassisId,
    lightbar: currentLightbar === 'none' ? emergencyDefaults.lightbar : currentLightbar,
    sirenKind: currentSiren === 'none' ? emergencyDefaults.sirenKind : currentSiren,
  };
}

type MobileGarageTab = 'style' | 'wheels' | 'tune';

export function GarageDrawer({ car, onChange, onBack, onRace }: GarageDrawerProps) {
  const [mobileTab, setMobileTab] = useState<MobileGarageTab>('style');
  const spec = computeCarPhysicsSpec(car);
  const activeLightbar = car.lightbar ?? 'none';
  const activeSiren = car.sirenKind ?? 'none';

  const topSpeedScore = Math.round(Math.min(100, Math.max(25, ((0.0068 - spec.dragCoeff) / 0.0034) * 85 + 15)));
  const loopForceScore = Math.round(Math.min(100, Math.max(25, ((spec.downforceCoeff - 0.006) / 0.022) * 85 + 15)));
  const boosterScore = Math.round(Math.min(100, Math.max(25, ((spec.boosterEfficiency - 0.92) / 0.16) * 85 + 15)));
  const cornerGripScore = Math.round(Math.min(100, Math.max(25, ((spec.lateralGrip - 0.75) / 0.72) * 85 + 15)));

  const renderChassisButton = (opt: ChassisOption) => {
    const active = car.chassis === opt.id;
    return (
      <button
        key={opt.id}
        type="button"
        onClick={() => onChange(applyChassisSelection(car, opt.id))}
        className={`min-h-[40px] px-2 py-1 rounded-lg border text-left transition-colors cursor-pointer overflow-hidden ${
          active
            ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
            : 'bg-slate-800 border-slate-700 text-slate-200 hover:bg-slate-700'
        }`}
      >
        <div className="font-display font-bold text-[11px] leading-tight truncate">
          {opt.label}
        </div>
        <div className={`text-[10px] leading-tight mt-0.5 truncate ${active ? 'text-orange-100' : 'text-slate-400'}`}>
          {opt.note}
        </div>
      </button>
    );
  };

  return (
    <div className="fixed inset-0 z-20 pointer-events-none flex flex-col justify-between safe-area-inset">
      {/* Top Bar */}
      <div className="flex items-center justify-between gap-2">
        <div
          className="pointer-events-auto flex items-center gap-2.5 px-3 py-1.5 rounded-xl border border-white/15"
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.92)' }}
        >
          <button
            type="button"
            onClick={onBack}
            className="min-h-[44px] px-2 flex items-center gap-1.5 text-sm font-medium text-slate-200 hover:text-white cursor-pointer whitespace-nowrap"
          >
            <ArrowLeft className="w-4 h-4" />
            <span>Back</span>
          </button>
          <span className="text-slate-600" aria-hidden="true">|</span>
          <h1 className="font-display font-bold text-base tracking-wide text-white whitespace-nowrap pr-1">
            Garage
          </h1>
        </div>

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => onChange(randomizeFullCar(car))}
            className="pointer-events-auto min-h-[44px] flex items-center gap-1.5 px-3.5 py-2.5 rounded-xl bg-slate-900/90 hover:bg-slate-800 border border-white/15 text-slate-100 font-display font-bold text-xs tracking-wide shadow-lg cursor-pointer whitespace-nowrap"
          >
            <Shuffle className="w-4 h-4 text-orange-400" />
            <span>Randomize</span>
          </button>

          <button
            type="button"
            data-start="true"
            data-tv-autofocus="true"
            onClick={onRace}
            className="pointer-events-auto min-h-[44px] flex items-center gap-2 px-5 py-2.5 rounded-xl bg-[#FF5A0A] hover:bg-[#EA4C00] text-white font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap"
          >
            <Play className="w-4 h-4 fill-current" />
            <span>Save & Race</span>
          </button>
        </div>
      </div>

      {/* Bottom Consolidated Customization Dock */}
      <div className="w-full flex justify-center">
        <div
          className="pointer-events-auto w-full max-w-[1120px] rounded-xl border border-white/15 p-3.5 sm:p-4 lg:p-5 text-white shadow-2xl max-h-[48dvh] overflow-y-auto"
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.93)' }}
        >
          {/* Mobile Tab Bar (< lg) */}
          <div className="grid grid-cols-3 gap-1.5 mb-3.5 lg:hidden">
            {(
              [
                { id: 'style', label: 'Style' },
                { id: 'wheels', label: 'Wheels' },
                { id: 'tune', label: 'Tune' },
              ] as const
            ).map((t) => {
              const active = mobileTab === t.id;
              return (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => setMobileTab(t.id)}
                  className={`min-h-[44px] rounded-lg border text-xs font-display font-bold tracking-wide cursor-pointer ${
                    active
                      ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                      : 'bg-slate-800 border-slate-700 text-slate-300'
                  }`}
                >
                  {t.label}
                </button>
              );
            })}
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-12 gap-4 lg:gap-5">
            {/* Column 1: Chassis & Paint */}
            <div className={`lg:col-span-4 space-y-2.5 ${mobileTab === 'style' ? 'block' : 'hidden lg:block'}`}>
              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Chassis Casting
                </div>
                <div className="text-[11px] font-medium text-slate-400 mb-1">Racers</div>
                <div className="grid grid-cols-3 gap-1.5">
                  {RACER_CHASSIS_OPTIONS.map(renderChassisButton)}
                </div>
                <div className="text-[11px] font-medium text-slate-400 mt-1.5 mb-1">Specialty</div>
                <div className="grid grid-cols-3 gap-1.5">
                  {SPECIALTY_CHASSIS_OPTIONS.map(renderChassisButton)}
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Spectraflame Paint
                </div>
                <div className="flex items-center gap-1.5 flex-wrap">
                  {PAINT_PALETTE.map((sw) => {
                    const active = car.paintHex.toLowerCase() === sw.hex.toLowerCase();
                    return (
                      <button
                        key={sw.id}
                        type="button"
                        aria-label={`Paint ${sw.name}`}
                        title={sw.name}
                        onClick={() => onChange({ ...car, paintHex: sw.hex, accentHex: sw.accent })}
                        className={`w-7 h-7 rounded-lg border-2 transition-transform cursor-pointer ${
                          active ? 'border-white scale-105' : 'border-slate-600 hover:border-slate-300'
                        }`}
                        style={{ backgroundColor: sw.hex }}
                      />
                    );
                  })}
                  <label
                    title="Pick any custom body paint color"
                    className="relative h-7 px-2 rounded-lg border border-slate-600 hover:border-white bg-slate-800 hover:bg-slate-700 text-slate-200 cursor-pointer inline-flex items-center gap-1.5 text-[11px] font-semibold"
                  >
                    <span
                      className="w-3 h-3 rounded-sm border border-white/40 shrink-0"
                      style={{ backgroundColor: car.paintHex }}
                    />
                    <Pipette className="w-3 h-3 text-slate-300 shrink-0" />
                    <span>Custom</span>
                    <input
                      type="color"
                      aria-label="Custom body paint color"
                      value={car.paintHex}
                      onChange={(e) => onChange({ ...car, paintHex: e.target.value.toUpperCase() })}
                      className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
                    />
                  </label>
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Accent &amp; Trim Color
                </div>
                <div className="flex items-center gap-1.5 flex-wrap">
                  {ACCENT_PALETTE.map((sw) => {
                    const active = car.accentHex.toLowerCase() === sw.hex.toLowerCase();
                    return (
                      <button
                        key={sw.id}
                        type="button"
                        aria-label={`Accent ${sw.name}`}
                        title={sw.name}
                        onClick={() => onChange({ ...car, accentHex: sw.hex })}
                        className={`w-7 h-7 rounded-lg border-2 transition-transform cursor-pointer ${
                          active ? 'border-white scale-105' : 'border-slate-600 hover:border-slate-300'
                        }`}
                        style={{ backgroundColor: sw.hex }}
                      />
                    );
                  })}
                  <label
                    title="Pick any custom accent color"
                    className="relative h-7 px-2 rounded-lg border border-slate-600 hover:border-white bg-slate-800 hover:bg-slate-700 text-slate-200 cursor-pointer inline-flex items-center gap-1.5 text-[11px] font-semibold"
                  >
                    <span
                      className="w-3 h-3 rounded-sm border border-white/40 shrink-0"
                      style={{ backgroundColor: car.accentHex }}
                    />
                    <Pipette className="w-3 h-3 text-slate-300 shrink-0" />
                    <span>Custom</span>
                    <input
                      type="color"
                      aria-label="Custom accent color"
                      value={car.accentHex}
                      onChange={(e) => onChange({ ...car, accentHex: e.target.value.toUpperCase() })}
                      className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
                    />
                  </label>
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Window Tint &amp; Sunroof
                </div>
                <div className="flex items-center gap-1.5 flex-wrap">
                  {WINDOW_TINT_PALETTE.map((tint) => {
                    const active = car.windowTintHex.toLowerCase() === tint.hex.toLowerCase();
                    return (
                      <button
                        key={tint.id}
                        type="button"
                        aria-label={`Window tint ${tint.name}`}
                        title={tint.name}
                        onClick={() => onChange({ ...car, windowTintHex: tint.hex })}
                        className={`w-8 h-8 rounded-lg border-2 transition-transform cursor-pointer ${
                          active ? 'border-white scale-105' : 'border-slate-600 hover:border-slate-300'
                        }`}
                        style={{ backgroundColor: tint.hex }}
                      />
                    );
                  })}
                  <button
                    type="button"
                    aria-pressed={car.hasSunroof}
                    onClick={() => onChange({ ...car, hasSunroof: !car.hasSunroof })}
                    className={`min-h-[32px] px-3 rounded-lg border text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
                      car.hasSunroof
                        ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                        : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    Sunroof
                  </button>
                </div>
              </div>
            </div>

            {/* Column 2: Livery, Wheels & Emergency */}
            <div className={`lg:col-span-4 space-y-3 ${mobileTab === 'wheels' ? 'block' : 'hidden lg:block'}`}>
              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
                  Body Livery
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {LIVERY_OPTIONS.map((opt) => {
                    const active = car.livery === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => onChange({ ...car, livery: opt.id })}
                        className={`min-h-[40px] px-2.5 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          active
                            ? 'bg-white text-slate-900 border-white'
                            : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
                  Wheel &amp; Axle Set
                </div>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-1.5">
                  {WHEEL_OPTIONS.map((opt) => {
                    const active = car.wheels === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => onChange({ ...car, wheels: opt.id })}
                        className={`min-h-[40px] px-1.5 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          active
                            ? 'bg-white text-slate-900 border-white'
                            : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
                  Roof Lightbar
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {LIGHTBAR_OPTIONS.map((opt) => {
                    const active = activeLightbar === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        aria-pressed={active}
                        onClick={() => onChange({ ...car, lightbar: opt.id })}
                        className={`min-h-[36px] px-2.5 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          active
                            ? 'bg-white text-slate-900 border-white'
                            : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
                  Siren Tone
                </div>
                <div className="grid grid-cols-4 gap-1.5">
                  {SIREN_OPTIONS.map((opt) => {
                    const active = activeSiren === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        aria-pressed={active}
                        onClick={() => onChange({ ...car, sirenKind: opt.id })}
                        className={`min-h-[36px] px-2 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          active
                            ? 'bg-white text-slate-900 border-white'
                            : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </div>
            </div>

            {/* Column 3: Simulation Physics Tune & Readouts */}
            <div className={`lg:col-span-4 space-y-3 ${mobileTab === 'tune' ? 'block' : 'hidden lg:block'}`}>
              <div className="text-xs font-semibold uppercase tracking-wider text-slate-400">
                Physics Tuning
              </div>

              <label className="block">
                <div className="flex justify-between text-xs text-slate-300 mb-1.5">
                  <span>Die-Cast Mass</span>
                  <span className="font-telemetry text-slate-400">
                    {Math.round(spec.mass * 42)} g
                  </span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.05}
                  value={car.weightBias}
                  onChange={(e) => onChange({ ...car, weightBias: Number(e.target.value) })}
                  className="sim-slider w-full"
                />
              </label>

              <label className="block">
                <div className="flex justify-between text-xs text-slate-300 mb-1.5">
                  <span>Axle Bearing vs Grip</span>
                  <span className="font-telemetry text-slate-400">
                    {car.gripBias < 0.4 ? 'Low Drag' : car.gripBias > 0.6 ? 'High Grip' : 'Balanced'}
                  </span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.05}
                  value={car.gripBias}
                  onChange={(e) => onChange({ ...car, gripBias: Number(e.target.value) })}
                  className="sim-slider w-full"
                />
              </label>

              <label className="block">
                <div className="flex justify-between text-xs text-slate-300 mb-1.5">
                  <span>Aero Downforce</span>
                  <span className="font-telemetry text-slate-400">
                    {Math.round(car.downforceBias * 100)}%
                  </span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.05}
                  value={car.downforceBias}
                  onChange={(e) => onChange({ ...car, downforceBias: Number(e.target.value) })}
                  className="sim-slider w-full"
                />
              </label>

              <div className="grid grid-cols-4 gap-2 pt-1.5 border-t border-slate-700/80">
                {[
                  { label: 'Speed', val: topSpeedScore },
                  { label: 'Loop G', val: loopForceScore },
                  { label: 'Boost', val: boosterScore },
                  { label: 'Grip', val: cornerGripScore },
                ].map((m) => (
                  <div key={m.label}>
                    <div className="flex justify-between text-[11px] text-slate-400 mb-0.5">
                      <span>{m.label}</span>
                      <span className="font-telemetry text-white">{m.val}</span>
                    </div>
                    <div className="h-1.5 w-full bg-slate-700 rounded-sm overflow-hidden">
                      <div
                        className="h-full bg-[#FF5A0A]"
                        style={{ width: `${m.val}%` }}
                      />
                    </div>
                  </div>
                ))}
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
