import { Save, Trash2 } from 'lucide-react';
import {
  BUILTIN_SECTION_PRESETS,
  mergePhysicsSections,
  PHYSICS_SECTION_META,
  physicsSectionEquals,
  pickPhysicsSection,
} from '../../../storage';
import type { PhysicsConfig, PhysicsSectionId, SectionPreset } from '../../../types';

interface SectionPresetsBlockProps {
  section: PhysicsSectionId;
  config: PhysicsConfig;
  factoryConfig: PhysicsConfig;
  savedSectionPresets: Record<PhysicsSectionId, SectionPreset[]>;
  sectionPresetName: string;
  onChangeSectionPresetName: (name: string) => void;
  onApplySectionPreset: (section: PhysicsSectionId, preset: SectionPreset) => void;
  onSaveSectionPresetSubmit: (section: PhysicsSectionId) => void;
  onDeleteSectionPreset: (section: PhysicsSectionId, id: string) => void;
}

export function SectionPresetsBlock({
  section,
  config,
  factoryConfig,
  savedSectionPresets,
  sectionPresetName,
  onChangeSectionPresetName,
  onApplySectionPreset,
  onSaveSectionPresetSubmit,
  onDeleteSectionPreset,
}: SectionPresetsBlockProps) {
  const meta = PHYSICS_SECTION_META[section];
  const builtins = BUILTIN_SECTION_PRESETS[section];
  const customList = savedSectionPresets[section] ?? [];

  return (
    <div
      data-testid={`section-presets-${section}`}
      className="mt-4 pt-3.5 border-t border-slate-700/80 space-y-3"
    >
      <div className="flex items-center justify-between gap-2">
        <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-300">
          {meta.label} Presets
        </span>
        <span className="text-[10px] text-slate-400">Only changes {meta.label}</span>
      </div>

      <div className="grid grid-cols-2 gap-1.5">
        {builtins.map((preset) => {
          const isFactoryBuiltin = preset.id === `sec-${section}-factory`;
          const targetValues = isFactoryBuiltin
            ? pickPhysicsSection(factoryConfig, section)
            : preset.values;
          const mergedPreview = mergePhysicsSections(config, targetValues, [section]);
          const isMatch = physicsSectionEquals(config, mergedPreview, section);
          return (
            <button
              key={preset.id}
              type="button"
              onClick={() => onApplySectionPreset(section, preset)}
              className={`text-left px-2.5 py-1.5 rounded border text-[11px] font-display font-semibold cursor-pointer transition-colors truncate ${
                isMatch
                  ? 'bg-[#FF5A0A] border-[#FF7A38] text-white'
                  : 'bg-slate-800/80 hover:bg-slate-700 border-slate-700 text-slate-100'
              }`}
            >
              {preset.name}
            </button>
          );
        })}
      </div>

      <div className="flex gap-1.5">
        <input
          type="text"
          value={sectionPresetName}
          onChange={(e) => onChangeSectionPresetName(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter') onSaveSectionPresetSubmit(section);
          }}
          placeholder={`Save ${meta.label} preset...`}
          maxLength={36}
          className="flex-1 min-w-0 px-2 py-1 rounded bg-slate-800 border border-slate-600 text-[11px] text-white placeholder-slate-500 focus:outline-none focus:border-sky-400"
        />
        <button
          type="button"
          onClick={() => onSaveSectionPresetSubmit(section)}
          className="px-2.5 py-1 rounded bg-[#0E72ED] hover:bg-[#0B5EC7] text-white text-[11px] font-display font-bold flex items-center gap-1 cursor-pointer shrink-0"
        >
          <Save className="w-3 h-3" />
          <span>Save</span>
        </button>
      </div>

      {customList.length > 0 && (
        <div className="space-y-1">
          {customList.map((preset) => (
            <div
              key={preset.id}
              className="flex items-center justify-between gap-2 px-2 py-1 rounded bg-slate-800/90 border border-slate-700"
            >
              <span className="text-[11px] font-semibold text-white truncate">{preset.name}</span>
              <div className="flex items-center gap-1 shrink-0">
                <button
                  type="button"
                  onClick={() => onApplySectionPreset(section, preset)}
                  className="px-2 py-0.5 rounded bg-slate-700 hover:bg-sky-600 text-[10px] font-semibold text-white cursor-pointer"
                >
                  Load
                </button>
                <button
                  type="button"
                  aria-label={`Delete ${preset.name}`}
                  onClick={() => onDeleteSectionPreset(section, preset.id)}
                  className="p-0.5 rounded hover:bg-rose-900/70 text-slate-400 hover:text-rose-300 cursor-pointer"
                >
                  <Trash2 className="w-3 h-3" />
                </button>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
