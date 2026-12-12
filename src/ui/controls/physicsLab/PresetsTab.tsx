import { Download, Save, Trash2, Upload, X } from 'lucide-react';
import { type ChangeEvent, type RefObject } from 'react';
import {
  BUILTIN_PHYSICS_PRESETS,
  PHYSICS_SECTION_IDS,
  PHYSICS_SECTION_META,
} from '../../../storage';
import type { PhysicsConfig, PhysicsPreset, PhysicsSectionId } from '../../../types';
import { summarizeSectionValues } from './sliderDefs';

export interface PendingImportFile {
  fileName: string;
  sections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>>;
  availableSections: PhysicsSectionId[];
}

interface PresetsTabProps {
  factoryConfig: PhysicsConfig;
  savedPresets: PhysicsPreset[];
  presetName: string;
  fullLoadSections: Record<PhysicsSectionId, boolean>;
  exportSections: Record<PhysicsSectionId, boolean>;
  pendingImport: PendingImportFile | null;
  importSelection: Record<PhysicsSectionId, boolean>;
  importAlsoSaveDefault: boolean;
  fileInputRef: RefObject<HTMLInputElement | null>;
  onChangePresetName: (name: string) => void;
  onToggleFullLoadSection: (sec: PhysicsSectionId) => void;
  onToggleExportSection: (sec: PhysicsSectionId) => void;
  onExportJson: () => void;
  onImportFile: (e: ChangeEvent<HTMLInputElement>) => void;
  onCancelPendingImport: () => void;
  onSetAllImportSelection: (checked: boolean) => void;
  onSetImportSection: (sec: PhysicsSectionId, checked: boolean) => void;
  onChangeImportAlsoSaveDefault: (checked: boolean) => void;
  onConfirmPendingImport: () => void;
  onApplyFullPreset: (name: string, cfg: PhysicsConfig, recommendedStyle?: string) => void;
  onSavePresetSubmit: () => void;
  onDeletePreset: (id: string) => void;
}

