import {
  Camera,
  CloudOff,
  Dices,
  Globe,
  LayoutGrid,
  Monitor,
  Moon,
  Pause,
  Play,
  Radio,
  RotateCcw,
  Shuffle,
  Siren,
  SkipForward,
  SlidersHorizontal,
  Sparkles,
  Sun,
  Sunset,
  Volume2,
  Zap,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import { APP_NAME } from '../../appMeta';
import { getCloudAvailability } from '../../cloud/firebaseClient';
import {
  joinRemoteRoom,
  normalizeRoomCode,
  sendRemoteCommand,
  type RemoteCommandPayload,
} from '../../cloud/remoteChannel';
import { getSavedTvRoomCode, saveTvRoomCode } from '../../cloud/remoteSession';
import { FLEET_PRESETS } from '../../entities/fleetPresets';
import {
  DEFAULT_FINISH_TYPE_ID,
  DEFAULT_LOCATION_ID,
  DEFAULT_RACE_TYPE_ID,
  SCENE_CATALOG,
  getFinishTypeMeta,
  getLocationMeta,
  getRaceTypeMeta,
  resolveFinishBinding,
} from '../../storage/sceneCatalog';
import { getAllowedFinishIds, isFinishAllowed } from '../../storage/envelopeResolver';
import { BUILTIN_SHOW_PRESETS, getFactoryShowPreset } from '../../storage/showPresets';
import type {
  CameraMode,
  FleetPresetId,
  GraphicsQuality,
  LightingMode,
  QualityMode,
  RemoteRoomState,
  ShowPreset,
  SirenMode,
  SoundPackId,
} from '../../types';
import { CommunityBrowser } from '../community/CommunityBrowser';
import { TvAppDownloadCard } from '../controls/TvAppDownloadCard';
import { RemotePresetCard } from './RemotePresetCard';

export interface RemoteControllerViewProps {
  initialRoomCode: string;
  favoriteIds: string[];
  onToggleFavorite: (id: string) => void;
}

type RemoteTabId = 'presets' | 'controls' | 'community';

const SPEED_OPTIONS: Array<{ label: string; value: number }> = [
  { label: 'Slow', value: 0.55 },
  { label: 'Normal', value: 0.8 },
  { label: 'Fast', value: 1.05 },
];

const SIREN_OPTIONS: Array<{ id: SirenMode; label: string }> = [
  { id: 'off', label: 'Off' },
  { id: 'smart', label: 'Smart' },
  { id: 'continuous', label: 'Always' },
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

const QUALITY_OPTIONS: Array<{ id: GraphicsQuality; label: string }> = [
  { id: 'tv-low', label: 'Low (TV)' },
  { id: 'medium', label: 'Medium' },
  { id: 'high', label: 'High' },
];

const CAMERA_OPTIONS: Array<{ id: CameraMode; label: string }> = [
  { id: 'auto', label: 'Mixed' },
  { id: 'tv', label: 'TV' },
  { id: 'chase', label: 'Chase' },
  { id: 'front', label: 'Front' },
  { id: 'flyby', label: 'Flyby' },
  { id: 'hood', label: 'Hood' },
];

function resolveInitialRoomCode(raw: string): string {
  const normalized = normalizeRoomCode(raw);
  if (normalized.length === 6) return normalized;
  return getSavedTvRoomCode() ?? normalized;
}

export function RemoteControllerView({
  initialRoomCode,
  favoriteIds,
  onToggleFavorite,
}: RemoteControllerViewProps) {
  const [roomCode, setRoomCode] = useState(() => resolveInitialRoomCode(initialRoomCode));
  const [codeDraft, setCodeDraft] = useState(() => resolveInitialRoomCode(initialRoomCode));
  const [showRoomSwitcher, setShowRoomSwitcher] = useState(
    () => resolveInitialRoomCode(initialRoomCode).length !== 6,
  );
  const [liveState, setLiveState] = useState<RemoteRoomState | null>(null);
  const [activeTab, setActiveTab] = useState<RemoteTabId>('presets');
  const [statusFeedback, setStatusFeedback] = useState<string | null>(null);

  const availability = getCloudAvailability();

  useEffect(() => {
    let cancelled = false;
    let disconnectFn: (() => void) | null = null;

    if (roomCode.length !== 6) {
      setLiveState(null);
      return;
    }

    saveTvRoomCode(roomCode);

    void joinRemoteRoom(roomCode, (nextState) => {
      if (!cancelled) {
        setLiveState(nextState);
      }
    }).then((handle) => {
      if (cancelled) {
        handle?.disconnect();
        return;
      }
      disconnectFn = handle?.disconnect ?? null;
    });

    return () => {
      cancelled = true;
      disconnectFn?.();
    };
  }, [roomCode]);

  const showToast = (msg: string) => {
    setStatusFeedback(msg);
    window.setTimeout(() => {
      setStatusFeedback((prev) => (prev === msg ? null : prev));
    }, 1800);
  };

  const dispatchCommand = async (payload: RemoteCommandPayload, label: string) => {
    if (roomCode.length !== 6) {
      showToast('Enter a 6-character TV room code first');
      setShowRoomSwitcher(true);
      return;
    }
    if (availability === 'unconfigured') {
      showToast('Cloud remote is not configured');
      return;
    }
    try {
      await sendRemoteCommand(roomCode, payload);
      showToast(`Sent: ${label}`);
    } catch {
      showToast('Could not reach TV — check connection');
    }
  };

  const handleSelectFleet = (fleetId: Exclude<FleetPresetId, 'custom'>, hasSirens: boolean, label: string) => {
    const base = getFactoryShowPreset();
    const preset: ShowPreset = {
      ...base,
      id: `remote-fleet-${fleetId}`,
      name: label,
      fleetId,
      lightingMode: liveState?.lightingMode ?? base.lightingMode,
      cameraMode: liveState?.cameraMode ?? base.cameraMode,
      simSpeed: liveState?.simSpeed ?? base.simSpeed,
      sirenMode: hasSirens ? (liveState?.sirenMode === 'off' ? 'smart' : liveState?.sirenMode ?? 'smart') : 'off',
      emergencyLightsEnabled: liveState?.emergencyLightsEnabled ?? true,
      physics: {
        ...base.physics,
        lightingMode: liveState?.lightingMode ?? base.lightingMode,
        simSpeed: liveState?.simSpeed ?? base.simSpeed,
      },
    };
    void dispatchCommand({ type: 'load-preset', preset }, label);
  };

  const handleSwitchRoom = (e: React.FormEvent) => {
    e.preventDefault();
    const normalized = saveTvRoomCode(codeDraft);
    if (!normalized) {
      showToast('Room code must be 6 characters');
      return;
    }
    setRoomCode(normalized);
    setCodeDraft(normalized);
    setShowRoomSwitcher(false);
    if (typeof window !== 'undefined') {
      const nextUrl = new URL(window.location.href);
      nextUrl.searchParams.set('remote', normalized);
      window.history.replaceState({}, '', nextUrl.toString());
    }
    showToast(`Paired to room ${normalized}`);
  };

  const activeSiren = liveState?.sirenMode ?? 'smart';
  const activeLights = liveState?.emergencyLightsEnabled ?? true;
  const activeLighting = liveState?.lightingMode ?? 'day';
  const activeSoundPack: SoundPackId = liveState?.soundPack ?? 'plastic-toy';
  const activeQuality: QualityMode = liveState?.graphicsQuality ?? 'auto';
  const activeCamera = liveState?.cameraMode ?? 'tv';
  const activeSpeed = liveState?.simSpeed ?? 0.8;
  const activeVariety = liveState?.autoVariety ?? false;
  const isPaused = liveState?.isPaused ?? false;
  const activeLocationId = liveState?.locationId ?? DEFAULT_LOCATION_ID;
  const activeRaceTypeId = liveState?.raceTypeId ?? DEFAULT_RACE_TYPE_ID;
  const activeFinishTypeId = liveState?.finishTypeId ?? DEFAULT_FINISH_TYPE_ID;

  const activeLocationMeta = getLocationMeta(activeLocationId);
  const activeRaceMeta = getRaceTypeMeta(activeRaceTypeId);
  const activeFinishMeta = getFinishTypeMeta(activeFinishTypeId);
  const activeFinishBinding = resolveFinishBinding(activeLocationId, activeFinishTypeId);

  const handleMixSceneCombo = () => {
    const locations = SCENE_CATALOG.stages;
    const raceTypes = SCENE_CATALOG.events;

    const pickDistinct = <T extends { id: string }>(items: readonly T[], currentId: string): T => {
      if (items.length <= 1) return items[0];
      const idx = Math.floor(Math.random() * items.length);
      if (items[idx].id !== currentId) return items[idx];
      return items[(idx + 1) % items.length];
    };

    const nextLoc = pickDistinct(locations, activeLocationId);
    const nextRace = pickDistinct(raceTypes, activeRaceTypeId);
    const allowedFinIds = getAllowedFinishIds(nextRace, SCENE_CATALOG);
    const finishPool = SCENE_CATALOG.finishes.filter((f) => allowedFinIds.includes(f.id));
    const finishes = finishPool.length > 0 ? finishPool : SCENE_CATALOG.finishes;
    const nextFin = pickDistinct(finishes, activeFinishTypeId);

    void dispatchCommand(
      {
        type: 'set-scene-combo',
        locationId: nextLoc.id,
        raceTypeId: nextRace.id,
        finishTypeId: nextFin.id,
        ruleConfig: { ...nextRace.defaultRuleConfig },
        finishConfig: { ...nextFin.defaultFinishConfig },
      },
      `${nextLoc.name} · ${nextRace.name} · ${nextFin.name}`,
    );
  };

  const connectionLabel = liveState
    ? isPaused
      ? 'Paused'
      : 'Connected'
    : availability === 'unconfigured'
      ? 'Offline'
      : roomCode.length === 6
        ? 'Waiting'
        : 'Unpaired';

  return (
    <div
      data-testid="remote-controller-view"
      className="h-[100dvh] w-full overflow-hidden bg-slate-950 text-slate-100 flex flex-col"
    >
      {/* Sticky Top Control Bar */}
      <header className="shrink-0 z-20 bg-slate-900/95 backdrop-blur-md border-b border-white/10 px-4 pb-2.5 pt-[max(10px,var(--safe-top))]">
        <div className="max-w-3xl mx-auto space-y-2">
          {/* Top bar: Title + Live Status + Room Switch */}
          <div className="flex items-center justify-between gap-2">
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-2 min-w-0">
                <h1 className="font-display font-bold text-sm tracking-wide text-white whitespace-nowrap shrink-0">
                  {APP_NAME} Remote
                </h1>
                {roomCode && (
                  <span
                    data-testid="remote-room-code-badge"
                    className="font-telemetry tabular-nums font-bold text-xs tracking-widest text-emerald-300 shrink-0"
                  >
                    {roomCode}
                  </span>
                )}
              </div>
              <div className="flex items-center gap-1.5 text-[11px] text-slate-300 min-w-0 mt-0.5">
                <span
                  className={`w-2 h-2 rounded-full shrink-0 ${
                    liveState
                      ? 'bg-emerald-400'
                      : availability === 'ready' && roomCode.length === 6
                        ? 'bg-amber-400'
                        : 'bg-slate-500'
                  }`}
                  aria-hidden="true"
                />
                <span className="truncate">
                  {liveState
                    ? `${liveState.activePresetName} · ${activeLocationMeta?.name ?? activeLocationId} · ${activeFinishMeta?.name ?? activeFinishTypeId} · ${connectionLabel}`
                    : availability === 'unconfigured'
                      ? 'Offline · Configure Firebase to sync live'
                      : roomCode.length === 6
                        ? 'Waiting for TV room state...'
                        : 'Enter a 6-character TV room code'}
                </span>
              </div>
            </div>

            <button
              type="button"
              onClick={() => setShowRoomSwitcher((v) => !v)}
              className="min-h-[40px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-slate-200 whitespace-nowrap shrink-0 cursor-pointer"
            >
              {showRoomSwitcher ? 'Hide' : 'Switch Room'}
            </button>
          </div>

          {showRoomSwitcher && (
            <form onSubmit={handleSwitchRoom} className="flex items-center gap-2">
              <input
                type="text"
                aria-label="TV Room Code"
                maxLength={8}
                value={codeDraft}
                onChange={(e) => setCodeDraft(normalizeRoomCode(e.target.value))}
                placeholder="6-char code (e.g. K7M9P2)"
                className="flex-1 min-h-[44px] rounded-xl bg-slate-950 border border-slate-700 px-3 font-telemetry text-sm tracking-widest text-white uppercase placeholder:text-slate-500 focus:outline-none focus:border-emerald-400"
              />
              <button
                type="submit"
                className="min-h-[44px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-xs font-display font-bold text-white whitespace-nowrap shrink-0 cursor-pointer"
              >
                Connect
              </button>
            </form>
          )}

          {/* Prominent Instant Transport: Play / Pause + Next Show */}
          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              data-testid="remote-play-pause"
              onClick={() =>
                void dispatchCommand(
                  { type: 'toggle-play' },
                  isPaused ? 'Resume Scene' : 'Pause Scene',
                )
              }
              className="min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 active:scale-[0.98] border border-slate-600 text-xs sm:text-sm font-display font-bold text-white flex items-center justify-center gap-2 whitespace-nowrap cursor-pointer transition-transform"
            >
              {isPaused ? (
                <>
                  <Play className="w-4 h-4 fill-current text-emerald-400 shrink-0" />
                  <span>Play</span>
                </>
              ) : (
                <>
                  <Pause className="w-4 h-4 text-amber-300 shrink-0" />
                  <span>Pause</span>
                </>
              )}
            </button>

            <button
              type="button"
              data-testid="remote-next-show"
              onClick={() => void dispatchCommand({ type: 'next-show' }, 'Next Scene')}
              className="min-h-[44px] rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] active:scale-[0.98] text-xs sm:text-sm font-display font-bold text-white flex items-center justify-center gap-2 whitespace-nowrap cursor-pointer transition-transform shadow-md shadow-[#FF5A0A]/20"
            >
              <SkipForward className="w-4 h-4 shrink-0" />
              <span>Next Scene</span>
            </button>
          </div>
        </div>
      </header>

      {/* Scrollable Main Content */}
      <main
        data-testid="remote-scroll-container"
        className="flex-1 min-h-0 overflow-y-auto overscroll-y-contain px-4 pt-3.5 pb-[max(80px,calc(var(--safe-bottom)+64px))]"
      >
        <div className="max-w-3xl mx-auto space-y-5">
          {/* 3-Tab Navigation: Presets | Live Controls | Community */}
          <div
            role="tablist"
            aria-label="Remote Sections"
            className="grid grid-cols-3 gap-1.5 p-1 rounded-2xl bg-slate-900 border border-slate-800"
          >
            <button
              type="button"
              role="tab"
              data-testid="remote-tab-presets"
              aria-selected={activeTab === 'presets'}
              onClick={() => setActiveTab('presets')}
              className={`min-h-[44px] rounded-xl px-2 text-xs font-display font-bold flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer ${
                activeTab === 'presets'
                  ? 'bg-slate-100 text-slate-950 shadow-sm'
                  : 'text-slate-300 hover:bg-slate-800/80 hover:text-white'
              }`}
            >
              <LayoutGrid className="w-3.5 h-3.5 shrink-0" />
              <span>Presets</span>
            </button>

            <button
              type="button"
              role="tab"
              data-testid="remote-tab-controls"
              aria-selected={activeTab === 'controls'}
              onClick={() => setActiveTab('controls')}
              className={`min-h-[44px] rounded-xl px-2 text-xs font-display font-bold flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer ${
                activeTab === 'controls'
                  ? 'bg-slate-100 text-slate-950 shadow-sm'
                  : 'text-slate-300 hover:bg-slate-800/80 hover:text-white'
              }`}
            >
              <SlidersHorizontal className="w-3.5 h-3.5 shrink-0" />
              <span>Live Controls</span>
            </button>

            <button
              type="button"
              role="tab"
              data-testid="remote-tab-community"
              aria-selected={activeTab === 'community'}
              onClick={() => setActiveTab('community')}
              className={`min-h-[44px] rounded-xl px-2 text-xs font-display font-bold flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer ${
                activeTab === 'community'
                  ? 'bg-slate-100 text-slate-950 shadow-sm'
                  : 'text-slate-300 hover:bg-slate-800/80 hover:text-white'
              }`}
            >
              <Globe className="w-3.5 h-3.5 shrink-0" />
              <span>Community</span>
            </button>
          </div>
          {availability === 'unconfigured' && activeTab !== 'community' && (
            <div className="rounded-xl bg-slate-900 border border-amber-500/40 px-3.5 py-2.5 text-xs text-amber-200 flex items-start gap-2.5">
              <CloudOff className="w-4 h-4 shrink-0 mt-0.5 text-amber-300" />
              <span>
                Firebase keys are not set on this deployment. Add{' '}
                <code className="text-sky-300">VITE_FIREBASE_*</code> variables to control a live TV.
              </span>
            </div>
          )}

          {activeTab === 'presets' && (
            <>
              <section className="space-y-3">
                <div className="flex items-baseline justify-between gap-2">
                  <h2 className="text-xs font-display font-bold tracking-wide text-slate-300">
                    Built-In Scenes
                  </h2>
                  <span className="text-xs text-slate-400 tabular-nums">
                    {BUILTIN_SHOW_PRESETS.length} presets
                  </span>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                  {BUILTIN_SHOW_PRESETS.map((preset) => (
                    <RemotePresetCard
                      key={preset.id}
                      preset={preset}
                      active={liveState?.activePresetId === preset.id}
                      onSelect={(selected) =>
                        void dispatchCommand({ type: 'load-preset', preset: selected }, selected.name)
                      }
                    />
                  ))}
                </div>
              </section>

              <section className="space-y-3 pt-2 border-t border-white/10">
                <h2 className="text-xs font-display font-bold tracking-wide text-slate-300 flex items-center gap-1.5">
                  <Zap className="w-3.5 h-3.5 text-[#FACC15]" />
                  <span>Quick Fleet Swap</span>
                </h2>
                <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">
                  {FLEET_PRESETS.map((fleet) => {
                    const active = liveState?.fleetId === fleet.id;
                    return (
                      <button
                        key={fleet.id}
                        type="button"
                        onClick={() => handleSelectFleet(fleet.id, fleet.hasSirens, fleet.name)}
                        className={`min-h-[54px] rounded-xl border px-3 py-2 text-left cursor-pointer transition-colors ${
                          active
                            ? 'bg-sky-600/25 border-sky-400 text-white'
                            : 'bg-slate-900 border-slate-700 text-slate-100 hover:bg-slate-800'
                        }`}
                      >
                        <div className="font-display font-bold text-xs truncate">{fleet.name}</div>
                        <div className="text-[11px] text-slate-400 truncate">{fleet.subtitle}</div>
                      </button>
                    );
                  })}
                </div>
              </section>

              <TvAppDownloadCard />
            </>
          )}

          {activeTab === 'controls' && (
            <>
              {/* Action Triggers */}
              <section className="space-y-2.5">
                <h2 className="text-xs font-display font-bold tracking-wide text-slate-300">
                  Live Actions
                </h2>

                <button
                  type="button"
                  onClick={() => void dispatchCommand({ type: 'pulse-siren' }, 'Pulse Siren')}
                  className="w-full min-h-[54px] rounded-2xl bg-gradient-to-r from-red-600 via-[#FF5A0A] to-amber-500 hover:brightness-110 active:scale-[0.99] text-sm font-display font-bold text-white shadow-lg flex items-center justify-center gap-2 cursor-pointer transition-all"
                >
                  <Siren className="w-5 h-5" />
                  <span>Pulse Siren &amp; Lights</span>
                </button>

                <div className="grid grid-cols-2 gap-2">
                  <button
                    type="button"
                    onClick={() => void dispatchCommand({ type: 'shuffle-track' }, 'New Track')}
                    className="min-h-[48px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-sky-300 flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    <Shuffle className="w-4 h-4" />
                    <span>New Track</span>
                  </button>

                  <button
                    type="button"
                    aria-pressed={activeVariety}
                    onClick={() =>
                      void dispatchCommand(
                        { type: 'toggle-variety', enabled: !activeVariety },
                        activeVariety ? 'Auto-Variety Off' : 'Auto-Variety On',
                      )
                    }
                    className={`min-h-[48px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer ${
                      activeVariety
                        ? 'bg-sky-600 border-sky-400 text-white'
                        : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    <Sparkles className="w-4 h-4" />
                    <span>Auto-Variety: {activeVariety ? 'On' : 'Off'}</span>
                  </button>
                </div>
              </section>

              {/* Scene Composer (Location × Race Type × Finish Type) */}
              <section
                data-testid="remote-scene-composer"
                className="space-y-3 pt-2 border-t border-white/10"
              >
                <div className="flex items-center justify-between gap-2">
                  <div className="min-w-0">
                    <h2 className="text-xs font-display font-bold tracking-wide text-slate-300">
                      Scene Composer
                    </h2>
                    <div className="text-[11px] text-slate-400 truncate mt-0.5">
                      {activeLocationMeta?.name ?? activeLocationId} ·{' '}
                      {activeRaceMeta?.name ?? activeRaceTypeId} ·{' '}
                      {activeFinishMeta?.name ?? activeFinishTypeId}
                      {activeFinishBinding === 'adaptive' ? ' · Adaptive rig' : ''}
                    </div>
                  </div>
                  <button
                    type="button"
                    data-testid="remote-mix-scene"
                    onClick={handleMixSceneCombo}
                    className="min-h-[44px] px-3 rounded-xl bg-[#FF5A0A]/20 hover:bg-[#FF5A0A]/30 border border-[#FF5A0A]/70 text-xs font-display font-bold text-[#FF9B6A] hover:text-white inline-flex items-center gap-1.5 whitespace-nowrap shrink-0 cursor-pointer"
                  >
                    <Dices className="w-4 h-4 shrink-0" />
                    <span>Mix Combo</span>
                  </button>
                </div>

                {/* Location */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Location</div>
                  <div className="grid grid-cols-2 gap-2">
                    {SCENE_CATALOG.stages.map((loc) => {
                      const active = activeLocationId === loc.id;
                      return (
                        <button
                          key={loc.id}
                          type="button"
                          data-testid={`remote-location-${loc.id}`}
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-scene-combo', locationId: loc.id },
                              `Location: ${loc.name}`,
                            )
                          }
                          className={`min-h-[44px] rounded-xl border px-2.5 text-xs font-display font-bold truncate cursor-pointer ${
                            active
                              ? 'bg-sky-600 border-sky-400 text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {loc.name}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Event Type */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Event Type</div>
                  <div className="grid grid-cols-2 gap-2">
                    {SCENE_CATALOG.events.map((rt) => {
                      const active = activeRaceTypeId === rt.id;
                      return (
                        <button
                          key={rt.id}
                          type="button"
                          data-testid={`remote-race-type-${rt.id}`}
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              {
                                type: 'set-scene-combo',
                                raceTypeId: rt.id,
                                ruleConfig: { ...rt.defaultRuleConfig },
                              },
                              `Event: ${rt.name}`,
                            )
                          }
                          className={`min-h-[44px] rounded-xl border px-2.5 text-xs font-display font-bold truncate cursor-pointer ${
                            active
                              ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {rt.name}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Finish Type */}
                <div className="space-y-1.5">
                  <div className="flex items-baseline justify-between gap-2 text-xs">
                    <span className="font-semibold text-slate-300">Finish Type</span>
                    <span
                      className={`text-[11px] truncate ${
                        activeFinishBinding === 'native'
                          ? 'text-emerald-300'
                          : activeFinishBinding === 'adaptive'
                            ? 'text-amber-300'
                            : 'text-slate-400'
                      }`}
                    >
                      {activeFinishBinding === 'native'
                        ? 'Seamless match'
                        : activeFinishBinding === 'adaptive'
                          ? 'Adaptive rig'
                          : 'Continuous'}
                    </span>
                  </div>
                  <div className="grid grid-cols-2 gap-2">
                    {SCENE_CATALOG.finishes.map((ft) => {
                      const active = activeFinishTypeId === ft.id;
                      const allowed = isFinishAllowed(ft, activeRaceMeta);
                      return (
                        <button
                          key={ft.id}
                          type="button"
                          data-testid={`remote-finish-type-${ft.id}`}
                          aria-pressed={active}
                          disabled={!allowed}
                          onClick={() =>
                            void dispatchCommand(
                              {
                                type: 'set-scene-combo',
                                finishTypeId: ft.id,
                                finishConfig: { ...ft.defaultFinishConfig },
                              },
                              `Finish: ${ft.name}`,
                            )
                          }
                          className={`min-h-[44px] rounded-xl border px-2.5 text-xs font-display font-bold truncate ${
                            active
                              ? 'bg-[#FF5A0A] border-[#FF8547] text-white cursor-pointer'
                              : allowed
                                ? 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800 cursor-pointer'
                                : 'bg-slate-950/60 border-slate-800 text-slate-600 cursor-not-allowed'
                          }`}
                        >
                          {ft.name}
                        </button>
                      );
                    })}
                  </div>
                </div>
              </section>

              {/* Camera, Lighting, Speed, Sirens */}
              <section className="space-y-4 pt-2 border-t border-white/10">
                {/* Camera */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300 flex items-center gap-1.5">
                    <Camera className="w-3.5 h-3.5 text-slate-400" />
                    <span>Camera</span>
                  </div>
                  <div className="grid grid-cols-3 gap-2">
                    {CAMERA_OPTIONS.map((opt) => {
                      const active = activeCamera === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-camera', cameraMode: opt.id },
                              `Camera: ${opt.label}`,
                            )
                          }
                          className={`min-h-[48px] rounded-xl border text-xs font-display font-bold cursor-pointer ${
                            active
                              ? 'bg-sky-600 border-sky-400 text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {opt.label}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Lighting */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Lighting</div>
                  <div className="grid grid-cols-3 gap-2">
                    {LIGHTING_OPTIONS.map((opt) => {
                      const active = activeLighting === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-lighting', lightingMode: opt.id },
                              `Lighting: ${opt.label}`,
                            )
                          }
                          className={`min-h-[48px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer ${
                            active
                              ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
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

                {/* Speed */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Speed</div>
                  <div className="grid grid-cols-3 gap-2">
                    {SPEED_OPTIONS.map((opt) => {
                      const active = Math.abs(activeSpeed - opt.value) < 0.08;
                      return (
                        <button
                          key={opt.label}
                          type="button"
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-speed', simSpeed: opt.value },
                              `Speed: ${opt.label}`,
                            )
                          }
                          className={`min-h-[48px] rounded-xl border text-xs font-display font-bold cursor-pointer ${
                            active
                              ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {opt.label}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Sirens & Emergency Lights */}
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-semibold text-slate-300">Sirens &amp; Emergency Lights</span>
                    <button
                      type="button"
                      role="switch"
                      aria-checked={activeLights}
                      onClick={() =>
                        void dispatchCommand(
                          {
                            type: 'set-siren',
                            sirenMode: activeSiren,
                            emergencyLightsEnabled: !activeLights,
                          },
                          activeLights ? 'Lights Off' : 'Lights On',
                        )
                      }
                      className={`min-h-[38px] px-3 rounded-lg border text-xs font-display font-bold cursor-pointer ${
                        activeLights
                          ? 'bg-emerald-600 border-emerald-400 text-white'
                          : 'bg-slate-900 border-slate-700 text-slate-400'
                      }`}
                    >
                      Lights: {activeLights ? 'On' : 'Off'}
                    </button>
                  </div>
                  <div className="grid grid-cols-3 gap-2">
                    {SIREN_OPTIONS.map((opt) => {
                      const active = activeSiren === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-siren', sirenMode: opt.id },
                              `Siren: ${opt.label}`,
                            )
                          }
                          className={`min-h-[48px] rounded-xl border text-xs font-display font-bold cursor-pointer ${
                            active
                              ? 'bg-red-600 border-red-400 text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {opt.label}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Sound Pack */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300 flex items-center gap-1.5">
                    <Volume2 className="w-3.5 h-3.5 text-amber-300" />
                    <span>Sound Pack</span>
                  </div>
                  <div className="grid grid-cols-3 gap-2">
                    {SOUND_PACK_OPTIONS.map((opt) => {
                      const active = activeSoundPack === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          data-testid={`remote-sound-pack-${opt.id}`}
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-sound-pack', soundPack: opt.id },
                              `Sound: ${opt.label}`,
                            )
                          }
                          className={`min-h-[48px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer ${
                            active
                              ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {opt.label}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Graphics Quality */}
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between text-xs">
                    <div className="font-semibold text-slate-300 flex items-center gap-1.5">
                      <Monitor className="w-3.5 h-3.5 text-sky-400" />
                      <span>Graphics Quality</span>
                    </div>
                    <button
                      type="button"
                      data-testid="remote-quality-auto"
                      aria-pressed={activeQuality === 'auto'}
                      onClick={() =>
                        void dispatchCommand(
                          { type: 'set-quality', quality: 'auto' },
                          'Quality: Auto',
                        )
                      }
                      className={`inline-flex items-center gap-1 min-h-[34px] px-2.5 rounded-lg border text-[11px] font-display font-bold cursor-pointer ${
                        activeQuality === 'auto'
                          ? 'bg-sky-600 border-sky-400 text-white'
                          : 'bg-slate-900 border-slate-700 text-slate-300 hover:bg-slate-800'
                      }`}
                    >
                      <RotateCcw className="w-3 h-3" />
                      <span>Auto</span>
                    </button>
                  </div>
                  <div className="grid grid-cols-3 gap-2">
                    {QUALITY_OPTIONS.map((opt) => {
                      const active = activeQuality === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          data-testid={`remote-quality-${opt.id}`}
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-quality', quality: opt.id },
                              `Quality: ${opt.label}`,
                            )
                          }
                          className={`min-h-[48px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer ${
                            active
                              ? 'bg-sky-600 border-sky-400 text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {opt.label}
                        </button>
                      );
                    })}
                  </div>
                </div>
              </section>
            </>
          )}

          {activeTab === 'community' && (
            <CommunityBrowser
              compact
              favoriteIds={favoriteIds}
              onToggleFavorite={onToggleFavorite}
              onPlayPreset={(preset, label) =>
                void dispatchCommand({ type: 'load-preset', preset }, label ?? preset.name)
              }
            />
          )}
        </div>
      </main>

      {/* Bottom Feedback Toast */}
      {statusFeedback && (
        <div
          role="status"
          className="fixed bottom-4 left-1/2 -translate-x-1/2 z-30 rounded-xl bg-slate-900/95 border border-emerald-400/50 px-4 py-2 text-xs font-display font-bold text-emerald-200 shadow-2xl flex items-center gap-1.5 whitespace-nowrap"
        >
          <Radio className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
          <span>{statusFeedback}</span>
        </div>
      )}
    </div>
  );
}
