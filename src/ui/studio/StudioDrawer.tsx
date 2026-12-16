import {
  ArrowLeft,
  ArrowUp,
  Camera,
  Download,
  Flame,
  Gauge,
  Globe,
  Moon,
  Palette,
  RotateCcw,
  Route,
  Save,
  Shuffle,
  SlidersHorizontal,
  Sparkles,
  Sun,
  Sunset,
  Trash2,
  Tv,
  Upload,
  Volume2,
  X,
  Zap,
} from 'lucide-react';
import { useRef, useState } from 'react';
import {
  BUILTIN_PHYSICS_PRESETS,
  BUILTIN_SECTION_PRESETS,
  COURSE_PRESETS,
  DEFAULT_CUSTOM_CAMERA_RIG,
  parseShowPresetJson,
  serializeShowPreset,
} from '../../storage';
import type { RecorderStatus } from '../../rendering/recorder/types';
import type {
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  LightingMode,
  PhysicsConfig,
  ShowPreset,
  SoundPackId,
  ViewportFraming,
} from '../../types';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { GraphicsQualityControl } from '../controls/GraphicsQualityControl';
import { VisualsControl } from '../controls/VisualsControl';
import {
  GRIP_SLIDERS,
  PHYSICS_SLIDERS,
  SPEED_SLIDERS,
  TRACK_SLIDERS,
  type SliderRowDef,
} from '../controls/physicsLab/sliderDefs';
import type { StudioTabId } from '../menus/QuickDrawer';
import { CameraDirectorTab } from './CameraDirectorTab';
import { PackBuilder } from './PackBuilder';
import { RecorderBar } from './RecorderBar';
import { SeedLockControl } from './SeedLockControl';

interface StudioDrawerProps {
  activeShow: ShowPreset;
  savedShows: ShowPreset[];
  initialTab?: StudioTabId;
  currentSeed?: number;
  viewportFraming?: ViewportFraming;
  cleanRecordingMode?: boolean;
  recorderSupported?: boolean;
  recorderStatus?: RecorderStatus;
  recordedSeconds?: number;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onLoadShow: (preset: ShowPreset) => void;
  onSaveShowAs: (name: string) => void;
  onDeleteShow: (id: string) => void;
  onResetFactory: () => void;
  onNudgePack: (kind: 'drop' | 'rail-kick' | 'speed-pulse') => void;
  onRestartShow: () => void;
  onShuffleTrack: () => void;
  onToggleSeedLock?: () => void;
  onApplySeed?: (seed: number) => void;
  onReplaySeed?: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onTabChange?: (tab: StudioTabId) => void;
  onOpenPublishModal?: () => void;
  onSendToTv?: (preset: ShowPreset) => void;
  savedTvRoomCode?: string | null;
  onCloseToQuickDrawer: () => void;
  onCloseToLive: () => void;
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}

const STUDIO_TABS: Array<{ id: StudioTabId; label: string }> = [
  { id: 'show', label: 'Show' },
  { id: 'track', label: 'Track' },
  { id: 'physics', label: 'Physics' },
  { id: 'visuals', label: 'Visuals' },
  { id: 'camera', label: 'Camera' },
];

const LIGHTING_OPTIONS: Array<{ id: LightingMode; label: string }> = [
  { id: 'day', label: 'Day' },
  { id: 'sunset', label: 'Sunset' },
  { id: 'night', label: 'Night' },
];

const SOUND_PACK_OPTIONS: Array<{ id: SoundPackId; label: string }> = [
  { id: 'plastic-toy', label: 'Plastic Toy' },
  { id: 'diecast-metal', label: 'Die-Cast Metal' },
  { id: 'real-cars', label: 'Real Cars' },
];

function applyLightingTheme(prev: ShowPreset, mode: LightingMode): ShowPreset {
  const presetId =
    mode === 'sunset'
      ? 'sec-visuals-sunset-glow'
      : mode === 'night'
        ? 'sec-visuals-night-lights'
        : 'sec-visuals-reference';
  const themeValues = BUILTIN_SECTION_PRESETS.visuals.find((p) => p.id === presetId)?.values;
  return {
    ...prev,
    lightingMode: mode,
    physics: {
      ...prev.physics,
      ...(themeValues ?? {}),
      lightingMode: mode,
    },
  };
}