export function PresetsTab({
  factoryConfig,
  savedPresets,
  presetName,
  fullLoadSections,
  exportSections,
  pendingImport,
  importSelection,
  importAlsoSaveDefault,
  fileInputRef,
  onChangePresetName,
  onToggleFullLoadSection,
  onToggleExportSection,
  onExportJson,
  onImportFile,
  onCancelPendingImport,
  onSetAllImportSelection,
  onSetImportSection,
  onChangeImportAlsoSaveDefault,
  onConfirmPendingImport,
  onApplyFullPreset,
  onSavePresetSubmit,
  onDeletePreset,
}: PresetsTabProps) {
  return (
    <div className="space-y-4">
      {pendingImport && (
        <div
          data-testid="import-section-picker"
          className="rounded-lg border border-sky-400/60 bg-slate-800/95 p-3 space-y-2.5 shadow-lg"
        >
          <div className="flex items-start justify-between gap-2">
            <div className="min-w-0">
              <div className="text-xs font-display font-bold text-sky-300">
                Import Sections from File
              </div>
              <div className="text-[10px] text-slate-300 truncate">{pendingImport.fileName}</div>
            </div>
            <button
              type="button"
              aria-label="Cancel file import"
              onClick={onCancelPendingImport}
              className="p-1 rounded hover:bg-slate-700 text-slate-400 hover:text-white cursor-pointer"
            >
              <X className="w-3.5 h-3.5" />
            </button>
          </div>

          <div className="flex items-center justify-between text-[10px] text-slate-400">
            <span>Choose which sections to load:</span>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => onSetAllImportSelection(true)}
                className="text-sky-300 hover:text-sky-200 font-semibold cursor-pointer"
              >
                All
              </button>
              <button
                type="button"
                onClick={() => onSetAllImportSelection(false)}
                className="text-slate-300 hover:text-white font-semibold cursor-pointer"
              >
                None
              </button>
            </div>
          </div>

          <div className="space-y-1.5">
            {pendingImport.availableSections.map((sec) => {
              const checked = importSelection[sec];
              const preview = summarizeSectionValues(sec, pendingImport.sections[sec] ?? {});
              return (
                <label
                  key={sec}
                  className={`flex items-start gap-2 px-2 py-1.5 rounded border cursor-pointer transition-colors ${
                    checked
                      ? 'bg-sky-500/15 border-sky-400/50 text-white'
                      : 'bg-slate-900/60 border-slate-700 text-slate-400'
                  }`}
                >
                  <input
                    type="checkbox"
                    checked={checked}
                    onChange={(e) => onSetImportSection(sec, e.target.checked)}
                    className="mt-0.5 accent-[#FF5A0A] cursor-pointer"
                  />
                  <div className="min-w-0 flex-1">
                    <div className="text-[11px] font-display font-bold leading-tight">
                      {PHYSICS_SECTION_META[sec].fullLabel}
                    </div>
                    <div className="text-[10px] text-slate-300 truncate">{preview}</div>
                  </div>
                </label>
              );
            })}
          </div>

          <label className="flex items-center gap-2 text-[11px] text-slate-200 cursor-pointer pt-0.5">
            <input
              type="checkbox"
              checked={importAlsoSaveDefault}
              onChange={(e) => onChangeImportAlsoSaveDefault(e.target.checked)}
              className="accent-[#FF5A0A] cursor-pointer"
            />
            <span>Also save loaded sections as Race Default</span>
          </label>

          <div className="grid grid-cols-2 gap-1.5 pt-0.5">
            <button
              type="button"
              onClick={onConfirmPendingImport}
              className="py-1.5 px-2.5 rounded bg-[#FF5A0A] hover:bg-[#EA4C00] text-white text-xs font-display font-bold cursor-pointer"
            >
              Load Selected (
              {pendingImport.availableSections.filter((s) => importSelection[s]).length})
            </button>
            <button
              type="button"
              onClick={onCancelPendingImport}
              className="py-1.5 px-2.5 rounded bg-slate-700 hover:bg-slate-600 text-slate-200 text-xs font-semibold cursor-pointer"
            >
              Cancel
            </button>
          </div>
        </div>
      )}

      {/* Sectioned File Export & Import */}
      <div className="rounded-md border border-slate-700/80 bg-slate-800/50 p-2.5 space-y-2">
        <div className="flex items-center justify-between gap-2">
          <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
            Sectioned File Backup
          </span>
          <span className="text-[10px] text-slate-400">Pick sections on load</span>
        </div>

        <div className="flex flex-wrap gap-1">
          {PHYSICS_SECTION_IDS.map((sec) => {
            const on = exportSections[sec];
            return (
              <button
                key={sec}
                type="button"
                onClick={() => onToggleExportSection(sec)}
                className={`px-2 py-0.5 rounded border text-[10px] font-display font-semibold cursor-pointer transition-colors ${
                  on
                    ? 'bg-sky-600/30 border-sky-400/60 text-sky-200'
                    : 'bg-slate-900/60 border-slate-700 text-slate-500'
                }`}
              >
                {on ? '✓ ' : ''}
                {PHYSICS_SECTION_META[sec].label}
              </button>
            );
          })}
        </div>

        <div className="grid grid-cols-2 gap-1.5">
          <button
            type="button"
            onClick={onExportJson}
            className="flex items-center justify-center gap-1.5 py-1.5 px-2.5 rounded bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-semibold text-slate-100 cursor-pointer"
          >
            <Download className="w-3.5 h-3.5" />
            <span>Export JSON</span>
          </button>
          <button
            type="button"
            onClick={() => fileInputRef.current?.click()}
            className="flex items-center justify-center gap-1.5 py-1.5 px-2.5 rounded bg-[#0E72ED] hover:bg-[#0B5EC7] border border-sky-400/40 text-xs font-semibold text-white cursor-pointer"
          >
            <Upload className="w-3.5 h-3.5" />
            <span>Load JSON...</span>
          </button>
          <input
            ref={fileInputRef}
            type="file"
            accept=".json,application/json"
            onChange={onImportFile}
            className="hidden"
          />
        </div>
      </div>

      {/* Section Filter for Full-Setup Profiles */}
      <div className="space-y-1.5">
        <div className="flex items-center justify-between gap-2">
          <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-400">
            Apply Sections on Full Load
          </span>
          <span className="text-[10px] text-slate-400">Unchecked stay as-is</span>
        </div>
        <div className="flex flex-wrap gap-1">
          {PHYSICS_SECTION_IDS.map((sec) => {
            const on = fullLoadSections[sec];
            return (
              <button
                key={sec}
                type="button"
                onClick={() => onToggleFullLoadSection(sec)}
                className={`px-2 py-0.5 rounded border text-[10px] font-display font-semibold cursor-pointer transition-colors ${
                  on
                    ? 'bg-[#FF5A0A]/25 border-[#FF5A0A]/70 text-orange-200'
                    : 'bg-slate-800/70 border-slate-700 text-slate-400 hover:text-slate-200'
                }`}
              >
                {on ? '✓ ' : ''}
                {PHYSICS_SECTION_META[sec].label}
              </button>
            );
          })}
        </div>
      </div>

      {/* Built-In Starter Profiles */}
      <div>
        <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-400 mb-1.5">
          Starter Profiles
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {BUILTIN_PHYSICS_PRESETS.map((preset) => (
            <button
              key={preset.id}
              type="button"
              onClick={() => {
                const srcCfg = preset.id === 'builtin-balanced' ? factoryConfig : preset.config;
                onApplyFullPreset(preset.name, srcCfg, preset.recommendedStyle);
              }}
              className="text-left px-2.5 py-2 rounded bg-slate-800/80 hover:bg-slate-700 border border-slate-700 text-xs font-display font-semibold text-slate-100 cursor-pointer"
            >
              {preset.name}
            </button>
          ))}
        </div>
      </div>

      {/* Save Full Setup */}
      <div className="pt-2 border-t border-slate-800 space-y-2.5">
        <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-400">
          Save Full Bundle ({savedPresets.length})
        </div>
        <div className="flex gap-1.5">
          <input
            type="text"
            value={presetName}
            onChange={(e) => onChangePresetName(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') onSavePresetSubmit();
            }}
            placeholder="e.g. Weekend Show Setup"
            maxLength={40}
            className="flex-1 min-w-0 px-2.5 py-1.5 rounded bg-slate-800 border border-slate-600 text-xs text-white placeholder-slate-500 focus:outline-none focus:border-sky-400"
          />
          <button
            type="button"
            onClick={onSavePresetSubmit}
            className="px-3 py-1.5 rounded bg-[#0E72ED] hover:bg-[#0B5EC7] text-white text-xs font-display font-bold flex items-center gap-1 cursor-pointer shrink-0"
          >
            <Save className="w-3.5 h-3.5" />
            <span>Save</span>
          </button>
        </div>

        {savedPresets.length > 0 && (
          <div className="space-y-1.5">
            {savedPresets.map((preset) => (
              <div
                key={preset.id}
                className="flex items-center justify-between gap-2 px-2.5 py-1.5 rounded bg-slate-800/90 border border-slate-700"
              >
                <span className="text-xs font-semibold text-white truncate">{preset.name}</span>
                <div className="flex items-center gap-1 shrink-0">
                  <button
                    type="button"
                    onClick={() => onApplyFullPreset(preset.name, preset.config)}
                    className="px-2 py-1 rounded bg-slate-700 hover:bg-sky-600 text-[11px] font-semibold text-white cursor-pointer"
                  >
                    Load
                  </button>
                  <button
                    type="button"
                    aria-label={`Delete ${preset.name}`}
                    onClick={() => onDeletePreset(preset.id)}
                    className="p-1 rounded hover:bg-rose-900/70 text-slate-400 hover:text-rose-300 cursor-pointer"
                  >
                    <Trash2 className="w-3.5 h-3.5" />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
