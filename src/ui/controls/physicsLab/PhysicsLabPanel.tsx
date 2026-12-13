import {
  Check,
  ChevronLeft,
  ChevronRight,
  Home,
  RotateCcw,
  Sliders,
  X,
  Zap,
} from 'lucide-react';
import { type ChangeEvent, useRef, useState } from 'react';
import {
  applyParsedFileSections,
  buildSectionedSaveFile,
  mergePhysicsSections,
  parseSectionedSaveFile,
  PHYSICS_SECTION_IDS,
  PHYSICS_SECTION_META,
  physicsSectionEquals,
  pickPhysicsSection,
} from '../../../storage';
import { COURSE_PRESETS } from '../../../track';
import type {
  CarCountSetting,
  CustomTrackConfig,
  PhysicsConfig,
  PhysicsPreset,
  PhysicsSectionId,
  SectionPreset,
} from '../../../types';
import { CameraAxesControl } from '../CameraAxesControl';
import { CustomTrackSliders } from '../CustomTrackSliders';
import { VisualsControl } from '../VisualsControl';
import { type PendingImportFile, PresetsTab } from './PresetsTab';
import { SectionPresetsBlock } from './SectionPresetsBlock';
import {
  GRIP_SLIDERS,
  type NumericPhysicsKey,
  PHYSICS_SLIDERS,
  type SliderRowDef,
  SPEED_SLIDERS,
  TRACK_SLIDERS,
} from './sliderDefs';

interface PhysicsLabPanelProps {
  config: PhysicsConfig;
  defaultRaceConfig: PhysicsConfig;
  factoryConfig: PhysicsConfig;
  isAppliedAsRaceDefault: boolean;
  isSavedDefaultFactory: boolean;
  savedPresets: PhysicsPreset[];
  savedSectionPresets: Record<PhysicsSectionId, SectionPreset[]>;
  carCount: CarCountSetting;
  courseStyleId: string;
  customTrack: CustomTrackConfig;
  onChangeConfig: (next: PhysicsConfig) => void;
  onApplyAsRaceDefault: (section?: PhysicsSectionId) => void;
  onRevertToRaceDefault: (section?: PhysicsSectionId) => void;
  onSetSavedDefaultAsFactory: (section?: PhysicsSectionId) => void;
  onResetFactory: (section?: PhysicsSectionId) => void;
  onSavePreset: (name: string) => void;
  onDeletePreset: (id: string) => void;
  onSaveSectionPreset: (section: PhysicsSectionId, name: string) => void;
  onDeleteSectionPreset: (section: PhysicsSectionId, id: string) => void;
  onApplyImportedSections: (
    nextDemo: PhysicsConfig,
    sections: PhysicsSectionId[],
    alsoSaveAsDefault: boolean,
  ) => void;
  onSelectCarCount: (count: CarCountSetting) => void;
  onSelectStyle: (styleId: string) => void;
  onChangeCustomTrack: (next: CustomTrackConfig) => void;
  onNudgePack: (kind: 'drop' | 'rail-kick' | 'speed-pulse') => void;
  onRestartDemo: () => void;
  onExitDemo: () => void;
}

type LabTab = PhysicsSectionId | 'presets';
const CAR_COUNTS: CarCountSetting[] = [1, 3, 6, 8, 12, 16];

