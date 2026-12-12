import {
  Check,
  ChevronLeft,
  ChevronRight,
  Download,
  Home,
  RotateCcw,
  Save,
  Sliders,
  Trash2,
  Upload,
  X,
  Zap,
} from 'lucide-react';
import { useRef, useState } from 'react';
import { speedToScaleKmh } from '../sim/carPhysics';
import { COURSE_PRESETS } from '../sim/tracks';
import type {
  CarCountSetting,
  CustomTrackConfig,
  PhysicsConfig,
  PhysicsPreset,
  PhysicsSectionId,
  SectionPreset,
} from '../sim/types';
import {
  applyParsedFileSections,
  buildSectionedSaveFile,
  BUILTIN_PHYSICS_PRESETS,
  BUILTIN_SECTION_PRESETS,
  mergePhysicsSections,
  parseSectionedSaveFile,
  PHYSICS_SECTION_IDS,
  PHYSICS_SECTION_META,
  physicsSectionEquals,
  pickPhysicsSection,
} from '../utils/storage';
import { CameraAxesControl } from './CameraAxesControl';
import { CustomTrackSliders } from './CustomTrackSliders';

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
  distanceMeters: number;
  speedKmh: number;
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

interface PendingImportFile {
  fileName: string;
  sections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>>;
  availableSections: PhysicsSectionId[];
}

function summarizeSectionValues(
  section: PhysicsSectionId,
  values: Partial<PhysicsConfig>,
): string {
  if (section === 'speed') {
    const parts: string[] = [];
    if (values.gravity !== undefined) parts.push(`G ${values.gravity.toFixed(1)}`);
    if (values.boosterStrength !== undefined)
      parts.push(`Boost ${Math.round(values.boosterStrength * 100)}%`);
    if (values.rubberBanding !== undefined)
      parts.push(`RB ${Math.round(values.rubberBanding * 100)}%`);
    return parts.join(' · ') || 'Speed settings';
  }
  if (section === 'physics') {
    const parts: string[] = [];
    if (values.carWeight !== undefined) parts.push(`Wt ${values.carWeight.toFixed(2)}×`);
    if (values.bounceRestitution !== undefined)
      parts.push(`Bounce ${Math.round(values.bounceRestitution * 100)}%`);
    if (values.angularDamping !== undefined) parts.push(`Damp ${values.angularDamping.toFixed(2)}`);
    return parts.join(' · ') || 'Physics settings';
  }
  if (section === 'grip') {
    const parts: string[] = [];
    if (values.flipPrevention !== undefined)
      parts.push(`Flip ${Math.round(values.flipPrevention * 100)}%`);
    if (values.sideSlideScale !== undefined)
      parts.push(`Slide ${Math.round(values.sideSlideScale * 100)}%`);
    if (values.downforce !== undefined) parts.push(`Aero ${values.downforce.toFixed(2)}×`);
    return parts.join(' · ') || 'Grip settings';
  }
  if (section === 'track') {
    const parts: string[] = [];
    if (values.trackLanes !== undefined) parts.push(`${Math.round(values.trackLanes)} Lanes`);
    if (values.railHeight !== undefined) parts.push(`Rail ${values.railHeight.toFixed(2)}`);
    if (values.transparentLoops !== undefined || values.transparentRails !== undefined) {
      parts.push(
        values.transparentLoops || values.transparentRails ? 'Clear Plastic' : 'Solid Plastic',
      );
    }
    return parts.join(' · ') || 'Track settings';
  }
  const x = values.cameraSide ?? 0;
  const y = values.cameraHeight ?? 7;
  const z = values.cameraBack ?? 4.4;
  const xTxt = Math.abs(x) < 0.05 ? 'Center' : x > 0 ? `R ${x.toFixed(1)}` : `L ${Math.abs(x).toFixed(1)}`;
  const zTxt = Math.abs(z) < 0.05 ? 'Side' : z > 0 ? `Back ${z.toFixed(1)}` : `Front ${Math.abs(z).toFixed(1)}`;
  return `X ${xTxt} · Y ${y.toFixed(1)}m · Z ${zTxt}`;
}

type NumericPhysicsKey = {
  [K in keyof PhysicsConfig]: PhysicsConfig[K] extends number ? K : never;
}[keyof PhysicsConfig];

interface SliderRowDef {
  key: NumericPhysicsKey;
  label: string;
  hint: string;
  min: number;
  max: number;
  step: number;
  format: (v: number) => string;
}

