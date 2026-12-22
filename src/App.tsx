/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { APP_NAME, isDevWebBuild } from './appMeta';
import {
  applyLightingModeTheme,
  CAMERA_ORDER,
  loadInitialShow,
  SIREN_ORDER,
} from './app/showHelpers';
import { useTvRemoteBridge } from './app/useTvRemoteBridge';
import { useViewportRecorder } from './app/useViewportRecorder';
import { getCommunityShowById, isFirebaseConfigured } from './cloud';
import { carToFleetSlot, FLEET_PRESETS, fleetHasEmergencyVehicles, resolveFleetSlot } from './entities';
import type { GarageBridgeHandle } from './godot/GodotViewport';
import { pickNextVarietyShow } from './rendering/varietyDirector';
import {
  BUILTIN_SHOW_PRESETS,
  clearGraphicsQuality,
  cloneShowPreset,
  createFreshSeed,
  deleteUserShowPreset,
  loadFavoritePresetIds,
  loadGraphicsQuality,
  loadUserShowPresets,
  resetToFactoryShowPreset,
  saveActiveSession,
  saveGraphicsQuality,
  saveUserShowPreset,
  toggleFavoritePresetId,
} from './storage';
import type {
  CameraMode,
  CustomFleetSlot,
  DriveMode,
  GamePhase,
  GarageViewOptions,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  HudTelemetry,
  LightingMode,
  QualityMode,
  RaceSnapshot,
  RenderDiagnostics,
  ShowPreset,
  UiTier,
  ViewportFraming,
} from './types';
import { ErrorBoundary } from './ui/controls/ErrorBoundary';
import { importWithChunkRecovery } from './ui/controls/chunkRecovery';
import { OfflineIndicator } from './ui/controls/PWAInstallButton';
import { DevStartGate } from './ui/hud/DevStartGate';
import { PinnedFpsBadge } from './ui/hud/PinnedFpsBadge';
import { RaceHud, type TouchDriveInput } from './ui/hud/RaceHud';
import { loadPinFpsPreference, savePinFpsPreference } from './ui/hud/fpsPinPreference';
import { useLowFpsWarning } from './ui/hud/useLowFpsWarning';
import type { DiagnosticsListener } from './ui/hud/useRenderDiagnostics';
import type { LineupTabId } from './ui/lineup/LineupDrawer';
import type { LineupRowId } from './ui/lineup/NowPlayingTab';
import { isBackKey, useTvSpatialNavigation } from './ui/navigation/tvNavigation';
import type { SettingsSectionId } from './ui/settings/SettingsModal';
import type { WorkshopTabId } from './ui/workshop/WorkshopDrawer';

const SPEED_CYCLE: readonly number[] = [0.55, 0.8, 1.05];
const LIGHTING_ORDER: readonly LightingMode[] = ['day', 'sunset', 'night'];
const DRIVE_ORDER: readonly DriveMode[] = ['auto', 'simple', 'expert'];

function stripVolatile(show: ShowPreset): Omit<ShowPreset, 'createdAt'> {
  const copy = { ...show };
  delete copy.createdAt;
  return copy;
}

function getNextSpeed(current: number): number {
  let nearestIdx = 0;
  for (let i = 1; i < SPEED_CYCLE.length; i++) {
    if (Math.abs(SPEED_CYCLE[i] - current) < Math.abs(SPEED_CYCLE[nearestIdx] - current)) {
      nearestIdx = i;
    }
  }
  return SPEED_CYCLE[(nearestIdx + 1) % SPEED_CYCLE.length];
}

