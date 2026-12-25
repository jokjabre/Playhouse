import {
  CopyPlus,
  Lightbulb,
  Moon,
  Pencil,
  Play,
  RotateCw,
  Save,
  Share2,
  Sun,
  Volume2,
  X,
} from 'lucide-react';
import type { GarageCameraPreset, GarageViewOptions } from '../../types';
import { CAMERA_PRESET_OPTIONS } from './garageOptions';

export interface GarageTopBarProps {
  /** Current pack name shown in the inline editable input. */
  packName?: string;
  /** Called as the user edits the pack name. When omitted, the input is read-only. */
  onPackNameChange?: (name: string) => void;
  /** True when the active pack has unsaved changes. */
  isDirty?: boolean;
  /** True when editing an unsaved draft pack not yet saved to the local library. */
  isDraft?: boolean;
  /** Legacy fallback for `packName` before T-13/T-14 wire pack props. */
  fleetName?: string;
  /** Legacy fallback for `isDraft` before T-13/T-14 wire pack props. */
  isBuiltInFleet?: boolean;
  garageView: GarageViewOptions;
  hasActiveSiren: boolean;
  onChangeView: (patch: Partial<GarageViewOptions>) => void;
  onTestSiren: () => void;
  /** Apply active roster and return to racing (falls back to `onClose`). */
  onDone?: () => void;
  /** Legacy alias for `onDone` before T-13/T-14 wire `onDone`. */
  onClose?: () => void;
  /** Discard draft changes and exit Garage. */
  onCancel: () => void;
  /** Save changes to the active pack (or persist the current draft). */
  onSave?: () => void;
  /** Save the current roster as a new named custom pack. */
  onSaveAs?: () => void;
  /** Share or publish the active pack. */
  onShare?: () => void;
}

function PackStatusBadge({ isDirty, isDraft }: { isDirty: boolean; isDraft: boolean }) {
  if (!isDirty && !isDraft) return null;

  if (isDirty) {
    return (
      <span
        data-testid="garage-pack-status-badge"
        className="inline-flex items-center gap-1 rounded-md bg-amber-500/20 border border-amber-400/40 px-1.5 py-0.5 text-[10px] font-bold uppercase tracking-wider text-amber-200 shrink-0"
      >
        <span className="w-1.5 h-1.5 rounded-full bg-amber-400" aria-hidden="true" />
        <span>Unsaved</span>
      </span>
    );
  }

  return (
    <span
      data-testid="garage-pack-status-badge"
      className="inline-flex items-center gap-1 rounded-md bg-sky-500/15 border border-sky-400/35 px-1.5 py-0.5 text-[10px] font-bold uppercase tracking-wider text-sky-200 shrink-0"
    >
      <span>Draft</span>
    </span>
  );
}

interface PackNameFieldProps {
  packName: string;
  isDirty: boolean;
  isDraft: boolean;
  onPackNameChange?: (name: string) => void;
}

function PackNameField({ packName, isDirty, isDraft, onPackNameChange }: PackNameFieldProps) {
  const isEditable = Boolean(onPackNameChange);

  return (
    <div
      data-testid="garage-pack-name-group"
      className="order-last sm:order-none w-full sm:w-auto sm:min-w-[200px] sm:max-w-[300px] inline-flex items-center gap-2 rounded-xl bg-slate-900/90 backdrop-blur-md border border-white/15 px-3 py-1.5 min-h-[42px] shadow-lg focus-within:border-[#FF5A0A]/75 transition-colors"
    >
      {isEditable && <Pencil className="w-3.5 h-3.5 text-slate-400 shrink-0" aria-hidden="true" />}
      <input
        type="text"
        data-testid="garage-pack-name-input"
        aria-label="Pack name"
        placeholder="Name this pack..."
        maxLength={48}
        value={packName}
        readOnly={!isEditable}
        onChange={onPackNameChange ? (e) => onPackNameChange(e.target.value) : undefined}
        onKeyDown={(e) => {
          if (e.key === 'Escape') {
            e.currentTarget.blur();
          }
        }}
        className="flex-1 min-w-0 bg-transparent text-sm font-display font-bold tracking-wide text-white placeholder:text-slate-500 focus:outline-none truncate"
      />
      <PackStatusBadge isDirty={isDirty} isDraft={isDraft} />
    </div>
  );
}

interface ShowroomControlsProps {
  garageView: GarageViewOptions;
  hasActiveSiren: boolean;
  onChangeView: (patch: Partial<GarageViewOptions>) => void;
  onTestSiren: () => void;
}

