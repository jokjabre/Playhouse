import {
  Car,
  Gauge,
  Globe,
  Minus,
  Moon,
  Pause,
  Play,
  Plus,
  Radio,
  RotateCcw,
  Save,
  Shuffle,
  Siren,
  SlidersHorizontal,
  Smartphone,
  Sparkles,
  Sun,
  Sunset,
  Tv,
  Volume2,
  Wrench,
  X,
} from 'lucide-react';
import { useState } from 'react';
import { BUILTIN_SECTION_PRESETS, clampTrackLanes, COURSE_PRESETS } from '../../storage';
import type {
  DriveMode,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  LightingMode,
  ShowPreset,
  SirenMode,
  SoundPackId,
  StartMode,
} from '../../types';
import { CommunityBrowser } from '../community/CommunityBrowser';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { FleetPicker } from '../controls/FleetPicker';
import { GraphicsQualityControl } from '../controls/GraphicsQualityControl';
import { ShowPresetList } from '../controls/ShowPresetList';
import { TvAppDownloadCard } from '../controls/TvAppDownloadCard';

export type StudioTabId = 'show' | 'track' | 'physics' | 'visuals' | 'camera';

interface QuickDrawerProps {
  activeShow: ShowPreset;
  allPresets: ShowPreset[];
  favoriteIds: string[];
  isPaused: boolean;
  driveMode: DriveMode;
  cleanTvView: boolean;
  remoteRoomCode?: string | null;
  savedTvRoomCode?: string | null;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onSelectPreset: (preset: ShowPreset) => void;
  onSaveShowAs: (name: string) => void;
  onDeletePreset: (id: string) => void;
  onToggleFavorite: (id: string) => void;
  onTogglePause: () => void;
  onRestart: () => void;
  onShuffleTrack: () => void;
  onSelectDriveMode: (nextMode: DriveMode) => void;
  onToggleCleanTv: () => void;
  onOpenPairModal?: () => void;
  onSendToTv?: (preset: ShowPreset, label?: string) => void;
  onOpenGarage: () => void;
  onOpenStudio: (initialTab?: StudioTabId) => void;
  onClose: () => void;
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}

const SPEED_OPTIONS: Array<{ label: string; value: number }> = [
  { label: 'Slow 0.55×', value: 0.55 },
  { label: 'Normal 0.80×', value: 0.8 },
  { label: 'Fast 1.05×', value: 1.05 },
];

const LIGHTING_OPTIONS: Array<{ id: LightingMode; label: string }> = [
  { id: 'day', label: 'Day' },
  { id: 'sunset', label: 'Sunset' },
  { id: 'night', label: 'Night' },
];

const SIREN_OPTIONS: Array<{ id: SirenMode; label: string }> = [
  { id: 'off', label: 'Off' },
  { id: 'smart', label: 'Smart' },
  { id: 'continuous', label: 'Always' },
];

const SOUND_PACK_OPTIONS: Array<{ id: SoundPackId; label: string }> = [
  { id: 'plastic-toy', label: 'Plastic Toy' },
  { id: 'diecast-metal', label: 'Die-Cast Metal' },
  { id: 'real-cars', label: 'Real Cars' },
];

