/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { APP_NAME } from './appMeta';
import {
  clearSavedTvRoomCode,
  createTvRemoteRoom,
  getCommunityShowById,
  getSavedTvRoomCode,
  isFirebaseConfigured,
  normalizeRoomCode,
  saveTvRoomCode,
  sendRemoteCommand,
  type TvRemoteRoomHandle,
} from './cloud';
import { fleetHasEmergencyVehicles } from './entities';
import type { ViewportRecorderHandle } from './godot/GodotViewport';
import type { RecorderStatus } from './rendering/recorder';
import { pickNextVarietyShow } from './rendering/varietyDirector';
import {
  BUILTIN_SECTION_PRESETS,
  BUILTIN_SHOW_PRESETS,
  clampTrackLanes,
  clearGraphicsQuality,
  cloneShowPreset,
  COURSE_PRESETS,
  createFreshSeed,
  deleteUserShowPreset,
  loadActiveSession,
  loadFavoritePresetIds,
  loadGraphicsQuality,
  loadSavedCar,
  loadUserShowPresets,
  resetToFactoryShowPreset,
  saveActiveSession,
  saveCarCustomization,
  saveGraphicsQuality,
  saveUserShowPreset,
  toggleFavoritePresetId,
} from './storage';
import type {
  CameraMode,
  CarCustomization,
  DriveMode,
  FleetPresetId,
  GamePhase,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  LightingMode,
  QualityMode,
  RaceSnapshot,
  RemoteCommand,
  RemoteRoomState,
  RenderDiagnostics,
  ShowPreset,
  SirenMode,
  StartMode,
  UiTier,
  ViewportFraming,
} from './types';
import { ErrorBoundary } from './ui/controls/ErrorBoundary';
import { importWithChunkRecovery } from './ui/controls/chunkRecovery';
import { OfflineIndicator } from './ui/controls/PWAInstallButton';
import { FpsCounter } from './ui/hud/FpsCounter';
import { RaceHud, type TouchDriveInput } from './ui/hud/RaceHud';
import { QuickDrawer, type StudioTabId } from './ui/menus/QuickDrawer';
import { useTvSpatialNavigation } from './ui/navigation/tvNavigation';

const GodotViewport = lazy(() =>
  importWithChunkRecovery(() =>
    import('./godot/GodotViewport').then((m) => ({ default: m.GodotViewport })),
  ),
);
const StudioDrawer = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/studio/StudioDrawer').then((m) => ({ default: m.StudioDrawer })),
  ),
);
const GarageDrawer = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/garage/GarageDrawer').then((m) => ({ default: m.GarageDrawer })),
  ),
);
const ResultsModal = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/menus/ResultsModal').then((m) => ({ default: m.ResultsModal })),
  ),
);
const PublishShowModal = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/community/PublishShowModal').then((m) => ({ default: m.PublishShowModal })),
  ),
);
const TvPairModal = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/remote/TvPairModal').then((m) => ({ default: m.TvPairModal })),
  ),
);
const RemoteControllerView = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/remote/RemoteControllerView').then((m) => ({ default: m.RemoteControllerView })),
  ),
);

const CAMERA_ORDER: CameraMode[] = [
  'auto',
  'tv',
  'chase',
  'front',
  'flyby',
  'hood',
  'custom',
];

const SIREN_ORDER: SirenMode[] = ['off', 'smart', 'continuous'];

const VALID_FLEETS: readonly FleetPresetId[] = [
  'rainbow',
  'police-chase',
  'fire-rescue',
  'emergency-mix',
  'muscle-monster',
  'all-police',
  'custom',
];

const VALID_LIGHTING: readonly LightingMode[] = ['day', 'sunset', 'night'];

