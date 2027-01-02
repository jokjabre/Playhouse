import {
  Camera,
  CloudOff,
  Dices,
  Globe,
  LayoutGrid,
  Lock,
  Monitor,
  Moon,
  Pause,
  Pin,
  Play,
  Radio,
  RotateCcw,
  Shuffle,
  Siren,
  SkipBack,
  SkipForward,
  SlidersHorizontal,
  Sparkles,
  Sun,
  Sunset,
  Unlock,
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
  BUILTIN_SCENES,
  DEFAULT_EVENT_ID,
  DEFAULT_FINALE_ID,
  DEFAULT_STAGE_ID,
  DEFAULT_TRACK_TYPE_ID,
  getAllowedFinaleIds,
  getEventMeta,
  getFactoryScene,
  getFinaleMeta,
  getStageMeta,
  getTrackTypeMeta,
  isFinaleAllowed,
  isTrackTypeAllowed,
  resolveFinaleBinding,
  SCENE_CATALOG,
  updateSceneToyBox,
} from '../../storage';
import type {
  CameraMode,
  FleetPresetId,
  GraphicsQuality,
  LightingMode,
  QualityMode,
  RemoteRoomState,
  Scene,
  SirenMode,
  SoundPackId,
} from '../../types';
import { CommunityBrowser } from '../community/CommunityBrowser';
import { CompactApkInstallCard } from '../settings/InstallSoftwareSection';
import { RemoteSceneCard } from './RemoteSceneCard';

export interface RemoteControllerViewProps {
  initialRoomCode: string;
  favoriteIds: string[];
  onToggleFavorite: (id: string) => void;
}

type RemoteTabId = 'scenes' | 'controls' | 'community';

const SPEED_OPTIONS: ReadonlyArray<{ label: string; value: number }> = [
  { label: '0.25×', value: 0.25 },
  { label: '0.5×', value: 0.5 },
  { label: '1.0×', value: 1.0 },
  { label: '1.5×', value: 1.5 },
];

const SIREN_OPTIONS: ReadonlyArray<{ id: SirenMode; label: string }> = [
  { id: 'off', label: 'Off' },
  { id: 'smart', label: 'Smart' },
  { id: 'continuous', label: 'Always' },
];

const LIGHTING_OPTIONS: ReadonlyArray<{ id: LightingMode; label: string }> = [
  { id: 'day', label: 'Day' },
  { id: 'sunset', label: 'Sunset' },
  { id: 'night', label: 'Night' },
];

const QUALITY_OPTIONS: ReadonlyArray<{ id: GraphicsQuality; label: string }> = [
  { id: 'low', label: 'Low' },
  { id: 'medium', label: 'Medium' },
  { id: 'high', label: 'High' },
  { id: 'ultra', label: 'Ultra' },
];

