import {
  Bot,
  Check,
  Dices,
  Pipette,
  Siren,
  Sparkles,
  Star,
  Wrench,
} from 'lucide-react';
import { useState } from 'react';
import {
  ACCENT_PALETTE,
  AI_ROLE_OPTIONS,
  normalizeFleetSlot,
  PAINT_PALETTE,
  resolveEmergencyGear,
  resolveFleetSlot,
  rollConcreteCarLook,
} from '../../entities';
import type {
  AiRoleId,
  CarCustomization,
  ChassisId,
  CustomFleetSlot,
  EmergencyGearId,
  FleetPresetId,
  GarageTransitionDir,
  GarageViewOptions,
  LiveryId,
  WheelId,
} from '../../types';
import { GarageNavOverlay } from './GarageNavOverlay';
import {
  type ChassisOption,
  EMERGENCY_GEAR_OPTIONS,
  getChassisLabel,
  getDefaultEmergencyGearForChassis,
  LIVERY_OPTIONS,
  RACER_CHASSIS_OPTIONS,
  SPECIALTY_CHASSIS_OPTIONS,
  WHEEL_OPTIONS,
} from './garageOptions';
import { GarageRosterStrip } from './GarageRosterStrip';
import { GarageTopBar } from './GarageTopBar';

export interface GarageDrawerProps {
  /** Current pack name shown in the top bar. */
  packName?: string;
  /** Called as the user edits the pack name in the top bar. */
  onPackNameChange?: (name: string) => void;
  /** True when the active pack has unsaved changes. */
  isDirty?: boolean;
  /** True when editing an unsaved draft pack. */
  isDraft?: boolean;
  slots: CustomFleetSlot[];
  selectedSlotIndex: number;
  garageView: GarageViewOptions;
  onSelectSlot: (index: number, dir?: GarageTransitionDir) => void;
  onChangeSlots: (nextSlots: CustomFleetSlot[], nextSelectedIndex?: number) => void;
  onChangeView: (patch: Partial<GarageViewOptions>) => void;
  onTestSiren: () => void;
  /** Apply active roster and return to racing (falls back to `onClose`). */
  onDone?: () => void;
  /** Discard draft changes and exit Garage. */
  onCancel: () => void;
  /** Save changes to the active pack (or persist the current draft). */
  onSave?: () => void;
  /** Save the current roster as a new named custom pack. */
  onSaveAs?: () => void;
  /** Share or publish the active pack. */
  onShare?: () => void;

  /** @deprecated Legacy fallback for `packName` before T-14 wires pack props. */
  fleetName?: string;
  /** @deprecated Legacy fallback for `isDraft` before T-14 wires pack props. */
  isBuiltInFleet?: boolean;
  /** @deprecated Legacy alias for `onDone` before T-14 wires pack props. */
  onClose?: () => void;
  /** @deprecated Legacy unused prop before T-14 removes it from App.tsx. */
  fleetId?: FleetPresetId;
  /** @deprecated Legacy unused prop before T-14 removes it from App.tsx. */
  previewCar?: CarCustomization;
  /** @deprecated Legacy unused prop before T-14 removes it from App.tsx. */
  onPreviewRoll?: () => void;
}

type GarageEditorTab = 'body' | 'gear' | 'role';

const MAX_PACK_SLOTS = 16;

const EDITOR_TABS: readonly {
  id: GarageEditorTab;
  label: string;
  icon: typeof Sparkles;
}[] = [
  { id: 'body', label: 'Body & Paint', icon: Sparkles },
  { id: 'gear', label: 'Wheels & Gear', icon: Wrench },
  { id: 'role', label: 'Role', icon: Bot },
];

interface EditorHeaderProps {
  slotIndex: number;
  carName: string;
  placeholderName: string;
  isDriver: boolean;
  onChangeName: (name: string) => void;
  onToggleDriver: () => void;
  onRollLook: () => void;
}