const SPEED_SLIDERS: SliderRowDef[] = [
  {
    key: 'gravity',
    label: 'Gravity',
    hint: 'Downhill pull & jump fall speed',
    min: 6,
    max: 32,
    step: 0.5,
    format: (v) => `${v.toFixed(1)} m/s²`,
  },
  {
    key: 'boosterStrength',
    label: 'Booster Power',
    hint: 'Motorized flywheel launch speed',
    min: 0.5,
    max: 1.6,
    step: 0.05,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'minCarSpeed',
    label: 'Minimum Car Speed',
    hint: 'Triggers catch-up burst below this speed',
    min: 0,
    max: 18,
    step: 0.5,
    format: (v) => (v <= 0.1 ? 'Off' : `${Math.round(speedToScaleKmh(v))} km/h`),
  },
  {
    key: 'rubberBanding',
    label: 'Rubber-Banding',
    hint: '0% = none at all, 100% = cars stay clustered',
    min: 0,
    max: 1,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off (0%)' : v >= 0.99 ? 'Clustered (100%)' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'demoTimeScale',
    label: 'Simulation Speed',
    hint: 'Slow-mo to real-time playback',
    min: 0.35,
    max: 1.4,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
];

const PHYSICS_SLIDERS: SliderRowDef[] = [
  {
    key: 'carWeight',
    label: 'Car Weight',
    hint: 'Die-cast mass & inertia',
    min: 0.5,
    max: 2.0,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'rollingResistance',
    label: 'Rolling Friction',
    hint: 'Axle & wheel drag on plastic track',
    min: 0.1,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'airDrag',
    label: 'Momentum / Air Drag',
    hint: 'High-speed aerodynamic resistance',
    min: 0.1,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'bounceRestitution',
    label: 'Landing Bounce',
    hint: 'Elastic rebound off deck & rails',
    min: 0.05,
    max: 0.85,
    step: 0.02,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'angularDamping',
    label: 'Rotation Damping',
    hint: 'Pitch, roll & tumble stabilization',
    min: 0.1,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}`,
  },
];

const GRIP_SLIDERS: SliderRowDef[] = [
  {
    key: 'flipPrevention',
    label: 'Flip Prevention',
    hint: '0% = off, higher % = faster leveling onto wheels',
    min: 0,
    max: 1,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off (0%)' : v >= 0.99 ? 'Max Speed (100%)' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'sideSlideScale',
    label: 'Angled Track Sliding',
    hint: '0% = zero sideways slide, 100% = real-life',
    min: 0,
    max: 1,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'None' : v >= 0.99 ? 'Real-Life' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'edgeAvoidance',
    label: 'Edge & Open-Lane Steer',
    hint: 'Gently steers off outer edges into free lanes',
    min: 0,
    max: 1.5,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off' : `${v.toFixed(2)}×`),
  },
  {
    key: 'lateralDamping',
    label: 'Lateral Damping',
    hint: 'Sideways slide calming force',
    min: 0.2,
    max: 3.0,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}`,
  },
  {
    key: 'downforce',
    label: 'Aero Downforce',
    hint: 'Speed-based track push-down',
    min: 0,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'crestGrip',
    label: 'Crest Adhesion',
    hint: '0 = pure real-life zero glue',
    min: 0,
    max: 25,
    step: 0.5,
    format: (v) => `${v.toFixed(1)}`,
  },
];

const TRACK_SLIDERS: SliderRowDef[] = [
  {
    key: 'trackLanes',
    label: 'Track Width (Lanes)',
    hint: '1 = single-file chute, 10 = mega highway',
    min: 1,
    max: 10,
    step: 1,
    format: (v) => `${Math.round(v)} ${Math.round(v) === 1 ? 'Lane' : 'Lanes'}`,
  },
  {
    key: 'railHeight',
    label: 'Side Rail Height',
    hint: 'Orange wall height on track',
    min: 0.25,
    max: 1.0,
    step: 0.02,
    format: (v) => `${v.toFixed(2)}`,
  },
  {
    key: 'railVaultThreshold',
    label: 'Rail Vault Threshold',
    hint: 'Sideways hit needed to jump rail',
    min: 5,
    max: 25,
    step: 0.5,
    format: (v) => `${v.toFixed(1)}`,
  },
];

