/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { fleetHasEmergencyVehicles } from './entities';
import { RaceViewport, type ViewportRecorderHandle } from './rendering/RaceViewport';
import type { RecorderStatus } from './rendering/recorder';
import { pickNextVarietyShow } from './rendering/varietyDirector';
import {
  BUILTIN_SHOW_PRESETS,
  cloneShowPreset,
  deleteUserShowPreset,
  loadActiveSession,
  loadFavoritePresetIds,
  loadSavedCar,
  loadUserShowPresets,
  resetToFactoryShowPreset,
  saveActiveSession,
  saveCarCustomization,
  saveUserShowPreset,
  toggleFavoritePresetId,
} from './storage';
import { clampTrackLanes, COURSE_PRESETS, createFreshSeed } from './track';
import type {
  CameraMode,
  CarCustomization,
  FleetPresetId,
  GamePhase,
  LightingMode,
  LoopCountSetting,
  RaceSnapshot,
  RenderDiagnostics,
  ShowPreset,
  SirenMode,
  StartMode,
  UiTier,
  ViewportFraming,
} from './types';
import { OfflineIndicator } from './ui/controls/PWAInstallButton';
import { FpsCounter } from './ui/hud/FpsCounter';
import { RaceHud, type TouchDriveInput } from './ui/hud/RaceHud';
import type { StudioTabId } from './ui/menus/QuickDrawer';
import { useTvSpatialNavigation } from './ui/navigation/tvNavigation';