const CAMERA_OPTIONS: ReadonlyArray<{ id: CameraMode; label: string }> = [
  { id: 'auto', label: 'Broadcast' },
  { id: 'diorama', label: 'Diorama' },
  { id: 'chase', label: 'Follow' },
  { id: 'onboard', label: 'Toy-Eye' },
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
  const [activeTab, setActiveTab] = useState<RemoteTabId>('scenes');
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

  const handleSelectFleet = (
    fleetId: Exclude<FleetPresetId, 'custom'>,
    hasSirens: boolean,
    label: string,
  ) => {
    const base = getFactoryScene();
    const nextLighting: LightingMode = liveState?.lightingMode ?? base.stage.lighting;
    const scene: Scene = updateSceneToyBox(
      {
        ...base,
        id: `remote-fleet-${fleetId}`,
        name: label,
        builtIn: false,
        stage: {
          id: liveState?.stageId ?? base.stage.id,
          lighting: nextLighting,
        },
        event: {
          id: liveState?.eventId ?? base.event.id,
        },
        finale: {
          id: liveState?.finaleId ?? base.finale.id,
        },
      },
      {
        fleetId,
        cameraMode: liveState?.cameraMode ?? 'auto',
        simSpeed: liveState?.simSpeed ?? 1.0,
        sirenMode: hasSirens
          ? liveState?.sirenMode === 'off'
            ? 'smart'
            : (liveState?.sirenMode ?? 'smart')
          : 'off',
        emergencyLightsEnabled: liveState?.emergencyLightsEnabled ?? true,
      },
    );
    void dispatchCommand({ type: 'load-scene', scene }, label);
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
  const activeCamera = liveState?.cameraMode ?? 'auto';
  const activeSpeed = liveState?.simSpeed ?? 1.0;
  const activeVariety = liveState?.autoVariety ?? false;
  const isPaused = liveState?.isPaused ?? false;
  const canPrev = liveState?.canPrev ?? false;
  const replayPinned = liveState?.replayPinned ?? false;
  const lockedDims = liveState?.lockedDims ?? [];
  const activeStageId = liveState?.stageId ?? DEFAULT_STAGE_ID;
  const activeTrackId = liveState?.trackId ?? DEFAULT_TRACK_TYPE_ID;
  const activeEventId = liveState?.eventId ?? DEFAULT_EVENT_ID;
  const activeFinaleId = liveState?.finaleId ?? DEFAULT_FINALE_ID;

  const activeStageMeta = getStageMeta(activeStageId);
  const activeTrackMeta = getTrackTypeMeta(activeTrackId);
  const activeEventMeta = getEventMeta(activeEventId);
  const activeFinaleMeta = getFinaleMeta(activeFinaleId);
  const activeFinaleBinding = resolveFinaleBinding(activeStageId, activeFinaleId);

  const handleMixSceneCombo = () => {
    const stages = SCENE_CATALOG.stages;
    const events = SCENE_CATALOG.events;

    const pickDistinct = <T extends { id: string }>(items: readonly T[], currentId: string): T => {
      if (items.length <= 1) return items[0];
      const idx = Math.floor(Math.random() * items.length);
      if (items[idx].id !== currentId) return items[idx];
      return items[(idx + 1) % items.length];
    };

    const nextStage = pickDistinct(stages, activeStageId);
    const nextEvent = pickDistinct(events, activeEventId);
    const trackPool = SCENE_CATALOG.trackTypes.filter((t) =>
      isTrackTypeAllowed(t, nextEvent, SCENE_CATALOG),
    );
    const tracks = trackPool.length > 0 ? trackPool : SCENE_CATALOG.trackTypes;
    const nextTrack = pickDistinct(tracks, activeTrackId);
    const allowedFinIds = getAllowedFinaleIds(nextEvent, SCENE_CATALOG);
    const finalePool = SCENE_CATALOG.finales.filter((f) => allowedFinIds.includes(f.id));
    const finales = finalePool.length > 0 ? finalePool : SCENE_CATALOG.finales;
    const nextFinale = pickDistinct(finales, activeFinaleId);

    void dispatchCommand(
      {
        type: 'set-scene-combo',
        stageId: nextStage.id,
        trackId: nextTrack.id,
        eventId: nextEvent.id,
        finaleId: nextFinale.id,
        ruleConfig: { ...nextEvent.defaultRuleConfig },
        finaleConfig: { ...nextFinale.defaultFinaleConfig },
      },
      `${nextStage.name} · ${nextTrack.name} · ${nextEvent.name} · ${nextFinale.name}`,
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
                    ? `${liveState.activeSceneName} · ${activeStageMeta?.name ?? activeStageId} · ${activeFinaleMeta?.name ?? activeFinaleId} · ${connectionLabel}`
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

          {/* Prominent Instant Transport: Prev · Play/Pause · Replay · Next */}
          <div className="grid grid-cols-4 gap-1.5">
            <button
              type="button"
              data-testid="remote-prev-round"
              disabled={!canPrev}
              onClick={() => void dispatchCommand({ type: 'prev-round' }, 'Previous Round')}
              className={`min-h-[44px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 whitespace-nowrap transition-transform ${
                canPrev
                  ? 'bg-slate-800 hover:bg-slate-700 active:scale-[0.98] border-slate-600 text-white cursor-pointer'
                  : 'bg-slate-900/70 border-slate-800 text-slate-600 cursor-not-allowed'
              }`}
            >
              <SkipBack className="w-4 h-4 shrink-0" />
              <span>Prev</span>
            </button>

            <button
              type="button"
              data-testid="remote-play-pause"
              onClick={() =>
                void dispatchCommand(
                  { type: 'toggle-play' },
                  isPaused ? 'Resume Scene' : 'Pause Scene',
                )
              }
              className="min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 active:scale-[0.98] border border-slate-600 text-xs font-display font-bold text-white flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer transition-transform"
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
              data-testid="remote-replay-track"
              onClick={() =>
                void dispatchCommand({ type: 'replay-track' }, 'Replay (New Track)')
              }
              className="min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 active:scale-[0.98] border border-sky-500/50 text-xs font-display font-bold text-sky-300 flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer transition-transform"
            >
              <RotateCcw className="w-4 h-4 shrink-0" />
              <span>Replay</span>
            </button>

            <button
              type="button"
              data-testid="remote-next-scene"
              onClick={() => void dispatchCommand({ type: 'next-scene' }, 'Next Mix')}
              className="min-h-[44px] rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] active:scale-[0.98] text-xs font-display font-bold text-white flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer transition-transform shadow-md shadow-[#FF5A0A]/20"
            >
              <SkipForward className="w-4 h-4 shrink-0" />
              <span>Next</span>
            </button>
          </div>

          {/* Live Mix Lock & Pin Strip */}
          <div className="flex items-center justify-between gap-2 pt-0.5">
            <div className="flex items-center gap-1.5 min-w-0 text-[11px] text-slate-300">
              <Lock className={`w-3.5 h-3.5 shrink-0 ${lockedDims.length > 0 ? 'text-amber-300' : 'text-slate-500'}`} />
              <span className="truncate">
                {lockedDims.length > 0
                  ? `${lockedDims.length} locked (${lockedDims.slice(0, 3).join(', ')}${lockedDims.length > 3 ? '…' : ''})`
                  : 'Everything Random'}
              </span>
            </div>
            <div className="flex items-center gap-1.5 shrink-0">
              <button
                type="button"
                data-testid="remote-replay-pin"
                aria-pressed={replayPinned}
                onClick={() =>
                  void dispatchCommand(
                    { type: 'toggle-replay-pin' },
                    replayPinned ? 'Unpin Setup' : 'Pin Setup',
                  )
                }
                className={`min-h-[34px] px-2.5 rounded-lg border text-[11px] font-display font-bold flex items-center gap-1 whitespace-nowrap cursor-pointer ${
                  replayPinned
                    ? 'bg-amber-500/25 border-amber-400 text-amber-200'
                    : 'bg-slate-800/90 border-slate-700 text-slate-300 hover:bg-slate-700'
                }`}
              >
                <Pin className="w-3 h-3 shrink-0" />
                <span>{replayPinned ? 'Pinned' : 'Pin Setup'}</span>
              </button>

              {lockedDims.length > 0 && (
                <button
                  type="button"
                  data-testid="remote-unlock-all"
                  onClick={() =>
                    void dispatchCommand({ type: 'unlock-all-mix' }, 'Unlock All')
                  }
                  className="min-h-[34px] px-2.5 rounded-lg bg-slate-800/90 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-bold text-slate-200 flex items-center gap-1 whitespace-nowrap cursor-pointer"
                >
                  <Unlock className="w-3 h-3 shrink-0" />
                  <span>Unlock All</span>
                </button>
              )}
            </div>
          </div>
        </div>
      </header>

      {/* Scrollable Main Content */}
      <main
        data-testid="remote-scroll-container"
        className="flex-1 min-h-0 overflow-y-auto overscroll-y-contain px-4 pt-3.5 pb-[max(80px,calc(var(--safe-bottom)+64px))]"
      >
        <div className="max-w-3xl mx-auto space-y-5">
          {/* 3-Tab Navigation: Scenes | Live Controls | Community */}
          <div
            role="tablist"
            aria-label="Remote Sections"
            className="grid grid-cols-3 gap-1.5 p-1 rounded-2xl bg-slate-900 border border-slate-800"
          >
            <button
              type="button"
              role="tab"
              data-testid="remote-tab-scenes"
              aria-selected={activeTab === 'scenes'}
              onClick={() => setActiveTab('scenes')}
              className={`min-h-[44px] rounded-xl px-2 text-xs font-display font-bold flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer ${
                activeTab === 'scenes'
                  ? 'bg-slate-100 text-slate-950 shadow-sm'
                  : 'text-slate-300 hover:bg-slate-800/80 hover:text-white'
              }`}
            >
              <LayoutGrid className="w-3.5 h-3.5 shrink-0" />
              <span>Scenes</span>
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

          {activeTab === 'scenes' && (
            <>
              <section className="space-y-3">
                <div className="flex items-baseline justify-between gap-2">
                  <h2 className="text-xs font-display font-bold tracking-wide text-slate-300">
                    {BUILTIN_SCENES.length > 0 ? 'Built-In Scenes' : 'Live Mix'}
                  </h2>
                  {BUILTIN_SCENES.length > 0 && (
                    <span className="text-xs text-slate-400 tabular-nums">
                      {BUILTIN_SCENES.length} scenes
                    </span>
                  )}
                </div>

                {BUILTIN_SCENES.length > 0 ? (
                  <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                    {BUILTIN_SCENES.map((scene) => (
                      <RemoteSceneCard
                        key={scene.id}
                        scene={scene}
                        active={liveState?.activeSceneId === scene.id}
                        onSelect={(selected) =>
                          void dispatchCommand(
                            { type: 'load-scene', scene: selected },
                            selected.name,
                          )
                        }
                      />
                    ))}
                  </div>
                ) : (
                  <div className="rounded-2xl bg-slate-900 border border-slate-800 p-4 space-y-3">
                    <div className="space-y-1">
                      <div className="font-display font-bold text-sm text-white">
                        Everything Random by Default
                      </div>
                      <p className="text-xs text-slate-400 leading-relaxed">
                        Tap <span className="text-slate-200 font-semibold">Next</span> to roll unlocked options,{' '}
                        <span className="text-slate-200 font-semibold">Replay</span> to keep this crew on a fresh track,
                        or pick a Quick Fleet Swap or Community Scene below.
                      </p>
                    </div>
                    <div className="grid grid-cols-2 gap-2">
                      <button
                        type="button"
                        onClick={() => void dispatchCommand({ type: 'next-scene' }, 'Roll Next Mix')}
                        className="min-h-[42px] rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white flex items-center justify-center gap-1.5 cursor-pointer"
                      >
                        <Dices className="w-4 h-4 shrink-0" />
                        <span>Roll New Mix</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => void dispatchCommand({ type: 'replay-track' }, 'Replay Track')}
                        className="min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-sky-300 flex items-center justify-center gap-1.5 cursor-pointer"
                      >
                        <RotateCcw className="w-4 h-4 shrink-0" />
                        <span>Same Crew, New Track</span>
                      </button>
                    </div>
                  </div>
                )}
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
                        onClick={() =>
                          handleSelectFleet(
                            fleet.id as Exclude<FleetPresetId, 'custom'>,
                            fleet.hasSirens,
                            fleet.name,
                          )
                        }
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

              <CompactApkInstallCard />
            </>
          )}

          {activeTab === 'controls' && (
            <>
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
                    onClick={() => void dispatchCommand({ type: 'replay-track' }, 'Replay (New Track)')}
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
                        activeVariety ? 'Auto-Roll Off' : 'Auto-Roll On',
                      )
                    }
                    className={`min-h-[48px] rounded-xl border text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer ${
                      activeVariety
                        ? 'bg-sky-600 border-sky-400 text-white'
                        : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                    }`}
                  >
                    <Sparkles className="w-4 h-4" />
                    <span>Auto-Roll: {activeVariety ? 'On' : 'Off'}</span>
                  </button>
                </div>
              </section>

              {/* Scene Composer (Stage × Event × Finale) */}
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
                      {activeStageMeta?.name ?? activeStageId} ·{' '}
                      {activeTrackMeta?.name ?? activeTrackId} ·{' '}
                      {activeEventMeta?.name ?? activeEventId} ·{' '}
                      {activeFinaleMeta?.name ?? activeFinaleId}
                      {activeFinaleBinding === 'adaptive' ? ' · Adaptive rig' : ''}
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

                {/* Stage */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Stage</div>
                  <div className="grid grid-cols-2 gap-2">
                    {SCENE_CATALOG.stages.map((stage) => {
                      const active = activeStageId === stage.id;
                      return (
                        <button
                          key={stage.id}
                          type="button"
                          data-testid={`remote-stage-${stage.id}`}
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-scene-combo', stageId: stage.id },
                              `Stage: ${stage.name}`,
                            )
                          }
                          className={`min-h-[44px] rounded-xl border px-2.5 text-xs font-display font-bold truncate cursor-pointer ${
                            active
                              ? 'bg-sky-600 border-sky-400 text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {stage.name}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Track Type */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Track</div>
                  <div className="grid grid-cols-2 gap-2">
                    {SCENE_CATALOG.trackTypes.map((tt) => {
                      const active = activeTrackId === tt.id;
                      const allowed = isTrackTypeAllowed(tt, activeEventMeta, SCENE_CATALOG);
                      return (
                        <button
                          key={tt.id}
                          type="button"
                          data-testid={`remote-track-${tt.id}`}
                          aria-pressed={active}
                          disabled={!allowed}
                          onClick={() =>
                            void dispatchCommand(
                              { type: 'set-scene-combo', trackId: tt.id },
                              `Track: ${tt.name}`,
                            )
                          }
                          className={`min-h-[44px] rounded-xl border px-2.5 text-xs font-display font-bold truncate ${
                            active
                              ? 'bg-violet-600 border-violet-400 text-white cursor-pointer'
                              : allowed
                                ? 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800 cursor-pointer'
                                : 'bg-slate-950/60 border-slate-800 text-slate-600 cursor-not-allowed'
                          }`}
                        >
                          {tt.name}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Event */}
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Event</div>
                  <div className="grid grid-cols-2 gap-2">
                    {SCENE_CATALOG.events.map((ev) => {
                      const active = activeEventId === ev.id;
                      return (
                        <button
                          key={ev.id}
                          type="button"
                          data-testid={`remote-event-${ev.id}`}
                          aria-pressed={active}
                          onClick={() =>
                            void dispatchCommand(
                              {
                                type: 'set-scene-combo',
                                eventId: ev.id,
                                ruleConfig: { ...ev.defaultRuleConfig },
                              },
                              `Event: ${ev.name}`,
                            )
                          }
                          className={`min-h-[44px] rounded-xl border px-2.5 text-xs font-display font-bold truncate cursor-pointer ${
                            active
                              ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {ev.name}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Finale */}
                <div className="space-y-1.5">
                  <div className="flex items-baseline justify-between gap-2 text-xs">
                    <span className="font-semibold text-slate-300">Finale</span>
                    <span
                      className={`text-[11px] truncate ${
                        activeFinaleBinding === 'native'
                          ? 'text-emerald-300'
                          : activeFinaleBinding === 'adaptive'
                            ? 'text-amber-300'
                            : 'text-slate-400'
                      }`}
                    >
                      {activeFinaleBinding === 'native'
                        ? 'Seamless match'
                        : activeFinaleBinding === 'adaptive'
                          ? 'Adaptive rig'
                          : 'Continuous'}
                    </span>
                  </div>
                  <div className="grid grid-cols-2 gap-2">
                    {SCENE_CATALOG.finales.map((fin) => {
                      const active = activeFinaleId === fin.id;
                      const allowed = isFinaleAllowed(fin, activeEventMeta);
                      return (
                        <button
                          key={fin.id}
                          type="button"
                          data-testid={`remote-finale-${fin.id}`}
                          aria-pressed={active}
                          disabled={!allowed}
                          onClick={() =>
                            void dispatchCommand(
                              {
                                type: 'set-scene-combo',
                                finaleId: fin.id,
                                finaleConfig: { ...fin.defaultFinaleConfig },
                              },
                              `Finale: ${fin.name}`,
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
                          {fin.name}
                        </button>
                      );
                    })}
                  </div>
                </div>
              </section>

              {/* Camera, Lighting, Speed, Sirens, Sound Pack, Quality */}
              <section className="space-y-4 pt-2 border-t border-white/10">
                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300 flex items-center gap-1.5">
                    <Camera className="w-3.5 h-3.5 text-slate-400" />
                    <span>Camera</span>
                  </div>
                  <div className="grid grid-cols-2 gap-2">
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

                {liveState?.racers && liveState.racers.length > 0 && (
                  <div className="space-y-1.5">
                    <div className="text-xs font-semibold text-slate-300">Follow Car</div>
                    <div className="grid grid-cols-2 gap-2">
                      {liveState.racers.map((car) => {
                        const focused = liveState.focusedRacerId === car.id;
                        return (
                          <button
                            key={car.id}
                            type="button"
                            aria-pressed={focused}
                            onClick={() =>
                              void dispatchCommand(
                                {
                                  type: 'set-focus-racer',
                                  racerId: focused ? '' : car.id,
                                },
                                focused ? 'Focus: Auto Story' : `Following: ${car.name}`,
                              )
                            }
                            className={`min-h-[42px] px-2.5 rounded-xl border text-xs font-semibold flex items-center gap-2 cursor-pointer ${
                              focused
                                ? 'bg-sky-600 border-sky-300 text-white'
                                : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                            }`}
                          >
                            <span
                              className="w-2.5 h-2.5 rounded-full shrink-0 border border-white/30"
                              style={{ backgroundColor: car.colorHex || '#E87A3E' }}
                            />
                            <span className="truncate">
                              {car.position ? `P${car.position} ` : ''}
                              {car.name}
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  </div>
                )}

                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Time of Day</div>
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

                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300">Playback Speed</div>
                  <div className="grid grid-cols-4 gap-2">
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
                          className={`min-h-[48px] rounded-xl border text-xs font-telemetry font-bold cursor-pointer ${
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

                <div className="space-y-1.5">
                  <div className="text-xs font-semibold text-slate-300 flex items-center gap-1.5">
                    <Volume2 className="w-3.5 h-3.5 text-amber-300" />
                    <span>Sound Pack</span>
                  </div>
                  <div className="grid grid-cols-3 gap-2">
                    {SCENE_CATALOG.soundPacks.map((opt) => {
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
                              `Sound: ${opt.name}`,
                            )
                          }
                          className={`min-h-[48px] rounded-xl border px-1.5 text-xs font-display font-bold cursor-pointer ${
                            active
                              ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                              : 'bg-slate-900 border-slate-700 text-slate-200 hover:bg-slate-800'
                          }`}
                        >
                          {opt.shortLabel}
                        </button>
                      );
                    })}
                  </div>
                </div>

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
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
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
              onPlayScene={(scene, label) =>
                void dispatchCommand({ type: 'load-scene', scene }, label ?? scene.name)
              }
            />
          )}
        </div>
      </main>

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