function applyLightingModeTheme(prev: ShowPreset, mode: LightingMode): ShowPreset {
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

function buildRemoteRoomState(
  roomCode: string,
  show: ShowPreset,
  isPaused: boolean,
  graphicsQuality: QualityMode = 'auto',
): RemoteRoomState {
  return {
    roomCode,
    activePresetName: show.name,
    activePresetId: show.id,
    fleetId: show.fleetId,
    cameraMode: show.cameraMode,
    sirenMode: show.sirenMode,
    emergencyLightsEnabled: show.emergencyLightsEnabled,
    lightingMode: show.lightingMode,
    soundPack: show.soundPack ?? 'plastic-toy',
    graphicsQuality,
    simSpeed: show.simSpeed,
    autoVariety: Boolean(show.autoVariety),
    isPaused,
    updatedAt: Date.now(),
  };
}

function loadInitialShow(params: URLSearchParams): ShowPreset {
  const loaded = loadActiveSession();
  let next = cloneShowPreset(loaded);

  const paramStyle = params.get('style');
  if (paramStyle && COURSE_PRESETS.some((p) => p.id === paramStyle)) {
    next = { ...next, trackStyleId: paramStyle };
  }

  const paramCars = Number(params.get('cars'));
  if (Number.isFinite(paramCars) && paramCars >= 1) {
    next = { ...next, carCount: Math.max(1, Math.min(16, Math.round(paramCars))) };
  }

  const paramLanesRaw = params.get('lanes');
  if (paramLanesRaw !== null && Number.isFinite(Number(paramLanesRaw))) {
    const safeLanes = clampTrackLanes(Number(paramLanesRaw));
    next = { ...next, physics: { ...next.physics, trackLanes: safeLanes } };
  }

  const paramStart = params.get('start');
  if (paramStart === 'show' || paramStart === 'race') {
    next = { ...next, startMode: paramStart as StartMode };
  }

  const paramFleet = params.get('fleet');
  if (paramFleet && VALID_FLEETS.includes(paramFleet as FleetPresetId)) {
    next = { ...next, fleetId: paramFleet as FleetPresetId };
  }

  const paramLighting = params.get('lighting');
  if (paramLighting && VALID_LIGHTING.includes(paramLighting as LightingMode)) {
    const mode = paramLighting as LightingMode;
    next = {
      ...next,
      lightingMode: mode,
      physics: { ...next.physics, lightingMode: mode },
    };
  }

  return next;
}

function RemoteRouteApp({ initialRoomCode }: { initialRoomCode: string }) {
  const [favoriteIds, setFavoriteIds] = useState<string[]>(() => loadFavoritePresetIds());

  useEffect(() => {
    document.body.dataset.state = 'remote';
    document.title = `${APP_NAME} Remote`;
  }, []);

  const handleToggleFavorite = useCallback((id: string) => {
    setFavoriteIds(toggleFavoritePresetId(id));
  }, []);

  return (
    <Suspense
      fallback={
        <div className="min-h-[100dvh] bg-slate-950 text-slate-300 flex items-center justify-center text-sm font-display">
          Loading {APP_NAME} Remote...
        </div>
      }
    >
      <RemoteControllerView
        initialRoomCode={initialRoomCode}
        favoriteIds={favoriteIds}
        onToggleFavorite={handleToggleFavorite}
      />
    </Suspense>
  );
}

function ShowHostApp({ initialParams }: { initialParams: URLSearchParams }) {
  const debugMode = initialParams.get('debug') === '1';
  const paramSeed = initialParams.get('seed');
  const paramShowId = initialParams.get('show');

  const [activeShow, setActiveShow] = useState<ShowPreset>(() => loadInitialShow(initialParams));
  const [uiTier, setUiTier] = useState<UiTier>('live');
  const [studioInitialTab, setStudioInitialTab] = useState<StudioTabId>('show');
  const [isPaused, setIsPaused] = useState<boolean>(false);
  const [driveMode, setDriveMode] = useState<DriveMode>('auto');
  const autoPilot = driveMode === 'auto';
  const [cleanTvView, setCleanTvView] = useState<boolean>(true);
  const [userShows, setUserShows] = useState<ShowPreset[]>(() => loadUserShowPresets());
  const [favoriteIds, setFavoriteIds] = useState<string[]>(() => loadFavoritePresetIds());
  const [playerCar, setPlayerCar] = useState<CarCustomization>(() => loadSavedCar());
  const [useCustomPlayerCar, setUseCustomPlayerCar] = useState<boolean>(false);

  const [remoteRoomCode, setRemoteRoomCode] = useState<string | null>(null);
  const [remoteConnecting, setRemoteConnecting] = useState<boolean>(false);
  const [pairModalOpen, setPairModalOpen] = useState<boolean>(false);
  const [publishModalOpen, setPublishModalOpen] = useState<boolean>(false);
  const [savedTvRoomCode, setSavedTvRoomCode] = useState<string | null>(() => getSavedTvRoomCode());
  const [pendingTvBeam, setPendingTvBeam] = useState<{ preset: ShowPreset; label: string } | null>(
    null,
  );
  const [tvCodeDraft, setTvCodeDraft] = useState<string>(() => getSavedTvRoomCode() ?? '');
  const [tvBeamToast, setTvBeamToast] = useState<string | null>(null);

  const [proceduralSeed, setProceduralSeed] = useState<number>(() => {
    if (paramSeed && Number.isFinite(Number(paramSeed))) {
      return Math.max(1, Math.abs(Math.floor(Number(paramSeed))));
    }
    return activeShow.lockedSeed ?? createFreshSeed();
  });
  const [viewportFraming, setViewportFraming] = useState<ViewportFraming>('fill');
  const [cleanRecordingMode, setCleanRecordingMode] = useState<boolean>(false);
  const [recorderStatus, setRecorderStatus] = useState<RecorderStatus>('idle');
  const [recordedSeconds, setRecordedSeconds] = useState<number>(0);
  const recorderSupported = useMemo(
    () =>
      typeof MediaRecorder !== 'undefined' &&
      typeof HTMLCanvasElement !== 'undefined' &&
      typeof HTMLCanvasElement.prototype.captureStream === 'function',
    [],
  );
  const [endlessStage, setEndlessStage] = useState<number>(1);
  const [raceRunId, setRaceRunId] = useState<number>(1);
  const [graphicsQuality, setGraphicsQuality] = useState<GraphicsQuality | null>(() =>
    loadGraphicsQuality(),
  );
  const [resolvedGraphicsTier, setResolvedGraphicsTier] = useState<GraphicsTier>(
    () => graphicsQuality ?? 'high',
  );
  const [graphicsProfileSource, setGraphicsProfileSource] = useState<GraphicsProfileSource>(() =>
    graphicsQuality ? 'saved' : 'auto',
  );
  const remoteQualityMode: QualityMode =
    graphicsProfileSource === 'saved' && graphicsQuality
      ? graphicsQuality
      : graphicsProfileSource === 'url' && resolvedGraphicsTier !== 'software'
        ? resolvedGraphicsTier
        : 'auto';
  const [lastSnapshot, setLastSnapshot] = useState<RaceSnapshot | null>(null);
  const [muted, setMuted] = useState<boolean>(false);
  const [audioNeedsUnlock, setAudioNeedsUnlock] = useState<boolean>(true);
  const [hudControlsVisible, setHudControlsVisible] = useState<boolean>(true);
  const [sirenPulseSignal, setSirenPulseSignal] = useState<number>(0);

  const diagListenerRef = useRef<((diag: RenderDiagnostics) => void) | null>(null);
  const hudHideTimerRef = useRef<number | null>(null);
  const touchInputRef = useRef<TouchDriveInput>({
    steer: 0,
    throttle: 0,
    brake: false,
    airPitch: 0,
  });
  const syncDriveInputRef = useRef<(() => void) | null>(null);
  const nudgePackRef = useRef<((kind: 'drop' | 'rail-kick' | 'speed-pulse') => void) | null>(null);
  const recorderRef = useRef<ViewportRecorderHandle | null>(null);
  const remoteRoomRef = useRef<TvRemoteRoomHandle | null>(null);
  const activeShowRef = useRef<ShowPreset>(activeShow);
  const isPausedRef = useRef<boolean>(isPaused);
  const remoteQualityModeRef = useRef<QualityMode>(remoteQualityMode);
  const sirenPulseTimerRef = useRef<number | null>(null);
  const sirenRestoreRef = useRef<{ sirenMode: SirenMode; emergencyLightsEnabled: boolean } | null>(
    null,
  );
  const tvToastTimerRef = useRef<number | null>(null);

  useEffect(() => {
    activeShowRef.current = activeShow;
    saveActiveSession(activeShow);
  }, [activeShow]);

  useEffect(() => {
    isPausedRef.current = isPaused;
  }, [isPaused]);

  useEffect(() => {
    remoteQualityModeRef.current = remoteQualityMode;
  }, [remoteQualityMode]);

  const phase: GamePhase =
    uiTier === 'garage'
      ? 'garage'
      : isPaused
        ? 'paused'
        : lastSnapshot !== null
          ? 'gameover'
          : 'playing';

  const allPresets = useMemo(
    () => [...BUILTIN_SHOW_PRESETS, ...userShows],
    [userShows],
  );
  const allPresetsRef = useRef<ShowPreset[]>(allPresets);
  useEffect(() => {
    allPresetsRef.current = allPresets;
  }, [allPresets]);

  const hasEmergencyVehicles = useMemo(
    () => fleetHasEmergencyVehicles(activeShow.fleetId, activeShow.customFleetSlots),
    [activeShow.fleetId, activeShow.customFleetSlots],
  );

  const registerDiagListener = useCallback((listener: ((diag: RenderDiagnostics) => void) | null) => {
    diagListenerRef.current = listener;
  }, []);

  const handleDiagnosticsUpdate = useCallback((nextDiag: RenderDiagnostics) => {
    diagListenerRef.current?.(nextDiag);
  }, []);

  const clearHudHideTimer = useCallback(() => {
    if (hudHideTimerRef.current !== null) {
      window.clearTimeout(hudHideTimerRef.current);
      hudHideTimerRef.current = null;
    }
  }, []);

  const wakeHudControls = useCallback(() => {
    setHudControlsVisible(true);
    clearHudHideTimer();
    if (phase === 'playing' && uiTier === 'live' && cleanTvView) {
      hudHideTimerRef.current = window.setTimeout(() => {
        setHudControlsVisible(false);
        hudHideTimerRef.current = null;
      }, 5000);
    }
  }, [phase, uiTier, cleanTvView, clearHudHideTimer]);

  useEffect(() => {
    if (phase === 'playing' && uiTier === 'live' && cleanTvView) {
      wakeHudControls();
      let lastMove = 0;
      const handlePointerMove = (e: PointerEvent) => {
        if (e.pointerType !== 'mouse') return;
        const now = performance.now();
        if (now - lastMove < 250) return;
        lastMove = now;
        wakeHudControls();
      };
      window.addEventListener('pointermove', handlePointerMove, { passive: true });
      return () => {
        window.removeEventListener('pointermove', handlePointerMove);
        clearHudHideTimer();
      };
    }
    clearHudHideTimer();
    setHudControlsVisible(true);
    return clearHudHideTimer;
  }, [phase, uiTier, cleanTvView, wakeHudControls, clearHudHideTimer]);

  const handleWakeHiddenHud = useCallback((): boolean => {
    if (phase === 'playing' && uiTier === 'live' && cleanTvView && !hudControlsVisible) {
      wakeHudControls();
      return true;
    }
    return false;
  }, [phase, uiTier, cleanTvView, hudControlsVisible, wakeHudControls]);

  useTvSpatialNavigation({
    focusScopeKey: `${uiTier}:${phase}:${pairModalOpen ? 'pair' : ''}:${publishModalOpen ? 'pub' : ''}:${pendingTvBeam ? 'beam' : ''}`,
    disabled: phase === 'playing' && uiTier === 'live' && !autoPilot,
    onWakeHiddenHud: handleWakeHiddenHud,
  });

  useEffect(() => {
    document.body.dataset.state = phase;
  }, [phase]);

  const handleUnlockAudio = useCallback(() => {
    setAudioNeedsUnlock(false);
  }, []);

  useEffect(() => {
    if (!audioNeedsUnlock) return;
    const onFirstGesture = () => handleUnlockAudio();
    window.addEventListener('pointerdown', onFirstGesture, { once: true, capture: true });
    window.addEventListener('keydown', onFirstGesture, { once: true, capture: true });
    return () => {
      window.removeEventListener('pointerdown', onFirstGesture, { capture: true });
      window.removeEventListener('keydown', onFirstGesture, { capture: true });
    };
  }, [audioNeedsUnlock, handleUnlockAudio]);

  const handleCarChange = useCallback((next: CarCustomization) => {
    setPlayerCar(next);
    setUseCustomPlayerCar(true);
    saveCarCustomization(next);
  }, []);

  const handleChangeShow = useCallback((updater: (prev: ShowPreset) => ShowPreset) => {
    setActiveShow((prev) => updater(prev));
  }, []);

  const handleSelectPreset = useCallback((preset: ShowPreset) => {
    setActiveShow(cloneShowPreset(preset));
    setProceduralSeed(preset.lockedSeed ?? createFreshSeed());
    setEndlessStage(1);
    setLastSnapshot(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, []);

  // Route 2: Deep-link ?show=<ID> loads community show preset on mount
  useEffect(() => {
    if (!paramShowId) return;
    let cancelled = false;
    void getCommunityShowById(paramShowId).then((record) => {
      if (!cancelled && record) {
        handleSelectPreset(record.preset);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [paramShowId, handleSelectPreset]);

  const handleSaveShowAs = useCallback(
    (name: string) => {
      const trimmed = name.trim();
      if (!trimmed) return;
      const toSave: ShowPreset = {
        ...cloneShowPreset(activeShow),
        id:
          !activeShow.builtIn && activeShow.name.toLowerCase() === trimmed.toLowerCase()
            ? activeShow.id
            : `user-show-${Date.now().toString(36)}`,
        name: trimmed,
        builtIn: false,
        createdAt: Date.now(),
      };
      const updatedList = saveUserShowPreset(toSave);
      setUserShows(updatedList);
      setActiveShow(toSave);
    },
    [activeShow],
  );

  const handleDeleteShow = useCallback((id: string) => {
    const updatedList = deleteUserShowPreset(id);
    setUserShows(updatedList);
  }, []);

  const handleToggleFavorite = useCallback((id: string) => {
    const nextFavs = toggleFavoritePresetId(id);
    setFavoriteIds(nextFavs);
  }, []);

  const handleResetFactory = useCallback(() => {
    const factory = resetToFactoryShowPreset();
    setActiveShow(factory);
    setProceduralSeed(createFreshSeed());
    setEndlessStage(1);
    setLastSnapshot(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, []);

  const handleShuffleTrack = useCallback(() => {
    setActiveShow((prev) => (prev.lockedSeed !== null ? { ...prev, lockedSeed: null } : prev));
    setProceduralSeed(createFreshSeed());
    setEndlessStage(1);
    setLastSnapshot(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, []);

  const handleRestartShow = useCallback(() => {
    if (activeShow.lockedSeed !== null) {
      setProceduralSeed(activeShow.lockedSeed);
    }
    setLastSnapshot(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, [activeShow.lockedSeed]);

  const handleToggleSeedLock = useCallback(() => {
    setActiveShow((prev) => ({
      ...prev,
      lockedSeed: prev.lockedSeed !== null ? null : proceduralSeed,
    }));
  }, [proceduralSeed]);

  const handleApplySeed = useCallback((seed: number) => {
    setProceduralSeed(seed);
    setActiveShow((prev) => ({ ...prev, lockedSeed: seed }));
    setEndlessStage(1);
    setLastSnapshot(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, []);

  const handleReplaySeed = useCallback(() => {
    const targetSeed = activeShow.lockedSeed ?? proceduralSeed;
    setProceduralSeed(targetSeed);
    setLastSnapshot(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, [activeShow.lockedSeed, proceduralSeed]);

  const handleEndlessStageAdvance = useCallback(() => {
    const nextStage = endlessStage + 1;
    setEndlessStage(nextStage);
    if (activeShow.lockedSeed !== null) {
      setProceduralSeed(activeShow.lockedSeed);
    } else {
      setProceduralSeed(createFreshSeed());
    }
    if (activeShow.autoVariety) {
      const nextShow = pickNextVarietyShow(activeShow, allPresets, nextStage);
      setActiveShow(nextShow);
    }
    setRaceRunId((n) => n + 1);
  }, [activeShow, allPresets, endlessStage]);

  const handleCameraCycle = useCallback(() => {
    setActiveShow((prev) => {
      const nextMode = CAMERA_ORDER[(CAMERA_ORDER.indexOf(prev.cameraMode) + 1) % CAMERA_ORDER.length];
      return { ...prev, cameraMode: nextMode };
    });
  }, []);

  const handleSelectCamera = useCallback((cameraMode: CameraMode) => {
    setActiveShow((prev) => ({ ...prev, cameraMode }));
  }, []);

  const handleCycleSiren = useCallback(() => {
    setActiveShow((prev) => {
      const idx = SIREN_ORDER.indexOf(prev.sirenMode);
      const nextMode = SIREN_ORDER[(idx + 1) % SIREN_ORDER.length];
      return { ...prev, sirenMode: nextMode };
    });
  }, []);

  const handleToggleMute = useCallback(() => {
    setMuted((m) => !m);
  }, []);

  const handleToggleCleanTv = useCallback(() => {
    setCleanTvView((v) => !v);
  }, []);

  const handleToggleCleanRecordingMode = useCallback(() => {
    setCleanRecordingMode((v) => !v);
  }, []);

  const handleHotkeyCleanToggle = useCallback(() => {
    if (cleanRecordingMode || uiTier === 'studio') {
      setCleanRecordingMode((v) => !v);
    } else {
      setCleanTvView((v) => !v);
    }
  }, [cleanRecordingMode, uiTier]);

  const handleTogglePause = useCallback(() => {
    setIsPaused((p) => !p);
  }, []);

  const handleRecorderStateChange = useCallback((status: RecorderStatus, elapsedSec: number) => {
    setRecorderStatus(status);
    setRecordedSeconds(elapsedSec);
  }, []);

  const handleRecorderError = useCallback((message: string) => {
    setRecorderStatus('idle');
    setRecordedSeconds(0);
    setTvBeamToast(message);
    if (tvToastTimerRef.current !== null) {
      window.clearTimeout(tvToastTimerRef.current);
    }
    tvToastTimerRef.current = window.setTimeout(() => {
      setTvBeamToast(null);
      tvToastTimerRef.current = null;
    }, 3500);
  }, []);

  const handleStartRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle || !handle.isSupported()) return;
    void handle.startRecording(activeShow.name).catch((err) => {
      handleRecorderError(err instanceof Error ? err.message : 'Could not start recording');
    });
  }, [activeShow.name, handleRecorderError]);

  const handleStopRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle) {
      setRecorderStatus('idle');
      setRecordedSeconds(0);
      return;
    }
    void handle.stopRecording().catch((err) => {
      handleRecorderError(err instanceof Error ? err.message : 'Could not save recording');
    });
  }, [handleRecorderError]);

  const handleToggleRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle || !handle.isSupported()) return;
    const status = handle.getStatus();
    if (status === 'idle') {
      handleStartRecord();
    } else if (status === 'recording') {
      handleStopRecord();
    }
  }, [handleStartRecord, handleStopRecord]);

  const handleSelectDriveMode = useCallback((nextMode: DriveMode) => {
    setDriveMode(nextMode);
    setLastSnapshot(null);
    setIsPaused(false);
    if (nextMode !== 'auto' && document.activeElement instanceof HTMLElement) {
      document.activeElement.blur();
    }
  }, []);

  const handleSyncTouchDriveInput = useCallback(() => {
    syncDriveInputRef.current?.();
  }, []);

  const handleNudgePack = useCallback((kind: 'drop' | 'rail-kick' | 'speed-pulse') => {
    nudgePackRef.current?.(kind);
  }, []);

  const handlePulseSiren = useCallback(() => {
    if (sirenPulseTimerRef.current !== null) {
      window.clearTimeout(sirenPulseTimerRef.current);
      sirenPulseTimerRef.current = null;
    } else {
      sirenRestoreRef.current = {
        sirenMode: activeShowRef.current.sirenMode,
        emergencyLightsEnabled: activeShowRef.current.emergencyLightsEnabled,
      };
    }

    setSirenPulseSignal((n) => n + 1);
    setActiveShow((prev) => ({
      ...prev,
      sirenMode: 'continuous',
      emergencyLightsEnabled: true,
    }));

    sirenPulseTimerRef.current = window.setTimeout(() => {
      const restore = sirenRestoreRef.current;
      sirenPulseTimerRef.current = null;
      sirenRestoreRef.current = null;
      if (restore) {
        setActiveShow((prev) => ({
          ...prev,
          sirenMode: restore.sirenMode,
          emergencyLightsEnabled: restore.emergencyLightsEnabled,
        }));
      }
    }, 4500);
  }, []);

  const handleGraphicsProfileResolved = useCallback(
    (tier: GraphicsTier, source: GraphicsProfileSource) => {
      setResolvedGraphicsTier(tier);
      setGraphicsProfileSource(source);
    },
    [],
  );

  const handleSelectGraphicsQuality = useCallback(
    (next: GraphicsQuality) => {
      if (
        resolvedGraphicsTier === next &&
        graphicsQuality === next &&
        graphicsProfileSource === 'saved'
      ) {
        return;
      }
      saveGraphicsQuality(next);
      setGraphicsQuality(next);
      setResolvedGraphicsTier(next);
      setGraphicsProfileSource('saved');
    },
    [graphicsProfileSource, graphicsQuality, resolvedGraphicsTier],
  );

  const handleAutoDetectGraphicsQuality = useCallback(() => {
    clearGraphicsQuality();
    setGraphicsQuality(null);
    setGraphicsProfileSource('auto');
  }, []);

  const handleRemoteCommand = useCallback(
    (cmd: RemoteCommand) => {
      switch (cmd.type) {
        case 'load-preset':
          handleSelectPreset(cmd.preset);
          return;
        case 'set-siren':
          setActiveShow((prev) => ({
            ...prev,
            sirenMode: cmd.sirenMode,
            emergencyLightsEnabled:
              typeof cmd.emergencyLightsEnabled === 'boolean'
                ? cmd.emergencyLightsEnabled
                : prev.emergencyLightsEnabled,
          }));
          return;
        case 'set-camera':
          setActiveShow((prev) => ({ ...prev, cameraMode: cmd.cameraMode }));
          return;
        case 'set-speed': {
          const clamped = Math.max(0.35, Math.min(1.4, cmd.simSpeed));
          setActiveShow((prev) => ({
            ...prev,
            simSpeed: clamped,
            physics: { ...prev.physics, simSpeed: clamped },
          }));
          return;
        }
        case 'set-lighting':
          setActiveShow((prev) => applyLightingModeTheme(prev, cmd.lightingMode));
          return;
        case 'set-sound-pack':
          setActiveShow((prev) => ({ ...prev, soundPack: cmd.soundPack }));
          return;
        case 'set-quality':
          if (cmd.quality === 'auto') {
            handleAutoDetectGraphicsQuality();
          } else {
            handleSelectGraphicsQuality(cmd.quality);
          }
          return;
        case 'shuffle-track':
          handleShuffleTrack();
          return;
        case 'toggle-play':
          setIsPaused((p) => !p);
          return;
        case 'toggle-variety':
          setActiveShow((prev) => ({ ...prev, autoVariety: cmd.enabled }));
          return;
        case 'pulse-siren':
          handlePulseSiren();
          return;
        case 'next-show': {
          const catalog = allPresetsRef.current;
          if (catalog.length === 0) return;
          const idx = catalog.findIndex((p) => p.id === activeShowRef.current.id);
          const next = catalog[(idx + 1) % catalog.length];
          handleSelectPreset(next);
          return;
        }
      }
    },
    [
      handleSelectPreset,
      handleShuffleTrack,
      handlePulseSiren,
      handleAutoDetectGraphicsQuality,
      handleSelectGraphicsQuality,
    ],
  );

  const showTvToast = useCallback((message: string) => {
    setTvBeamToast(message);
    if (tvToastTimerRef.current !== null) {
      window.clearTimeout(tvToastTimerRef.current);
    }
    tvToastTimerRef.current = window.setTimeout(() => {
      setTvBeamToast(null);
      tvToastTimerRef.current = null;
    }, 2600);
  }, []);

  const dispatchPresetToTvCode = useCallback(
    async (roomCode: string, preset: ShowPreset, label?: string) => {
      const displayName = label ?? preset.name;
      if (!isFirebaseConfigured()) {
        showTvToast(`Saved TV ${roomCode} (configure Firebase to beam live)`);
        return;
      }
      try {
        await sendRemoteCommand(roomCode, { type: 'load-preset', preset });
        showTvToast(`Sent "${displayName}" to TV (${roomCode})`);
      } catch {
        showTvToast('Could not reach TV — check connection');
      }
    },
    [showTvToast],
  );

  const sendPresetToTv = useCallback(
    (preset: ShowPreset, label?: string) => {
      const savedCode = getSavedTvRoomCode();
      if (savedCode) {
        setSavedTvRoomCode(savedCode);
        void dispatchPresetToTvCode(savedCode, preset, label);
        return;
      }
      setTvCodeDraft('');
      setPendingTvBeam({ preset, label: label ?? preset.name });
    },
    [dispatchPresetToTvCode],
  );

  const handleConfirmTvCode = useCallback(
    (e: React.FormEvent) => {
      e.preventDefault();
      if (!pendingTvBeam) return;
      const saved = saveTvRoomCode(tvCodeDraft);
      if (!saved) {
        showTvToast('Enter a valid 6-character TV room code');
        return;
      }
      const target = pendingTvBeam;
      setSavedTvRoomCode(saved);
      setPendingTvBeam(null);
      void dispatchPresetToTvCode(saved, target.preset, target.label);
    },
    [pendingTvBeam, tvCodeDraft, dispatchPresetToTvCode, showTvToast],
  );

  const handleClearSavedTvCode = useCallback(() => {
    clearSavedTvRoomCode();
    setSavedTvRoomCode(null);
    setTvCodeDraft('');
    showTvToast('Cleared saved TV code');
  }, [showTvToast]);

  const handleStartRemotePairing = useCallback(async () => {
    if (remoteRoomRef.current || remoteConnecting) return;
    setRemoteConnecting(true);
    try {
      const initialState = buildRemoteRoomState(
        '',
        activeShowRef.current,
        isPausedRef.current,
        remoteQualityModeRef.current,
      );
      const handle = await createTvRemoteRoom(initialState, handleRemoteCommand);
      if (handle) {
        remoteRoomRef.current = handle;
        setRemoteRoomCode(handle.roomCode);
      }
    } finally {
      setRemoteConnecting(false);
    }
  }, [remoteConnecting, handleRemoteCommand]);

  const handleDisconnectRemote = useCallback(() => {
    remoteRoomRef.current?.disconnect();
    remoteRoomRef.current = null;
    setRemoteRoomCode(null);
  }, []);

  // Sync live TV state to Firestore room whenever activeShow, isPaused, or quality changes
  useEffect(() => {
    const room = remoteRoomRef.current;
    if (!room || !remoteRoomCode) return;
    void room
      .updateState(buildRemoteRoomState(remoteRoomCode, activeShow, isPaused, remoteQualityMode))
      .catch(() => {});
  }, [remoteRoomCode, activeShow, isPaused, remoteQualityMode]);

  // Clean up remote listener and siren pulse timer on unmount
  useEffect(() => {
    return () => {
      remoteRoomRef.current?.disconnect();
      remoteRoomRef.current = null;
      if (sirenPulseTimerRef.current !== null) {
        window.clearTimeout(sirenPulseTimerRef.current);
      }
      if (tvToastTimerRef.current !== null) {
        window.clearTimeout(tvToastTimerRef.current);
      }
    };
  }, []);

  const handleToggleDrawer = useCallback(() => {
    setUiTier((prev) => (prev === 'live' ? 'drawer' : 'live'));
  }, []);

  const handleCloseOverlay = useCallback(() => {
    if (pendingTvBeam) {
      setPendingTvBeam(null);
      return;
    }
    if (pairModalOpen) {
      setPairModalOpen(false);
      return;
    }
    if (publishModalOpen) {
      setPublishModalOpen(false);
      return;
    }
    setLastSnapshot(null);
    setIsPaused(false);
    setUiTier('live');
  }, [pendingTvBeam, pairModalOpen, publishModalOpen]);

  const handleOpenStudio = useCallback((tab: StudioTabId = 'show') => {
    setStudioInitialTab(tab);
    setUiTier('studio');
  }, []);

  const cloudReady = isFirebaseConfigured();

  return (
    <main
      data-clean-recording={cleanRecordingMode ? 'true' : undefined}
      className={`relative w-full h-full overflow-hidden ${cleanRecordingMode ? 'cursor-none' : ''}`}
    >
      <Suspense fallback={null}>
        <GodotViewport
          showPreset={activeShow}
          proceduralSeed={proceduralSeed}
          raceRunId={raceRunId}
          phase={phase}
          uiTier={uiTier}
          driveMode={driveMode}
          autoPilot={autoPilot}
          paused={isPaused}
          cameraMode={activeShow.cameraMode}
          customCamera={activeShow.customCamera}
          lightingMode={activeShow.lightingMode}
          sirenMode={activeShow.sirenMode}
          emergencyLightsEnabled={activeShow.emergencyLightsEnabled}
          simSpeed={activeShow.physics.simSpeed}
          soundPack={activeShow.soundPack ?? 'plastic-toy'}
          muted={muted}
          autoVariety={Boolean(activeShow.autoVariety)}
          playerCar={useCustomPlayerCar ? playerCar : null}
          viewportFraming={viewportFraming}
          graphicsQuality={graphicsQuality}
          qualityMode={remoteQualityMode}
          cleanRecordingMode={cleanRecordingMode}
          sirenPulseSignal={sirenPulseSignal}
          nudgePackRef={nudgePackRef}
          recorderRef={recorderRef}
          touchInputRef={touchInputRef}
          syncDriveInputRef={syncDriveInputRef}
          onGraphicsProfileResolved={handleGraphicsProfileResolved}
          onRecorderStateChange={handleRecorderStateChange}
          onRecorderError={handleRecorderError}
          onDiagnosticsUpdate={handleDiagnosticsUpdate}
          onRoundFinished={handleEndlessStageAdvance}
          onToggleDrawer={handleToggleDrawer}
          onCloseOverlay={handleCloseOverlay}
          onCameraCycle={handleCameraCycle}
          onSelectCamera={handleSelectCamera}
          onToggleMute={handleToggleMute}
          onToggleCleanTv={handleToggleCleanTv}
          onToggleCleanMode={handleHotkeyCleanToggle}
          onToggleRecord={handleToggleRecord}
          onTogglePause={handleTogglePause}
          onRestartRequest={handleRestartShow}
          onShuffleTrack={handleShuffleTrack}
          onPulseSiren={handlePulseSiren}
          onAudioUnlocked={() => setAudioNeedsUnlock(false)}
          onCanvasTap={wakeHudControls}
        />
      </Suspense>

      <FpsCounter
        registerListener={registerDiagListener}
        debugMode={debugMode}
        hidden={cleanRecordingMode}
      />
      {!cleanRecordingMode && <OfflineIndicator />}

      {!cleanRecordingMode && uiTier === 'live' && !lastSnapshot && (
        <RaceHud
          showName={activeShow.name}
          countdownNum={0}
          driveMode={driveMode}
          autoPilot={autoPilot}
          cameraMode={activeShow.cameraMode}
          cleanTvView={cleanTvView}
          cleanRecordingMode={cleanRecordingMode}
          controlsVisible={hudControlsVisible}
          muted={muted}
          hasEmergencyVehicles={hasEmergencyVehicles}
          sirenMode={activeShow.sirenMode}
          audioNeedsUnlock={audioNeedsUnlock}
          isRemotePaired={remoteRoomCode !== null}
          touchInputRef={touchInputRef}
          onTouchDriveChange={handleSyncTouchDriveInput}
          onSelectCamera={handleSelectCamera}
          onShuffleTrack={handleShuffleTrack}
          onCycleSiren={handleCycleSiren}
          onToggleMute={handleToggleMute}
          onOpenDrawer={() => setUiTier('drawer')}
          onUnlockAudio={handleUnlockAudio}
          onUserInteract={wakeHudControls}
        />
      )}

      <ErrorBoundary
        variant="overlay"
        resetKey={`${uiTier}:${lastSnapshot ? 'res' : ''}:${pairModalOpen ? 'pair' : ''}:${publishModalOpen ? 'pub' : ''}`}
        onClose={handleCloseOverlay}
      >
        {!cleanRecordingMode && uiTier === 'drawer' && (
          <QuickDrawer
            activeShow={activeShow}
            allPresets={allPresets}
            favoriteIds={favoriteIds}
            isPaused={isPaused}
            driveMode={driveMode}
            cleanTvView={cleanTvView}
            remoteRoomCode={remoteRoomCode}
            savedTvRoomCode={savedTvRoomCode}
            onChangeShow={handleChangeShow}
            onSelectPreset={handleSelectPreset}
            onSaveShowAs={handleSaveShowAs}
            onDeletePreset={handleDeleteShow}
            onToggleFavorite={handleToggleFavorite}
            onTogglePause={handleTogglePause}
            onRestart={handleRestartShow}
            onShuffleTrack={handleShuffleTrack}
            onSelectDriveMode={handleSelectDriveMode}
            onToggleCleanTv={handleToggleCleanTv}
            onOpenPairModal={() => setPairModalOpen(true)}
            onSendToTv={sendPresetToTv}
            onOpenGarage={() => setUiTier('garage')}
            onOpenStudio={handleOpenStudio}
            onClose={() => setUiTier('live')}
            graphicsTier={resolvedGraphicsTier}
            graphicsSource={graphicsProfileSource}
            onSelectGraphicsQuality={handleSelectGraphicsQuality}
            onAutoDetectGraphicsQuality={handleAutoDetectGraphicsQuality}
          />
        )}

        {!cleanRecordingMode && uiTier === 'studio' && (
          <Suspense fallback={null}>
            <StudioDrawer
              activeShow={activeShow}
              savedShows={userShows}
              initialTab={studioInitialTab}
              currentSeed={proceduralSeed}
              viewportFraming={viewportFraming}
              cleanRecordingMode={cleanRecordingMode}
              recorderSupported={recorderSupported}
              recorderStatus={recorderStatus}
              recordedSeconds={recordedSeconds}
              onChangeShow={handleChangeShow}
              onLoadShow={handleSelectPreset}
              onSaveShowAs={handleSaveShowAs}
              onDeleteShow={handleDeleteShow}
              onResetFactory={handleResetFactory}
              onNudgePack={handleNudgePack}
              onRestartShow={handleRestartShow}
              onShuffleTrack={handleShuffleTrack}
              onToggleSeedLock={handleToggleSeedLock}
              onApplySeed={handleApplySeed}
              onReplaySeed={handleReplaySeed}
              onChangeFraming={setViewportFraming}
              onToggleCleanMode={handleToggleCleanRecordingMode}
              onStartRecord={handleStartRecord}
              onStopRecord={handleStopRecord}
              onTabChange={setStudioInitialTab}
              onOpenPublishModal={() => setPublishModalOpen(true)}
              onSendToTv={sendPresetToTv}
              savedTvRoomCode={savedTvRoomCode}
              onCloseToQuickDrawer={() => setUiTier('drawer')}
              onCloseToLive={() => setUiTier('live')}
              graphicsTier={resolvedGraphicsTier}
              graphicsSource={graphicsProfileSource}
              onSelectGraphicsQuality={handleSelectGraphicsQuality}
              onAutoDetectGraphicsQuality={handleAutoDetectGraphicsQuality}
            />
          </Suspense>
        )}

        {!cleanRecordingMode && uiTier === 'garage' && (
          <Suspense fallback={null}>
            <GarageDrawer
              car={playerCar}
              onChange={handleCarChange}
              onBack={() => setUiTier('drawer')}
              onRace={() => {
                setUseCustomPlayerCar(true);
                setDriveMode((prev) => (prev === 'auto' ? 'simple' : prev));
                setLastSnapshot(null);
                setIsPaused(false);
                setUiTier('live');
                if (document.activeElement instanceof HTMLElement) {
                  document.activeElement.blur();
                }
                setRaceRunId((n) => n + 1);
              }}
            />
          </Suspense>
        )}

        {!cleanRecordingMode && lastSnapshot && (
          <Suspense fallback={null}>
            <ResultsModal
              snapshot={lastSnapshot}
              hasNextCourse={true}
              onRaceAgain={() => {
                setLastSnapshot(null);
                setRaceRunId((n) => n + 1);
              }}
              onNextCourse={() => {
                setLastSnapshot(null);
                handleShuffleTrack();
              }}
              onOpenGarage={() => {
                setLastSnapshot(null);
                setUiTier('garage');
              }}
              onTitle={() => {
                setLastSnapshot(null);
                setUiTier('drawer');
              }}
            />
          </Suspense>
        )}

        {pairModalOpen && (
          <Suspense fallback={null}>
            <TvPairModal
              roomCode={remoteRoomCode}
              isConnecting={remoteConnecting}
              cloudReady={cloudReady}
              onStartPairing={() => void handleStartRemotePairing()}
              onDisconnect={handleDisconnectRemote}
              onClose={() => setPairModalOpen(false)}
            />
          </Suspense>
        )}

        {publishModalOpen && (
          <Suspense fallback={null}>
            <PublishShowModal
              preset={activeShow}
              onClose={() => setPublishModalOpen(false)}
            />
          </Suspense>
        )}
      </ErrorBoundary>

      {pendingTvBeam && (
        <div
          role="dialog"
          aria-modal="true"
          aria-labelledby="send-to-tv-modal-title"
          data-testid="send-to-tv-modal"
          className="fixed inset-0 z-50 bg-slate-950/75 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <form
            onSubmit={handleConfirmTvCode}
            className="w-full max-w-sm rounded-2xl bg-slate-900 border border-slate-700 p-5 space-y-4 shadow-2xl text-slate-100"
          >
            <div className="space-y-1">
              <h2 id="send-to-tv-modal-title" className="font-display font-bold text-base text-white">
                Send to TV
              </h2>
              <p className="text-xs text-slate-300 leading-relaxed">
                Enter the 6-character code shown on your {APP_NAME} TV screen to send{' '}
                <span className="font-semibold text-white">&ldquo;{pendingTvBeam.label}&rdquo;</span>.
              </p>
            </div>

            <input
              type="text"
              autoFocus
              aria-label="TV Room Code"
              maxLength={8}
              value={tvCodeDraft}
              onChange={(e) => setTvCodeDraft(normalizeRoomCode(e.target.value))}
              placeholder="e.g. K7M9P2"
              className="w-full min-h-[46px] rounded-xl bg-slate-950 border border-slate-700 px-3.5 font-telemetry text-base tracking-widest text-white uppercase placeholder:text-slate-500 focus:outline-none focus:border-emerald-400"
            />

            <div className="flex items-center justify-between gap-2 pt-1">
              {savedTvRoomCode ? (
                <button
                  type="button"
                  onClick={handleClearSavedTvCode}
                  className="min-h-[42px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-slate-300 cursor-pointer"
                >
                  Unpair
                </button>
              ) : (
                <span />
              )}

              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => setPendingTvBeam(null)}
                  className="min-h-[42px] px-4 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-display font-bold text-slate-200 cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  data-testid="send-to-tv-confirm"
                  disabled={normalizeRoomCode(tvCodeDraft).length !== 6}
                  className="min-h-[42px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 disabled:opacity-40 text-xs font-display font-bold text-white cursor-pointer"
                >
                  Pair &amp; Send
                </button>
              </div>
            </div>
          </form>
        </div>
      )}

      {tvBeamToast && (
        <div
          role="status"
          data-testid="tv-beam-toast"
          className="fixed bottom-5 left-1/2 -translate-x-1/2 z-50 rounded-xl bg-slate-900/95 border border-emerald-400/50 px-4 py-2.5 text-xs font-display font-bold text-emerald-200 shadow-2xl whitespace-nowrap"
        >
          {tvBeamToast}
        </div>
      )}
    </main>
  );
}

export default function App() {
  const initialParams = useMemo(() => new URLSearchParams(window.location.search), []);

  if (initialParams.has('remote')) {
    return <RemoteRouteApp initialRoomCode={initialParams.get('remote') ?? ''} />;
  }

  return <ShowHostApp initialParams={initialParams} />;
}