const QuickDrawer = lazy(() =>
  import('./ui/menus/QuickDrawer').then((m) => ({ default: m.QuickDrawer })),
);
const StudioDrawer = lazy(() =>
  import('./ui/studio/StudioDrawer').then((m) => ({ default: m.StudioDrawer })),
);
const GarageDrawer = lazy(() =>
  import('./ui/garage/GarageDrawer').then((m) => ({ default: m.GarageDrawer })),
);
const ResultsModal = lazy(() =>
  import('./ui/menus/ResultsModal').then((m) => ({ default: m.ResultsModal })),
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

export default function App() {
  const initialParams = useMemo(() => new URLSearchParams(window.location.search), []);
  const debugMode = initialParams.get('debug') === '1';
  const paramSeed = initialParams.get('seed');

  const [activeShow, setActiveShow] = useState<ShowPreset>(() => loadInitialShow(initialParams));
  const [uiTier, setUiTier] = useState<UiTier>('live');
  const [studioInitialTab, setStudioInitialTab] = useState<StudioTabId>('show');
  const [isPaused, setIsPaused] = useState<boolean>(false);
  const [autoPilot, setAutoPilot] = useState<boolean>(true);
  const [cleanTvView, setCleanTvView] = useState<boolean>(true);
  const [userShows, setUserShows] = useState<ShowPreset[]>(() => loadUserShowPresets());
  const [favoriteIds, setFavoriteIds] = useState<string[]>(() => loadFavoritePresetIds());
  const [playerCar, setPlayerCar] = useState<CarCustomization>(() => loadSavedCar());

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
  const [countdownNum, setCountdownNum] = useState<number>(0);
  const [lastSnapshot, setLastSnapshot] = useState<RaceSnapshot | null>(null);
  const [muted, setMuted] = useState<boolean>(false);
  const [audioNeedsUnlock, setAudioNeedsUnlock] = useState<boolean>(true);
  const [audioUnlockSignal, setAudioUnlockSignal] = useState<number>(0);
  const [hudControlsVisible, setHudControlsVisible] = useState<boolean>(true);
  const [demoNudgeSignal, setDemoNudgeSignal] = useState<{
    id: number;
    kind: 'drop' | 'rail-kick' | 'speed-pulse';
  } | null>(null);

  const diagListenerRef = useRef<((diag: RenderDiagnostics) => void) | null>(null);
  const hudHideTimerRef = useRef<number | null>(null);
  const touchInputRef = useRef<TouchDriveInput>({ steer: 0, tuck: false, brake: false });
  const recorderRef = useRef<ViewportRecorderHandle | null>(null);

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

  const loopCount: LoopCountSetting = autoPilot ? 'endless' : 'random';

  const allPresets = useMemo(
    () => [...BUILTIN_SHOW_PRESETS, ...userShows],
    [userShows],
  );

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
    focusScopeKey: `${uiTier}:${phase}`,
    disabled: phase === 'playing' && uiTier === 'live' && !autoPilot,
    onWakeHiddenHud: handleWakeHiddenHud,
  });

  useEffect(() => {
    document.body.dataset.state = phase;
  }, [phase]);

  const handleUnlockAudio = useCallback(() => {
    setAudioNeedsUnlock(false);
    setAudioUnlockSignal((n) => n + 1);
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
  }, [activeShow, allPresets, endlessStage]);

  const handleRaceFinish = useCallback((snapshot: RaceSnapshot) => {
    setLastSnapshot(snapshot);
    setUiTier('live');
  }, []);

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

  const handleStartRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle || !handle.isSupported()) return;
    void handle.startRecording(activeShow.name).catch(() => {
      setRecorderStatus('idle');
      setRecordedSeconds(0);
    });
  }, [activeShow.name]);

  const handleStopRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle) return;
    void handle.stopRecording().catch(() => {
      setRecorderStatus('idle');
      setRecordedSeconds(0);
    });
  }, []);

  const handleToggleAutoPilot = useCallback((nextAuto: boolean) => {
    setAutoPilot(nextAuto);
    setLastSnapshot(null);
    setIsPaused(false);
    setRaceRunId((n) => n + 1);
  }, []);

  const handleNudgePack = useCallback((kind: 'drop' | 'rail-kick' | 'speed-pulse') => {
    setDemoNudgeSignal((prev) => ({ id: (prev?.id ?? 0) + 1, kind }));
  }, []);

  const handleToggleDrawer = useCallback(() => {
    setUiTier((prev) => (prev === 'live' ? 'drawer' : 'live'));
  }, []);

  const handleCloseOverlay = useCallback(() => {
    setLastSnapshot(null);
    setIsPaused(false);
    setUiTier('live');
  }, []);

  const handleOpenStudio = useCallback((tab: StudioTabId = 'show') => {
    setStudioInitialTab(tab);
    setUiTier('studio');
  }, []);

  return (
    <main
      data-clean-recording={cleanRecordingMode ? 'true' : undefined}
      className={`relative w-full h-full overflow-hidden ${cleanRecordingMode ? 'cursor-none' : ''}`}
    >
      <RaceViewport
        phase={phase}
        uiTier={uiTier}
        startMode={activeShow.startMode}
        courseId={activeShow.trackStyleId}
        customTrack={activeShow.customTrack}
        loopCount={loopCount}
        carCount={activeShow.carCount}
        fleetId={activeShow.fleetId}
        customFleetSlots={activeShow.customFleetSlots}
        sirenMode={activeShow.sirenMode}
        emergencyLightsEnabled={activeShow.emergencyLightsEnabled}
        lightingMode={activeShow.lightingMode}
        proceduralSeed={proceduralSeed}
        endlessStage={endlessStage}
        playerCar={playerCar}
        physicsConfig={activeShow.physics}
        demoNudgeSignal={demoNudgeSignal}
        audioUnlockSignal={audioUnlockSignal}
        cameraMode={activeShow.cameraMode}
        customCamera={activeShow.customCamera}
        viewportFraming={viewportFraming}
        autoPilot={autoPilot}
        muted={muted}
        raceRunId={raceRunId}
        recorderRef={recorderRef}
        onCountdownChange={setCountdownNum}
        onRaceFinish={handleRaceFinish}
        onEndlessStageAdvance={handleEndlessStageAdvance}
        onToggleDrawer={handleToggleDrawer}
        onCloseOverlay={handleCloseOverlay}
        onCameraCycle={handleCameraCycle}
        onSelectCamera={handleSelectCamera}
        onToggleMute={handleToggleMute}
        onToggleCleanTv={handleToggleCleanTv}
        onToggleCleanMode={handleHotkeyCleanToggle}
        onTogglePause={handleTogglePause}
        onRestartRequest={handleRestartShow}
        onShuffleTrack={handleShuffleTrack}
        onAudioUnlocked={() => setAudioNeedsUnlock(false)}
        onRecorderStateChange={handleRecorderStateChange}
        touchInputRef={touchInputRef}
        onCanvasTap={wakeHudControls}
        onDiagnosticsUpdate={handleDiagnosticsUpdate}
      />

      <FpsCounter
        registerListener={registerDiagListener}
        debugMode={debugMode}
        hidden={cleanRecordingMode}
      />
      {!cleanRecordingMode && <OfflineIndicator />}

      {!cleanRecordingMode && uiTier === 'live' && !lastSnapshot && (
        <RaceHud
          showName={activeShow.name}
          countdownNum={countdownNum}
          autoPilot={autoPilot}
          cameraMode={activeShow.cameraMode}
          cleanTvView={cleanTvView}
          cleanRecordingMode={cleanRecordingMode}
          controlsVisible={hudControlsVisible}
          muted={muted}
          hasEmergencyVehicles={hasEmergencyVehicles}
          sirenMode={activeShow.sirenMode}
          audioNeedsUnlock={audioNeedsUnlock}
          touchInputRef={touchInputRef}
          onSelectCamera={handleSelectCamera}
          onShuffleTrack={handleShuffleTrack}
          onCycleSiren={handleCycleSiren}
          onToggleMute={handleToggleMute}
          onOpenDrawer={() => setUiTier('drawer')}
          onUnlockAudio={handleUnlockAudio}
          onUserInteract={wakeHudControls}
        />
      )}

      {!cleanRecordingMode && uiTier === 'drawer' && (
        <Suspense fallback={null}>
          <QuickDrawer
            activeShow={activeShow}
            allPresets={allPresets}
            favoriteIds={favoriteIds}
            isPaused={isPaused}
            autoPilot={autoPilot}
            cleanTvView={cleanTvView}
            onChangeShow={handleChangeShow}
            onSelectPreset={handleSelectPreset}
            onSaveShowAs={handleSaveShowAs}
            onDeletePreset={handleDeleteShow}
            onToggleFavorite={handleToggleFavorite}
            onTogglePause={handleTogglePause}
            onRestart={handleRestartShow}
            onShuffleTrack={handleShuffleTrack}
            onToggleAutoPilot={handleToggleAutoPilot}
            onToggleCleanTv={handleToggleCleanTv}
            onOpenGarage={() => setUiTier('garage')}
            onOpenStudio={handleOpenStudio}
            onClose={() => setUiTier('live')}
          />
        </Suspense>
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
            onCloseToQuickDrawer={() => setUiTier('drawer')}
            onCloseToLive={() => setUiTier('live')}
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
              setAutoPilot(false);
              setLastSnapshot(null);
              setIsPaused(false);
              setUiTier('live');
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
    </main>
  );
}