function applyLightingModePatch(prev: ShowPreset, mode: LightingMode): ShowPreset {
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

export function QuickDrawer({
  activeShow,
  allPresets,
  favoriteIds,
  isPaused,
  driveMode,
  cleanTvView,
  remoteRoomCode = null,
  savedTvRoomCode = null,
  onChangeShow,
  onSelectPreset,
  onSaveShowAs,
  onDeletePreset,
  onToggleFavorite,
  onTogglePause,
  onRestart,
  onShuffleTrack,
  onSelectDriveMode,
  onToggleCleanTv,
  onOpenPairModal,
  onSendToTv,
  onOpenGarage,
  onOpenStudio,
  onClose,
  graphicsTier,
  graphicsSource,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: QuickDrawerProps) {
  const [drawerTab, setDrawerTab] = useState<'controls' | 'community'>('controls');
  const [saveName, setSaveName] = useState('');
  const [showSaveInput, setShowSaveInput] = useState(false);

  const handleSaveSubmit = () => {
    const trimmed = saveName.trim();
    if (!trimmed) return;
    onSaveShowAs(trimmed);
    setSaveName('');
    setShowSaveInput(false);
  };

  const adjustCars = (delta: number) => {
    onChangeShow((prev) => ({
      ...prev,
      carCount: Math.max(1, Math.min(16, prev.carCount + delta)),
    }));
  };

  const adjustLanes = (delta: number) => {
    onChangeShow((prev) => ({
      ...prev,
      physics: {
        ...prev.physics,
        trackLanes: clampTrackLanes(prev.physics.trackLanes + delta),
      },
    }));
  };

  const setStartMode = (mode: StartMode) => {
    onChangeShow((prev) => ({ ...prev, startMode: mode }));
  };

  const setSimSpeed = (speed: number) => {
    onChangeShow((prev) => ({
      ...prev,
      simSpeed: speed,
      physics: { ...prev.physics, simSpeed: speed },
    }));
  };

  return (
    <aside
      role="dialog"
      aria-label="Show Controls"
      data-testid="quick-drawer"
      className="fixed inset-y-0 right-0 z-30 w-full max-w-[440px] border-l border-white/15 text-slate-100 shadow-2xl flex flex-col safe-area-inset"
      style={{ backgroundColor: 'rgba(15, 23, 42, 0.90)' }}
    >
      {/* Header */}
      <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2 shrink-0">
        <div className="min-w-0">
          <h2 className="font-display font-bold text-base tracking-wide text-white truncate">
            Show Controls
          </h2>
          <p className="text-[11px] text-slate-400 truncate">{activeShow.name}</p>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          <button
            type="button"
            aria-label={isPaused ? 'Resume Show' : 'Pause Show'}
            title={isPaused ? 'Play' : 'Pause'}
            onClick={onTogglePause}
            className="min-w-[44px] min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-white"
          >
            {isPaused ? <Play className="w-4 h-4 fill-current" /> : <Pause className="w-4 h-4" />}
          </button>

          <button
            type="button"
            aria-label="Restart Show"
            title="Restart"
            onClick={onRestart}
            className="min-w-[44px] min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-white"
          >
            <RotateCcw className="w-4 h-4" />
          </button>

          <button
            type="button"
            aria-label="New Track"
            title="New Track"
            onClick={onShuffleTrack}
            className="min-w-[44px] min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-sky-300"
          >
            <Shuffle className="w-4 h-4" />
          </button>

          <button
            type="button"
            data-testid="quick-drawer-close"
            data-tv-autofocus="true"
            aria-label="Close Show Controls"
            title="Close"
            onClick={onClose}
            className="min-w-[44px] min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200"
          >
            <X className="w-5 h-5" />
          </button>
        </div>
      </div>

      {/* Drawer Tabs (Controls | Community) */}
      <div
        role="tablist"
        aria-label="Quick Drawer Sections"
        className="px-4 py-2 border-b border-white/10 grid grid-cols-2 gap-1.5 shrink-0"
      >
        <button
          type="button"
          role="tab"
          data-testid="quick-drawer-tab-controls"
          aria-selected={drawerTab === 'controls'}
          onClick={() => setDrawerTab('controls')}
          className={`min-h-[40px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
            drawerTab === 'controls'
              ? 'bg-[#FF5A0A] text-white'
              : 'bg-slate-800/80 text-slate-300 hover:bg-slate-700'
          }`}
        >
          <SlidersHorizontal className="w-3.5 h-3.5" />
          <span>Controls</span>
        </button>

        <button
          type="button"
          role="tab"
          data-testid="quick-drawer-tab-community"
          aria-selected={drawerTab === 'community'}
          onClick={() => setDrawerTab('community')}
          className={`min-h-[40px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
            drawerTab === 'community'
              ? 'bg-[#FF5A0A] text-white'
              : 'bg-slate-800/80 text-slate-300 hover:bg-slate-700'
          }`}
        >
          <Globe className="w-3.5 h-3.5" />
          <span>Community</span>
        </button>
      </div>

      {/* Scrollable Body */}
      <div className="flex-1 overflow-y-auto px-4 py-4 space-y-5">
        {drawerTab === 'community' ? (
          <CommunityBrowser
            compact
            favoriteIds={favoriteIds}
            onToggleFavorite={onToggleFavorite}
            onPlayPreset={(preset) => onSelectPreset(preset)}
            onSendToTv={onSendToTv}
          />
        ) : (
          <>
        {/* Section 1 — Show Presets */}
        <section className="space-y-2.5">
          <div className="flex items-center justify-between gap-2">
            <h3 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
              Show Presets
            </h3>
            <button
              type="button"
              onClick={() => setShowSaveInput((v) => !v)}
              className="min-h-[36px] px-2.5 py-1 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-[11px] font-semibold text-sky-300 flex items-center gap-1.5 cursor-pointer"
            >
              <Save className="w-3.5 h-3.5" />
              <span>Save Current Show</span>
            </button>
          </div>

          {showSaveInput && (
            <div className="flex items-center gap-2 p-2 rounded-xl bg-slate-900/90 border border-sky-500/40">
              <input
                type="text"
                aria-label="New Show Preset Name"
                placeholder="e.g. Bedtime Sunset Patrol"
                value={saveName}
                onChange={(e) => setSaveName(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') handleSaveSubmit();
                }}
                className="flex-1 min-h-[40px] rounded-lg bg-slate-950 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
              />
              <button
                type="button"
                onClick={handleSaveSubmit}
                disabled={!saveName.trim()}
                className="min-h-[40px] px-3 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-40 text-xs font-display font-bold text-white cursor-pointer"
              >
                Save
              </button>
            </div>
          )}

          <ShowPresetList
            presets={allPresets}
            activePresetId={activeShow.id}
            favoriteIds={favoriteIds}
            onSelectPreset={onSelectPreset}
            onToggleFavorite={onToggleFavorite}
            onDeletePreset={onDeletePreset}
          />
        </section>

        {/* Section 2 — Car Pack / Fleet */}
        <section className="space-y-2.5 pt-3 border-t border-white/10">
          <h3 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
            Car Pack / Fleet
          </h3>
          <FleetPicker
            selectedFleet={activeShow.fleetId}
            hasCustomSlots={activeShow.customFleetSlots.length > 0}
            customSlotCount={activeShow.customFleetSlots.length}
            onSelectFleet={(fleetId) => onChangeShow((prev) => ({ ...prev, fleetId }))}
            onOpenPackBuilder={() => onOpenStudio('track')}
          />
        </section>

        {/* Section 3 — Track & Pack Settings */}
        <section className="space-y-3 pt-3 border-t border-white/10">
          <h3 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
            Track &amp; Pack Settings
          </h3>

          <div className="grid grid-cols-2 gap-1.5">
            {COURSE_PRESETS.map((course) => {
              const active = activeShow.trackStyleId === course.id;
              return (
                <button
                  key={course.id}
                  type="button"
                  aria-pressed={active}
                  onClick={() => onChangeShow((prev) => ({ ...prev, trackStyleId: course.id }))}
                  className={`min-h-[44px] rounded-xl border px-2.5 py-2 text-left transition-all cursor-pointer ${
                    active
                      ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white'
                      : 'bg-slate-800/75 border-slate-700 text-slate-200 hover:bg-slate-800'
                  }`}
                >
                  <div className="font-display font-bold text-xs leading-tight truncate">
                    {course.name}
                  </div>
                  <div className="text-[10px] text-slate-400 truncate">{course.subtitle}</div>
                </button>
              );
            })}
          </div>

          {activeShow.trackStyleId === 'custom' && (
            <CustomTrackSliders
              config={activeShow.customTrack}
              onChange={(customTrack) => onChangeShow((prev) => ({ ...prev, customTrack }))}
              compact
            />
          )}

          {/* Speed Pills */}
          <div className="space-y-1.5">
            <div className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
              Show Speed
            </div>
            <div className="grid grid-cols-3 gap-1.5">
              {SPEED_OPTIONS.map((opt) => {
                const active = Math.abs(activeShow.simSpeed - opt.value) < 0.06;
                return (
                  <button
                    key={opt.label}
                    type="button"
                    aria-pressed={active}
                    onClick={() => setSimSpeed(opt.value)}
                    className={`min-h-[44px] rounded-xl border text-xs font-display font-bold cursor-pointer transition-colors ${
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

          {/* Start Mode */}
          <div className="grid grid-cols-2 gap-1.5">
            <button
              type="button"
              aria-pressed={activeShow.startMode === 'race'}
              onClick={() => setStartMode('race')}
              className={`min-h-[44px] rounded-xl border text-xs font-display font-bold cursor-pointer transition-colors ${
                activeShow.startMode === 'race'
                  ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              Pack Race
            </button>
            <button
              type="button"
              aria-pressed={activeShow.startMode === 'show'}
              onClick={() => setStartMode('show')}
              className={`min-h-[44px] rounded-xl border text-xs font-display font-bold cursor-pointer transition-colors ${
                activeShow.startMode === 'show'
                  ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              One-by-One
            </button>
          </div>

          {/* Cars & Lanes Counters */}
          <div className="grid grid-cols-2 gap-2">
            <div className="rounded-xl bg-slate-800/75 border border-slate-700 p-2 flex items-center justify-between gap-1">
              <button
                type="button"
                aria-label="Decrease car count"
                disabled={activeShow.carCount <= 1}
                onClick={() => adjustCars(-1)}
                className="min-w-[40px] min-h-[40px] rounded-lg bg-slate-900 hover:bg-slate-700 disabled:opacity-35 flex items-center justify-center cursor-pointer"
              >
                <Minus className="w-4 h-4" />
              </button>
              <div className="text-center">
                <div className="text-[10px] uppercase text-slate-400 font-semibold">Cars</div>
                <div className="font-telemetry font-bold text-sm text-[#FACC15]">
                  {activeShow.carCount}
                </div>
              </div>
              <button
                type="button"
                aria-label="Increase car count"
                disabled={activeShow.carCount >= 16}
                onClick={() => adjustCars(1)}
                className="min-w-[40px] min-h-[40px] rounded-lg bg-slate-900 hover:bg-slate-700 disabled:opacity-35 flex items-center justify-center cursor-pointer"
              >
                <Plus className="w-4 h-4" />
              </button>
            </div>

            <div className="rounded-xl bg-slate-800/75 border border-slate-700 p-2 flex items-center justify-between gap-1">
              <button
                type="button"
                aria-label="Decrease track lanes"
                disabled={activeShow.physics.trackLanes <= 1}
                onClick={() => adjustLanes(-1)}
                className="min-w-[40px] min-h-[40px] rounded-lg bg-slate-900 hover:bg-slate-700 disabled:opacity-35 flex items-center justify-center cursor-pointer"
              >
                <Minus className="w-4 h-4" />
              </button>
              <div className="text-center">
                <div className="text-[10px] uppercase text-slate-400 font-semibold">Lanes</div>
                <div className="font-telemetry font-bold text-sm text-[#FACC15]">
                  {Math.round(activeShow.physics.trackLanes)}
                </div>
              </div>
              <button
                type="button"
                aria-label="Increase track lanes"
                disabled={activeShow.physics.trackLanes >= 10}
                onClick={() => adjustLanes(1)}
                className="min-w-[40px] min-h-[40px] rounded-lg bg-slate-900 hover:bg-slate-700 disabled:opacity-35 flex items-center justify-center cursor-pointer"
              >
                <Plus className="w-4 h-4" />
              </button>
            </div>
          </div>
        </section>

        {/* Section 4 — Lights, Sirens & TV */}
        <section className="space-y-3 pt-3 border-t border-white/10">
          <h3 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
            Lights, Sirens &amp; TV
          </h3>

          {/* Lighting Pills */}
          <div className="grid grid-cols-3 gap-1.5">
            {LIGHTING_OPTIONS.map((opt) => {
              const active = activeShow.lightingMode === opt.id;
              return (
                <button
                  key={opt.id}
                  type="button"
                  data-testid={`lighting-${opt.id}`}
                  aria-pressed={active}
                  onClick={() => onChangeShow((prev) => applyLightingModePatch(prev, opt.id))}
                  className={`min-h-[44px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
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

          {/* Emergency Lights & Sirens */}
          <div className="space-y-2">
            <div className="flex items-center justify-between gap-2 rounded-xl bg-slate-800/75 border border-slate-700 px-3 py-2">
              <div className="flex items-center gap-2 text-xs font-semibold text-slate-100">
                <Siren className="w-4 h-4 text-red-400" />
                <span>Emergency Lights</span>
              </div>
              <button
                type="button"
                role="switch"
                aria-checked={activeShow.emergencyLightsEnabled}
                onClick={() =>
                  onChangeShow((prev) => ({
                    ...prev,
                    emergencyLightsEnabled: !prev.emergencyLightsEnabled,
                  }))
                }
                className={`min-w-[64px] min-h-[36px] rounded-lg px-3 text-xs font-display font-bold cursor-pointer border transition-colors ${
                  activeShow.emergencyLightsEnabled
                    ? 'bg-emerald-600 border-emerald-400 text-white'
                    : 'bg-slate-900 border-slate-600 text-slate-400'
                }`}
              >
                {activeShow.emergencyLightsEnabled ? 'ON' : 'OFF'}
              </button>
            </div>

            <div className="grid grid-cols-3 gap-1.5">
              {SIREN_OPTIONS.map((opt) => {
                const active = activeShow.sirenMode === opt.id;
                return (
                  <button
                    key={opt.id}
                    type="button"
                    data-testid={`siren-${opt.id}`}
                    aria-pressed={active}
                    onClick={() => onChangeShow((prev) => ({ ...prev, sirenMode: opt.id }))}
                    className={`min-h-[44px] rounded-xl border text-xs font-display font-bold cursor-pointer transition-colors ${
                      active
                        ? 'bg-red-600 border-red-400 text-white'
                        : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                    }`}
                  >
                    Siren: {opt.label}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Sound Pack */}
          <div className="space-y-1.5">
            <div className="flex items-center gap-1.5 text-[10px] font-semibold uppercase tracking-wider text-slate-400">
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
                    data-testid={`sound-pack-${opt.id}`}
                    aria-pressed={active}
                    onClick={() => onChangeShow((prev) => ({ ...prev, soundPack: opt.id }))}
                    className={`min-h-[44px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer transition-colors ${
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

          {/* TV Toggles */}
          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              aria-pressed={Boolean(activeShow.autoVariety)}
              onClick={() =>
                onChangeShow((prev) => ({ ...prev, autoVariety: !prev.autoVariety }))
              }
              className={`min-h-[44px] rounded-xl border px-3 py-2 text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
                activeShow.autoVariety
                  ? 'bg-sky-600 border-sky-400 text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
              }`}
            >
              <Sparkles className="w-4 h-4 shrink-0" />
              <span>TV Auto-Variety</span>
            </button>

            <button
              type="button"
              aria-pressed={cleanTvView}
              onClick={onToggleCleanTv}
              className={`min-h-[44px] rounded-xl border px-3 py-2 text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
                cleanTvView
                  ? 'bg-sky-600 border-sky-400 text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
              }`}
            >
              <Tv className="w-4 h-4 shrink-0" />
              <span>Auto-Hide HUD</span>
            </button>
          </div>

          <GraphicsQualityControl
            activeTier={graphicsTier}
            source={graphicsSource}
            onSelectQuality={onSelectGraphicsQuality}
            onAutoDetect={onAutoDetectGraphicsQuality}
          />
        </section>

        {/* Section 5 — Driving Mode & Studio Footer */}
        <section className="space-y-2.5 pt-3 border-t border-white/10 pb-2">
          <div className="grid grid-cols-3 gap-1.5" role="group" aria-label="Driving Mode">
            <button
              type="button"
              data-testid="drive-mode-auto"
              aria-pressed={driveMode === 'auto'}
              onClick={() => onSelectDriveMode('auto')}
              className={`min-h-[44px] rounded-xl border px-2 text-xs font-display font-bold flex items-center justify-center gap-1 cursor-pointer transition-colors ${
                driveMode === 'auto'
                  ? 'bg-emerald-600 border-emerald-400 text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              <Tv className="w-3.5 h-3.5 shrink-0" />
              <span>Auto</span>
            </button>

            <button
              type="button"
              data-testid="drive-mode-simple"
              aria-pressed={driveMode === 'simple'}
              onClick={() => onSelectDriveMode('simple')}
              className={`min-h-[44px] rounded-xl border px-2 text-xs font-display font-bold flex items-center justify-center gap-1 cursor-pointer transition-colors ${
                driveMode === 'simple'
                  ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              <Car className="w-3.5 h-3.5 shrink-0" />
              <span>Simple</span>
            </button>

            <button
              type="button"
              data-testid="drive-mode-expert"
              aria-pressed={driveMode === 'expert'}
              onClick={() => onSelectDriveMode('expert')}
              className={`min-h-[44px] rounded-xl border px-2 text-xs font-display font-bold flex items-center justify-center gap-1 cursor-pointer transition-colors ${
                driveMode === 'expert'
                  ? 'bg-amber-600 border-amber-400 text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              <Gauge className="w-3.5 h-3.5 shrink-0" />
              <span>Expert</span>
            </button>
          </div>

          {driveMode === 'simple' && (
            <p className="text-[11px] text-slate-300 leading-snug px-0.5">
              Steer only (A/D, ←/→, or touch left/right screen half). Speed &amp; landings match the pack.
            </p>
          )}
          {driveMode === 'expert' && (
            <p className="text-[11px] text-amber-200/90 leading-snug px-0.5">
              Full manual: W/↑ gas &amp; nose-down air tilt, S/↓ brakes &amp; nose-up air tilt, A/D or ←/→ steer &amp; air roll. No AI assists.
            </p>
          )}

          {driveMode !== 'auto' && (
            <button
              type="button"
              onClick={onOpenGarage}
              className="w-full min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-amber-300 flex items-center justify-center gap-2 cursor-pointer"
            >
              <Wrench className="w-4 h-4" />
              <span>Open Garage (Customize My Car)</span>
            </button>
          )}

          {onSendToTv && (
            <button
              type="button"
              data-testid="quick-drawer-send-to-tv-button"
              onClick={() => onSendToTv(activeShow)}
              className="w-full min-h-[44px] rounded-xl bg-emerald-600/20 hover:bg-emerald-600/30 border border-emerald-400/50 px-3 py-2 text-xs font-display font-bold text-emerald-200 flex items-center justify-center gap-2 whitespace-nowrap cursor-pointer transition-colors"
            >
              <Tv className="w-4 h-4 text-emerald-300 shrink-0" />
              <span>
                {savedTvRoomCode ? `Send to TV (${savedTvRoomCode})` : 'Send to TV'}
              </span>
            </button>
          )}

          {onOpenPairModal && (
            <button
              type="button"
              data-testid="pair-remote-button"
              onClick={onOpenPairModal}
              className={`w-full min-h-[44px] rounded-xl border px-3 py-2 text-xs font-display font-bold flex items-center justify-center gap-2 cursor-pointer transition-colors ${
                remoteRoomCode
                  ? 'bg-emerald-600/25 border-emerald-400/60 text-emerald-200 hover:bg-emerald-600/35'
                  : 'bg-slate-800/85 border-slate-600 text-slate-100 hover:bg-slate-700'
              }`}
            >
              {remoteRoomCode ? (
                <>
                  <Radio className="w-4 h-4 text-emerald-400" />
                  <span>Remote Paired: {remoteRoomCode}</span>
                </>
              ) : (
                <>
                  <Smartphone className="w-4 h-4 text-emerald-400" />
                  <span>Pair Phone / PC Remote</span>
                </>
              )}
            </button>
          )}

          <button
            type="button"
            data-testid="open-studio-button"
            onClick={() => onOpenStudio('show')}
            className="w-full min-h-[48px] rounded-xl bg-gradient-to-r from-[#FF5A0A] to-amber-500 hover:brightness-110 text-sm font-display font-bold text-white shadow-lg flex items-center justify-center gap-2 cursor-pointer transition-all"
          >
            <SlidersHorizontal className="w-4 h-4" />
            <span>Open Director Studio</span>
          </button>

          <TvAppDownloadCard />
        </section>
          </>
        )}
      </div>
    </aside>
  );
}
