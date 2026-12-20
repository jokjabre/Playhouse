import {
  Dices,
  Pipette,
  Shuffle,
  Sliders,
  Sparkles,
  Star,
  Wrench,
} from 'lucide-react';
import { useState } from 'react';
import {
  ACCENT_PALETTE,
  computeCarPhysicsSpec,
  countRandomizedFields,
  normalizeFleetSlot,
  PAINT_PALETTE,
  randomizeFullCar,
  WINDOW_TINT_PALETTE,
} from '../../entities';
import type {
  CarCustomization,
  CarFieldKey,
  CarFieldMode,
  ChassisId,
  CustomFleetSlot,
  FleetPresetId,
  GarageViewOptions,
  SirenKind,
} from '../../types';
import { FieldModeToggle } from './FieldModeToggle';
import {
  type ChassisOption,
  EMERGENCY_CHASSIS_DEFAULTS,
  LIGHTBAR_OPTIONS,
  LIVERY_OPTIONS,
  RACER_CHASSIS_OPTIONS,
  SIREN_OPTIONS,
  SPECIALTY_CHASSIS_OPTIONS,
  WHEEL_OPTIONS,
} from './garageOptions';
import { GarageRosterStrip } from './GarageRosterStrip';
import { GarageTopBar } from './GarageTopBar';

export interface GarageDrawerProps {
  fleetId: FleetPresetId;
  fleetName: string;
  slots: CustomFleetSlot[];
  isBuiltInFleet: boolean;
  selectedSlotIndex: number;
  previewCar: CarCustomization;
  garageView: GarageViewOptions;
  onSelectSlot: (index: number) => void;
  onChangeSlots: (nextSlots: CustomFleetSlot[], nextSelectedIndex?: number) => void;
  onPreviewRoll: () => void;
  onChangeView: (patch: Partial<GarageViewOptions>) => void;
  onTestSiren: () => void;
  onClose: () => void;
}

type GarageEditorTab = 'body' | 'gear' | 'tune';

const SIREN_LABEL_MAP: Record<SirenKind, string> = {
  none: 'Off',
  police: 'Police',
  fire: 'Fire',
  ambulance: 'EMS',
};

function getFieldMode(slot: CustomFleetSlot, field: CarFieldKey): CarFieldMode {
  return slot.fieldModes?.[field] ?? 'fixed';
}

function updateSlotFieldModes(
  slot: CustomFleetSlot,
  updates: Partial<Record<CarFieldKey, CarFieldMode>>,
): CustomFleetSlot['fieldModes'] {
  const next: Record<string, CarFieldMode> = { ...(slot.fieldModes ?? {}) };
  for (const [key, mode] of Object.entries(updates)) {
    if (!mode || mode === 'fixed') {
      delete next[key];
    } else {
      next[key] = mode;
    }
  }
  return Object.keys(next).length > 0 ? (next as CustomFleetSlot['fieldModes']) : undefined;
}