const CAR_COUNTS: CarCountSetting[] = [1, 3, 6, 8, 12];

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
  distanceMeters,
  speedKmh,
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
  const [collapsed, setCollapsed] = useState(false);
  const [tab, setTab] = useState<LabTab>('speed');
  const [presetName, setPresetName] = useState('');
  const [sectionPresetName, setSectionPresetName] = useState('');
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  // Track per-tab green save confirmations so saving one tab never makes other tabs look green
  const [defaultSavedTabs, setDefaultSavedTabs] = useState<Partial<Record<LabTab, boolean>>>({});
  const [factorySavedTabs, setFactorySavedTabs] = useState<Partial<Record<LabTab, boolean>>>({});
  // Sections included when loading a full setup from the Presets tab (Camera OFF by default so your camera stays safe!)
  const [fullLoadSections, setFullLoadSections] = useState<Record<PhysicsSectionId, boolean>>({
    speed: true,
    physics: true,
    grip: true,
    track: true,
    camera: false,
  });
  // Sections included when exporting a sectioned JSON file
  const [exportSections, setExportSections] = useState<Record<PhysicsSectionId, boolean>>({
    speed: true,
    physics: true,
    grip: true,
    track: true,
    camera: true,
  });
  // Pending uploaded JSON waiting for the user to pick which sections to load
  const [pendingImport, setPendingImport] = useState<PendingImportFile | null>(null);
  const [importSelection, setImportSelection] = useState<Record<PhysicsSectionId, boolean>>({
    speed: true,
    physics: true,
    grip: true,
    track: true,
    camera: false,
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

  const handleToggle = (key: 'transparentLoops' | 'transparentRails') => {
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

  const handleImportFile = (e: React.ChangeEvent<HTMLInputElement>) => {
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
        const initialSel: Record<PhysicsSectionId, boolean> = {
          speed: parsed.availableSections.includes('speed'),
          physics: parsed.availableSections.includes('physics'),
          grip: parsed.availableSections.includes('grip'),
          track: parsed.availableSections.includes('track'),
          // If the file ONLY has camera, check it by default; otherwise leave all available checked so user can untick what to keep!
          camera: parsed.availableSections.includes('camera'),
        };
        setImportSelection(initialSel);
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
      importAlsoSaveDefault
        ? `Loaded & saved defaults for: ${names}`
        : `Loaded sections: ${names}`,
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
              className="w-full h-1.5 accent-[#FF5A0A] cursor-pointer"
            />
            <div className="text-[10px] text-slate-400 leading-tight mt-0.5">{row.hint}</div>
          </div>
        );
      })}
    </div>
  );

  const renderSectionPresetsBlock = (section: PhysicsSectionId) => {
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

        {/* Built-in Presets for This Tab */}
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
                onClick={() => handleApplySectionPreset(section, preset)}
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

        {/* Save Current Tab Values as a Tab-Only Preset */}
        <div className="flex gap-1.5">
          <input
            type="text"
            value={sectionPresetName}
            onChange={(e) => setSectionPresetName(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') handleSaveSectionPresetSubmit(section);
            }}
            placeholder={`Save ${meta.label} preset...`}
            maxLength={36}
            className="flex-1 min-w-0 px-2 py-1 rounded bg-slate-800 border border-slate-600 text-[11px] text-white placeholder-slate-500 focus:outline-none focus:border-sky-400"
          />
          <button
            type="button"
            onClick={() => handleSaveSectionPresetSubmit(section)}
            className="px-2.5 py-1 rounded bg-[#0E72ED] hover:bg-[#0B5EC7] text-white text-[11px] font-display font-bold flex items-center gap-1 cursor-pointer shrink-0"
          >
            <Save className="w-3 h-3" />
            <span>Save</span>
          </button>
        </div>

        {/* User Saved Presets for This Tab */}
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
                    onClick={() => handleApplySectionPreset(section, preset)}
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
  };

  return (
    <div className="fixed inset-y-0 right-0 z-25 pointer-events-none flex items-start justify-end p-3 sm:p-4">
      <div className="pointer-events-auto flex items-start gap-2 max-h-[calc(100vh-24px)]">
        {/* Collapse/Expand Drawer Toggle */}
        <button
          type="button"
          tabIndex={-1}
          onClick={(e) => {
            e.currentTarget.blur();
            setCollapsed((v) => !v);
          }}
          aria-label={collapsed ? 'Open Physics Lab Panel' : 'Hide Physics Lab Panel'}
          className="h-10 px-2.5 rounded-md border border-white/15 text-white hover:bg-slate-800 flex items-center gap-1.5 text-xs font-display font-bold shadow-xl cursor-pointer"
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
            className="w-[335px] sm:w-[356px] max-h-[calc(100vh-28px)] flex flex-col rounded-lg border border-white/15 text-white shadow-2xl overflow-hidden"
            style={{ backgroundColor: 'rgba(15, 23, 42, 0.93)' }}
          >
            {/* Header */}
            <div className="px-4 py-3 border-b border-slate-700/80 flex items-center justify-between gap-2 shrink-0">
              <div className="min-w-0">
                <div className="flex items-center gap-1.5 text-[10px] font-semibold uppercase tracking-wider text-sky-400">
                  <Sliders className="w-3 h-3" />
                  <span>Endless Demo Track</span>
                </div>
                <div className="flex items-baseline gap-2.5 mt-0.5">
                  <h2 className="font-display font-bold text-base tracking-wide">Physics Lab</h2>
                  <span className="font-telemetry text-xs text-slate-400">
                    {distanceMeters}m · {speedKmh} km/h
                  </span>
                </div>
              </div>
              <div className="flex items-center gap-1">
                <button
                  type="button"
                  tabIndex={-1}
                  title="Fresh Endless Track"
                  onClick={(e) => {
                    e.currentTarget.blur();
                    onRestartDemo();
                  }}
                  className="w-8 h-8 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 flex items-center justify-center cursor-pointer"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                </button>
                <button
                  type="button"
                  tabIndex={-1}
                  title="Back to Main Menu"
                  onClick={(e) => {
                    e.currentTarget.blur();
                    onExitDemo();
                  }}
                  className="w-8 h-8 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 flex items-center justify-center cursor-pointer"
                >
                  <Home className="w-3.5 h-3.5" />
                </button>
              </div>
            </div>

            {/* Live Sandbox Test Actions + Pack Size & Stream Style */}
            <div className="px-4 py-2.5 border-b border-slate-800 space-y-2 shrink-0 bg-slate-900/50">
              <div className="grid grid-cols-3 gap-1.5">
                <button
                  type="button"
                  tabIndex={-1}
                  onClick={(e) => {
                    e.currentTarget.blur();
                    onNudgePack('drop');
                  }}
                  className="py-1.5 px-2 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-semibold text-amber-300 cursor-pointer"
                >
                  Hop Test
                </button>
                <button
                  type="button"
                  tabIndex={-1}
                  onClick={(e) => {
                    e.currentTarget.blur();
                    onNudgePack('rail-kick');
                  }}
                  className="py-1.5 px-2 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-semibold text-orange-300 cursor-pointer"
                >
                  Rail Bump
                </button>
                <button
                  type="button"
                  tabIndex={-1}
                  onClick={(e) => {
                    e.currentTarget.blur();
                    onNudgePack('speed-pulse');
                  }}
                  className="py-1.5 px-2 rounded bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-semibold text-sky-300 flex items-center justify-center gap-1 cursor-pointer"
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
                      tabIndex={-1}
                      onClick={(e) => {
                        e.currentTarget.blur();
                        onSelectCarCount(cnt);
                      }}
                      className={`w-7 h-6 rounded text-[11px] font-display font-bold border cursor-pointer ${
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
                  className="h-6 px-2 rounded bg-slate-800 border border-slate-700 text-[11px] text-slate-200 font-medium cursor-pointer"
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

            {/* Category Tabs (6 clean focused groups with unsaved dot indicators) */}
            <div className="grid grid-cols-6 border-b border-slate-700/80 shrink-0 text-[11px] font-display font-bold">
              {(
                [
                  { id: 'speed', label: 'Speed' },
                  { id: 'physics', label: 'Physics' },
                  { id: 'grip', label: 'Grip' },
                  { id: 'track', label: 'Track' },
                  { id: 'camera', label: 'Cam' },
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
                    tabIndex={-1}
                    onClick={(e) => {
                      e.currentTarget.blur();
                      setTab(item.id);
                      setSectionPresetName('');
                    }}
                    className={`relative py-2 px-0.5 border-b-2 transition-colors cursor-pointer whitespace-nowrap flex items-center justify-center gap-1 ${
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
                  {renderSectionPresetsBlock('speed')}
                </div>
              )}
              {tab === 'physics' && (
                <div>
                  {renderSliders(PHYSICS_SLIDERS)}
                  {renderSectionPresetsBlock('physics')}
                </div>
              )}
              {tab === 'grip' && (
                <div>
                  {renderSliders(GRIP_SLIDERS)}
                  {renderSectionPresetsBlock('grip')}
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
                  {renderSectionPresetsBlock('camera')}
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
                  {renderSectionPresetsBlock('track')}
                </div>
              )}
              {tab === 'presets' && (
                <div className="space-y-4">
                  {/* Interactive Section Picker when Importing a JSON File */}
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
                          <div className="text-[10px] text-slate-300 truncate">
                            {pendingImport.fileName}
                          </div>
                        </div>
                        <button
                          type="button"
                          aria-label="Cancel file import"
                          onClick={() => setPendingImport(null)}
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
                            onClick={() => {
                              const next = { ...importSelection };
                              for (const sec of pendingImport.availableSections) next[sec] = true;
                              setImportSelection(next);
                            }}
                            className="text-sky-300 hover:text-sky-200 font-semibold cursor-pointer"
                          >
                            All
                          </button>
                          <button
                            type="button"
                            onClick={() => {
                              const next = { ...importSelection };
                              for (const sec of pendingImport.availableSections) next[sec] = false;
                              setImportSelection(next);
                            }}
                            className="text-slate-300 hover:text-white font-semibold cursor-pointer"
                          >
                            None
                          </button>
                        </div>
                      </div>

                      <div className="space-y-1.5">
                        {pendingImport.availableSections.map((sec) => {
                          const checked = importSelection[sec];
                          const preview = summarizeSectionValues(
                            sec,
                            pendingImport.sections[sec] ?? {},
                          );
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
                                onChange={(e) =>
                                  setImportSelection((prev) => ({
                                    ...prev,
                                    [sec]: e.target.checked,
                                  }))
                                }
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
                          onChange={(e) => setImportAlsoSaveDefault(e.target.checked)}
                          className="accent-[#FF5A0A] cursor-pointer"
                        />
                        <span>Also save loaded sections as Race Default</span>
                      </label>

                      <div className="grid grid-cols-2 gap-1.5 pt-0.5">
                        <button
                          type="button"
                          onClick={handleConfirmPendingImport}
                          className="py-1.5 px-2.5 rounded bg-[#FF5A0A] hover:bg-[#EA4C00] text-white text-xs font-display font-bold cursor-pointer"
                        >
                          Load Selected (
                          {
                            pendingImport.availableSections.filter((s) => importSelection[s])
                              .length
                          }
                          )
                        </button>
                        <button
                          type="button"
                          onClick={() => setPendingImport(null)}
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
                            onClick={() =>
                              setExportSections((prev) => ({ ...prev, [sec]: !prev[sec] }))
                            }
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
                        onClick={handleExportJson}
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
                        onChange={handleImportFile}
                        className="hidden"
                      />
                    </div>
                  </div>

                  {/* Section Filter for Full-Setup Profiles (Camera OFF by default so your camera stays safe!) */}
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
                            onClick={() =>
                              setFullLoadSections((prev) => ({ ...prev, [sec]: !prev[sec] }))
                            }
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

                  {/* Built-In Multi-Section Starter Profiles */}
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
                            const srcCfg =
                              preset.id === 'builtin-balanced' ? factoryConfig : preset.config;
                            handleApplyFullPreset(preset.name, srcCfg, preset.recommendedStyle);
                          }}
                          className="text-left px-2.5 py-2 rounded bg-slate-800/80 hover:bg-slate-700 border border-slate-700 text-xs font-display font-semibold text-slate-100 cursor-pointer"
                        >
                          {preset.name}
                        </button>
                      ))}
                    </div>
                  </div>

                  {/* Save Full Multi-Section Setup */}
                  <div className="pt-2 border-t border-slate-800 space-y-2.5">
                    <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-400">
                      Save Full Bundle ({savedPresets.length})
                    </div>
                    <div className="flex gap-1.5">
                      <input
                        type="text"
                        value={presetName}
                        onChange={(e) => setPresetName(e.target.value)}
                        onKeyDown={(e) => {
                          if (e.key === 'Enter') handleSavePresetSubmit();
                        }}
                        placeholder="e.g. Weekend Show Setup"
                        maxLength={40}
                        className="flex-1 min-w-0 px-2.5 py-1.5 rounded bg-slate-800 border border-slate-600 text-xs text-white placeholder-slate-500 focus:outline-none focus:border-sky-400"
                      />
                      <button
                        type="button"
                        onClick={handleSavePresetSubmit}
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
                            <span className="text-xs font-semibold text-white truncate">
                              {preset.name}
                            </span>
                            <div className="flex items-center gap-1 shrink-0">
                              <button
                                type="button"
                                onClick={() => handleApplyFullPreset(preset.name, preset.config)}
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
              )}
            </div>

            {/* Sticky Footer: Strictly Scoped to Active Tab (or All when on Presets tab) */}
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