function createSeededRng(seed: number): () => number {
  let state = (seed >>> 0) || 1;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function deriveBuiltInFleetSlots(fleetId: ShowPreset['fleetId'], carCount: number): CustomFleetSlot[] {
  const fleet = FLEET_PRESETS.find((item) => item.id === fleetId) ?? FLEET_PRESETS[0];
  if (!fleet || fleet.cars.length === 0) return [];
  const count = Math.max(1, Math.min(16, Math.round(carCount)));
  return Array.from({ length: count }, (_, idx) =>
    carToFleetSlot(fleet.cars[idx % fleet.cars.length]),
  );
}

const GodotViewport = lazy(() =>
  importWithChunkRecovery(() =>
    import('./godot/GodotViewport').then((m) => ({ default: m.GodotViewport })),
  ),
);
const LineupDrawer = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/lineup/LineupDrawer').then((m) => ({ default: m.LineupDrawer })),
  ),
);
const WorkshopDrawer = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/workshop/WorkshopDrawer').then((m) => ({ default: m.WorkshopDrawer })),
  ),
);
const SettingsModal = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/settings/SettingsModal').then((m) => ({ default: m.SettingsModal })),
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
const SendToTvModal = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/remote/SendToTvModal').then((m) => ({ default: m.SendToTvModal })),
  ),
);
const RemoteControllerView = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/remote/RemoteControllerView').then((m) => ({ default: m.RemoteControllerView })),
  ),
);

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
  const devStartGateEnabled = useMemo(() => isDevWebBuild(), []);
  const debugMode = initialParams.get('debug') === '1';
  const paramSeed = initialParams.get('seed');
  const paramShowId = initialParams.get('show');

  const [activeShow, setActiveShow] = useState<ShowPreset>(() => loadInitialShow(initialParams));
  const [baselineShow, setBaselineShow] = useState<ShowPreset>(() => cloneShowPreset(activeShow));
  const [uiTier, setUiTier] = useState<UiTier>('live');
  const [workshopTab, setWorkshopTab] = useState<WorkshopTabId>('track');
  const [lineupTab, setLineupTab] = useState<LineupTabId>('now');
  const [lineupRow, setLineupRow] = useState<LineupRowId | null>(null);
  const [awaitingStart, setAwaitingStart] = useState<boolean>(devStartGateEnabled);
  const [engineReady, setEngineReady] = useState<boolean>(false);
  const [isPaused, setIsPaused] = useState<boolean>(devStartGateEnabled);
  const [driveMode, setDriveMode] = useState<DriveMode>('auto');
  const autoPilot = driveMode === 'auto';
  const [cleanTvView, setCleanTvView] = useState<boolean>(true);
  const [userShows, setUserShows] = useState<ShowPreset[]>(() => loadUserShowPresets());
  const [favoriteIds, setFavoriteIds] = useState<string[]>(() => loadFavoritePresetIds());
  const [garageSlotIndex, setGarageSlotIndex] = useState<number>(0);
  const [garageRollNonce, setGarageRollNonce] = useState<number>(1);
  const [garageView, setGarageView] = useState<GarageViewOptions>(() => ({
    lightingMode: activeShow.lightingMode === 'night' ? 'night' : 'day',
    cameraPreset: 'three-quarter',
    autoSpin: true,
    lightsActive: true,
  }));
  const [isDesktopViewport, setIsDesktopViewport] = useState<boolean>(() =>
    typeof window !== 'undefined' ? window.innerWidth >= 768 : true,
  );
  const [settingsOpen, setSettingsOpen] = useState<boolean>(false);
  const [settingsSection, setSettingsSection] = useState<SettingsSectionId>('display');
  const [pairModalOpen, setPairModalOpen] = useState<boolean>(false);
  const [publishModalOpen, setPublishModalOpen] = useState<boolean>(false);

  const [proceduralSeed, setProceduralSeed] = useState<number>(() => {
    if (paramSeed && Number.isFinite(Number(paramSeed))) {
      return Math.max(1, Math.abs(Math.floor(Number(paramSeed))));
    }
    return activeShow.lockedSeed ?? createFreshSeed();
  });
  const [viewportFraming, setViewportFraming] = useState<ViewportFraming>('fill');
  const [cleanRecordingMode, setCleanRecordingMode] = useState<boolean>(false);
  const [endlessStage, setEndlessStage] = useState<number>(1);
  const [raceRunId, setRaceRunId] = useState<number>(1);
  const [graphicsQuality, setGraphicsQuality] = useState<GraphicsQuality | null>(() =>
    loadGraphicsQuality(),
  );
  const [diagnosticScale, setDiagnosticScale] = useState<number>(0);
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
  const [hudTelemetry, setHudTelemetry] = useState<HudTelemetry | null>(null);
  const [muted, setMuted] = useState<boolean>(false);
  const [audioNeedsUnlock, setAudioNeedsUnlock] = useState<boolean>(true);
  const [hudControlsVisible, setHudControlsVisible] = useState<boolean>(true);
  const [sirenPulseSignal, setSirenPulseSignal] = useState<number>(0);
  const [pinFps, setPinFps] = useState<boolean>(() => loadPinFpsPreference());

  const diagListenersRef = useRef<Set<DiagnosticsListener>>(new Set());
  const lastDiagRef = useRef<RenderDiagnostics | null>(null);
  const awaitingStartRef = useRef<boolean>(awaitingStart);
  awaitingStartRef.current = awaitingStart;
  const hudHideTimerRef = useRef<number | null>(null);
  const touchInputRef = useRef<TouchDriveInput>({
    steer: 0,
    throttle: 0,
    brake: false,
    airPitch: 0,
  });
  const syncDriveInputRef = useRef<(() => void) | null>(null);
  const nudgePackRef = useRef<((kind: 'drop' | 'rail-kick' | 'speed-pulse') => void) | null>(null);
  const garageBridgeRef = useRef<GarageBridgeHandle | null>(null);
  const garageEnteredRef = useRef<boolean>(false);
  const lastSentGarageCarRef = useRef<string>('');
  const lastSentGarageViewRef = useRef<string>('');

  useEffect(() => {
    const handleResize = () => setIsDesktopViewport(window.innerWidth >= 768);
    window.addEventListener('resize', handleResize, { passive: true });
    return () => window.removeEventListener('resize', handleResize);
  }, []);

  useEffect(() => {
    saveActiveSession(activeShow);
  }, [activeShow]);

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

  const hasEmergencyVehicles = useMemo(
    () => fleetHasEmergencyVehicles(activeShow.fleetId, activeShow.customFleetSlots),
    [activeShow.fleetId, activeShow.customFleetSlots],
  );

  const isBuiltInFleet =
    activeShow.fleetId !== 'custom' || activeShow.customFleetSlots.length === 0;

  const activeFleetName = useMemo(() => {
    if (!isBuiltInFleet) return 'Custom Pack';
    return FLEET_PRESETS.find((item) => item.id === activeShow.fleetId)?.name ?? activeShow.fleetId;
  }, [activeShow.fleetId, isBuiltInFleet]);

  const garageSlots = useMemo<CustomFleetSlot[]>(() => {
    if (activeShow.fleetId === 'custom' && activeShow.customFleetSlots.length > 0) {
      return activeShow.customFleetSlots;
    }
    return deriveBuiltInFleetSlots(activeShow.fleetId, activeShow.carCount);
  }, [activeShow.fleetId, activeShow.customFleetSlots, activeShow.carCount]);

  const safeGarageSlotIndex = Math.max(0, Math.min(garageSlots.length - 1, garageSlotIndex));

  const previewCar = useMemo(() => {
    const slot = garageSlots[safeGarageSlotIndex] ?? garageSlots[0];
    const seed = ((safeGarageSlotIndex + 1) * 2654435761) ^ (garageRollNonce * 2246822519);
    return resolveFleetSlot(slot, createSeededRng(seed), `Car ${safeGarageSlotIndex + 1}`);
  }, [garageSlots, safeGarageSlotIndex, garageRollNonce]);

  const effectiveGarageView = useMemo<GarageViewOptions>(
    () => ({
      ...garageView,
      viewportBiasX: isDesktopViewport ? 0.22 : 0.0,
      viewportBiasY: isDesktopViewport ? 0.02 : 0.22,
    }),
    [garageView, isDesktopViewport],
  );

  const isModified = useMemo(
    () => JSON.stringify(stripVolatile(activeShow)) !== JSON.stringify(stripVolatile(baselineShow)),
    [activeShow, baselineShow],
  );

  const registerDiagListener = useCallback((listener: DiagnosticsListener) => {
    diagListenersRef.current.add(listener);
    if (lastDiagRef.current) {
      listener(lastDiagRef.current);
    }
    return () => {
      diagListenersRef.current.delete(listener);
    };
  }, []);

  const handleDiagnosticsUpdate = useCallback((nextDiag: RenderDiagnostics) => {
    lastDiagRef.current = nextDiag;
    diagListenersRef.current.forEach((listener) => {
      listener(nextDiag);
    });
  }, []);

  const handleTogglePinFps = useCallback((pinned: boolean) => {
    setPinFps(pinned);
    savePinFpsPreference(pinned);
  }, []);

  const perfWarning = useLowFpsWarning(registerDiagListener);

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

  useEffect(() => {
    document.body.dataset.state = phase;
  }, [phase]);

  const handleUnlockAudio = useCallback(() => {
    setAudioNeedsUnlock(false);
  }, []);

  const handleStartRun = useCallback(() => {
    if (!engineReady) return;
    awaitingStartRef.current = false;
    setAwaitingStart(false);
    setIsPaused(false);
    handleUnlockAudio();
  }, [engineReady, handleUnlockAudio]);

  useEffect(() => {
    if (!audioNeedsUnlock || awaitingStart) return;
    const onFirstGesture = () => handleUnlockAudio();
    window.addEventListener('pointerdown', onFirstGesture, { once: true, capture: true });
    window.addEventListener('keydown', onFirstGesture, { once: true, capture: true });
    return () => {
      window.removeEventListener('pointerdown', onFirstGesture, { capture: true });
      window.removeEventListener('keydown', onFirstGesture, { capture: true });
    };
  }, [audioNeedsUnlock, awaitingStart, handleUnlockAudio]);

  // Block background viewport hotkeys while the dev-only start gate is active.
  useEffect(() => {
    if (!awaitingStart) return;
    const handleGateKeyDown = (e: KeyboardEvent) => {
      if (e.ctrlKey || e.metaKey || e.altKey || /^F\d+$/.test(e.code)) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      if (engineReady && (e.code === 'Enter' || e.code === 'Space')) {
        handleStartRun();
      }
    };
    window.addEventListener('keydown', handleGateKeyDown, { capture: true });
    return () => window.removeEventListener('keydown', handleGateKeyDown, { capture: true });
  }, [awaitingStart, engineReady, handleStartRun]);

  const handleChangeShow = useCallback((updater: (prev: ShowPreset) => ShowPreset) => {
    setActiveShow((prev) => updater(prev));
  }, []);

  const handleSelectPreset = useCallback((preset: ShowPreset) => {
    const cloned = cloneShowPreset(preset);
    setActiveShow(cloned);
    setBaselineShow(cloneShowPreset(cloned));
    setProceduralSeed(preset.lockedSeed ?? createFreshSeed());
    setEndlessStage(1);
    setLastSnapshot(null);
    setHudTelemetry(null);
    setIsPaused(awaitingStartRef.current);
    setRaceRunId((n) => n + 1);
  }, []);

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
      setBaselineShow(cloneShowPreset(toSave));
    },
    [activeShow],
  );

  const handleDeleteShow = useCallback((id: string) => {
    setUserShows(deleteUserShowPreset(id));
  }, []);

  const handleToggleFavorite = useCallback((id: string) => {
    setFavoriteIds(toggleFavoritePresetId(id));
  }, []);

  const handleResetFactory = useCallback(() => {
    const factory = resetToFactoryShowPreset();
    setActiveShow(factory);
    setBaselineShow(cloneShowPreset(factory));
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
    setHudTelemetry(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, []);

  const handleRestartShow = useCallback(() => {
    if (activeShow.lockedSeed !== null) {
      setProceduralSeed(activeShow.lockedSeed);
    }
    setLastSnapshot(null);
    setHudTelemetry(null);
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
    setProceduralSeed(activeShow.lockedSeed ?? createFreshSeed());
    if (activeShow.autoVariety) {
      setActiveShow(pickNextVarietyShow(activeShow, allPresets, nextStage));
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
      return { ...prev, sirenMode: SIREN_ORDER[(idx + 1) % SIREN_ORDER.length] };
    });
  }, []);

  const handleToggleMute = useCallback(() => setMuted((m) => !m), []);
  const handleToggleCleanTv = useCallback(() => setCleanTvView((v) => !v), []);
  const handleToggleCleanRecordingMode = useCallback(() => setCleanRecordingMode((v) => !v), []);
  const handleTogglePause = useCallback(() => setIsPaused((p) => !p), []);

  const handleHotkeyCleanToggle = useCallback(() => {
    if (cleanRecordingMode || uiTier === 'workshop') {
      setCleanRecordingMode((v) => !v);
    } else {
      setCleanTvView((v) => !v);
    }
  }, [cleanRecordingMode, uiTier]);

  const handleCycleSpeed = useCallback(() => {
    setActiveShow((prev) => {
      const nextSpeed = getNextSpeed(prev.physics.simSpeed);
      return {
        ...prev,
        simSpeed: nextSpeed,
        physics: { ...prev.physics, simSpeed: nextSpeed },
      };
    });
  }, []);

  const handleCycleLighting = useCallback(() => {
    setActiveShow((prev) => {
      const nextMode =
        LIGHTING_ORDER[(LIGHTING_ORDER.indexOf(prev.lightingMode) + 1) % LIGHTING_ORDER.length];
      return applyLightingModeTheme(prev, nextMode);
    });
  }, []);

  const handleSelectDriveMode = useCallback((nextMode: DriveMode) => {
    setDriveMode(nextMode);
    setLastSnapshot(null);
    setIsPaused(false);
    if (nextMode !== 'auto' && document.activeElement instanceof HTMLElement) {
      document.activeElement.blur();
    }
  }, []);

  const handleCycleDriveMode = useCallback(() => {
    const nextMode = DRIVE_ORDER[(DRIVE_ORDER.indexOf(driveMode) + 1) % DRIVE_ORDER.length];
    handleSelectDriveMode(nextMode);
  }, [driveMode, handleSelectDriveMode]);

  const handleSyncTouchDriveInput = useCallback(() => {
    syncDriveInputRef.current?.();
  }, []);

  const handleNudgePack = useCallback((kind: 'drop' | 'rail-kick' | 'speed-pulse') => {
    nudgePackRef.current?.(kind);
  }, []);

  const handlePulseSiren = useCallback(() => {
    setSirenPulseSignal((n) => n + 1);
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

  const tvRemote = useTvRemoteBridge({
    activeShow,
    isPaused,
    remoteQualityMode,
    allPresets,
    setActiveShow,
    setIsPaused,
    onSelectPreset: handleSelectPreset,
    onShuffleTrack: handleShuffleTrack,
    onPulseSiren: handlePulseSiren,
    onSelectGraphicsQuality: handleSelectGraphicsQuality,
    onAutoDetectGraphicsQuality: handleAutoDetectGraphicsQuality,
  });

  const handleRecorderToast = useCallback(
    (message: string) => tvRemote.showToast(message, 3500),
    [tvRemote.showToast],
  );

  const recorder = useViewportRecorder({
    activeShowName: activeShow.name,
    onNotifyError: handleRecorderToast,
  });

  const hasModalOpen =
    settingsOpen || pairModalOpen || publishModalOpen || Boolean(tvRemote.pendingTvBeam);

  useTvSpatialNavigation({
    focusScopeKey: `${uiTier}:${phase}:${settingsOpen ? 'settings' : ''}:${pairModalOpen ? 'pair' : ''}:${publishModalOpen ? 'pub' : ''}:${tvRemote.pendingTvBeam ? 'beam' : ''}`,
    disabled: awaitingStart || (phase === 'playing' && uiTier === 'live' && !autoPilot && !hasModalOpen),
    onWakeHiddenHud: handleWakeHiddenHud,
  });

  const handleToggleWorkshop = useCallback(() => {
    setUiTier((prev) => (prev === 'workshop' ? 'live' : 'workshop'));
  }, []);

  const handleOpenLineup = useCallback(() => {
    setLineupRow(null);
    setLineupTab('now');
    setUiTier('lineup');
  }, []);

  const handleOpenLineupRow = useCallback((rowId: LineupRowId) => {
    setLineupRow(rowId);
    setLineupTab('now');
    setUiTier('lineup');
  }, []);

  const handleOpenGarage = useCallback(
    (initialSlotIndex = 0) => {
      const targetIdx = Math.max(0, Math.min(Math.max(0, garageSlots.length - 1), initialSlotIndex));
      setGarageSlotIndex(targetIdx);
      setGarageRollNonce((n) => n + 1);
      setGarageView({
        lightingMode: activeShow.lightingMode === 'night' ? 'night' : 'day',
        cameraPreset: 'three-quarter',
        autoSpin: true,
        lightsActive: true,
      });
      setLastSnapshot(null);
      setIsPaused(false);
      setUiTier('garage');
    },
    [activeShow.lightingMode, garageSlots.length],
  );

  const handleCloseGarage = useCallback(() => {
    setLastSnapshot(null);
    setIsPaused(false);
    setUiTier('live');
    if (document.activeElement instanceof HTMLElement) {
      document.activeElement.blur();
    }
  }, []);

  const handleGarageSlotsChange = useCallback(
    (nextSlots: CustomFleetSlot[], nextSelectedIndex?: number) => {
      setActiveShow((prev) => ({
        ...prev,
        fleetId: 'custom',
        customFleetSlots: nextSlots,
        carCount: Math.max(1, Math.min(16, nextSlots.length)),
      }));
      if (typeof nextSelectedIndex === 'number') {
        setGarageSlotIndex(Math.max(0, Math.min(nextSlots.length - 1, nextSelectedIndex)));
      }
    },
    [],
  );

  const handleGarageViewPatch = useCallback((patch: Partial<GarageViewOptions>) => {
    setGarageView((prev) => ({ ...prev, ...patch }));
  }, []);

  const handleGarageOrbitChange = useCallback(
    (patch: { orbitYaw: number; orbitPitch: number; zoomDist: number; autoSpin: boolean }) => {
      setGarageView((prev) => {
        const next: GarageViewOptions = {
          ...prev,
          cameraPreset: undefined,
          orbitYaw: patch.orbitYaw,
          orbitPitch: patch.orbitPitch,
          zoomDist: patch.zoomDist,
          autoSpin: patch.autoSpin,
        };
        const resolvedNext: GarageViewOptions = {
          ...next,
          viewportBiasX: isDesktopViewport ? 0.22 : 0.0,
          viewportBiasY: isDesktopViewport ? 0.02 : 0.22,
        };
        lastSentGarageViewRef.current = JSON.stringify(resolvedNext);
        return next;
      });
    },
    [isDesktopViewport],
  );

  const handleGarageTestSiren = useCallback(() => {
    garageBridgeRef.current?.pulseGarageSiren(previewCar.sirenKind);
  }, [previewCar.sirenKind]);

  // Synchronize Garage Showroom enter / exit lifecycle with Godot
  useEffect(() => {
    if (uiTier === 'garage') {
      if (!garageEnteredRef.current) {
        garageEnteredRef.current = true;
        const carJson = JSON.stringify(previewCar);
        const viewJson = JSON.stringify(effectiveGarageView);
        lastSentGarageCarRef.current = carJson;
        lastSentGarageViewRef.current = viewJson;
        garageBridgeRef.current?.enterGarage(previewCar, effectiveGarageView);
      }
      return;
    }

    if (garageEnteredRef.current) {
      garageEnteredRef.current = false;
      lastSentGarageCarRef.current = '';
      lastSentGarageViewRef.current = '';
      garageBridgeRef.current?.exitGarage();
    }
  }, [uiTier, previewCar, effectiveGarageView]);

  // Stream live showcase car updates while inside Garage Showroom
  useEffect(() => {
    if (uiTier !== 'garage' || !garageEnteredRef.current) return;
    const carJson = JSON.stringify(previewCar);
    if (carJson === lastSentGarageCarRef.current) return;
    lastSentGarageCarRef.current = carJson;
    garageBridgeRef.current?.updateGarageCar(previewCar);
  }, [uiTier, previewCar]);

  // Stream live showroom view/lighting/camera preset updates while inside Garage Showroom
  useEffect(() => {
    if (uiTier !== 'garage' || !garageEnteredRef.current) return;
    const viewJson = JSON.stringify(effectiveGarageView);
    if (viewJson === lastSentGarageViewRef.current) return;
    lastSentGarageViewRef.current = viewJson;
    garageBridgeRef.current?.setGarageView(effectiveGarageView);
  }, [uiTier, effectiveGarageView]);

  const handleEditInWorkshop = useCallback((tab: WorkshopTabId) => {
    setWorkshopTab(tab);
    setUiTier('workshop');
  }, []);

  const handleOpenSettings = useCallback((section: SettingsSectionId = 'display') => {
    setSettingsSection(section);
    setSettingsOpen(true);
  }, []);

  const handleCloseOverlay = useCallback(() => {
    if (tvRemote.pendingTvBeam) {
      tvRemote.setPendingTvBeam(null);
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
    if (settingsOpen) {
      setSettingsOpen(false);
      return;
    }
    setLastSnapshot(null);
    setIsPaused(false);
    setUiTier('live');
  }, [tvRemote, pairModalOpen, publishModalOpen, settingsOpen]);

  // Close topmost modal before side-panel or viewport Escape listeners fire.
  useEffect(() => {
    if (!hasModalOpen) return;
    const handleEscapeCapture = (e: KeyboardEvent) => {
      if (!isBackKey(e)) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      handleCloseOverlay();
    };
    window.addEventListener('keydown', handleEscapeCapture, { capture: true });
    return () => window.removeEventListener('keydown', handleEscapeCapture, { capture: true });
  }, [hasModalOpen, handleCloseOverlay]);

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
          garageView={uiTier === 'garage' ? effectiveGarageView : null}
          viewportFraming={viewportFraming}
          graphicsQuality={graphicsQuality}
          qualityMode={remoteQualityMode}
          diagnosticScale={diagnosticScale}
          cleanRecordingMode={cleanRecordingMode}
          sirenPulseSignal={sirenPulseSignal}
          garageBridgeRef={garageBridgeRef}
          nudgePackRef={nudgePackRef}
          recorderRef={recorder.recorderRef}
          touchInputRef={touchInputRef}
          syncDriveInputRef={syncDriveInputRef}
          onGarageOrbitChange={handleGarageOrbitChange}
          onGraphicsProfileResolved={handleGraphicsProfileResolved}
          onRecorderStateChange={recorder.handleRecorderStateChange}
          onRecorderError={recorder.handleRecorderError}
          onDiagnosticsUpdate={handleDiagnosticsUpdate}
          onHudTelemetry={setHudTelemetry}
          onRoundFinished={handleEndlessStageAdvance}
          onToggleDrawer={handleToggleWorkshop}
          onCloseOverlay={handleCloseOverlay}
          onCameraCycle={handleCameraCycle}
          onSelectCamera={handleSelectCamera}
          onToggleMute={handleToggleMute}
          onToggleCleanTv={handleToggleCleanTv}
          onToggleCleanMode={handleHotkeyCleanToggle}
          onToggleRecord={recorder.handleToggleRecord}
          onTogglePause={handleTogglePause}
          onRestartRequest={handleRestartShow}
          onShuffleTrack={handleShuffleTrack}
          onPulseSiren={handlePulseSiren}
          onAudioUnlocked={() => setAudioNeedsUnlock(false)}
          onCanvasTap={wakeHudControls}
          onEngineReadyChange={setEngineReady}
        />
      </Suspense>

      {awaitingStart && engineReady && <DevStartGate onStart={handleStartRun} />}

      {!awaitingStart && !cleanRecordingMode && <OfflineIndicator />}

      {!awaitingStart && !cleanRecordingMode && uiTier !== 'garage' && !lastSnapshot && (
        <RaceHud
          showName={activeShow.name}
          countdownNum={0}
          hudTelemetry={hudTelemetry}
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
          isRemotePaired={tvRemote.remoteRoomCode !== null}
          isPaused={isPaused}
          simSpeed={activeShow.physics.simSpeed}
          lightingMode={activeShow.lightingMode}
          viewportFraming={viewportFraming}
          recorderSupported={recorder.recorderSupported}
          recorderStatus={recorder.recorderStatus}
          recordedSeconds={recorder.recordedSeconds}
          remoteRoomCode={tvRemote.remoteRoomCode}
          hasSavedTvCode={Boolean(tvRemote.savedTvRoomCode)}
          perfWarning={perfWarning}
          lineupOpen={uiTier === 'lineup'}
          workshopOpen={uiTier === 'workshop'}
          touchInputRef={touchInputRef}
          onTouchDriveChange={handleSyncTouchDriveInput}
          onSelectCamera={handleSelectCamera}
          onShuffleTrack={handleShuffleTrack}
          onCycleSiren={handleCycleSiren}
          onToggleMute={handleToggleMute}
          onOpenLineup={handleOpenLineup}
          onOpenWorkshop={handleToggleWorkshop}
          onOpenSettings={() => handleOpenSettings()}
          onOpenGarage={handleOpenGarage}
          onTogglePause={handleTogglePause}
          onRestart={handleRestartShow}
          onCycleSpeed={handleCycleSpeed}
          onCycleLighting={handleCycleLighting}
          onCycleDriveMode={handleCycleDriveMode}
          onChangeFraming={setViewportFraming}
          onToggleCleanMode={handleToggleCleanRecordingMode}
          onStartRecord={recorder.handleStartRecord}
          onStopRecord={recorder.handleStopRecord}
          onUnlockAudio={handleUnlockAudio}
          onUserInteract={wakeHudControls}
        />
      )}

      <PinnedFpsBadge
        registerListener={registerDiagListener}
        pinFps={pinFps}
        debugMode={debugMode}
        hidden={awaitingStart || cleanRecordingMode}
      />

      <ErrorBoundary
        variant="overlay"
        resetKey={`${uiTier}:${lastSnapshot ? 'res' : ''}:${settingsOpen ? 'settings' : ''}:${pairModalOpen ? 'pair' : ''}:${publishModalOpen ? 'pub' : ''}`}
        onClose={handleCloseOverlay}
      >
        {!cleanRecordingMode && uiTier === 'lineup' && (
          <Suspense fallback={null}>
            <LineupDrawer
              activeShow={activeShow}
              isModified={isModified}
              allPresets={allPresets}
              favoriteIds={favoriteIds}
              autoVariety={Boolean(activeShow.autoVariety)}
              driveMode={driveMode}
              initialTab={lineupTab}
              initialRow={lineupRow}
              onChangeShow={handleChangeShow}
              onShuffleTrack={handleShuffleTrack}
              onSelectDriveMode={handleSelectDriveMode}
              onOpenGarage={() => handleOpenGarage(0)}
              onEditInWorkshop={handleEditInWorkshop}
              onSelectPreset={handleSelectPreset}
              onSaveShow={handleSaveShowAs}
              onSaveShowAs={handleSaveShowAs}
              onDeletePreset={handleDeleteShow}
              onToggleFavorite={handleToggleFavorite}
              onToggleAutoVariety={(value) =>
                setActiveShow((prev) => ({ ...prev, autoVariety: value }))
              }
              onOpenPublishModal={() => setPublishModalOpen(true)}
              onClose={() => setUiTier('live')}
            />
          </Suspense>
        )}

        {!cleanRecordingMode && uiTier === 'workshop' && (
          <Suspense fallback={null}>
            <WorkshopDrawer
              activeShow={activeShow}
              isModified={isModified}
              initialTab={workshopTab}
              currentSeed={proceduralSeed}
              onChangeShow={handleChangeShow}
              onSaveShow={handleSaveShowAs}
              onOpenGarage={handleOpenGarage}
              onOpenLineupRow={handleOpenLineupRow}
              onNudgePack={handleNudgePack}
              onToggleSeedLock={handleToggleSeedLock}
              onApplySeed={handleApplySeed}
              onReplaySeed={handleReplaySeed}
              onTabChange={setWorkshopTab}
              onClose={() => setUiTier('live')}
            />
          </Suspense>
        )}

        {!cleanRecordingMode && uiTier === 'garage' && (
          <Suspense fallback={null}>
            <GarageDrawer
              fleetId={activeShow.fleetId}
              fleetName={activeFleetName}
              slots={garageSlots}
              isBuiltInFleet={isBuiltInFleet}
              selectedSlotIndex={safeGarageSlotIndex}
              previewCar={previewCar}
              garageView={effectiveGarageView}
              onSelectSlot={(idx) => {
                setGarageSlotIndex(idx);
                setGarageRollNonce((n) => n + 1);
              }}
              onChangeSlots={handleGarageSlotsChange}
              onPreviewRoll={() => setGarageRollNonce((n) => n + 1)}
              onChangeView={handleGarageViewPatch}
              onTestSiren={handleGarageTestSiren}
              onClose={handleCloseGarage}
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
              onOpenGarage={() => handleOpenGarage(0)}
              onTitle={() => {
                setLastSnapshot(null);
                handleOpenLineup();
              }}
            />
          </Suspense>
        )}

        {settingsOpen && (
          <Suspense fallback={null}>
            <SettingsModal
              isOpen={settingsOpen}
              initialSection={settingsSection}
              onClose={() => setSettingsOpen(false)}
              activeShowName={activeShow.name}
              savedTvRoomCode={tvRemote.savedTvRoomCode}
              remoteRoomCode={tvRemote.remoteRoomCode}
              cleanTvView={cleanTvView}
              graphicsTier={resolvedGraphicsTier}
              graphicsSource={graphicsProfileSource}
              diagnosticScale={diagnosticScale}
              pinFps={pinFps}
              debugMode={debugMode}
              registerDiagListener={registerDiagListener}
              onSelectGraphicsQuality={handleSelectGraphicsQuality}
              onAutoDetectGraphicsQuality={handleAutoDetectGraphicsQuality}
              onSelectDiagnosticScale={setDiagnosticScale}
              onTogglePinFps={handleTogglePinFps}
              onSendToTv={() => tvRemote.sendPresetToTv(activeShow)}
              onOpenPairModal={() => setPairModalOpen(true)}
              onToggleCleanTvView={(value) => setCleanTvView(value)}
              onResetFactory={handleResetFactory}
            />
          </Suspense>
        )}

        {pairModalOpen && (
          <Suspense fallback={null}>
            <TvPairModal
              roomCode={tvRemote.remoteRoomCode}
              isConnecting={tvRemote.remoteConnecting}
              cloudReady={cloudReady}
              onStartPairing={() => void tvRemote.handleStartRemotePairing()}
              onDisconnect={tvRemote.handleDisconnectRemote}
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

      {(tvRemote.pendingTvBeam || tvRemote.tvBeamToast) && (
        <Suspense fallback={null}>
          <SendToTvModal
            pendingLabel={tvRemote.pendingTvBeam?.label ?? null}
            tvCodeDraft={tvRemote.tvCodeDraft}
            savedTvRoomCode={tvRemote.savedTvRoomCode}
            toastMessage={tvRemote.tvBeamToast}
            onChangeCode={tvRemote.setTvCodeDraft}
            onConfirm={tvRemote.handleConfirmTvCode}
            onClearSavedCode={tvRemote.handleClearSavedTvCode}
            onCancel={() => tvRemote.setPendingTvBeam(null)}
          />
        </Suspense>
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
