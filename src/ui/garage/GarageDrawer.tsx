import { ArrowLeft, Play, Shuffle } from 'lucide-react';
import { useState } from 'react';
import { computeCarPhysicsSpec, PAINT_PALETTE, randomizeFullCar, WINDOW_TINT_PALETTE } from '../../entities';
import type { CarCustomization, ChassisId, LiveryId, WheelId } from '../../types';

interface GarageDrawerProps {
  car: CarCustomization;
  onChange: (next: CarCustomization) => void;
  onBack: () => void;
  onRace: () => void;
}

const CHASSIS_OPTIONS: Array<{ id: ChassisId; label: string; note: string }> = [
  { id: 'apex-proto', label: 'Apex Proto', note: 'Low drag' },
  { id: 'twin-mill', label: 'Twin-Mill', note: 'Momentum' },
  { id: 'baja-gt', label: 'Baja GT', note: 'High grip' },
];

const LIVERY_OPTIONS: Array<{ id: LiveryId; label: string }> = [
  { id: 'clean', label: 'Clean' },
  { id: 'rally-stripes', label: 'Rally' },
  { id: 'flames', label: 'Flames' },
  { id: 'checkered', label: 'Checkered' },
];

const WHEEL_OPTIONS: Array<{ id: WheelId; label: string }> = [
  { id: 'chrome-5spoke', label: '5-Spoke' },
  { id: 'redline', label: 'Redline' },
  { id: 'aero-disc', label: 'Aero Disc' },
  { id: 'gold-mesh', label: 'Gold Mesh' },
];

type MobileGarageTab = 'style' | 'wheels' | 'tune';

export function GarageDrawer({ car, onChange, onBack, onRace }: GarageDrawerProps) {
  const [mobileTab, setMobileTab] = useState<MobileGarageTab>('style');
  const spec = computeCarPhysicsSpec(car);

  const topSpeedScore = Math.round(Math.min(100, Math.max(25, ((0.0068 - spec.dragCoeff) / 0.0034) * 85 + 15)));
  const loopForceScore = Math.round(Math.min(100, Math.max(25, ((spec.downforceCoeff - 0.006) / 0.022) * 85 + 15)));
  const boosterScore = Math.round(Math.min(100, Math.max(25, ((spec.boosterEfficiency - 0.92) / 0.16) * 85 + 15)));
  const cornerGripScore = Math.round(Math.min(100, Math.max(25, ((spec.lateralGrip - 0.75) / 0.72) * 85 + 15)));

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
          className="pointer-events-auto w-full max-w-[1040px] rounded-xl border border-white/15 p-3.5 sm:p-5 text-white shadow-2xl max-h-[44dvh] overflow-y-auto"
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

          <div className="grid grid-cols-1 lg:grid-cols-12 gap-5">
            {/* Column 1: Chassis & Paint */}
            <div className={`lg:col-span-4 space-y-3.5 ${mobileTab === 'style' ? 'block' : 'hidden lg:block'}`}>
              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
                  Chassis Casting
                </div>
                <div className="grid grid-cols-3 gap-1.5">
                  {CHASSIS_OPTIONS.map((opt) => {
                    const active = car.chassis === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => onChange({ ...car, chassis: opt.id })}
                        className={`min-h-[44px] px-2 py-2 rounded-lg border text-left transition-colors cursor-pointer ${
                          active
                            ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                            : 'bg-slate-800 border-slate-700 text-slate-200 hover:bg-slate-700'
                        }`}
                      >
                        <div className="font-display font-bold text-xs leading-tight truncate">
                          {opt.label}
                        </div>
                        <div className={`text-[11px] truncate mt-0.5 ${active ? 'text-orange-100' : 'text-slate-400'}`}>
                          {opt.note}
                        </div>
                      </button>
                    );
                  })}
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
                  Spectraflame Paint
                </div>
                <div className="flex items-center gap-2 flex-wrap">
                  {PAINT_PALETTE.map((sw) => {
                    const active = car.paintHex.toLowerCase() === sw.hex.toLowerCase();
                    return (
                      <button
                        key={sw.id}
                        type="button"
                        aria-label={`Paint ${sw.name}`}
                        title={sw.name}
                        onClick={() => onChange({ ...car, paintHex: sw.hex, accentHex: sw.accent })}
                        className={`w-11 h-11 rounded-lg border-2 transition-transform cursor-pointer ${
                          active ? 'border-white scale-105' : 'border-slate-600 hover:border-slate-300'
                        }`}
                        style={{ backgroundColor: sw.hex }}
                      />
                    );
                  })}
                </div>
              </div>

              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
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
                        className={`w-9 h-9 rounded-lg border-2 transition-transform cursor-pointer ${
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
                    className={`min-h-[36px] px-3 rounded-lg border text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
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

            {/* Column 2: Livery & Wheels */}
            <div className={`lg:col-span-4 space-y-3.5 ${mobileTab === 'wheels' ? 'block' : 'hidden lg:block'}`}>
              <div>
                <div className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
                  Body Livery
                </div>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-1.5">
                  {LIVERY_OPTIONS.map((opt) => {
                    const active = car.livery === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => onChange({ ...car, livery: opt.id })}
                        className={`min-h-[44px] px-2 py-2 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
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
                  Wheel & Axle Set
                </div>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-1.5">
                  {WHEEL_OPTIONS.map((opt) => {
                    const active = car.wheels === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => onChange({ ...car, wheels: opt.id })}
                        className={`min-h-[44px] px-2 py-2 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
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