function EditorHeader({
  slotIndex,
  carName,
  placeholderName,
  isDriver,
  onChangeName,
  onToggleDriver,
  onRollLook,
}: EditorHeaderProps) {
  return (
    <div className="px-3.5 pt-3 pb-2.5 border-b border-white/10 space-y-2 shrink-0">
      <div className="flex items-center gap-2">
        <span
          data-testid="garage-slot-number"
          className="font-telemetry text-xs font-bold text-[#FF5A0A] shrink-0"
        >
          #{slotIndex + 1}
        </span>
        <input
          id="garage-car-name"
          name="carName"
          type="text"
          data-testid="garage-car-name"
          aria-label="Car name"
          maxLength={32}
          value={carName}
          placeholder={placeholderName}
          onChange={(e) => onChangeName(e.target.value)}
          className="flex-1 min-w-0 rounded-lg bg-slate-950/75 border border-white/15 focus:border-[#FF5A0A] focus:outline-none px-2.5 py-1.5 text-sm font-display font-bold text-white placeholder:text-slate-500"
        />
        <button
          type="button"
          data-testid="garage-pin-driver"
          aria-pressed={isDriver}
          title={
            isDriver
              ? 'Pinned for manual driving (click to unpin)'
              : 'Pin this car for manual driving'
          }
          onClick={onToggleDriver}
          className={`min-h-[34px] inline-flex items-center gap-1 rounded-lg border px-2.5 py-1 text-xs font-semibold transition-colors cursor-pointer shrink-0 whitespace-nowrap ${
            isDriver
              ? 'bg-amber-500/25 border-amber-400/60 text-amber-200'
              : 'bg-slate-800/80 border-white/15 text-slate-300 hover:bg-slate-700'
          }`}
        >
          <Star
            className={`w-3.5 h-3.5 ${
              isDriver ? 'fill-amber-400 text-amber-400' : 'text-slate-400'
            }`}
          />
          <span>Driver</span>
        </button>
      </div>

      <div className="flex items-center justify-between gap-2">
        <span className="text-[11px] text-slate-400 truncate">
          Concrete look saved directly to this car
        </span>
        <button
          type="button"
          data-testid="garage-roll-look"
          onClick={onRollLook}
          className="min-h-[30px] inline-flex items-center gap-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-white/15 hover:border-[#FF5A0A]/60 px-2.5 py-1 text-xs font-display font-bold text-orange-200 hover:text-white cursor-pointer transition-colors whitespace-nowrap shrink-0"
        >
          <Dices className="w-3.5 h-3.5 text-[#FF5A0A]" />
          <span>Roll Look</span>
        </button>
      </div>
    </div>
  );
}

interface ColorSwatchSectionProps {
  title: string;
  palette: readonly { id: string; name: string; hex: string }[];
  selectedHex: string;
  swatchPrefix: string;
  customInputId: string;
  customInputName: string;
  customAriaLabel: string;
  customTitle: string;
  onSelectHex: (hex: string) => void;
}

function ColorSwatchSection({
  title,
  palette,
  selectedHex,
  swatchPrefix,
  customInputId,
  customInputName,
  customAriaLabel,
  customTitle,
  onSelectHex,
}: ColorSwatchSectionProps) {
  return (
    <section className="space-y-1.5">
      <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
        {title}
      </div>
      <div className="flex items-center gap-1.5 flex-wrap">
        {palette.map((sw) => {
          const active = selectedHex.toLowerCase() === sw.hex.toLowerCase();
          return (
            <button
              key={sw.id}
              type="button"
              aria-label={`${swatchPrefix} ${sw.name}`}
              aria-pressed={active}
              title={sw.name}
              onClick={() => onSelectHex(sw.hex)}
              className={`w-7 h-7 rounded-lg border-2 transition-transform cursor-pointer ${
                active ? 'border-white scale-105' : 'border-slate-600 hover:border-slate-300'
              }`}
              style={{ backgroundColor: sw.hex }}
            />
          );
        })}
        <label
          title={customTitle}
          className="relative h-7 px-2 rounded-lg border border-slate-600 hover:border-white bg-slate-800 hover:bg-slate-700 text-slate-200 cursor-pointer inline-flex items-center gap-1.5 text-[11px] font-semibold"
        >
          <span
            className="w-3 h-3 rounded-sm border border-white/40 shrink-0"
            style={{ backgroundColor: selectedHex }}
          />
          <Pipette className="w-3 h-3 text-slate-300 shrink-0" />
          <span>Custom</span>
          <input
            id={customInputId}
            name={customInputName}
            type="color"
            aria-label={customAriaLabel}
            value={selectedHex}
            onChange={(e) => onSelectHex(e.target.value.toUpperCase())}
            className="absolute inset-0 opacity-0 w-full h-full cursor-pointer"
          />
        </label>
      </div>
    </section>
  );
}

