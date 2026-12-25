import {
  Dices,
  Pipette,
  Shuffle,
  Siren,
  Sparkles,
  Star,
  Wrench,
} from 'lucide-react';
import { useState } from 'react';
import {
  ACCENT_PALETTE,
  normalizeFleetSlot,
  PAINT_PALETTE,
  randomizeFullCar,
  resolveEmergencyGear,
} from '../../entities';
import type {
  CarCustomization,
  ChassisId,
  CustomFleetSlot,
  EmergencyGearId,
  FleetPresetId,
  GarageViewOptions,
  SlotMode,
} from '../../types';
import {
  type ChassisOption,
  EMERGENCY_GEAR_OPTIONS,
  getDefaultEmergencyGearForChassis,
  LIVERY_OPTIONS,
  RACER_CHASSIS_OPTIONS,
  SLOT_MODE_OPTIONS,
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
  onCancel: () => void;
}

type GarageEditorTab = 'body' | 'gear';

const SLOT_MODE_HINTS: Record<SlotMode, string> = {
  fixed: 'Exact vehicle used every race.',
  'random-paint': 'Keeps this chassis & gear, rolls fresh paint each race.',
  'random-car': 'Rolls any vehicle from the catalog each race.',
  'random-racer': 'Rolls a fresh racing car each race.',
  'random-emergency': 'Rolls a police, fire, or rescue vehicle each race.',
};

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
  onCancel,
}: GarageDrawerProps) {
  const [activeTab, setActiveTab] = useState<GarageEditorTab>('body');

  const safeIndex = Math.max(0, Math.min(slots.length - 1, selectedSlotIndex));
  const rawSlot = slots[safeIndex];
  const activeSlot = normalizeFleetSlot(rawSlot);
  const slotMode: SlotMode = activeSlot.slotMode;
  const isRandomizedSlot = slotMode !== 'fixed';

  const commitSlotUpdate = (updater: (slot: CustomFleetSlot) => CustomFleetSlot) => {
    const nextSlots = slots.map((item, idx) => (idx === safeIndex ? updater(item) : item));
    onChangeSlots(nextSlots, safeIndex);
  };

  const handleSelectChassis = (chassisId: ChassisId) => {
    commitSlotUpdate((slot) => {
      const defaultGear = getDefaultEmergencyGearForChassis(chassisId);
      const nextGear: EmergencyGearId =
        defaultGear !== 'none' && slot.emergencyGear === 'none' ? defaultGear : slot.emergencyGear;
      return {
        ...slot,
        chassis: chassisId,
        emergencyGear: nextGear,
        slotMode: slot.slotMode === 'random-paint' ? 'random-paint' : 'fixed',
      };
    });
  };

  const handleSetSlotMode = (nextMode: SlotMode) => {
    commitSlotUpdate((slot) => ({
      ...slot,
      slotMode: nextMode,
    }));
  };

  const handleTogglePinDriver = () => {
    const nextPinned = !activeSlot.isDriver;
    const nextSlots = slots.map((slot, idx) => ({
      ...slot,
      isDriver: idx === safeIndex ? nextPinned : false,
    }));
    onChangeSlots(nextSlots, safeIndex);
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
        emergencyGear: normalized.emergencyGear,
      });
      return {
        ...slot,
        chassis: rolled.chassis,
        paintHex: rolled.paintHex,
        accentHex: rolled.accentHex,
        livery: rolled.livery,
        wheels: rolled.wheels,
        emergencyGear: rolled.emergencyGear,
        slotMode: 'fixed',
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

  const renderChassisButton = (opt: ChassisOption) => {
    const isChassisRandomized =
      slotMode === 'random-car' || slotMode === 'random-racer' || slotMode === 'random-emergency';
    const isFixedActive = !isChassisRandomized && activeSlot.chassis === opt.id;
    const isPreviewMatch = isChassisRandomized && previewCar.chassis === opt.id;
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

  const previewGear = resolveEmergencyGear(previewCar.emergencyGear);
  const hasActiveSiren = previewGear.sirenKind !== 'none';

  return (
    <div
      data-testid="garage-showroom"
      className="fixed inset-0 z-20 pointer-events-none safe-area-inset"
    >
      <div className="flex flex-col items-stretch">
        <GarageTopBar
          fleetName={fleetName}
          isBuiltInFleet={isBuiltInFleet}
          garageView={garageView}
          hasActiveSiren={hasActiveSiren}
          isRandomizedSlot={isRandomizedSlot}
          onChangeView={onChangeView}
          onTestSiren={onTestSiren}
          onPreviewRoll={onPreviewRoll}
          onClose={onClose}
          onCancel={onCancel}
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
        className="pointer-events-auto fixed inset-x-2 bottom-2 max-h-[46dvh] md:inset-x-auto md:right-3 md:top-28 md:bottom-3 md:max-h-none md:w-[390px] rounded-2xl border border-white/15 bg-slate-900/92 backdrop-blur-md text-white shadow-2xl flex flex-col overflow-hidden"
      >
        {/* Editor Header: Car Name, Driver Pin, Slot Mode */}
        <div className="px-3.5 pt-3 pb-2.5 border-b border-white/10 space-y-2.5 shrink-0">
          <div className="flex items-center gap-2">
            <span className="font-telemetry text-xs font-bold text-[#FF5A0A] shrink-0">
              #{safeIndex + 1}
            </span>
            <input
              id="garage-car-name"
              name="carName"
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
                  : 'Pin this car for manual driving'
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

          {/* Single Slot Mode Selector + Quick Roll */}
          <div className="space-y-1.5">
            <div className="flex items-center justify-between gap-2 text-[11px]">
              <span className="font-semibold uppercase tracking-wider text-slate-400 inline-flex items-center gap-1">
                <Dices className="w-3 h-3 text-amber-300" />
                <span>Slot Mode</span>
              </span>
              <button
                type="button"
                data-testid="garage-randomize-values"
                onClick={handleRandomizeValues}
                className="inline-flex items-center gap-1 rounded-md bg-slate-800 hover:bg-slate-700 border border-white/15 px-2 py-0.5 text-[10px] font-semibold text-orange-200 cursor-pointer transition-colors whitespace-nowrap"
              >
                <Shuffle className="w-2.5 h-2.5" />
                <span>Randomize Car</span>
              </button>
            </div>
            <div className="flex flex-wrap gap-1" role="group" aria-label="Slot randomization mode">
              {SLOT_MODE_OPTIONS.map((opt) => {
                const active = slotMode === opt.id;
                return (
                  <button
                    key={opt.id}
                    type="button"
                    data-testid={`garage-slot-mode-${opt.id}`}
                    aria-pressed={active}
                    onClick={() => handleSetSlotMode(opt.id)}
                    className={`min-h-[30px] px-2 rounded-lg border text-[11px] font-display font-bold transition-colors cursor-pointer whitespace-nowrap ${
                      active
                        ? opt.id === 'fixed'
                          ? 'bg-white text-slate-950 border-white'
                          : 'bg-amber-500/25 border-amber-400 text-amber-100'
                        : 'bg-slate-800/80 border-white/10 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    {opt.label}
                  </button>
                );
              })}
            </div>
            <p className="text-[11px] text-slate-400 leading-tight">{SLOT_MODE_HINTS[slotMode]}</p>
          </div>
        </div>

        {/* 2 Editor Tabs: Body · Gear (Tune tab removed — physics is chassis-driven) */}
        <div
          role="tablist"
          aria-label="Garage editor tabs"
          className="px-3.5 py-2 border-b border-white/10 grid grid-cols-2 gap-1.5 shrink-0"
        >
          {(
            [
              { id: 'body', label: 'Body & Paint', icon: Sparkles },
              { id: 'gear', label: 'Wheels & Emergency', icon: Wrench },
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
              <section className="space-y-2">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                  Chassis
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

              <section className="space-y-1.5">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                  Body Paint
                </div>
                <div className="flex items-center gap-1.5 flex-wrap">
                  {PAINT_PALETTE.map((sw) => {
                    const active =
                      slotMode === 'fixed' &&
                      activeSlot.paintHex.toLowerCase() === sw.hex.toLowerCase();
                    return (
                      <button
                        key={sw.id}
                        type="button"
                        aria-label={`Paint ${sw.name}`}
                        title={sw.name}
                        onClick={() =>
                          commitSlotUpdate((slot) => ({
                            ...slot,
                            paintHex: sw.hex,
                            slotMode: 'fixed',
                          }))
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
                      id="garage-body-paint-custom"
                      name="bodyPaintCustom"
                      type="color"
                      aria-label="Custom body paint color"
                      value={activeSlot.paintHex}
                      onChange={(e) =>
                        commitSlotUpdate((slot) => ({
                          ...slot,
                          paintHex: e.target.value.toUpperCase(),
                          slotMode: 'fixed',
                        }))
                      }
                      className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
                    />
                  </label>
                </div>
              </section>

              <section className="space-y-1.5">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                  Accent &amp; Trim
                </div>
                <div className="flex items-center gap-1.5 flex-wrap">
                  {ACCENT_PALETTE.map((sw) => {
                    const active =
                      slotMode === 'fixed' &&
                      activeSlot.accentHex.toLowerCase() === sw.hex.toLowerCase();
                    return (
                      <button
                        key={sw.id}
                        type="button"
                        aria-label={`Accent ${sw.name}`}
                        title={sw.name}
                        onClick={() =>
                          commitSlotUpdate((slot) => ({
                            ...slot,
                            accentHex: sw.hex,
                            slotMode: 'fixed',
                          }))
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
                      id="garage-accent-color-custom"
                      name="accentColorCustom"
                      type="color"
                      aria-label="Custom accent color"
                      value={activeSlot.accentHex}
                      onChange={(e) =>
                        commitSlotUpdate((slot) => ({
                          ...slot,
                          accentHex: e.target.value.toUpperCase(),
                          slotMode: 'fixed',
                        }))
                      }
                      className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
                    />
                  </label>
                </div>
              </section>

              <section className="space-y-1.5">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                  Body Livery
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {LIVERY_OPTIONS.map((opt) => {
                    const isFixedActive = slotMode === 'fixed' && activeSlot.livery === opt.id;
                    const isPreviewMatch = slotMode !== 'fixed' && previewCar.livery === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() =>
                          commitSlotUpdate((slot) => ({
                            ...slot,
                            livery: opt.id,
                            slotMode: 'fixed',
                          }))
                        }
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
            </>
          )}

          {activeTab === 'gear' && (
            <>
              <section className="space-y-1.5">
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                  Cosmetic Wheels
                </div>
                <div className="grid grid-cols-2 gap-1.5">
                  {WHEEL_OPTIONS.map((opt) => {
                    const isFixedActive = slotMode === 'fixed' && activeSlot.wheels === opt.id;
                    const isPreviewMatch = slotMode !== 'fixed' && previewCar.wheels === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() =>
                          commitSlotUpdate((slot) => ({
                            ...slot,
                            wheels: opt.id,
                            slotMode: 'fixed',
                          }))
                        }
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

              <section className="space-y-2">
                <div className="flex items-center gap-1.5 text-[11px] font-semibold uppercase tracking-wider text-slate-300">
                  <Siren className="w-3.5 h-3.5 text-rose-400" />
                  <span>Emergency Gear (Lights &amp; Siren)</span>
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {EMERGENCY_GEAR_OPTIONS.map((opt) => {
                    const isFixedActive =
                      slotMode === 'fixed' && activeSlot.emergencyGear === opt.id;
                    const isPreviewMatch =
                      slotMode !== 'fixed' && previewCar.emergencyGear === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        data-testid={`garage-emergency-gear-${opt.id}`}
                        aria-pressed={isFixedActive}
                        onClick={() =>
                          commitSlotUpdate((slot) => ({
                            ...slot,
                            emergencyGear: opt.id,
                            slotMode: 'fixed',
                          }))
                        }
                        className={`min-h-[38px] px-3 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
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
                <p className="text-[11px] text-slate-400 leading-snug">
                  Pairs the roof lightbar and matching siren automatically.
                </p>
              </section>
            </>
          )}
        </div>
      </aside>
    </div>
  );
}
