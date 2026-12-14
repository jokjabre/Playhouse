import {
  Camera,
  CloudOff,
  Globe,
  Moon,
  Pause,
  Play,
  Radio,
  Shuffle,
  Siren,
  SlidersHorizontal,
  Sparkles,
  Sun,
  Sunset,
  Zap,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import { getCloudAvailability } from '../../cloud/firebaseClient';
import {
  joinRemoteRoom,
  normalizeRoomCode,
  sendRemoteCommand,
  type RemoteCommandPayload,
} from '../../cloud/remoteChannel';
import { FLEET_PRESETS } from '../../entities/fleetPresets';
import { BUILTIN_SHOW_PRESETS, getFactoryShowPreset } from '../../storage/showPresets';
import type {
  CameraMode,
  FleetPresetId,
  LightingMode,
  RemoteRoomState,
  ShowPreset,
  SirenMode,
} from '../../types';
import { CommunityBrowser } from '../community/CommunityBrowser';
import { TvAppDownloadCard } from '../controls/TvAppDownloadCard';

export interface RemoteControllerViewProps {
  initialRoomCode: string;
  favoriteIds: string[];
  onToggleFavorite: (id: string) => void;
}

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

const CAMERA_OPTIONS: Array<{ id: CameraMode; label: string }> = [
  { id: 'auto', label: 'Auto' },
  { id: 'tv', label: 'TV' },
  { id: 'chase', label: 'Chase' },
  { id: 'front', label: 'Front' },
  { id: 'flyby', label: 'Flyby' },
  { id: 'hood', label: 'Hood' },
];

export function RemoteControllerView({
  initialRoomCode,
  favoriteIds,
  onToggleFavorite,
}: RemoteControllerViewProps) {
  const [roomCode, setRoomCode] = useState(() => normalizeRoomCode(initialRoomCode));
  const [codeDraft, setCodeDraft] = useState(() => normalizeRoomCode(initialRoomCode));
  const [showRoomSwitcher, setShowRoomSwitcher] = useState(
    () => normalizeRoomCode(initialRoomCode).length !== 6,
  );
  const [liveState, setLiveState] = useState<RemoteRoomState | null>(null);
  const [activeTab, setActiveTab] = useState<'controls' | 'community'>('controls');
  const [statusFeedback, setStatusFeedback] = useState<string | null>(null);

  const availability = getCloudAvailability();

  useEffect(() => {
    let cancelled = false;
    let disconnectFn: (() => void) | null = null;

    if (roomCode.length !== 6) {
      setLiveState(null);
      return;
    }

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
    const normalized = normalizeRoomCode(codeDraft);
    if (normalized.length !== 6) {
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
  };

  const activeSiren = liveState?.sirenMode ?? 'smart';
  const activeLights = liveState?.emergencyLightsEnabled ?? true;
  const activeLighting = liveState?.lightingMode ?? 'day';
  const activeCamera = liveState?.cameraMode ?? 'tv';
  const activeSpeed = liveState?.simSpeed ?? 0.8;
  const activeVariety = liveState?.autoVariety ?? false;
  const isPaused = liveState?.isPaused ?? false;

  return (
    <div
      data-testid="remote-controller-view"
      className="h-[100dvh] w-full overflow-hidden bg-slate-950 text-slate-100 flex flex-col"
    >
      {/* Pinned Header */}
      <header className="shrink-0 z-20 bg-slate-900/95 backdrop-blur-md border-b border-white/10 px-4 pb-3 pt-[max(12px,var(--safe-top))] space-y-2.5">
        <div className="max-w-lg mx-auto flex items-center justify-between gap-2">
          <div className="min-w-0">
            <div className="flex items-center gap-2">
              <span
                className={`w-2.5 h-2.5 rounded-full shrink-0 ${
                  liveState ? 'bg-emerald-400' : availability === 'ready' ? 'bg-amber-400' : 'bg-slate-500'
                }`}
                aria-hidden="true"
              />
              <h1 className="font-display font-bold text-sm tracking-wide text-white truncate">
                Playhouse Remote
              </h1>
              {roomCode && (
                <span
                  data-testid="remote-room-code-badge"
                  className="px-2 py-0.5 rounded-md bg-slate-800 border border-slate-700 font-telemetry font-bold text-xs tracking-widest text-emerald-300"
                >
                  {roomCode}
                </span>
              )}
            </div>
            <p className="text-[11px] text-slate-400 truncate mt-0.5">
              {liveState
                ? `${liveState.activePresetName} · ${isPaused ? 'Paused' : 'Playing Live'}`
                : availability === 'unconfigured'
                  ? 'Offline preview (Firebase unconfigured)'
                  : roomCode.length === 6
                    ? 'Waiting for TV room state...'
                    : 'Enter a 6-character TV room code'}
            </p>
          </div>

          <button
            type="button"
            onClick={() => setShowRoomSwitcher((v) => !v)}
            className="min-h-[40px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-slate-200 shrink-0 cursor-pointer"
          >
            {showRoomSwitcher ? 'Hide' : 'Switch Room'}
          </button>
        </div>

        {showRoomSwitcher && (
          <form
            onSubmit={handleSwitchRoom}
            className="max-w-lg mx-auto flex items-center gap-2 pt-1"
          >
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
              className="min-h-[44px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-xs font-display font-bold text-white shrink-0 cursor-pointer"
            >
              Connect
            </button>
          </form>
        )}

        {/* Primary Tab Bar */}
        <div
          role="tablist"
          aria-label="Remote Sections"
          className="max-w-lg mx-auto grid grid-cols-2 gap-1.5"
        >
          <button
            type="button"
            role="tab"
            aria-selected={activeTab === 'controls'}
            onClick={() => setActiveTab('controls')}
            className={`min-h-[44px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              activeTab === 'controls'
                ? 'bg-[#FF5A0A] text-white'
                : 'bg-slate-800/80 text-slate-300 hover:bg-slate-800'
            }`}
          >
            <SlidersHorizontal className="w-4 h-4" />
            <span>Controls &amp; Shows</span>
          </button>

          <button
            type="button"
            role="tab"
            aria-selected={activeTab === 'community'}
            onClick={() => setActiveTab('community')}
            className={`min-h-[44px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              activeTab === 'community'
                ? 'bg-[#FF5A0A] text-white'
                : 'bg-slate-800/80 text-slate-300 hover:bg-slate-800'
            }`}
          >
            <Globe className="w-4 h-4" />
            <span>Community</span>
          </button>
        </div>
      </header>

      {/* Scrollable Main Content */}
      <main
        data-testid="remote-scroll-container"
        className="flex-1 min-h-0 overflow-y-auto overscroll-y-contain px-4 pt-4 pb-[max(80px,calc(var(--safe-bottom)+64px))]"
      >
        <div className="max-w-lg mx-auto space-y-5">
          {availability === 'unconfigured' && activeTab === 'controls' && (
            <div className="rounded-xl bg-slate-900 border border-amber-500/40 px-3.5 py-2.5 text-xs text-amber-200 flex items-start gap-2.5">
              <CloudOff className="w-4 h-4 shrink-0 mt-0.5 text-amber-300" />
              <span>
                Firebase keys are not set on this deployment. Add{' '}
                <code className="text-sky-300">VITE_FIREBASE_*</code> variables to control a live TV.
              </span>
            </div>
          )}

          {activeTab === 'community' ? (
            <CommunityBrowser
              compact
              favoriteIds={favoriteIds}
              onToggleFavorite={onToggleFavorite}
              onPlayPreset={(preset, label) =>
                void dispatchCommand({ type: 'load-preset', preset }, label ?? preset.name)
              }
            />
          ) : (
            <>
              {/* Quick Controls */}
              <section className="space-y-2.5">
                <h2 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
                  Quick Controls
                </h2>

                <button
                  type="button"
                  onClick={() => void dispatchCommand({ type: 'pulse-siren' }, 'Pulse Siren')}
                  className="w-full min-h-[54px] rounded-2xl bg-gradient-to-r from-red-600 via-[#FF5A0A] to-amber-500 hover:brightness-110 active:scale-[0.99] text-sm font-display font-bold text-white shadow-lg flex items-center justify-center gap-2 cursor-pointer transition-all"
                >
                  <Siren className="w-5 h-5" />
                  <span>Pulse Siren &amp; Lights!</span>
                </button>

                <div className="grid grid-cols-3 gap-2">
                  <button
                    type="button"
                    onClick={() =>
                      void dispatchCommand(
                        { type: 'toggle-play' },
                        isPaused ? 'Resume Show' : 'Pause Show',
                      )
                    }
                    className="min-h-[48px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-white flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    {isPaused ? (
                      <>
                        <Play className="w-4 h-4 fill-current text-emerald-400" />
                        <span>Play</span>
                      </>
                    ) : (
                      <>
                        <Pause className="w-4 h-4 text-amber-300" />
                        <span>Pause</span>
                      </>
                    )}
                  </button>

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
                    <span>Variety</span>
                  </button>
                </div>
              </section>

              {/* Speed, Siren, Lights, Lighting, Camera */}
              <section className="space-y-3.5 pt-2 border-t border-white/10">
                <h2 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
                  Live Toggles
                </h2>

                {/* Speed */}
                <div className="space-y-1.5">
                  <div className="text-[11px] font-semibold text-slate-400">Speed</div>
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
                  <div className="flex items-center justify-between text-[11px]">
                    <span className="font-semibold text-slate-400">Siren &amp; Emergency Lights</span>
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
                      className={`min-h-[34px] px-3 rounded-lg border text-[11px] font-display font-bold cursor-pointer ${
                        activeLights
                          ? 'bg-emerald-600 border-emerald-400 text-white'
                          : 'bg-slate-900 border-slate-700 text-slate-400'
                      }`}
                    >
                      Lights: {activeLights ? 'ON' : 'OFF'}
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

                {/* Lighting */}
                <div className="space-y-1.5">
                  <div className="text-[11px] font-semibold text-slate-400">Lighting</div>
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

                {/* Camera */}
                <div className="space-y-1.5">
                  <div className="text-[11px] font-semibold text-slate-400 flex items-center gap-1">
                    <Camera className="w-3.5 h-3.5" />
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
              </section>

              {/* Built-In Shows */}
              <section className="space-y-2.5 pt-2 border-t border-white/10">
                <h2 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
                  Built-In Shows
                </h2>
                <div className="grid grid-cols-2 gap-2">
                  {BUILTIN_SHOW_PRESETS.map((preset) => {
                    const active = liveState?.activePresetId === preset.id;
                    return (
                      <button
                        key={preset.id}
                        type="button"
                        onClick={() =>
                          void dispatchCommand({ type: 'load-preset', preset }, preset.name)
                        }
                        className={`min-h-[54px] rounded-xl border px-3 py-2 text-left cursor-pointer transition-colors ${
                          active
                            ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white'
                            : 'bg-slate-900 border-slate-700 text-slate-100 hover:bg-slate-800'
                        }`}
                      >
                        <div className="font-display font-bold text-xs leading-tight truncate">
                          {preset.name}
                        </div>
                        <div className="text-[10px] text-slate-400 mt-0.5 capitalize truncate">
                          {preset.carCount} cars · {preset.lightingMode}
                        </div>
                      </button>
                    );
                  })}
                </div>
              </section>

              {/* Quick Fleets */}
              <section className="space-y-2.5 pt-2 border-t border-white/10">
                <h2 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400 flex items-center gap-1.5">
                  <Zap className="w-3.5 h-3.5 text-[#FACC15]" />
                  <span>Switch Car Fleet</span>
                </h2>
                <div className="grid grid-cols-2 gap-2">
                  {FLEET_PRESETS.map((fleet) => {
                    const active = liveState?.fleetId === fleet.id;
                    return (
                      <button
                        key={fleet.id}
                        type="button"
                        onClick={() => handleSelectFleet(fleet.id, fleet.hasSirens, fleet.name)}
                        className={`min-h-[52px] rounded-xl border px-3 py-2 text-left cursor-pointer transition-colors ${
                          active
                            ? 'bg-sky-600/25 border-sky-400 text-white'
                            : 'bg-slate-900 border-slate-700 text-slate-100 hover:bg-slate-800'
                        }`}
                      >
                        <div className="font-display font-bold text-xs truncate">{fleet.name}</div>
                        <div className="text-[10px] text-slate-400 truncate">{fleet.subtitle}</div>
                      </button>
                    );
                  })}
                </div>
              </section>

              <TvAppDownloadCard />
            </>
          )}
        </div>
      </main>

      {/* Bottom Feedback Toast */}
      {statusFeedback && (
        <div
          role="status"
          className="fixed bottom-4 left-1/2 -translate-x-1/2 z-30 rounded-full bg-slate-900/95 border border-emerald-400/50 px-4 py-2 text-xs font-display font-bold text-emerald-200 shadow-2xl flex items-center gap-1.5"
        >
          <Radio className="w-3.5 h-3.5 text-emerald-400" />
          <span>{statusFeedback}</span>
        </div>
      )}
    </div>
  );
}