interface BodyPaintTabProps {
  chassis: ChassisId;
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
  onSelectChassis: (chassisId: ChassisId) => void;
  onSelectPaint: (hex: string) => void;
  onSelectAccent: (hex: string) => void;
  onSelectLivery: (liveryId: LiveryId) => void;
}

function BodyPaintTab({
  chassis,
  paintHex,
  accentHex,
  livery,
  onSelectChassis,
  onSelectPaint,
  onSelectAccent,
  onSelectLivery,
}: BodyPaintTabProps) {
  const renderChassisButton = (opt: ChassisOption) => {
    const active = chassis === opt.id;
    return (
      <button
        key={opt.id}
        type="button"
        aria-pressed={active}
        onClick={() => onSelectChassis(opt.id)}
        className={`min-h-[42px] px-2 py-1 rounded-lg border text-left transition-colors cursor-pointer overflow-hidden ${
          active
            ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
            : 'bg-slate-800/85 border-slate-700 text-slate-200 hover:bg-slate-700'
        }`}
      >
        <div className="font-display font-bold text-[11px] leading-tight truncate">{opt.label}</div>
        <div
          className={`text-[10px] leading-tight mt-0.5 truncate ${
            active ? 'text-orange-100' : 'text-slate-400'
          }`}
        >
          {opt.note}
        </div>
      </button>
    );
  };

  return (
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

      <ColorSwatchSection
        title="Body Paint"
        palette={PAINT_PALETTE}
        selectedHex={paintHex}
        swatchPrefix="Paint"
        customInputId="garage-body-paint-custom"
        customInputName="bodyPaintCustom"
        customAriaLabel="Custom body paint color"
        customTitle="Pick any custom body paint color"
        onSelectHex={onSelectPaint}
      />

      <ColorSwatchSection
        title="Accent & Trim"
        palette={ACCENT_PALETTE}
        selectedHex={accentHex}
        swatchPrefix="Accent"
        customInputId="garage-accent-color-custom"
        customInputName="accentColorCustom"
        customAriaLabel="Custom accent color"
        customTitle="Pick any custom accent color"
        onSelectHex={onSelectAccent}
      />

      <section className="space-y-1.5">
        <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
          Body Livery
        </div>
        <div className="flex flex-wrap gap-1.5">
          {LIVERY_OPTIONS.map((opt) => {
            const active = livery === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                aria-pressed={active}
                onClick={() => onSelectLivery(opt.id)}
                className={`min-h-[34px] px-2.5 py-1 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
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
      </section>
    </>
  );
}

interface WheelsGearTabProps {
  wheels: WheelId;
  emergencyGear: EmergencyGearId;
  onSelectWheels: (wheelsId: WheelId) => void;
  onSelectEmergencyGear: (gearId: EmergencyGearId) => void;
}

function WheelsGearTab({
  wheels,
  emergencyGear,
  onSelectWheels,
  onSelectEmergencyGear,
}: WheelsGearTabProps) {
  return (
    <>
      <section className="space-y-1.5">
        <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
          Cosmetic Wheels
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {WHEEL_OPTIONS.map((opt) => {
            const active = wheels === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                aria-pressed={active}
                onClick={() => onSelectWheels(opt.id)}
                className={`min-h-[38px] px-2.5 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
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
      </section>

      <section className="space-y-2">
        <div className="flex items-center gap-1.5 text-[11px] font-semibold uppercase tracking-wider text-slate-300">
          <Siren className="w-3.5 h-3.5 text-rose-400" />
          <span>Emergency Gear (Lights &amp; Siren)</span>
        </div>
        <div className="flex flex-wrap gap-1.5">
          {EMERGENCY_GEAR_OPTIONS.map((opt) => {
            const active = emergencyGear === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                data-testid={`garage-emergency-gear-${opt.id}`}
                aria-pressed={active}
                onClick={() => onSelectEmergencyGear(opt.id)}
                className={`min-h-[38px] px-3 py-1.5 rounded-lg text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap ${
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
        <p className="text-[11px] text-slate-400 leading-snug">
          Pairs the roof lightbar and matching siren automatically.
        </p>
      </section>
    </>
  );
}

interface RoleTabProps {
  selectedRole: AiRoleId;
  onSelectRole: (roleId: AiRoleId) => void;
}

function RoleTab({ selectedRole, onSelectRole }: RoleTabProps) {
  return (
    <section className="space-y-2">
      <div className="space-y-0.5">
        <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
          Preferred AI Role
        </div>
        <p className="text-[11px] text-slate-400 leading-snug">
          Choose how this car drives when controlled by AI, or leave on Auto to follow event rules.
        </p>
      </div>

      <div
        role="radiogroup"
        aria-label="Preferred AI role"
        className="grid grid-cols-1 gap-1.5"
      >
        {AI_ROLE_OPTIONS.map((role) => {
          const selected = selectedRole === role.id;
          return (
            <button
              key={role.id}
              type="button"
              role="radio"
              aria-checked={selected}
              data-testid={`garage-role-${role.id}`}
              onClick={() => onSelectRole(role.id)}
              className={`w-full rounded-xl border px-3 py-2 text-left transition-colors cursor-pointer flex items-start justify-between gap-2 ${
                selected
                  ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white shadow-sm'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700/80 hover:border-slate-500'
              }`}
            >
              <div className="min-w-0">
                <div className="flex items-center gap-1.5">
                  <span className="font-display font-bold text-xs">{role.label}</span>
                  {role.id === 'auto' && (
                    <span className="rounded bg-white/10 px-1.5 py-0.5 text-[10px] font-semibold uppercase tracking-wider text-slate-300">
                      Default
                    </span>
                  )}
                </div>
                <p
                  className={`text-[11px] leading-snug mt-0.5 ${
                    selected ? 'text-orange-100/90' : 'text-slate-400'
                  }`}
                >
                  {role.description}
                </p>
              </div>
              <span
                aria-hidden="true"
                className={`mt-0.5 w-4 h-4 rounded-full border flex items-center justify-center shrink-0 ${
                  selected
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'border-slate-500 bg-slate-900/60'
                }`}
              >
                {selected && <Check className="w-2.5 h-2.5 stroke-[3]" />}
              </span>
            </button>
          );
        })}
      </div>
    </section>
  );
}

export function GarageDrawer({
  packName,
  onPackNameChange,
  isDirty,
  isDraft,
  fleetName,
  isBuiltInFleet,
  slots,
  selectedSlotIndex,
  garageView,
  onSelectSlot,
  onChangeSlots,
  onChangeView,
  onTestSiren,
  onDone,
  onClose,
  onCancel,
  onSave,
  onSaveAs,
  onShare,
}: GarageDrawerProps) {
  const [activeTab, setActiveTab] = useState<GarageEditorTab>('body');

  const safeIndex = Math.max(0, Math.min(slots.length - 1, selectedSlotIndex));
  const rawSlot = slots[safeIndex];
  if (!rawSlot) return null;
  const activeSlot = normalizeFleetSlot(rawSlot);
  const activeChassisLabel = getChassisLabel(activeSlot.chassis);
  const activeCarLabel = activeSlot.name?.trim() || activeChassisLabel;
  const hasActiveSiren = resolveEmergencyGear(activeSlot.emergencyGear).sirenKind !== 'none';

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

  const handleRollLook = () => {
    commitSlotUpdate((slot) => {
      const baseCar = resolveFleetSlot(normalizeFleetSlot(slot));
      const rolled = rollConcreteCarLook(baseCar);
      return {
        ...slot,
        chassis: rolled.chassis,
        paintHex: rolled.paintHex,
        accentHex: rolled.accentHex,
        livery: rolled.livery,
        wheels: rolled.wheels,
        emergencyGear: rolled.emergencyGear,
      };
    });
  };

  const handleSelectRole = (roleId: AiRoleId) => {
    commitSlotUpdate((slot) => {
      if (roleId === 'auto') {
        const { preferredRole: _omitted, ...rest } = slot;
        return rest;
      }
      return {
        ...slot,
        preferredRole: roleId,
      };
    });
  };

  const handlePrevSlot = () => {
    if (slots.length <= 1) return;
    const nextIdx = (safeIndex - 1 + slots.length) % slots.length;
    onSelectSlot(nextIdx, 'prev');
  };

  const handleNextSlot = () => {
    if (slots.length <= 1) return;
    const nextIdx = (safeIndex + 1) % slots.length;
    onSelectSlot(nextIdx, 'next');
  };

  const handleAddSlot = (template: CustomFleetSlot) => {
    if (slots.length >= MAX_PACK_SLOTS) return;
    const nextSlots = [...slots, { ...template, isDriver: false }];
    onChangeSlots(nextSlots, nextSlots.length - 1);
  };

  const handleDuplicateActiveSlot = () => {
    if (slots.length >= MAX_PACK_SLOTS) return;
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

  return (
    <div
      data-testid="garage-showroom"
      className="fixed inset-0 z-20 pointer-events-none safe-area-inset"
    >
      <div className="flex flex-col items-stretch">
        <GarageTopBar
          packName={packName ?? fleetName}
          onPackNameChange={onPackNameChange}
          isDirty={isDirty}
          isDraft={isDraft ?? isBuiltInFleet}
          garageView={garageView}
          hasActiveSiren={hasActiveSiren}
          onChangeView={onChangeView}
          onTestSiren={onTestSiren}
          onDone={onDone ?? onClose}
          onCancel={onCancel}
          onSave={onSave}
          onSaveAs={onSaveAs}
          onShare={onShare}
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

      <GarageNavOverlay
        activeIndex={safeIndex}
        totalCount={slots.length}
        onPrev={handlePrevSlot}
        onNext={handleNextSlot}
        carLabel={activeCarLabel}
      />

      {/* Editor Panel: Desktop right-docked / Mobile bottom sheet */}
      <aside
        role="region"
        aria-label="Garage Vehicle Editor"
        data-testid="garage-editor-panel"
        className="pointer-events-auto fixed inset-x-2 bottom-2 max-h-[46dvh] md:inset-x-auto md:right-3 md:top-28 md:bottom-3 md:max-h-none md:w-[390px] rounded-2xl border border-white/15 bg-slate-900/92 backdrop-blur-md text-white shadow-2xl flex flex-col overflow-hidden"
      >
        <EditorHeader
          slotIndex={safeIndex}
          carName={activeSlot.name ?? ''}
          placeholderName={activeChassisLabel}
          isDriver={Boolean(activeSlot.isDriver)}
          onChangeName={(name) => commitSlotUpdate((slot) => ({ ...slot, name }))}
          onToggleDriver={handleTogglePinDriver}
          onRollLook={handleRollLook}
        />

        <div
          role="tablist"
          aria-label="Garage editor tabs"
          className="px-3.5 py-2 border-b border-white/10 grid grid-cols-3 gap-1.5 shrink-0"
        >
          {EDITOR_TABS.map((tab) => {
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
                className={`min-h-[36px] inline-flex items-center justify-center gap-1.5 rounded-lg border text-xs font-display font-bold tracking-wide transition-colors cursor-pointer whitespace-nowrap px-2 ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white shadow-sm'
                    : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700 hover:text-white'
                }`}
              >
                <Icon className="w-3.5 h-3.5 shrink-0" />
                <span>{tab.label}</span>
              </button>
            );
          })}
        </div>

        <div className="flex-1 overflow-y-auto px-3.5 py-3 space-y-4">
          {activeTab === 'body' && (
            <BodyPaintTab
              chassis={activeSlot.chassis}
              paintHex={activeSlot.paintHex}
              accentHex={activeSlot.accentHex}
              livery={activeSlot.livery}
              onSelectChassis={handleSelectChassis}
              onSelectPaint={(paintHex) => commitSlotUpdate((slot) => ({ ...slot, paintHex }))}
              onSelectAccent={(accentHex) => commitSlotUpdate((slot) => ({ ...slot, accentHex }))}
              onSelectLivery={(livery) => commitSlotUpdate((slot) => ({ ...slot, livery }))}
            />
          )}

          {activeTab === 'gear' && (
            <WheelsGearTab
              wheels={activeSlot.wheels}
              emergencyGear={activeSlot.emergencyGear}
              onSelectWheels={(wheels) => commitSlotUpdate((slot) => ({ ...slot, wheels }))}
              onSelectEmergencyGear={(emergencyGear) =>
                commitSlotUpdate((slot) => ({ ...slot, emergencyGear }))
              }
            />
          )}

          {activeTab === 'role' && (
            <RoleTab selectedRole={activeSlot.preferredRole} onSelectRole={handleSelectRole} />
          )}
        </div>
      </aside>
    </div>
  );
}