function ShowroomControls({
  garageView,
  hasActiveSiren,
  onChangeView,
  onTestSiren,
}: ShowroomControlsProps) {
  const lightingMode = garageView.lightingMode === 'night' ? 'night' : 'day';
  const autoSpin = garageView.autoSpin ?? true;
  const lightsActive = garageView.lightsActive ?? true;
  const activeCam: GarageCameraPreset | undefined = garageView.cameraPreset;

  return (
    <div data-testid="garage-view-controls" className="flex items-center gap-1.5 flex-wrap">
      <div
        role="group"
        aria-label="Garage camera presets"
        className="inline-flex items-center rounded-xl bg-slate-900/90 backdrop-blur-md border border-white/15 p-1 shadow-lg"
      >
        {CAMERA_PRESET_OPTIONS.map((cam) => {
          const selected = activeCam === cam.id;
          return (
            <button
              key={cam.id}
              type="button"
              data-testid={`garage-cam-${cam.id}`}
              aria-pressed={selected}
              onClick={() =>
                onChangeView({
                  cameraPreset: cam.id,
                  orbitYaw: undefined,
                  orbitPitch: undefined,
                  zoomDist: undefined,
                })
              }
              className={`min-h-[32px] px-2.5 rounded-lg text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
                selected
                  ? 'bg-white text-slate-900'
                  : 'text-slate-300 hover:text-white hover:bg-white/10'
              }`}
            >
              {cam.label}
            </button>
          );
        })}
      </div>

      <button
        type="button"
        data-testid="garage-lighting-toggle"
        aria-pressed={lightingMode === 'night'}
        title={
          lightingMode === 'night'
            ? 'Switch showroom to Day lighting'
            : 'Switch showroom to Night lighting'
        }
        onClick={() =>
          onChangeView({ lightingMode: lightingMode === 'night' ? 'day' : 'night' })
        }
        className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg cursor-pointer transition-colors whitespace-nowrap ${
          lightingMode === 'night'
            ? 'bg-indigo-950/90 border-indigo-400/45 text-indigo-100 hover:bg-indigo-900/90'
            : 'bg-slate-900/90 border-white/15 text-amber-200 hover:bg-slate-800/90'
        }`}
      >
        {lightingMode === 'night' ? (
          <Moon className="w-3.5 h-3.5" />
        ) : (
          <Sun className="w-3.5 h-3.5" />
        )}
        <span className="hidden md:inline">{lightingMode === 'night' ? 'Night' : 'Day'}</span>
      </button>

      <button
        type="button"
        data-testid="garage-spin-toggle"
        aria-pressed={autoSpin}
        title="Toggle turntable auto-spin"
        onClick={() => onChangeView({ autoSpin: !autoSpin })}
        className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg cursor-pointer transition-colors whitespace-nowrap ${
          autoSpin
            ? 'bg-slate-800/95 border-[#FF5A0A]/60 text-white'
            : 'bg-slate-900/90 border-white/15 text-slate-400 hover:text-slate-200'
        }`}
      >
        <RotateCw className={`w-3.5 h-3.5 ${autoSpin ? 'text-[#FF5A0A]' : ''}`} />
        <span className="hidden lg:inline">Spin</span>
      </button>

      <button
        type="button"
        data-testid="garage-lights-toggle"
        aria-pressed={lightsActive}
        title="Toggle roof lightbars and headlights"
        onClick={() => onChangeView({ lightsActive: !lightsActive })}
        className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg cursor-pointer transition-colors whitespace-nowrap ${
          lightsActive
            ? 'bg-sky-950/90 border-sky-400/50 text-sky-100'
            : 'bg-slate-900/90 border-white/15 text-slate-400 hover:text-slate-200'
        }`}
      >
        <Lightbulb className={`w-3.5 h-3.5 ${lightsActive ? 'text-sky-300' : ''}`} />
        <span className="hidden lg:inline">Lights</span>
      </button>

      <button
        type="button"
        data-testid="garage-test-siren"
        disabled={!hasActiveSiren}
        title={hasActiveSiren ? 'Test previewed car siren' : 'Select Emergency Gear with siren'}
        onClick={onTestSiren}
        className={`min-h-[40px] inline-flex items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold backdrop-blur-md shadow-lg transition-colors whitespace-nowrap ${
          hasActiveSiren
            ? 'bg-slate-900/90 border-white/15 text-slate-100 hover:bg-slate-800 cursor-pointer'
            : 'bg-slate-900/60 border-white/10 text-slate-500 cursor-not-allowed'
        }`}
      >
        <Volume2 className="w-3.5 h-3.5 text-rose-400" />
        <span className="hidden sm:inline">Test Siren</span>
      </button>
    </div>
  );
}

export function GarageTopBar({
  packName,
  onPackNameChange,
  isDirty = false,
  isDraft,
  fleetName,
  isBuiltInFleet,
  garageView,
  hasActiveSiren,
  onChangeView,
  onTestSiren,
  onDone,
  onClose,
  onCancel,
  onSave,
  onSaveAs,
  onShare,
}: GarageTopBarProps) {
  const handleDone = onDone ?? onClose;
  const resolvedPackName = packName ?? fleetName ?? 'Custom Pack';
  const resolvedIsDraft = isDraft ?? Boolean(isBuiltInFleet);
  const saveHighlighted = isDirty || resolvedIsDraft;

  return (
    <div
      data-testid="garage-top-bar"
      className="pointer-events-auto flex flex-wrap items-center justify-between gap-2 px-3 pt-3"
    >
      <div data-testid="garage-topbar-actions" className="flex items-center gap-1.5 flex-wrap">
        <button
          type="button"
          data-testid="garage-done-race"
          data-start="true"
          data-tv-autofocus="true"
          onClick={handleDone}
          className="min-h-[42px] inline-flex items-center gap-2 rounded-xl bg-[#FF5A0A] hover:bg-[#EA4C00] px-4 py-2 text-white font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap transition-colors"
        >
          <Play className="w-4 h-4 fill-current" />
          <span>Done &amp; Race</span>
        </button>

        <button
          type="button"
          data-testid="garage-cancel"
          onClick={onCancel}
          title="Discard draft changes and leave Garage"
          className="min-h-[42px] inline-flex items-center gap-1.5 rounded-xl bg-slate-900/90 hover:bg-slate-800 backdrop-blur-md border border-white/15 px-3 py-2 text-slate-200 hover:text-white font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap transition-colors"
        >
          <X className="w-4 h-4" />
          <span className="hidden sm:inline">Cancel</span>
        </button>

        {onSave && (
          <button
            type="button"
            data-testid="garage-save"
            onClick={onSave}
            title="Save custom car pack to library"
            className={`min-h-[42px] inline-flex items-center gap-1.5 rounded-xl backdrop-blur-md border px-3 py-2 font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap transition-colors ${
              saveHighlighted
                ? 'bg-emerald-600/90 hover:bg-emerald-500 border-emerald-400/50 text-white'
                : 'bg-slate-900/90 hover:bg-slate-800 border-white/15 text-slate-200 hover:text-white'
            }`}
          >
            <Save className="w-3.5 h-3.5" />
            <span>Save</span>
          </button>
        )}

        {onSaveAs && (
          <button
            type="button"
            data-testid="garage-save-as"
            onClick={onSaveAs}
            title="Save as a new custom car pack"
            className="min-h-[42px] inline-flex items-center gap-1.5 rounded-xl bg-slate-900/90 hover:bg-slate-800 backdrop-blur-md border border-white/15 px-3 py-2 text-slate-200 hover:text-white font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap transition-colors"
          >
            <CopyPlus className="w-3.5 h-3.5" />
            <span className="hidden md:inline">Save As</span>
          </button>
        )}

        {onShare && (
          <button
            type="button"
            data-testid="garage-share"
            onClick={onShare}
            title="Share car pack to Community or copy JSON"
            className="min-h-[42px] inline-flex items-center gap-1.5 rounded-xl bg-slate-900/90 hover:bg-slate-800 backdrop-blur-md border border-white/15 px-3 py-2 text-slate-100 hover:text-white font-display font-bold text-sm tracking-wide shadow-lg cursor-pointer whitespace-nowrap transition-colors"
          >
            <Share2 className="w-3.5 h-3.5 text-sky-300" />
            <span className="hidden md:inline">Share</span>
          </button>
        )}
      </div>

      <PackNameField
        packName={resolvedPackName}
        isDirty={isDirty}
        isDraft={resolvedIsDraft}
        onPackNameChange={onPackNameChange}
      />

      <ShowroomControls
        garageView={garageView}
        hasActiveSiren={hasActiveSiren}
        onChangeView={onChangeView}
        onTestSiren={onTestSiren}
      />
    </div>
  );
}