export function GarageDrawer({
  fleetName,
  slots,
  isBuiltInFleet,
  selectedSlotIndex,
  previewCar,
  garageView,
  onSelectSlot,
  onChangeSlots,
  onPreviewRoll,
  onChangeView,
  onTestSiren,
  onClose,
}: GarageDrawerProps) {
  const [activeTab, setActiveTab] = useState<GarageEditorTab>('body');

  const safeIndex = Math.max(0, Math.min(slots.length - 1, selectedSlotIndex));
  const rawSlot = slots[safeIndex];
  const activeSlot = normalizeFleetSlot(rawSlot);
  const randomFieldCount = countRandomizedFields(activeSlot);

  const spec = computeCarPhysicsSpec(previewCar);
  const topSpeedScore = Math.round(
    Math.min(100, Math.max(25, ((0.0068 - spec.dragCoeff) / 0.0034) * 85 + 15)),
  );
  const loopForceScore = Math.round(
    Math.min(100, Math.max(25, ((spec.downforceCoeff - 0.006) / 0.022) * 85 + 15)),
  );
  const boosterScore = Math.round(
    Math.min(100, Math.max(25, ((spec.boosterEfficiency - 0.92) / 0.16) * 85 + 15)),
  );
  const cornerGripScore = Math.round(
    Math.min(100, Math.max(25, ((spec.lateralGrip - 0.75) / 0.72) * 85 + 15)),
  );

  const commitSlotUpdate = (updater: (slot: CustomFleetSlot) => CustomFleetSlot) => {
    const nextSlots = slots.map((item, idx) => (idx === safeIndex ? updater(item) : item));
    onChangeSlots(nextSlots, safeIndex);
  };

  const setFixedValues = (
    patch: Partial<CustomFleetSlot>,
    fieldsToFix: readonly CarFieldKey[],
  ) => {
    commitSlotUpdate((slot) => {
      const modeUpdates: Partial<Record<CarFieldKey, CarFieldMode>> = {};
      for (const field of fieldsToFix) {
        modeUpdates[field] = 'fixed';
      }
      const nextModes = updateSlotFieldModes(slot, modeUpdates);
      return {
        ...slot,
        ...patch,
        fieldModes: nextModes,
      };
    });
  };

  const setFieldMode = (field: CarFieldKey, mode: CarFieldMode) => {
    commitSlotUpdate((slot) => ({
      ...slot,
      fieldModes: updateSlotFieldModes(slot, { [field]: mode }),
    }));
  };

  const handleSelectChassis = (chassisId: ChassisId) => {
    commitSlotUpdate((slot) => {
      const emergencyDefaults = EMERGENCY_CHASSIS_DEFAULTS[chassisId];
      const lightbarMode = getFieldMode(slot, 'lightbar');
      const sirenMode = getFieldMode(slot, 'sirenKind');
      const patch: Partial<CustomFleetSlot> = { chassis: chassisId };
      if (emergencyDefaults) {
        if (lightbarMode === 'fixed' && slot.lightbar === 'none') {
          patch.lightbar = emergencyDefaults.lightbar;
        }
        if (sirenMode === 'fixed' && slot.sirenKind === 'none') {
          patch.sirenKind = emergencyDefaults.sirenKind;
        }
      }
      return {
        ...slot,
        ...patch,
        fieldModes: updateSlotFieldModes(slot, { chassis: 'fixed' }),
      };
    });
  };

  const handleTogglePinDriver = () => {
    const nextPinned = !activeSlot.isDriver;
    const nextSlots = slots.map((slot, idx) => ({
      ...slot,
      isDriver: idx === safeIndex ? nextPinned : false,
    }));
    onChangeSlots(nextSlots, safeIndex);
  };

  const handleAllFixed = () => {
    commitSlotUpdate((slot) => ({
      ...slot,
      fieldModes: undefined,
    }));
  };

  const handleRandomizeValues = () => {
    commitSlotUpdate((slot) => {
      const normalized = normalizeFleetSlot(slot);
      const rolled = randomizeFullCar({
        name: normalized.name ?? previewCar.name,
        chassis: normalized.chassis,
        paintHex: normalized.paintHex,
        accentHex: normalized.accentHex,
        livery: normalized.livery,
        wheels: normalized.wheels,
        windowTintHex: normalized.windowTintHex,
        hasSunroof: normalized.hasSunroof,
        weightBias: normalized.weightBias,
        gripBias: normalized.gripBias,
        downforceBias: normalized.downforceBias,
        lightbar: normalized.lightbar,
        sirenKind: normalized.sirenKind,
      });
      const isFixed = (field: CarFieldKey) => getFieldMode(slot, field) === 'fixed';
      return {
        ...slot,
        chassis: isFixed('chassis') ? rolled.chassis : slot.chassis,
        paintHex: isFixed('paintHex') ? rolled.paintHex : slot.paintHex,
        accentHex: isFixed('accentHex') ? rolled.accentHex : slot.accentHex,
        livery: isFixed('livery') ? rolled.livery : slot.livery,
        wheels: isFixed('wheels') ? rolled.wheels : slot.wheels,
        windowTintHex: isFixed('windowTintHex') ? rolled.windowTintHex : slot.windowTintHex,
        hasSunroof: isFixed('hasSunroof') ? rolled.hasSunroof : slot.hasSunroof,
        weightBias: isFixed('weightBias') ? rolled.weightBias : slot.weightBias,
        gripBias: isFixed('gripBias') ? rolled.gripBias : slot.gripBias,
        downforceBias: isFixed('downforceBias') ? rolled.downforceBias : slot.downforceBias,
        lightbar: isFixed('lightbar') ? (rolled.lightbar ?? 'none') : slot.lightbar,
        sirenKind: isFixed('sirenKind') ? (rolled.sirenKind ?? 'none') : slot.sirenKind,
      };
    });
  };

  const handleAddSlot = (template: CustomFleetSlot) => {
    if (slots.length >= 16) return;
    const nextSlots = [...slots, { ...template, isDriver: false }];
    onChangeSlots(nextSlots, nextSlots.length - 1);
  };

  const handleDuplicateActiveSlot = () => {
    if (slots.length >= 16) return;
    const clone: CustomFleetSlot = {
      ...rawSlot,
      isDriver: false,
      fieldModes: rawSlot.fieldModes ? { ...rawSlot.fieldModes } : undefined,
    };
    const nextSlots = [
      ...slots.slice(0, safeIndex + 1),
      clone,
      ...slots.slice(safeIndex + 1),
    ];
    onChangeSlots(nextSlots, safeIndex + 1);
  };

  const handleDeleteActiveSlot = () => {
    if (slots.length <= 1) return;
    const nextSlots = slots.filter((_, idx) => idx !== safeIndex);
    const nextIdx = Math.min(safeIndex, nextSlots.length - 1);
    onChangeSlots(nextSlots, nextIdx);
  };

  const chassisMode = getFieldMode(activeSlot, 'chassis');
  const paintMode = getFieldMode(activeSlot, 'paintHex');
  const accentMode = getFieldMode(activeSlot, 'accentHex');
  const liveryMode = getFieldMode(activeSlot, 'livery');
  const tintMode = getFieldMode(activeSlot, 'windowTintHex');
  const sunroofMode = getFieldMode(activeSlot, 'hasSunroof');
  const wheelsMode = getFieldMode(activeSlot, 'wheels');
  const lightbarMode = getFieldMode(activeSlot, 'lightbar');
  const sirenMode = getFieldMode(activeSlot, 'sirenKind');
  const weightMode = getFieldMode(activeSlot, 'weightBias');
  const gripMode = getFieldMode(activeSlot, 'gripBias');
  const downforceMode = getFieldMode(activeSlot, 'downforceBias');

  const renderChassisButton = (opt: ChassisOption) => {
    const isFixedActive = chassisMode === 'fixed' && activeSlot.chassis === opt.id;
    const isPreviewMatch = chassisMode !== 'fixed' && previewCar.chassis === opt.id;
    return (
      <button
        key={opt.id}
        type="button"
        onClick={() => handleSelectChassis(opt.id)}
        className={`min-h-[42px] px-2 py-1 rounded-lg border text-left transition-colors cursor-pointer overflow-hidden ${
          isFixedActive
            ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
            : isPreviewMatch
              ? 'bg-amber-500/20 border-amber-400/60 text-amber-100'
              : 'bg-slate-800/85 border-slate-700 text-slate-200 hover:bg-slate-700'
        }`}
      >
        <div className="font-display font-bold text-[11px] leading-tight truncate">{opt.label}</div>
        <div
          className={`text-[10px] leading-tight mt-0.5 truncate ${
            isFixedActive ? 'text-orange-100' : 'text-slate-400'
          }`}
        >
          {opt.note}
        </div>
      </button>
    );
  };

  const hasActiveSiren = (previewCar.sirenKind ?? 'none') !== 'none';

  return (
    <div
      data-testid="garage-showroom"
      className="fixed inset-0 z-20 pointer-events-none safe-area-inset"
    >
      {/* Floating Showroom Controls & Pack Roster Strip */}
      <div className="flex flex-col items-stretch">
        <GarageTopBar
          fleetName={fleetName}
          isBuiltInFleet={isBuiltInFleet}
          garageView={garageView}
          hasActiveSiren={hasActiveSiren}
          randomFieldCount={randomFieldCount}
          onChangeView={onChangeView}
          onTestSiren={onTestSiren}
          onPreviewRoll={onPreviewRoll}
          onClose={onClose}
        />

        <GarageRosterStrip
          slots={slots}
          selectedSlotIndex={safeIndex}
          onSelectSlot={onSelectSlot}
          onAddSlot={handleAddSlot}
          onDuplicateActiveSlot={handleDuplicateActiveSlot}
          onDeleteActiveSlot={handleDeleteActiveSlot}
        />
      </div>

      {/* Editor Panel: Desktop right-docked / Mobile bottom sheet */}
      <aside
        role="region"
        aria-label="Garage Vehicle Editor"
        data-testid="garage-editor-panel"
        className="pointer-events-auto fixed inset-x-2 bottom-2 max-h-[46dvh] md:inset-x-auto md:right-3 md:top-28 md:bottom-3 md:max-h-none md:w-[400px] rounded-2xl border border-white/15 bg-slate-900/92 backdrop-blur-md text-white shadow-2xl flex flex-col overflow-hidden"
      >
        {/* Editor Header: Car Name, Driver Pin, Bulk Actions */}
        <div className="px-3.5 pt-3 pb-2.5 border-b border-white/10 space-y-2 shrink-0">
          <div className="flex items-center gap-2">
            <span className="font-telemetry text-xs font-bold text-[#FF5A0A] shrink-0">
              #{safeIndex + 1}
            </span>
            <input
              type="text"
              data-testid="garage-car-name"
              aria-label="Car name"
              maxLength={32}
              value={activeSlot.name ?? ''}
              placeholder={previewCar.name || 'Car Name'}
              onChange={(e) =>
                commitSlotUpdate((slot) => ({
                  ...slot,
                  name: e.target.value,
                }))
              }
              className="flex-1 min-w-0 rounded-lg bg-slate-950/75 border border-white/15 focus:border-[#FF5A0A] focus:outline-none px-2.5 py-1.5 text-sm font-display font-bold text-white placeholder:text-slate-500"
            />
            <button
              type="button"
              data-testid="garage-pin-driver"
              aria-pressed={Boolean(activeSlot.isDriver)}
              title={
                activeSlot.isDriver
                  ? 'Pinned for manual driving (click to unpin)'
                  : 'Random car driven in manual mode (click to pin this car)'
              }
              onClick={handleTogglePinDriver}
              className={`min-h-[34px] inline-flex items-center gap-1 rounded-lg border px-2.5 py-1 text-xs font-semibold transition-colors cursor-pointer shrink-0 whitespace-nowrap ${
                activeSlot.isDriver
                  ? 'bg-amber-500/25 border-amber-400/60 text-amber-200'
                  : 'bg-slate-800/80 border-white/15 text-slate-300 hover:bg-slate-700'
              }`}
            >
              <Star
                className={`w-3.5 h-3.5 ${
                  activeSlot.isDriver ? 'fill-amber-400 text-amber-400' : 'text-slate-400'
                }`}
              />
              <span>Driver</span>
            </button>
          </div>

          <div className="flex items-center justify-between gap-2 text-[11px]">
            <span className="text-slate-400 truncate">
              {activeSlot.isDriver
                ? 'Pinned for manual driving'
                : 'Random car driven in manual mode'}
            </span>
            <div className="flex items-center gap-1.5 shrink-0">
              <button
                type="button"
                data-testid="garage-all-fixed"
                disabled={randomFieldCount === 0}
                onClick={handleAllFixed}
                className={`rounded-md border px-2 py-0.5 text-[10px] font-semibold transition-colors whitespace-nowrap ${
                  randomFieldCount > 0
                    ? 'bg-slate-800 border-white/15 text-slate-200 hover:bg-slate-700 cursor-pointer'
                    : 'bg-slate-900/60 border-white/5 text-slate-500 cursor-not-allowed'
                }`}
              >
                All Fixed
              </button>
              <button
                type="button"
                data-testid="garage-randomize-values"
                onClick={handleRandomizeValues}
                className="inline-flex items-center gap-1 rounded-md bg-slate-800 hover:bg-slate-700 border border-white/15 px-2 py-0.5 text-[10px] font-semibold text-orange-200 cursor-pointer transition-colors whitespace-nowrap"
              >
                <Shuffle className="w-2.5 h-2.5" />
                <span>Randomize Values</span>
              </button>
            </div>
          </div>
        </div>

        {/* 3 Editor Tabs: Body · Gear · Tune */}
        <div
          role="tablist"
          aria-label="Garage editor tabs"
          className="px-3.5 py-2 border-b border-white/10 grid grid-cols-3 gap-1.5 shrink-0"
        >
          {(
            [
              { id: 'body', label: 'Body', icon: Sparkles },
              { id: 'gear', label: 'Gear', icon: Wrench },
              { id: 'tune', label: 'Tune', icon: Sliders },
            ] as const
          ).map((tab) => {
            const Icon = tab.icon;
            const active = activeTab === tab.id;
            return (
              <button
                key={tab.id}
                type="button"
                role="tab"
                data-testid={`garage-tab-${tab.id}`}
                aria-selected={active}
                onClick={() => setActiveTab(tab.id)}
                className={`min-h-[36px] inline-flex items-center justify-center gap-1.5 rounded-lg border text-xs font-display font-bold tracking-wide transition-colors cursor-pointer ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white shadow-sm'
                    : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700 hover:text-white'
                }`}
              >
                <Icon className="w-3.5 h-3.5" />
                <span>{tab.label}</span>
              </button>
            );
          })}
        </div>

        {/* Scrollable Tab Content */}
        <div className="flex-1 overflow-y-auto px-3.5 py-3 space-y-4">
          {activeTab === 'body' && (
            <>
              {/* Chassis */}
              <section className="space-y-2">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Chassis
                  </span>
                  <FieldModeToggle
                    field="chassis"
                    mode={chassisMode}
                    onChange={(m) => setFieldMode('chassis', m)}
                  />
                </div>
                <div>
                  <div className="text-[10px] font-medium text-slate-400 mb-1">Racers</div>
                  <div className="grid grid-cols-3 gap-1.5">
                    {RACER_CHASSIS_OPTIONS.map(renderChassisButton)}
                  </div>
                  <div className="text-[10px] font-medium text-slate-400 mt-2 mb-1">Specialty</div>
                  <div className="grid grid-cols-3 gap-1.5">
                    {SPECIALTY_CHASSIS_OPTIONS.map(renderChassisButton)}
                  </div>
                </div>
              </section>

              {/* Body Paint */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Body Paint
                  </span>
                  <FieldModeToggle
                    field="paintHex"
                    mode={paintMode}
                    onChange={(m) => setFieldMode('paintHex', m)}
                  />
                </div>
                {paintMode !== 'fixed' && (
                  <div className="flex items-center gap-2 rounded-lg bg-amber-500/10 border border-amber-400/30 px-2.5 py-1 text-[11px] text-amber-200">
                    <span
                      className="w-3.5 h-3.5 rounded-full border border-white/40 shrink-0"
                      style={{ backgroundColor: previewCar.paintHex }}
                    />
                    <span>Any color rolled each race · Preview {previewCar.paintHex}</span>
                  </div>
                )}
                <div className="flex items-center gap-1.5 flex-wrap">
                  {PAINT_PALETTE.map((sw) => {
                    const active =
                      paintMode === 'fixed' &&
                      activeSlot.paintHex.toLowerCase() === sw.hex.toLowerCase();
                    return (
                      <button
                        key={sw.id}
                        type="button"
                        aria-label={`Paint ${sw.name}`}
                        title={sw.name}
                        onClick={() =>
                          setFixedValues({ paintHex: sw.hex }, ['paintHex'])
                        }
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
                      style={{ backgroundColor: previewCar.paintHex }}
                    />
                    <Pipette className="w-3 h-3 text-slate-300 shrink-0" />
                    <span>Custom</span>
                    <input
                      type="color"
                      aria-label="Custom body paint color"
                      value={activeSlot.paintHex}
                      onChange={(e) =>
                        setFixedValues({ paintHex: e.target.value.toUpperCase() }, ['paintHex'])
                      }
                      className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
                    />
                  </label>
                </div>
              </section>

              {/* Accent & Trim */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Accent &amp; Trim
                  </span>
                  <FieldModeToggle
                    field="accentHex"
                    mode={accentMode}
                    onChange={(m) => setFieldMode('accentHex', m)}
                  />
                </div>
                {accentMode !== 'fixed' && (
                  <div className="flex items-center gap-2 rounded-lg bg-amber-500/10 border border-amber-400/30 px-2.5 py-1 text-[11px] text-amber-200">
                    <span
                      className="w-3.5 h-3.5 rounded-full border border-white/40 shrink-0"
                      style={{ backgroundColor: previewCar.accentHex }}
                    />
                    <span>Any accent rolled each race · Preview {previewCar.accentHex}</span>
                  </div>
                )}
                <div className="flex items-center gap-1.5 flex-wrap">
                  {ACCENT_PALETTE.map((sw) => {
                    const active =
                      accentMode === 'fixed' &&
                      activeSlot.accentHex.toLowerCase() === sw.hex.toLowerCase();
                    return (
                      <button
                        key={sw.id}
                        type="button"
                        aria-label={`Accent ${sw.name}`}
                        title={sw.name}
                        onClick={() =>
                          setFixedValues({ accentHex: sw.hex }, ['accentHex'])
                        }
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
                      style={{ backgroundColor: previewCar.accentHex }}
                    />
                    <Pipette className="w-3 h-3 text-slate-300 shrink-0" />
                    <span>Custom</span>
                    <input
                      type="color"
                      aria-label="Custom accent color"
                      value={activeSlot.accentHex}
                      onChange={(e) =>
                        setFixedValues({ accentHex: e.target.value.toUpperCase() }, ['accentHex'])
                      }
                      className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
                    />
                  </label>
                </div>
              </section>

              {/* Body Livery */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Body Livery
                  </span>
                  <FieldModeToggle
                    field="livery"
                    mode={liveryMode}
                    onChange={(m) => setFieldMode('livery', m)}
                  />
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {LIVERY_OPTIONS.map((opt) => {
                    const isFixedActive = liveryMode === 'fixed' && activeSlot.livery === opt.id;
                    const isPreviewMatch = liveryMode !== 'fixed' && previewCar.livery === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => setFixedValues({ livery: opt.id }, ['livery'])}
                        className={`min-h-[34px] px-2.5 py-1 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          isFixedActive
                            ? 'bg-white text-slate-900 border-white'
                            : isPreviewMatch
                              ? 'bg-amber-500/20 text-amber-100 border-amber-400/60'
                              : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </section>

              {/* Window Tint */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Window Tint
                  </span>
                  <FieldModeToggle
                    field="windowTintHex"
                    mode={tintMode}
                    onChange={(m) => setFieldMode('windowTintHex', m)}
                  />
                </div>
                {tintMode !== 'fixed' && (
                  <div className="flex items-center gap-2 rounded-lg bg-amber-500/10 border border-amber-400/30 px-2.5 py-1 text-[11px] text-amber-200">
                    <span
                      className="w-3.5 h-3.5 rounded-full border border-white/40 shrink-0"
                      style={{ backgroundColor: previewCar.windowTintHex }}
                    />
                    <span>Any tint rolled each race · Preview {previewCar.windowTintHex}</span>
                  </div>
                )}
                <div className="flex items-center gap-1.5 flex-wrap">
                  {WINDOW_TINT_PALETTE.map((tint) => {
                    const active =
                      tintMode === 'fixed' &&
                      activeSlot.windowTintHex.toLowerCase() === tint.hex.toLowerCase();
                    return (
                      <button
                        key={tint.id}
                        type="button"
                        aria-label={`Window tint ${tint.name}`}
                        title={tint.name}
                        onClick={() =>
                          setFixedValues({ windowTintHex: tint.hex }, ['windowTintHex'])
                        }
                        className={`w-7 h-7 rounded-lg border-2 transition-transform cursor-pointer ${
                          active ? 'border-white scale-105' : 'border-slate-600 hover:border-slate-300'
                        }`}
                        style={{ backgroundColor: tint.hex }}
                      />
                    );
                  })}
                  <label
                    title="Pick any custom window tint color"
                    className="relative h-7 px-2 rounded-lg border border-slate-600 hover:border-white bg-slate-800 hover:bg-slate-700 text-slate-200 cursor-pointer inline-flex items-center gap-1.5 text-[11px] font-semibold"
                  >
                    <span
                      className="w-3 h-3 rounded-sm border border-white/40 shrink-0"
                      style={{ backgroundColor: previewCar.windowTintHex }}
                    />
                    <Pipette className="w-3 h-3 text-slate-300 shrink-0" />
                    <span>Custom</span>
                    <input
                      type="color"
                      aria-label="Custom window tint color"
                      value={activeSlot.windowTintHex}
                      onChange={(e) =>
                        setFixedValues({ windowTintHex: e.target.value.toUpperCase() }, [
                          'windowTintHex',
                        ])
                      }
                      className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
                    />
                  </label>
                </div>
              </section>

              {/* Sunroof */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Sunroof
                  </span>
                  <FieldModeToggle
                    field="hasSunroof"
                    mode={sunroofMode}
                    onChange={(m) => setFieldMode('hasSunroof', m)}
                  />
                </div>
                <div className="grid grid-cols-2 gap-1.5">
                  {[
                    { value: false, label: 'Solid Roof' },
                    { value: true, label: 'Sunroof' },
                  ].map((opt) => {
                    const isFixedActive =
                      sunroofMode === 'fixed' && activeSlot.hasSunroof === opt.value;
                    const isPreviewMatch =
                      sunroofMode !== 'fixed' && previewCar.hasSunroof === opt.value;
                    return (
                      <button
                        key={String(opt.value)}
                        type="button"
                        onClick={() => setFixedValues({ hasSunroof: opt.value }, ['hasSunroof'])}
                        className={`min-h-[34px] rounded-lg border text-xs font-semibold transition-colors cursor-pointer ${
                          isFixedActive
                            ? 'bg-white text-slate-900 border-white'
                            : isPreviewMatch
                              ? 'bg-amber-500/20 text-amber-100 border-amber-400/60'
                              : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </section>
            </>
          )}

          {activeTab === 'gear' && (
            <>
              {/* Wheel & Axle Set */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Wheel &amp; Axle Set
                  </span>
                  <FieldModeToggle
                    field="wheels"
                    mode={wheelsMode}
                    onChange={(m) => setFieldMode('wheels', m)}
                  />
                </div>
                <div className="grid grid-cols-2 gap-1.5">
                  {WHEEL_OPTIONS.map((opt) => {
                    const isFixedActive = wheelsMode === 'fixed' && activeSlot.wheels === opt.id;
                    const isPreviewMatch = wheelsMode !== 'fixed' && previewCar.wheels === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => setFixedValues({ wheels: opt.id }, ['wheels'])}
                        className={`min-h-[38px] px-2.5 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          isFixedActive
                            ? 'bg-white text-slate-900 border-white'
                            : isPreviewMatch
                              ? 'bg-amber-500/20 text-amber-100 border-amber-400/60'
                              : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </section>

              {/* Roof Lightbar */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Roof Lightbar
                  </span>
                  <FieldModeToggle
                    field="lightbar"
                    mode={lightbarMode}
                    onChange={(m) => setFieldMode('lightbar', m)}
                  />
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {LIGHTBAR_OPTIONS.map((opt) => {
                    const isFixedActive =
                      lightbarMode === 'fixed' && activeSlot.lightbar === opt.id;
                    const isPreviewMatch =
                      lightbarMode !== 'fixed' && (previewCar.lightbar ?? 'none') === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        aria-pressed={isFixedActive}
                        onClick={() => setFixedValues({ lightbar: opt.id }, ['lightbar'])}
                        className={`min-h-[36px] px-2.5 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          isFixedActive
                            ? 'bg-white text-slate-900 border-white'
                            : isPreviewMatch
                              ? 'bg-amber-500/20 text-amber-100 border-amber-400/60'
                              : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </section>

              {/* Siren Tone */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                    Siren Tone
                  </span>
                  <FieldModeToggle
                    field="sirenKind"
                    mode={sirenMode}
                    onChange={(m) => setFieldMode('sirenKind', m)}
                  />
                </div>
                {sirenMode === 'match-lightbar' && (
                  <div className="flex items-center gap-1.5 rounded-lg bg-amber-500/10 border border-amber-400/30 px-2.5 py-1 text-[11px] text-amber-200">
                    <Dices className="w-3.5 h-3.5 shrink-0" />
                    <span>
                      Auto-matches rolled lightbar · Preview:{' '}
                      {SIREN_LABEL_MAP[previewCar.sirenKind ?? 'none']}
                    </span>
                  </div>
                )}
                <div className="grid grid-cols-4 gap-1.5">
                  {SIREN_OPTIONS.map((opt) => {
                    const isFixedActive = sirenMode === 'fixed' && activeSlot.sirenKind === opt.id;
                    const isPreviewMatch =
                      sirenMode !== 'fixed' && (previewCar.sirenKind ?? 'none') === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        aria-pressed={isFixedActive}
                        onClick={() => setFixedValues({ sirenKind: opt.id }, ['sirenKind'])}
                        className={`min-h-[36px] px-2 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
                          isFixedActive
                            ? 'bg-white text-slate-900 border-white'
                            : isPreviewMatch
                              ? 'bg-amber-500/20 text-amber-100 border-amber-400/60'
                              : 'bg-slate-800 text-slate-200 border-slate-700 hover:bg-slate-700'
                        }`}
                      >
                        {opt.label}
                      </button>
                    );
                  })}
                </div>
              </section>
            </>
          )}

          {activeTab === 'tune' && (
            <>
              {/* Die-Cast Mass */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-xs font-medium text-slate-200">Die-Cast Mass</span>
                  <FieldModeToggle
                    field="weightBias"
                    mode={weightMode}
                    onChange={(m) => setFieldMode('weightBias', m)}
                  />
                </div>
                <div className="flex justify-between text-[11px] text-slate-400">
                  <span>{weightMode !== 'fixed' ? 'Rolled each race' : 'Fixed mass'}</span>
                  <span className="font-telemetry text-slate-200">
                    {Math.round(spec.mass * 42)} g
                  </span>
                </div>
                <input
                  type="range"
                  aria-label="Die-Cast Mass"
                  min={0}
                  max={1}
                  step={0.05}
                  value={weightMode === 'fixed' ? activeSlot.weightBias : previewCar.weightBias}
                  onChange={(e) =>
                    setFixedValues({ weightBias: Number(e.target.value) }, ['weightBias'])
                  }
                  className="sim-slider w-full"
                />
              </section>

              {/* Axle Bearing vs Grip */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-xs font-medium text-slate-200">Axle Bearing vs Grip</span>
                  <FieldModeToggle
                    field="gripBias"
                    mode={gripMode}
                    onChange={(m) => setFieldMode('gripBias', m)}
                  />
                </div>
                <div className="flex justify-between text-[11px] text-slate-400">
                  <span>{gripMode !== 'fixed' ? 'Rolled each race' : 'Fixed bearing bias'}</span>
                  <span className="font-telemetry text-slate-200">
                    {previewCar.gripBias < 0.4
                      ? 'Low Drag'
                      : previewCar.gripBias > 0.6
                        ? 'High Grip'
                        : 'Balanced'}
                  </span>
                </div>
                <input
                  type="range"
                  aria-label="Axle Bearing vs Grip"
                  min={0}
                  max={1}
                  step={0.05}
                  value={gripMode === 'fixed' ? activeSlot.gripBias : previewCar.gripBias}
                  onChange={(e) =>
                    setFixedValues({ gripBias: Number(e.target.value) }, ['gripBias'])
                  }
                  className="sim-slider w-full"
                />
              </section>

              {/* Aero Downforce */}
              <section className="space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-xs font-medium text-slate-200">Aero Downforce</span>
                  <FieldModeToggle
                    field="downforceBias"
                    mode={downforceMode}
                    onChange={(m) => setFieldMode('downforceBias', m)}
                  />
                </div>
                <div className="flex justify-between text-[11px] text-slate-400">
                  <span>{downforceMode !== 'fixed' ? 'Rolled each race' : 'Fixed downforce'}</span>
                  <span className="font-telemetry text-slate-200">
                    {Math.round(previewCar.downforceBias * 100)}%
                  </span>
                </div>
                <input
                  type="range"
                  aria-label="Aero Downforce"
                  min={0}
                  max={1}
                  step={0.05}
                  value={
                    downforceMode === 'fixed' ? activeSlot.downforceBias : previewCar.downforceBias
                  }
                  onChange={(e) =>
                    setFixedValues({ downforceBias: Number(e.target.value) }, ['downforceBias'])
                  }
                  className="sim-slider w-full"
                />
              </section>

              {/* Live 4-bar Physics Spec Readout */}
              <div className="grid grid-cols-2 gap-3 pt-3 border-t border-white/10">
                {[
                  { label: 'Speed', val: topSpeedScore },
                  { label: 'Loop G', val: loopForceScore },
                  { label: 'Boost', val: boosterScore },
                  { label: 'Grip', val: cornerGripScore },
                ].map((m) => (
                  <div key={m.label}>
                    <div className="flex justify-between text-[11px] text-slate-400 mb-1">
                      <span>{m.label}</span>
                      <span className="font-telemetry text-white">{m.val}</span>
                    </div>
                    <div className="h-1.5 w-full bg-slate-800 rounded-sm overflow-hidden">
                      <div
                        className="h-full bg-[#FF5A0A] transition-all duration-150"
                        style={{ width: `${m.val}%` }}
                      />
                    </div>
                  </div>
                ))}
              </div>
            </>
          )}
        </div>
      </aside>
    </div>
  );
}