function SliderGroup({
  title,
  sliders,
  physics,
  onChangeField,
}: {
  title: string;
  sliders: SliderRowDef[];
  physics: PhysicsConfig;
  onChangeField: (key: SliderRowDef['key'], value: number) => void;
}) {
  return (
    <div className="space-y-2.5 pt-2.5 border-t border-slate-700/80">
      <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
        {title}
      </div>
      {sliders.map((s) => {
        const val = physics[s.key];
        return (
          <div key={s.key}>
            <div className="flex items-baseline justify-between gap-2 mb-0.5">
              <label
                htmlFor={`studio-slider-${s.key}`}
                className="text-xs font-semibold text-slate-100"
              >
                {s.label}
              </label>
              <span className="text-xs font-telemetry font-bold text-[#FACC15]">
                {s.format(val)}
              </span>
            </div>
            <input
              id={`studio-slider-${s.key}`}
              type="range"
              min={s.min}
              max={s.max}
              step={s.step}
              value={val}
              onChange={(e) => onChangeField(s.key, Number(e.target.value))}
              className="sim-slider w-full cursor-pointer"
            />
            <div className="text-[10px] text-slate-400 leading-tight mt-0.5">{s.hint}</div>
          </div>
        );
      })}
    </div>
  );
}

function ShowTab({
  activeShow,
  savedShows,
  currentSeed,
  onToggleSeedLock,
  onApplySeed,
  onReplaySeed,
  onLoadShow,
  onSaveShowAs,
  onDeleteShow,
  onResetFactory,
  onOpenPublishModal,
  onSendToTv,
  savedTvRoomCode,
}: {
  activeShow: ShowPreset;
  savedShows: ShowPreset[];
  currentSeed: number;
  onToggleSeedLock: () => void;
  onApplySeed: (seed: number) => void;
  onReplaySeed: () => void;
  onLoadShow: (preset: ShowPreset) => void;
  onSaveShowAs: (name: string) => void;
  onDeleteShow: (id: string) => void;
  onResetFactory: () => void;
  onOpenPublishModal?: () => void;
  onSendToTv?: (preset: ShowPreset) => void;
  savedTvRoomCode?: string | null;
}) {
  const [nameInput, setNameInput] = useState(activeShow.builtIn ? '' : activeShow.name);
  const [confirmFactory, setConfirmFactory] = useState(false);
  const [importMessage, setImportMessage] = useState<string | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const handleSave = () => {
    const trimmed = nameInput.trim();
    if (!trimmed) return;
    onSaveShowAs(trimmed);
    setImportMessage(`Saved "${trimmed}"`);
  };

  const handleExport = () => {
    const json = serializeShowPreset(activeShow);
    const blob = new Blob([json], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    const safeName = activeShow.name.toLowerCase().replace(/[^a-z0-9]+/g, '-') || 'show-preset';
    link.href = url;
    link.download = `${safeName}.playhouse.json`;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
    setImportMessage('Exported JSON preset');
  };

  const handleImportFile = (file: File) => {
    const reader = new FileReader();
    reader.onload = () => {
      const text = typeof reader.result === 'string' ? reader.result : '';
      const parsed = parseShowPresetJson(text);
      if (!parsed) {
        setImportMessage('Import failed: invalid Show Preset JSON');
        return;
      }
      onLoadShow(parsed);
      setImportMessage(`Loaded "${parsed.name}"`);
    };
    reader.readAsText(file);
  };

  return (
    <div className="space-y-4">
      <SeedLockControl
        currentSeed={currentSeed}
        lockedSeed={activeShow.lockedSeed}
        onToggleLock={onToggleSeedLock}
        onApplySeed={onApplySeed}
        onReplaySeed={onReplaySeed}
      />

      {/* Save Preset */}
      <div className="rounded-xl bg-slate-900/80 border border-slate-700/80 p-3 space-y-2.5">
        <div className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-300">
          Save Show Preset
        </div>
        <div className="flex items-center gap-2">
          <input
            type="text"
            aria-label="Show Preset Name"
            placeholder="Name this show..."
            value={nameInput}
            onChange={(e) => setNameInput(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') handleSave();
            }}
            className="flex-1 min-h-[40px] rounded-lg bg-slate-950 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
          />
          <button
            type="button"
            onClick={handleSave}
            disabled={!nameInput.trim()}
            className="min-h-[40px] px-3 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-40 text-xs font-display font-bold text-white flex items-center gap-1.5 cursor-pointer"
          >
            <Save className="w-3.5 h-3.5" />
            <span>Save</span>
          </button>
        </div>

        {!activeShow.builtIn && (
          <button
            type="button"
            onClick={() => {
              onSaveShowAs(activeShow.name);
              setImportMessage(`Updated "${activeShow.name}"`);
            }}
            className="w-full min-h-[38px] rounded-lg bg-sky-600/25 hover:bg-sky-600/35 border border-sky-400/40 text-xs font-semibold text-sky-200 cursor-pointer"
          >
            Update &ldquo;{activeShow.name}&rdquo;
          </button>
        )}
      </div>

      {/* JSON Export / Import */}
      <div className="grid grid-cols-2 gap-2">
        <button
          type="button"
          onClick={handleExport}
          className="min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
        >
          <Download className="w-4 h-4 text-sky-300" />
          <span>Export JSON</span>
        </button>

        <button
          type="button"
          onClick={() => fileInputRef.current?.click()}
          className="min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
        >
          <Upload className="w-4 h-4 text-amber-300" />
          <span>Import JSON</span>
        </button>
        <input
          ref={fileInputRef}
          type="file"
          accept="application/json,.json"
          className="hidden"
          onChange={(e) => {
            const file = e.target.files?.[0];
            if (file) handleImportFile(file);
            e.target.value = '';
          }}
        />
      </div>

      {onSendToTv && (
        <button
          type="button"
          data-testid="studio-send-to-tv-button"
          onClick={() => onSendToTv(activeShow)}
          className="w-full min-h-[44px] rounded-xl bg-emerald-600/25 hover:bg-emerald-600/35 border border-emerald-400/50 text-xs font-display font-bold text-emerald-100 flex items-center justify-center gap-2 whitespace-nowrap cursor-pointer transition-colors"
        >
          <Tv className="w-4 h-4 text-emerald-300 shrink-0" />
          <span>{savedTvRoomCode ? `Send to TV (${savedTvRoomCode})` : 'Send to TV'}</span>
        </button>
      )}

      {onOpenPublishModal && (
        <button
          type="button"
          data-testid="publish-to-community-button"
          onClick={onOpenPublishModal}
          className="w-full min-h-[44px] rounded-xl bg-sky-600/25 hover:bg-sky-600/35 border border-sky-400/50 text-xs font-display font-bold text-sky-100 flex items-center justify-center gap-2 cursor-pointer transition-colors"
        >
          <Globe className="w-4 h-4 text-sky-300" />
          <span>Publish to Community</span>
        </button>
      )}

      {importMessage && (
        <div className="rounded-lg bg-slate-800/90 border border-slate-600 px-3 py-2 text-[11px] text-sky-200">
          {importMessage}
        </div>
      )}

      {/* User Saved Shows List */}
      {savedShows.length > 0 && (
        <div className="space-y-1.5 pt-2 border-t border-slate-700/80">
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            My Saved Shows ({savedShows.length})
          </div>
          {savedShows.map((preset) => (
            <div
              key={preset.id}
              className="flex items-center justify-between gap-2 rounded-xl bg-slate-800/75 border border-slate-700 px-3 py-2"
            >
              <button
                type="button"
                onClick={() => onLoadShow(preset)}
                className="flex-1 min-w-0 text-left cursor-pointer"
              >
                <div className="text-xs font-display font-bold text-white truncate">
                  {preset.name}
                </div>
                <div className="text-[10px] text-slate-400">
                  {preset.carCount} cars · {preset.lightingMode} · {preset.fleetId}
                </div>
              </button>
              <button
                type="button"
                aria-label={`Delete saved show ${preset.name}`}
                onClick={() => onDeleteShow(preset.id)}
                className="min-w-[36px] min-h-[36px] rounded-lg bg-slate-900 hover:bg-red-950/70 flex items-center justify-center text-slate-400 hover:text-red-300 cursor-pointer"
              >
                <Trash2 className="w-3.5 h-3.5" />
              </button>
            </div>
          ))}
        </div>
      )}

      {/* Immutable Factory Reset */}
      <div className="pt-3 border-t border-slate-700/80">
        {!confirmFactory ? (
          <button
            type="button"
            data-testid="factory-reset-button"
            onClick={() => setConfirmFactory(true)}
            className="w-full min-h-[44px] rounded-xl bg-slate-800 hover:bg-red-950/60 border border-red-500/40 text-xs font-display font-bold text-red-200 flex items-center justify-center gap-2 cursor-pointer transition-colors"
          >
            <RotateCcw className="w-4 h-4" />
            <span>Reset All to Factory</span>
          </button>
        ) : (
          <div className="rounded-xl bg-red-950/60 border border-red-500/60 p-3 space-y-2">
            <div className="text-xs font-semibold text-red-100">
              Restore the default Factory Show Preset?
            </div>
            <div className="grid grid-cols-2 gap-2">
              <button
                type="button"
                onClick={() => setConfirmFactory(false)}
                className="min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-slate-200 cursor-pointer"
              >
                Cancel
              </button>
              <button
                type="button"
                data-testid="factory-reset-confirm"
                onClick={() => {
                  onResetFactory();
                  setConfirmFactory(false);
                  setImportMessage('Restored Factory Defaults');
                }}
                className="min-h-[38px] rounded-lg bg-red-600 hover:bg-red-500 text-xs font-display font-bold text-white cursor-pointer"
              >
                Confirm Reset
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}

function TrackAndPackTab({
  activeShow,
  onChangeShow,
}: {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
}) {
  const updatePhysicsField = (key: SliderRowDef['key'], value: number) => {
    onChangeShow((prev) => ({
      ...prev,
      physics: { ...prev.physics, [key]: value },
    }));
  };

  const togglePlastic = (key: 'transparentTrack' | 'transparentLoops' | 'transparentRails') => {
    onChangeShow((prev) => ({
      ...prev,
      physics: { ...prev.physics, [key]: !prev.physics[key] },
    }));
  };

  return (
    <div className="space-y-4">
      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Track Style
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {COURSE_PRESETS.map((course) => {
            const active = activeShow.trackStyleId === course.id;
            return (
              <button
                key={course.id}
                type="button"
                onClick={() => onChangeShow((prev) => ({ ...prev, trackStyleId: course.id }))}
                className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate ${
                  active
                    ? 'bg-[#FF5A0A]/25 border-[#FF5A0A] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {course.name}
              </button>
            );
          })}
        </div>

        {activeShow.trackStyleId === 'custom' && (
          <CustomTrackSliders
            config={activeShow.customTrack}
            onChange={(customTrack) => onChangeShow((prev) => ({ ...prev, customTrack }))}
          />
        )}
      </div>

      <SliderGroup
        title="Track Geometry"
        sliders={TRACK_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />

      {/* Clear Plastic Toggles */}
      <div className="space-y-2 pt-2.5 border-t border-slate-700/80">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Clear Translucent Plastic
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {(
            [
              ['transparentTrack', 'Track Deck'],
              ['transparentLoops', 'Loops'],
              ['transparentRails', 'Side Rails'],
            ] as const
          ).map(([key, label]) => {
            const active = activeShow.physics[key];
            return (
              <button
                key={key}
                type="button"
                aria-pressed={active}
                onClick={() => togglePlastic(key)}
                className={`min-h-[40px] rounded-lg border text-[11px] font-display font-bold cursor-pointer ${
                  active
                    ? 'bg-sky-600 border-sky-400 text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                }`}
              >
                {label}
              </button>
            );
          })}
        </div>
      </div>

      {/* Custom Pack Builder */}
      <div className="pt-3 border-t border-slate-700/80">
        <PackBuilder
          slots={activeShow.customFleetSlots}
          onChangeSlots={(nextSlots) =>
            onChangeShow((prev) => ({
              ...prev,
              customFleetSlots: nextSlots,
              fleetId: nextSlots.length > 0 ? 'custom' : prev.fleetId,
            }))
          }
        />
      </div>
    </div>
  );
}

function PhysicsTab({
  activeShow,
  onChangeShow,
}: {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
}) {
  const updatePhysicsField = (key: SliderRowDef['key'], value: number) => {
    onChangeShow((prev) => ({
      ...prev,
      simSpeed: key === 'simSpeed' ? value : prev.simSpeed,
      physics: { ...prev.physics, [key]: value },
    }));
  };

  return (
    <div className="space-y-4">
      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Quick Physics Styles
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {BUILTIN_PHYSICS_PRESETS.map((preset) => (
            <button
              key={preset.id}
              type="button"
              onClick={() =>
                onChangeShow((prev) => ({
                  ...prev,
                  simSpeed: preset.config.simSpeed,
                  physics: {
                    ...prev.physics,
                    ...preset.config,
                    lightingMode: prev.lightingMode,
                  },
                }))
              }
              className="min-h-[38px] rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-slate-700 px-2.5 py-1.5 text-left text-[11px] font-display font-bold text-slate-200 truncate cursor-pointer"
            >
              {preset.name}
            </button>
          ))}
        </div>
      </div>

      <SliderGroup
        title="Speed & Playback"
        sliders={SPEED_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />
      <SliderGroup
        title="Mass & Bounce"
        sliders={PHYSICS_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />
      <SliderGroup
        title="Grip & Stability"
        sliders={GRIP_SLIDERS}
        physics={activeShow.physics}
        onChangeField={updatePhysicsField}
      />
    </div>
  );
}

function VisualsTab({
  activeShow,
  onChangeShow,
  graphicsTier,
  graphicsSource,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}) {
  return (
    <div className="space-y-4">
      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Time of Day
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {LIGHTING_OPTIONS.map((opt) => {
            const active = activeShow.lightingMode === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                aria-pressed={active}
                onClick={() => onChangeShow((prev) => applyLightingTheme(prev, opt.id))}
                className={`min-h-[42px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {opt.id === 'day' && <Sun className="w-4 h-4" />}
                {opt.id === 'sunset' && <Sunset className="w-4 h-4" />}
                {opt.id === 'night' && <Moon className="w-4 h-4" />}
                <span>{opt.label}</span>
              </button>
            );
          })}
        </div>
      </div>

      <div className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400 flex items-center gap-1.5">
          <Volume2 className="w-3.5 h-3.5 text-amber-300" />
          <span>Sound Pack</span>
        </div>
        <div className="grid grid-cols-3 gap-1.5">
          {SOUND_PACK_OPTIONS.map((opt) => {
            const active = (activeShow.soundPack ?? 'plastic-toy') === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                data-testid={`studio-sound-pack-${opt.id}`}
                aria-pressed={active}
                onClick={() => onChangeShow((prev) => ({ ...prev, soundPack: opt.id }))}
                className={`min-h-[42px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>
      </div>

      <GraphicsQualityControl
        activeTier={graphicsTier}
        source={graphicsSource}
        onSelectQuality={onSelectGraphicsQuality}
        onAutoDetect={onAutoDetectGraphicsQuality}
      />

      <VisualsControl
        values={activeShow.physics}
        showQuickPresets
        onChange={(patch) =>
          onChangeShow((prev) => {
            const nextPhysics = { ...prev.physics, ...patch };
            return {
              ...prev,
              lightingMode: nextPhysics.lightingMode,
              physics: nextPhysics,
            };
          })
        }
      />
    </div>
  );
}

export function StudioDrawer({
  activeShow,
  savedShows,
  initialTab = 'show',
  currentSeed = 1,
  viewportFraming = 'fill',
  cleanRecordingMode = false,
  recorderSupported = false,
  recorderStatus = 'idle',
  recordedSeconds = 0,
  onChangeShow,
  onLoadShow,
  onSaveShowAs,
  onDeleteShow,
  onResetFactory,
  onNudgePack,
  onRestartShow,
  onShuffleTrack,
  onToggleSeedLock = () => {},
  onApplySeed = () => {},
  onReplaySeed = () => {},
  onChangeFraming = () => {},
  onToggleCleanMode = () => {},
  onStartRecord = () => {},
  onStopRecord = () => {},
  onTabChange,
  onOpenPublishModal,
  onSendToTv,
  savedTvRoomCode = null,
  onCloseToQuickDrawer,
  onCloseToLive,
  graphicsTier,
  graphicsSource,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: StudioDrawerProps) {
  const [activeTab, setActiveTab] = useState<StudioTabId>(initialTab);

  const handleSelectTab = (tab: StudioTabId) => {
    setActiveTab(tab);
    onTabChange?.(tab);
  };

  return (
    <aside
      role="dialog"
      aria-label="Director Studio"
      data-testid="studio-drawer"
      className="fixed inset-y-0 right-0 z-30 w-full sm:w-[400px] border-l border-white/15 text-slate-100 shadow-2xl flex flex-col safe-area-inset"
      style={{ backgroundColor: 'rgba(15, 23, 42, 0.94)' }}
    >
      {/* Header */}
      <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2 shrink-0">
        <div className="flex items-center gap-2 min-w-0">
          <button
            type="button"
            aria-label="Back to Quick Drawer"
            title="Back to Show Controls"
            onClick={onCloseToQuickDrawer}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <ArrowLeft className="w-4 h-4" />
          </button>
          <div className="min-w-0">
            <h2 className="font-display font-bold text-sm tracking-wide text-white flex items-center gap-1.5">
              <SlidersHorizontal className="w-4 h-4 text-[#FF5A0A]" />
              <span>Director Studio</span>
            </h2>
            <p className="text-[10px] text-slate-400 truncate">{activeShow.name}</p>
          </div>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          {onSendToTv && (
            <button
              type="button"
              data-testid="studio-header-send-to-tv"
              aria-label="Send active show to TV"
              title={savedTvRoomCode ? `Send to TV (${savedTvRoomCode})` : 'Send to TV'}
              onClick={() => onSendToTv(activeShow)}
              className="min-h-[40px] px-2.5 rounded-xl bg-emerald-600/25 hover:bg-emerald-600/35 border border-emerald-400/50 text-xs font-display font-bold text-emerald-200 flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer shrink-0 transition-colors"
            >
              <Tv className="w-3.5 h-3.5 text-emerald-300 shrink-0" />
              <span>TV</span>
            </button>
          )}

          <button
            type="button"
            data-testid="studio-close"
            data-tv-autofocus="true"
            aria-label="Close Director Studio"
            title="Close to Live Show"
            onClick={onCloseToLive}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <X className="w-5 h-5" />
          </button>
        </div>
      </div>

      {/* Quick Action Bar */}
      <div className="px-3 py-2 border-b border-white/10 bg-slate-900/70 grid grid-cols-5 gap-1 shrink-0">
        <button
          type="button"
          title="Hop Test"
          onClick={() => onNudgePack('drop')}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <ArrowUp className="w-3 h-3 text-sky-300 shrink-0" />
          <span>Hop</span>
        </button>
        <button
          type="button"
          title="Rail Bump"
          onClick={() => onNudgePack('rail-kick')}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <Zap className="w-3 h-3 text-amber-300 shrink-0" />
          <span>Bump</span>
        </button>
        <button
          type="button"
          title="Boost Pulse"
          onClick={() => onNudgePack('speed-pulse')}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <Flame className="w-3 h-3 text-orange-400 shrink-0" />
          <span>Boost</span>
        </button>
        <button
          type="button"
          title="Restart Show"
          onClick={onRestartShow}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <RotateCcw className="w-3 h-3 shrink-0" />
          <span>Restart</span>
        </button>
        <button
          type="button"
          title="New Track"
          onClick={onShuffleTrack}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-sky-300 flex items-center justify-center gap-1 cursor-pointer"
        >
          <Shuffle className="w-3 h-3 shrink-0" />
          <span>Track</span>
        </button>
      </div>

      {/* Studio Framing & Recording Bar */}
      <RecorderBar
        framing={viewportFraming}
        cleanRecordingMode={cleanRecordingMode}
        recorderSupported={recorderSupported}
        recorderStatus={recorderStatus}
        recordedSeconds={recordedSeconds}
        onChangeFraming={onChangeFraming}
        onToggleCleanMode={onToggleCleanMode}
        onStartRecord={onStartRecord}
        onStopRecord={onStopRecord}
      />

      {/* 5 Clean Tabs */}
      <div
        role="tablist"
        aria-label="Studio Sections"
        className="px-3 pt-2 pb-1.5 border-b border-white/10 grid grid-cols-5 gap-1 shrink-0"
      >
        {STUDIO_TABS.map((tab) => {
          const active = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              data-testid={`studio-tab-${tab.id}`}
              aria-selected={active}
              onClick={() => handleSelectTab(tab.id)}
              className={`min-h-[40px] rounded-lg px-1 py-1.5 text-[10px] font-display font-bold flex flex-col items-center justify-center gap-0.5 cursor-pointer transition-colors ${
                active
                  ? 'bg-[#FF5A0A] text-white shadow'
                  : 'bg-slate-800/70 text-slate-300 hover:bg-slate-800 hover:text-white'
              }`}
            >
              {tab.id === 'show' && <Sparkles className="w-3.5 h-3.5" />}
              {tab.id === 'track' && <Route className="w-3.5 h-3.5" />}
              {tab.id === 'physics' && <Gauge className="w-3.5 h-3.5" />}
              {tab.id === 'visuals' && <Palette className="w-3.5 h-3.5" />}
              {tab.id === 'camera' && <Camera className="w-3.5 h-3.5" />}
              <span className="truncate max-w-full">{tab.label}</span>
            </button>
          );
        })}
      </div>

      {/* Tab Body */}
      <div className="flex-1 overflow-y-auto px-4 py-4">
        {activeTab === 'show' && (
          <ShowTab
            activeShow={activeShow}
            savedShows={savedShows}
            currentSeed={currentSeed}
            onToggleSeedLock={onToggleSeedLock}
            onApplySeed={onApplySeed}
            onReplaySeed={onReplaySeed}
            onLoadShow={onLoadShow}
            onSaveShowAs={onSaveShowAs}
            onDeleteShow={onDeleteShow}
            onResetFactory={onResetFactory}
            onOpenPublishModal={onOpenPublishModal}
            onSendToTv={onSendToTv}
            savedTvRoomCode={savedTvRoomCode}
          />
        )}
        {activeTab === 'track' && (
          <TrackAndPackTab activeShow={activeShow} onChangeShow={onChangeShow} />
        )}
        {activeTab === 'physics' && (
          <PhysicsTab activeShow={activeShow} onChangeShow={onChangeShow} />
        )}
        {activeTab === 'visuals' && (
          <VisualsTab
            activeShow={activeShow}
            onChangeShow={onChangeShow}
            graphicsTier={graphicsTier}
            graphicsSource={graphicsSource}
            onSelectGraphicsQuality={onSelectGraphicsQuality}
            onAutoDetectGraphicsQuality={onAutoDetectGraphicsQuality}
          />
        )}
        {activeTab === 'camera' && (
          <CameraDirectorTab
            cameraMode={activeShow.cameraMode}
            customCamera={activeShow.customCamera}
            onSelectCameraMode={(cameraMode) =>
              onChangeShow((prev) => ({ ...prev, cameraMode }))
            }
            onChangeCustomCamera={(customCamera) =>
              onChangeShow((prev) => ({ ...prev, cameraMode: 'custom', customCamera }))
            }
            onResetCustomCamera={() =>
              onChangeShow((prev) => ({
                ...prev,
                customCamera: { ...DEFAULT_CUSTOM_CAMERA_RIG },
              }))
            }
          />
        )}
      </div>
    </aside>
  );
}