export function PhysicsLabPanel({
  config,
  defaultRaceConfig,
  factoryConfig,
  isAppliedAsRaceDefault,
  isSavedDefaultFactory,
  savedPresets,
  savedSectionPresets,
  carCount,
  courseStyleId,
  customTrack,
  onChangeConfig,
  onApplyAsRaceDefault,
  onRevertToRaceDefault,
  onSetSavedDefaultAsFactory,
  onResetFactory,
  onSavePreset,
  onDeletePreset,
  onSaveSectionPreset,
  onDeleteSectionPreset,
  onApplyImportedSections,
  onSelectCarCount,
  onSelectStyle,
  onChangeCustomTrack,
  onNudgePack,
  onRestartDemo,
  onExitDemo,
}: PhysicsLabPanelProps) {
  const [collapsed, setCollapsed] = useState(
    () => typeof window !== 'undefined' && window.innerWidth < 768,
  );
  const [tab, setTab] = useState<LabTab>('speed');
  const [presetName, setPresetName] = useState('');
  const [sectionPresetName, setSectionPresetName] = useState('');
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  const [defaultSavedTabs, setDefaultSavedTabs] = useState<Partial<Record<LabTab, boolean>>>({});
  const [factorySavedTabs, setFactorySavedTabs] = useState<Partial<Record<LabTab, boolean>>>({});
  const [fullLoadSections, setFullLoadSections] = useState<Record<PhysicsSectionId, boolean>>({
    speed: true,
    physics: true,
    grip: true,
    track: true,
    camera: false,
    visuals: false,
  });
  const [exportSections, setExportSections] = useState<Record<PhysicsSectionId, boolean>>({
    speed: true,
    physics: true,
    grip: true,
    track: true,
    camera: true,
    visuals: true,
  });
  const [pendingImport, setPendingImport] = useState<PendingImportFile | null>(null);
  const [importSelection, setImportSelection] = useState<Record<PhysicsSectionId, boolean>>({
    speed: true,
    physics: true,
    grip: true,
    track: true,
    camera: false,
    visuals: false,
  });
  const [importAlsoSaveDefault, setImportAlsoSaveDefault] = useState(false);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const activeSection: PhysicsSectionId | null = tab === 'presets' ? null : tab;
  const activeSectionLabel = activeSection ? PHYSICS_SECTION_META[activeSection].label : 'All';
  const scopeIsApplied = activeSection
    ? physicsSectionEquals(config, defaultRaceConfig, activeSection)
    : isAppliedAsRaceDefault;
  const scopeDefaultIsFactory = activeSection
    ? physicsSectionEquals(defaultRaceConfig, factoryConfig, activeSection)
    : isSavedDefaultFactory;
  const showDefaultGreen = scopeIsApplied && Boolean(defaultSavedTabs[tab]);
  const showFactoryGreen = scopeDefaultIsFactory && Boolean(factorySavedTabs[tab]);

  const clearTabSaveFeedback = (sections: PhysicsSectionId[]) => {
    setDefaultSavedTabs((prev) => {
      const next = { ...prev, presets: false };
      for (const s of sections) next[s] = false;
      return next;
    });
  };

  const flashStatus = (msg: string) => {
    setStatusMessage(msg);
    window.setTimeout(() => {
      setStatusMessage((prev) => (prev === msg ? null : prev));
    }, 2600);
  };

  const handleSlider = (key: NumericPhysicsKey, value: number) => {
    const owner = PHYSICS_SECTION_IDS.find((s) => PHYSICS_SECTION_META[s].keys.includes(key));
    if (owner) clearTabSaveFeedback([owner]);
    onChangeConfig({ ...config, [key]: value });
  };

  const handleToggle = (key: 'transparentTrack' | 'transparentLoops' | 'transparentRails') => {
    clearTabSaveFeedback(['track']);
    onChangeConfig({ ...config, [key]: !config[key] });
  };

  const handleSavePresetSubmit = () => {
    const clean = presetName.trim() || `Setup ${savedPresets.length + 1}`;
    onSavePreset(clean);
    setPresetName('');
    flashStatus(`Saved full setup "${clean}"`);
  };

  const handleSaveSectionPresetSubmit = (section: PhysicsSectionId) => {
    const label = PHYSICS_SECTION_META[section].label;
    const clean =
      sectionPresetName.trim() || `${label} ${savedSectionPresets[section].length + 1}`;
    onSaveSectionPreset(section, clean);
    setSectionPresetName('');
    flashStatus(`Saved ${label} preset "${clean}"`);
  };

  const handleApplySectionPreset = (section: PhysicsSectionId, preset: SectionPreset) => {
    const isFactoryBuiltin = preset.id === `sec-${section}-factory`;
    const sourceValues = isFactoryBuiltin
      ? pickPhysicsSection(factoryConfig, section)
      : preset.values;
    const nextCfg = mergePhysicsSections(config, sourceValues, [section]);
    clearTabSaveFeedback([section]);
    onChangeConfig(nextCfg);
    if (preset.recommendedStyle) {
      onSelectStyle(preset.recommendedStyle);
      flashStatus(`Loaded ${PHYSICS_SECTION_META[section].label}: "${preset.name}" + hills track`);
    } else {
      flashStatus(`Loaded ${PHYSICS_SECTION_META[section].label}: "${preset.name}" (other tabs kept)`);
    }
  };

  const handleApplyFullPreset = (
    name: string,
    sourceConfig: PhysicsConfig,
    recommendedStyle?: string,
  ) => {
    const chosen = PHYSICS_SECTION_IDS.filter((sec) => fullLoadSections[sec]);
    if (chosen.length === 0) {
      flashStatus('Select at least one section above to load');
      return;
    }
    const nextCfg = mergePhysicsSections(config, sourceConfig, chosen);
    clearTabSaveFeedback(chosen);
    onChangeConfig(nextCfg);
    if (recommendedStyle) {
      onSelectStyle(recommendedStyle);
    }
    const skipped = PHYSICS_SECTION_IDS.filter((sec) => !fullLoadSections[sec]).map(
      (sec) => PHYSICS_SECTION_META[sec].label,
    );
    flashStatus(
      skipped.length > 0
        ? `Loaded "${name}" (kept ${skipped.join(', ')})`
        : `Loaded "${name}" (all sections)`,
    );
  };

  const handleExportJson = () => {
    const chosen = PHYSICS_SECTION_IDS.filter((sec) => exportSections[sec]);
    if (chosen.length === 0) {
      flashStatus('Select at least one section to export');
      return;
    }
    const saveObj = buildSectionedSaveFile(config, chosen);
    const payload = JSON.stringify(saveObj, null, 2);
    const blob = new Blob([payload], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download =
      chosen.length === PHYSICS_SECTION_IDS.length
        ? 'apex-diecast-setup.json'
        : `apex-diecast-${chosen.join('-')}.json`;
    a.click();
    URL.revokeObjectURL(url);
    flashStatus(`Exported ${chosen.length} section${chosen.length === 1 ? '' : 's'} to JSON`);
  };

  const handleImportFile = (e: ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      try {
        const parsedRaw = JSON.parse(String(reader.result));
        const parsed = parseSectionedSaveFile(parsedRaw);
        if (!parsed) {
          flashStatus('No valid settings sections found in file');
          return;
        }
        setImportSelection({
          speed: parsed.availableSections.includes('speed'),
          physics: parsed.availableSections.includes('physics'),
          grip: parsed.availableSections.includes('grip'),
          track: parsed.availableSections.includes('track'),
          camera: parsed.availableSections.includes('camera'),
          visuals: parsed.availableSections.includes('visuals'),
        });
        setImportAlsoSaveDefault(false);
        setPendingImport({
          fileName: file.name,
          sections: parsed.sections,
          availableSections: parsed.availableSections,
        });
        setTab('presets');
      } catch {
        flashStatus('Invalid JSON setup file');
      }
    };
    reader.readAsText(file);
    e.target.value = '';
  };

  const handleConfirmPendingImport = () => {
    if (!pendingImport) return;
    const chosen = pendingImport.availableSections.filter((sec) => importSelection[sec]);
    if (chosen.length === 0) {
      flashStatus('Choose at least one section to load');
      return;
    }
    const nextCfg = applyParsedFileSections(config, pendingImport.sections, chosen);
    onApplyImportedSections(nextCfg, chosen, importAlsoSaveDefault);
    const names = chosen.map((sec) => PHYSICS_SECTION_META[sec].label).join(', ');
    flashStatus(
      importAlsoSaveDefault ? `Loaded & saved defaults for: ${names}` : `Loaded sections: ${names}`,
    );
    setPendingImport(null);
  };

  const renderSliders = (list: SliderRowDef[]) => (
    <div className="space-y-3">
      {list.map((row) => {
        const val = config[row.key];
        return (
          <div key={row.key}>
            <div className="flex items-baseline justify-between gap-2 mb-0.5">
              <label
                htmlFor={`phys-${row.key}`}
                className="text-xs font-semibold text-slate-100 tracking-wide"
              >
                {row.label}
              </label>
              <span className="text-xs font-telemetry font-bold text-[#FACC15]">
                {row.format(val)}
              </span>
            </div>
            <input
              id={`phys-${row.key}`}
              type="range"
              min={row.min}
              max={row.max}
              step={row.step}
              value={val}
              onChange={(e) => handleSlider(row.key, Number(e.target.value))}
              className="sim-slider w-full cursor-pointer"
            />
            <div className="text-[10px] text-slate-400 leading-tight mt-0.5">{row.hint}</div>
          </div>
        );
      })}
    </div>
  );

  const renderSectionPresets = (section: PhysicsSectionId) => (
    <SectionPresetsBlock
      section={section}
      config={config}
      factoryConfig={factoryConfig}
      savedSectionPresets={savedSectionPresets}
      sectionPresetName={sectionPresetName}
      onChangeSectionPresetName={setSectionPresetName}
      onApplySectionPreset={handleApplySectionPreset}
      onSaveSectionPresetSubmit={handleSaveSectionPresetSubmit}
      onDeleteSectionPreset={onDeleteSectionPreset}
    />
  );

  return (
    <div className="fixed inset-y-0 right-0 z-25 pointer-events-none flex items-start justify-end p-3 sm:p-4">
      <div className="pointer-events-auto flex items-start gap-2 max-h-[calc(100vh-24px)]">
        <button
          type="button"
          onClick={() => setCollapsed((v) => !v)}
          aria-label={collapsed ? 'Open Physics Lab Panel' : 'Hide Physics Lab Panel'}
          className="min-h-[44px] px-3 rounded-lg border border-white/15 text-white hover:bg-slate-800 flex items-center gap-1.5 text-xs font-display font-bold shadow-xl cursor-pointer"
          style={{ backgroundColor: 'rgba(15, 23, 42, 0.92)' }}
        >
          {collapsed ? (
            <>
              <ChevronLeft className="w-4 h-4 text-[#FF5A0A]" />
              <Sliders className="w-3.5 h-3.5" />
              <span>Physics Lab</span>
            </>
          ) : (
            <ChevronRight className="w-4 h-4 text-slate-300" />
          )}
        </button>

        {!collapsed && (
          <aside
            aria-label="Physics Lab Controls"
            className="w-[calc(100vw-24px)] sm:w-[378px] max-h-[calc(100dvh-28px)] flex flex-col rounded-xl border border-white/15 text-white shadow-2xl overflow-hidden"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.93)' }}
          >
            {/* Header */}
            <div className="px-4 py-3 border-b border-slate-700/80 flex items-center justify-between gap-2 shrink-0">
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10px] font-semibold uppercase tracking-wider text-sky-400">
                  <Sliders className="w-3 h-3" />
                  <span>Physics Sandbox</span>
                </div>
                <h2 className="font-display font-bold text-base tracking-wide mt-0.5">Physics Lab</h2>
              </div>
              <div className="flex items-center gap-1">
                <button
                  type="button"
                  title="Fresh Endless Track"
                  onClick={onRestartDemo}
                  className="w-9 h-9 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 flex items-center justify-center cursor-pointer"
                >
                  <RotateCcw className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  title="Back to Main Menu"
                  onClick={onExitDemo}
                  className="w-9 h-9 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 flex items-center justify-center cursor-pointer"
                >
                  <Home className="w-4 h-4" />
                </button>
              </div>
            </div>

            {/* Sandbox Actions */}
            <div className="px-4 py-2.5 border-b border-slate-800 space-y-2 shrink-0 bg-slate-900/50">
              <div className="grid grid-cols-3 gap-1.5">
                <button
                  type="button"
                  onClick={() => onNudgePack('drop')}
                  className="py-2 px-2 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-semibold text-amber-300 cursor-pointer"
                >
                  Hop Test
                </button>
                <button
                  type="button"
                  onClick={() => onNudgePack('rail-kick')}
                  className="py-2 px-2 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-semibold text-orange-300 cursor-pointer"
                >
                  Rail Bump
                </button>
                <button
                  type="button"
                  onClick={() => onNudgePack('speed-pulse')}
                  className="py-2 px-2 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-semibold text-sky-300 flex items-center justify-center gap-1 cursor-pointer"
                >
                  <Zap className="w-3 h-3" />
                  <span>Pulse</span>
                </button>
              </div>

              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-1">
                  {CAR_COUNTS.map((cnt) => (
                    <button
                      key={cnt}
                      type="button"
                      onClick={() => onSelectCarCount(cnt)}
                      className={`w-7 h-7 rounded text-[11px] font-display font-bold border cursor-pointer ${
                        carCount === cnt
                          ? 'bg-[#0E72ED] border-sky-400 text-white'
                          : 'bg-slate-800 border-slate-700 text-slate-400 hover:text-white'
                      }`}
                    >
                      {cnt}
                    </button>
                  ))}
                </div>
                <select
                  aria-label="Upcoming Track Feature Style"
                  value={courseStyleId === 'endless-no-finish' ? 'anything' : courseStyleId}
                  onChange={(e) => onSelectStyle(e.target.value)}
                  className="h-7 px-2 rounded bg-slate-800 border border-slate-700 text-[11px] text-slate-200 font-medium cursor-pointer"
                >
                  {COURSE_PRESETS.filter((p) => p.id !== 'endless-no-finish').map((p) => (
                    <option key={p.id} value={p.id}>
                      Stream: {p.name}
                    </option>
                  ))}
                </select>
              </div>
              {courseStyleId === 'custom' && (
                <CustomTrackSliders
                  config={customTrack}
                  onChange={onChangeCustomTrack}
                  hideFinishControls
                  compact
                />
              )}
            </div>

            {/* Category Tabs */}
            <div className="grid grid-cols-7 border-b border-slate-700/80 shrink-0 text-[10px] font-display font-bold">
              {(
                [
                  { id: 'speed', label: 'Speed' },
                  { id: 'physics', label: 'Physics' },
                  { id: 'grip', label: 'Grip' },
                  { id: 'track', label: 'Track' },
                  { id: 'camera', label: 'Cam' },
                  { id: 'visuals', label: 'Visuals' },
                  { id: 'presets', label: 'Presets' },
                ] as const
              ).map((item) => {
                const active = tab === item.id;
                const isDirty =
                  item.id !== 'presets' && !physicsSectionEquals(config, defaultRaceConfig, item.id);
                return (
                  <button
                    key={item.id}
                    type="button"
                    onClick={() => {
                      setTab(item.id);
                      setSectionPresetName('');
                    }}
                    className={`relative py-2 px-0.5 border-b-2 transition-colors cursor-pointer whitespace-nowrap flex items-center justify-center gap-0.5 ${
                      active
                        ? 'border-[#FF5A0A] text-white bg-white/5'
                        : 'border-transparent text-slate-400 hover:text-slate-200'
                    }`}
                  >
                    <span>{item.label}</span>
                    {isDirty && (
                      <span
                        className="w-1.5 h-1.5 rounded-full bg-[#FF5A0A] shrink-0"
                        title={`Unsaved ${item.label} changes`}
                      />
                    )}
                  </button>
                );
              })}
            </div>

            {/* Scrollable Body */}
            <div className="flex-1 overflow-y-auto px-4 py-3.5">
              {tab === 'speed' && (
                <div>
                  {renderSliders(SPEED_SLIDERS)}
                  {renderSectionPresets('speed')}
                </div>
              )}
              {tab === 'physics' && (
                <div>
                  {renderSliders(PHYSICS_SLIDERS)}
                  {renderSectionPresets('physics')}
                </div>
              )}
              {tab === 'grip' && (
                <div>
                  {renderSliders(GRIP_SLIDERS)}
                  {renderSectionPresets('grip')}
                </div>
              )}
              {tab === 'camera' && (
                <div>
                  <CameraAxesControl
                    values={config}
                    defaultValues={factoryConfig}
                    showQuickAngles={false}
                    onChange={(patch) => {
                      clearTabSaveFeedback(['camera']);
                      onChangeConfig({ ...config, ...patch });
                    }}
                  />
                  {renderSectionPresets('camera')}
                </div>
              )}
              {tab === 'visuals' && (
                <div>
                  <VisualsControl
                    values={config}
                    defaultValues={factoryConfig}
                    onChange={(patch) => {
                      clearTabSaveFeedback(['visuals']);
                      onChangeConfig({ ...config, ...patch });
                    }}
                  />
                  {renderSectionPresets('visuals')}
                </div>
              )}
              {tab === 'track' && (
                <div>
                  <div className="space-y-4">
                    {renderSliders(TRACK_SLIDERS)}
                    <div className="pt-3 border-t border-slate-800 space-y-2.5">
                      <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-400">
                        Clear Plastic Visibility
                      </div>
                      {(
                        [
                          {
                            key: 'transparentTrack' as const,
                            label: 'Clear Plastic Track',
                            hint: 'Translucent orange track deck so cars and ocean pop cleanly',
                          },
                          {
                            key: 'transparentLoops' as const,
                            label: 'Clear Plastic Loops',
                            hint: 'See cars cleanly through the top of loop-the-loops',
                          },
                          {
                            key: 'transparentRails' as const,
                            label: 'Clear Plastic Fences',
                            hint: 'See-through side guardrails with crisp orange top rims',
                          },
                        ] as const
                      ).map((item) => {
                        const enabled = config[item.key];
                        return (
                          <div
                            key={item.key}
                            className="flex items-center justify-between gap-3 px-2.5 py-2 rounded bg-slate-800/75 border border-slate-700/80"
                          >
                            <div className="min-w-0">
                              <div className="text-xs font-semibold text-slate-100 leading-tight">
                                {item.label}
                              </div>
                              <div className="text-[10px] text-slate-400 leading-tight mt-0.5">
                                {item.hint}
                              </div>
                            </div>
                            <button
                              type="button"
                              role="switch"
                              aria-checked={enabled}
                              aria-label={item.label}
                              onClick={() => handleToggle(item.key)}
                              className={`relative w-10 h-5 rounded-full transition-colors shrink-0 cursor-pointer ${
                                enabled ? 'bg-[#FF5A0A]' : 'bg-slate-700'
                              }`}
                            >
                              <span
                                className={`block w-4 h-4 rounded-full bg-white shadow transform transition-transform ${
                                  enabled ? 'translate-x-5.5' : 'translate-x-0.5'
                                }`}
                              />
                            </button>
                          </div>
                        );
                      })}
                    </div>
                  </div>
                  {renderSectionPresets('track')}
                </div>
              )}
              {tab === 'presets' && (
                <PresetsTab
                  factoryConfig={factoryConfig}
                  savedPresets={savedPresets}
                  presetName={presetName}
                  fullLoadSections={fullLoadSections}
                  exportSections={exportSections}
                  pendingImport={pendingImport}
                  importSelection={importSelection}
                  importAlsoSaveDefault={importAlsoSaveDefault}
                  fileInputRef={fileInputRef}
                  onChangePresetName={setPresetName}
                  onToggleFullLoadSection={(sec) =>
                    setFullLoadSections((prev) => ({ ...prev, [sec]: !prev[sec] }))
                  }
                  onToggleExportSection={(sec) =>
                    setExportSections((prev) => ({ ...prev, [sec]: !prev[sec] }))
                  }
                  onExportJson={handleExportJson}
                  onImportFile={handleImportFile}
                  onCancelPendingImport={() => setPendingImport(null)}
                  onSetAllImportSelection={(checked) => {
                    if (!pendingImport) return;
                    const next = { ...importSelection };
                    for (const sec of pendingImport.availableSections) next[sec] = checked;
                    setImportSelection(next);
                  }}
                  onSetImportSection={(sec, checked) =>
                    setImportSelection((prev) => ({ ...prev, [sec]: checked }))
                  }
                  onChangeImportAlsoSaveDefault={setImportAlsoSaveDefault}
                  onConfirmPendingImport={handleConfirmPendingImport}
                  onApplyFullPreset={handleApplyFullPreset}
                  onSavePresetSubmit={handleSavePresetSubmit}
                  onDeletePreset={onDeletePreset}
                />
              )}
            </div>

            {/* Sticky Footer */}
            <div className="px-4 py-3 border-t border-slate-700/80 bg-slate-900/80 space-y-2 shrink-0">
              {statusMessage && (
                <div className="text-[11px] font-semibold text-sky-300 text-center">
                  {statusMessage}
                </div>
              )}
              <div className="flex items-stretch gap-1.5">
                <button
                  type="button"
                  data-apply-default="true"
                  onClick={() => {
                    onApplyAsRaceDefault(activeSection ?? undefined);
                    setStatusMessage(null);
                    setDefaultSavedTabs((prev) => ({ ...prev, [tab]: true }));
                    setFactorySavedTabs((prev) => ({ ...prev, [tab]: false }));
                  }}
                  className={`flex-1 py-2.5 px-3 rounded-md font-display font-bold text-xs tracking-wide flex items-center justify-center gap-1.5 transition-colors cursor-pointer ${
                    showDefaultGreen
                      ? 'bg-emerald-600 hover:bg-emerald-500 text-white'
                      : scopeIsApplied
                        ? 'bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-300'
                        : 'bg-[#FF5A0A] hover:bg-[#EA4C00] text-white'
                  }`}
                >
                  <Check className="w-4 h-4 shrink-0" />
                  <span className="truncate">
                    {showDefaultGreen
                      ? `${activeSectionLabel} Saved as Default`
                      : scopeIsApplied
                        ? `${activeSectionLabel} at Default`
                        : `Apply ${activeSectionLabel} as Default`}
                  </span>
                </button>
                <button
                  type="button"
                  data-discard-default="true"
                  disabled={scopeIsApplied}
                  aria-label={`Discard unsaved ${activeSectionLabel} changes and revert to Race Default`}
                  title={`Discard unsaved ${activeSectionLabel} changes and revert to Race Default`}
                  onClick={() => {
                    onRevertToRaceDefault(activeSection ?? undefined);
                    clearTabSaveFeedback(activeSection ? [activeSection] : PHYSICS_SECTION_IDS);
                    setStatusMessage(null);
                  }}
                  className={`w-10 rounded-md border flex items-center justify-center transition-colors shrink-0 ${
                    scopeIsApplied
                      ? 'bg-slate-800/50 border-slate-700/60 text-slate-600 cursor-not-allowed'
                      : 'bg-slate-800 hover:bg-rose-600 border-slate-600 hover:border-rose-400 text-slate-200 hover:text-white cursor-pointer'
                  }`}
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="grid grid-cols-2 gap-1.5">
                <button
                  type="button"
                  onClick={() => {
                    onResetFactory(activeSection ?? undefined);
                    clearTabSaveFeedback(activeSection ? [activeSection] : PHYSICS_SECTION_IDS);
                    setStatusMessage(null);
                  }}
                  className="py-1.5 px-2 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-semibold text-slate-300 cursor-pointer truncate"
                >
                  Reset {activeSectionLabel} Factory
                </button>
                <button
                  type="button"
                  data-set-factory="true"
                  onClick={() => {
                    onSetSavedDefaultAsFactory(activeSection ?? undefined);
                    setStatusMessage(null);
                    setFactorySavedTabs((prev) => ({ ...prev, [tab]: true }));
                  }}
                  className={`py-1.5 px-2 rounded-md border text-[11px] font-semibold cursor-pointer transition-colors truncate ${
                    showFactoryGreen
                      ? 'bg-emerald-600/25 border-emerald-500 text-emerald-300 hover:bg-emerald-600/35'
                      : scopeDefaultIsFactory
                        ? 'bg-slate-800/70 border-slate-700 text-slate-400 hover:bg-slate-700 hover:text-slate-200'
                        : 'bg-slate-800 hover:bg-slate-700 border-amber-500/60 text-amber-300'
                  }`}
                >
                  {showFactoryGreen
                    ? `${activeSectionLabel} Saved as Factory`
                    : scopeDefaultIsFactory
                      ? `${activeSectionLabel} = Factory`
                      : `Save ${activeSectionLabel} as Factory`}
                </button>
              </div>
            </div>
          </aside>
        )}
      </div>
    </div>
  );
}
