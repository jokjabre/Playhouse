/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { RaceViewport } from './rendering/RaceViewport';
import { OfflineIndicator } from './ui/controls/PWAInstallButton';
import { FpsCounter } from './ui/hud/FpsCounter';
import {
  deleteCustomPhysicsPreset,
  deleteCustomSectionPreset,
  loadCustomTrackConfig,
  loadDefaultRacePhysics,
  loadFactoryPhysics,
  loadSavedCar,
  loadSavedPhysicsPresets,
  loadSavedSectionPresets,
  mergePhysicsSections,
  PHYSICS_SECTION_IDS,
  physicsConfigsEqual,
  saveCarCustomization,
  saveCustomPhysicsPreset,
  saveCustomSectionPreset,
  saveCustomTrackConfig,
  saveDefaultRacePhysics,
  saveFactoryPhysics,
} from './storage';
import { clampTrackLanes, COURSE_PRESETS, createFreshSeed } from './track';
import type {
  CameraMode,
  CarCountSetting,
  CarCustomization,
  CustomTrackConfig,
  GamePhase,
  LoopCountSetting,
  PhysicsConfig,
  PhysicsPreset,
  PhysicsSectionId,
  RaceSnapshot,
  RenderDiagnostics,
  SectionPreset,
  SimMode,
  SimPace,
  StartMode,
} from './types';
import { RaceHud, type TouchDriveInput } from './ui/hud/RaceHud';
import { TitleOverlay } from './ui/menus/TitleOverlay';
import { useTvSpatialNavigation } from './ui/navigation/tvNavigation';

const PhysicsLabPanel = lazy(() =>
  import('./ui/controls/physicsLab/PhysicsLabPanel').then((m) => ({ default: m.PhysicsLabPanel })),
);
const GarageDrawer = lazy(() =>
  import('./ui/garage/GarageDrawer').then((m) => ({ default: m.GarageDrawer })),
);
const PauseModal = lazy(() =>
  import('./ui/menus/PauseModal').then((m) => ({ default: m.PauseModal })),
);
const ResultsModal = lazy(() =>
  import('./ui/menus/ResultsModal').then((m) => ({ default: m.ResultsModal })),
);

const CAMERA_ORDER: CameraMode[] = [
  'tv',
  'action',
  'spin',
  'flyby',
  'chase',
  'hood',
  'broadcast',
  'orbit',
];
const clampCarCount = (n: number): CarCountSetting => Math.max(1, Math.min(16, Math.round(n)));

export default function App() {
  const initialParams = useMemo(() => new URLSearchParams(window.location.search), []);
  const startDemo = initialParams.get('demo') === '1';
  const startInTv = initialParams.get('tv') === '1';
  const startAuto = initialParams.get('autostart') === '1';
  const startWater = initialParams.get('water') === '1';
  const debugMode = initialParams.get('debug') === '1';
  const paramCars = Number(initialParams.get('cars'));
  const initialCarCount: CarCountSetting =
    Number.isFinite(paramCars) && paramCars >= 1 ? clampCarCount(paramCars) : 6;
  const paramSeed = initialParams.get('seed');
  const paramLanesRaw = initialParams.get('lanes');
  const paramLanes =
    paramLanesRaw !== null && Number.isFinite(Number(paramLanesRaw))
      ? clampTrackLanes(Number(paramLanesRaw))
      : null;

  const paramStyle = initialParams.get('style');
  const initialStyleId =
    paramStyle && COURSE_PRESETS.some((p) => p.id === paramStyle) ? paramStyle : COURSE_PRESETS[0].id;
  const initialLoops: LoopCountSetting =
    startInTv || initialParams.get('loops') === 'endless' ? 'endless' : 'random';
  const initialStartMode: StartMode = initialParams.get('start') === 'show' ? 'show' : 'race';

  const [phase, setPhase] = useState<GamePhase>(
    startDemo || startInTv || startAuto || startWater ? 'playing' : 'title',
  );
  const [simMode, setSimMode] = useState<SimMode>(startDemo ? 'demo' : 'race');
  const [startMode, setStartMode] = useState<StartMode>(initialStartMode);
  const [courseId, setCourseId] = useState<string>(initialStyleId);
  const [customTrack, setCustomTrack] = useState<CustomTrackConfig>(() => loadCustomTrackConfig());
  const [loopCount, setLoopCount] = useState<LoopCountSetting>(initialLoops);
  const [carCount, setCarCount] = useState<CarCountSetting>(initialCarCount);
  const [simPace, setSimPace] = useState<SimPace>(startInTv ? 'chill' : 'gentle');
  const [proceduralSeed, setProceduralSeed] = useState<number>(() =>
    paramSeed && Number.isFinite(Number(paramSeed)) ? Math.abs(Math.floor(Number(paramSeed))) : createFreshSeed(),
  );
  const [endlessStage, setEndlessStage] = useState<number>(1);
  const [playerCar, setPlayerCar] = useState<CarCustomization>(() => loadSavedCar());
  const [factoryPhysics, setFactoryPhysics] = useState<PhysicsConfig>(() => loadFactoryPhysics());
  const [defaultRacePhysics, setDefaultRacePhysics] = useState<PhysicsConfig>(() => {
    const loaded = loadDefaultRacePhysics();
    return paramLanes !== null ? { ...loaded, trackLanes: paramLanes } : loaded;
  });
  const [demoPhysics, setDemoPhysics] = useState<PhysicsConfig>(() => {
    const loaded = loadDefaultRacePhysics();
    return paramLanes !== null ? { ...loaded, trackLanes: paramLanes } : loaded;
  });
  const [savedPresets, setSavedPresets] = useState<PhysicsPreset[]>(() => loadSavedPhysicsPresets());
  const [savedSectionPresets, setSavedSectionPresets] = useState<
    Record<PhysicsSectionId, SectionPreset[]>
  >(() => loadSavedSectionPresets());
  const [demoNudgeSignal, setDemoNudgeSignal] = useState<{
    id: number;
    kind: 'drop' | 'rail-kick' | 'speed-pulse';
  } | null>(null);
  const [cameraMode, setCameraMode] = useState<CameraMode>('tv');
  const [autoPilot, setAutoPilot] = useState<boolean>(startDemo || startInTv || startWater);
  const [cleanTvView, setCleanTvView] = useState<boolean>(!startDemo && (startInTv || startWater));
  const [muted, setMuted] = useState<boolean>(false);
  const [raceRunId, setRaceRunId] = useState<number>(1);
  const [countdownNum, setCountdownNum] = useState<number>(0);
  const [lastSnapshot, setLastSnapshot] = useState<RaceSnapshot | null>(null);
  const [hudControlsVisible, setHudControlsVisible] = useState<boolean>(true);
  const diagListenerRef = useRef<((diag: RenderDiagnostics) => void) | null>(null);
  const hudHideTimerRef = useRef<number | null>(null);
  const touchInputRef = useRef<TouchDriveInput>({ steer: 0, tuck: false, brake: false });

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
    if (phase === 'playing' && simMode === 'race' && cleanTvView) {
      hudHideTimerRef.current = window.setTimeout(() => {
        setHudControlsVisible(false);
        hudHideTimerRef.current = null;
      }, 3500);
    }
  }, [phase, simMode, cleanTvView, clearHudHideTimer]);

  useEffect(() => {
    if (phase === 'playing' && simMode === 'race' && cleanTvView) {
      wakeHudControls();
    } else {
      clearHudHideTimer();
      setHudControlsVisible(true);
    }
    return clearHudHideTimer;
  }, [phase, simMode, cleanTvView, wakeHudControls, clearHudHideTimer]);

  const handleWakeHiddenHud = useCallback((): boolean => {
    if (phase === 'playing' && simMode === 'race' && cleanTvView && !hudControlsVisible) {
      wakeHudControls();
      return true;
    }
    return false;
  }, [phase, simMode, cleanTvView, hudControlsVisible, wakeHudControls]);

  useTvSpatialNavigation({
    focusScopeKey: phase,
    disabled: phase === 'playing' && simMode === 'race' && !autoPilot,
    onWakeHiddenHud: handleWakeHiddenHud,
  });

  useEffect(() => {
    const mapped = phase === 'garage' ? 'title' : phase;
    document.body.dataset.state = mapped;
  }, [phase]);

  const activePhysics = simMode === 'demo' ? demoPhysics : defaultRacePhysics;

  const hasCustomRacePhysics = useMemo(
    () => !physicsConfigsEqual(defaultRacePhysics, factoryPhysics),
    [defaultRacePhysics, factoryPhysics],
  );
  const isDemoAppliedAsDefault = useMemo(
    () => physicsConfigsEqual(demoPhysics, defaultRacePhysics),
    [demoPhysics, defaultRacePhysics],
  );
  const isSavedDefaultFactory = useMemo(
    () => physicsConfigsEqual(defaultRacePhysics, factoryPhysics),
    [defaultRacePhysics, factoryPhysics],
  );

  const handleCarChange = useCallback((next: CarCustomization) => {
    setPlayerCar(next);
    saveCarCustomization(next);
  }, []);

  const handleCustomTrackChange = useCallback((next: CustomTrackConfig) => {
    setCustomTrack(next);
    saveCustomTrackConfig(next);
  }, []);

  const handleSelectCourse = useCallback((nextId: string) => {
    setCourseId(nextId);
    setProceduralSeed(createFreshSeed());
    setEndlessStage(1);
  }, []);

  const handleShuffleSeed = useCallback(() => {
    setProceduralSeed(createFreshSeed());
    setEndlessStage(1);
    setRaceRunId((n) => n + 1);
  }, []);

  const startNewRace = useCallback(
    (options?: {
      targetCourseId?: string;
      freshSeed?: boolean;
      keepEndless?: boolean;
      autoPilot?: boolean;
      cleanTvView?: boolean;
    }) => {
      if (document.activeElement instanceof HTMLElement) {
        document.activeElement.blur();
      }
      if (options?.targetCourseId) {
        setCourseId(options.targetCourseId);
      }
      if (options?.freshSeed) {
        setProceduralSeed(createFreshSeed());
      }
      if (!options?.keepEndless) {
        setLoopCount('random');
      }
      if (options?.autoPilot !== undefined) {
        setAutoPilot(options.autoPilot);
      }
      if (options?.cleanTvView !== undefined) {
        setCleanTvView(options.cleanTvView);
      }
      setSimMode('race');
      setLastSnapshot(null);
      setEndlessStage(1);
      setRaceRunId((n) => n + 1);
      document.body.dataset.state = 'playing';
      setPhase('playing');
    },
    [],
  );

  const startTvCartoonMode = useCallback(() => {
    if (document.activeElement instanceof HTMLElement) {
      document.activeElement.blur();
    }
    setSimMode('race');
    setProceduralSeed(createFreshSeed());
    setLoopCount('endless');
    setAutoPilot(true);
    setCameraMode('tv');
    setCleanTvView(true);
    setEndlessStage(1);
    setLastSnapshot(null);
    setRaceRunId((n) => n + 1);
    document.body.dataset.state = 'playing';
    setPhase('playing');
  }, []);

  const startDemoLabMode = useCallback(() => {
    if (document.activeElement instanceof HTMLElement) {
      document.activeElement.blur();
    }
    setSimMode('demo');
    setLoopCount('random');
    setDemoPhysics({ ...defaultRacePhysics });
    setProceduralSeed(createFreshSeed());
    setAutoPilot(true);
    setCameraMode('tv');
    setCleanTvView(false);
    setLastSnapshot(null);
    setRaceRunId((n) => n + 1);
    document.body.dataset.state = 'playing';
    setPhase('playing');
  }, [defaultRacePhysics]);

  const handleRestartCurrent = useCallback(() => {
    if (simMode === 'demo') {
      setProceduralSeed(createFreshSeed());
      setRaceRunId((n) => n + 1);
      setPhase('playing');
    } else {
      startNewRace({ freshSeed: false, keepEndless: loopCount === 'endless' });
    }
  }, [simMode, loopCount, startNewRace]);

  const handleSelectTrackLanes = useCallback((lanes: number) => {
    const safeLanes = clampTrackLanes(lanes);
    setDefaultRacePhysics((prev) => {
      const next = { ...prev, trackLanes: safeLanes };
      saveDefaultRacePhysics(next);
      return next;
    });
    setDemoPhysics((prev) => ({ ...prev, trackLanes: safeLanes }));
  }, []);

  const handleChangeCameraAxes = useCallback(
    (patch: Partial<Pick<PhysicsConfig, 'cameraSide' | 'cameraHeight' | 'cameraBack'>>) => {
      setDefaultRacePhysics((prev) => {
        const next = { ...prev, ...patch };
        saveDefaultRacePhysics(next);
        return next;
      });
      setDemoPhysics((prev) => ({ ...prev, ...patch }));
    },
    [],
  );

  const handleChangeVisuals = useCallback((patch: Partial<PhysicsConfig>) => {
    setDefaultRacePhysics((prev) => {
      const next = { ...prev, ...patch };
      saveDefaultRacePhysics(next);
      return next;
    });
    setDemoPhysics((prev) => ({ ...prev, ...patch }));
  }, []);

  const handleApplyAsRaceDefault = useCallback(
    (section?: PhysicsSectionId) => {
      const sections = section ? [section] : PHYSICS_SECTION_IDS;
      const next = mergePhysicsSections(defaultRacePhysics, demoPhysics, sections);
      saveDefaultRacePhysics(next);
      setDefaultRacePhysics(next);
    },
    [defaultRacePhysics, demoPhysics],
  );

  const handleRevertToRaceDefault = useCallback(
    (section?: PhysicsSectionId) => {
      const sections = section ? [section] : PHYSICS_SECTION_IDS;
      setDemoPhysics((prev) => mergePhysicsSections(prev, defaultRacePhysics, sections));
    },
    [defaultRacePhysics],
  );

  const handleSetSavedDefaultAsFactory = useCallback(
    (section?: PhysicsSectionId) => {
      const sections = section ? [section] : PHYSICS_SECTION_IDS;
      const merged = mergePhysicsSections(factoryPhysics, defaultRacePhysics, sections);
      const promoted = saveFactoryPhysics(merged);
      setFactoryPhysics(promoted);
    },
    [defaultRacePhysics, factoryPhysics],
  );

  const handleResetFactory = useCallback(
    (section?: PhysicsSectionId) => {
      const sections = section ? [section] : PHYSICS_SECTION_IDS;
      setDemoPhysics((prev) => mergePhysicsSections(prev, factoryPhysics, sections));
    },
    [factoryPhysics],
  );

  const handleSavePreset = useCallback(
    (name: string) => {
      const next = saveCustomPhysicsPreset(name, demoPhysics);
      setSavedPresets(next);
    },
    [demoPhysics],
  );

  const handleDeletePreset = useCallback((id: string) => {
    const next = deleteCustomPhysicsPreset(id);
    setSavedPresets(next);
  }, []);

  const handleSaveSectionPreset = useCallback(
    (section: PhysicsSectionId, name: string) => {
      const next = saveCustomSectionPreset(section, name, demoPhysics);
      setSavedSectionPresets(next);
    },
    [demoPhysics],
  );

  const handleDeleteSectionPreset = useCallback((section: PhysicsSectionId, id: string) => {
    const next = deleteCustomSectionPreset(section, id);
    setSavedSectionPresets(next);
  }, []);

  const handleApplyImportedSections = useCallback(
    (nextDemo: PhysicsConfig, sections: PhysicsSectionId[], alsoSaveAsDefault: boolean) => {
      setDemoPhysics(nextDemo);
      if (alsoSaveAsDefault && sections.length > 0) {
        const nextDefault = mergePhysicsSections(defaultRacePhysics, nextDemo, sections);
        saveDefaultRacePhysics(nextDefault);
        setDefaultRacePhysics(nextDefault);
      }
    },
    [defaultRacePhysics],
  );

  const handleDemoNudge = useCallback((kind: 'drop' | 'rail-kick' | 'speed-pulse') => {
    setDemoNudgeSignal((prev) => ({ id: (prev?.id ?? 0) + 1, kind }));
  }, []);

  const handleReturnToTitle = useCallback(() => {
    setSimMode('race');
    setLoopCount('random');
    setCleanTvView(false);
    setProceduralSeed(createFreshSeed());
    setPhase('title');
  }, []);

  const handleEndlessStageAdvance = useCallback(() => {
    setProceduralSeed(createFreshSeed());
    setEndlessStage((s) => s + 1);
  }, []);

  const handleRaceFinish = useCallback((snapshot: RaceSnapshot) => {
    setLastSnapshot(snapshot);
    document.body.dataset.state = 'gameover';
    setPhase('gameover');
  }, []);

  const handlePhaseRequest = useCallback(
    (next: GamePhase) => {
      if (next === 'playing' && (phase === 'title' || phase === 'garage' || phase === 'gameover')) {
        startNewRace({ freshSeed: phase === 'gameover' });
      } else {
        setPhase(next);
      }
    },
    [phase, startNewRace],
  );

  const handleCameraCycle = useCallback(() => {
    setCameraMode((prev) => CAMERA_ORDER[(CAMERA_ORDER.indexOf(prev) + 1) % CAMERA_ORDER.length]);
  }, []);

  const handleToggleMute = useCallback(() => {
    setMuted((m) => !m);
  }, []);

  const handleToggleCleanTv = useCallback(() => {
    setCleanTvView((v) => !v);
  }, []);

  const handleNextCourseFromResults = useCallback(() => {
    startNewRace({ freshSeed: true });
  }, [startNewRace]);

  return (
    <main className="relative w-full h-full overflow-hidden">
      <RaceViewport
        phase={phase}
        simMode={simMode}
        startMode={startMode}
        courseId={courseId}
        customTrack={customTrack}
        loopCount={loopCount}
        carCount={carCount}
        simPace={simPace}
        proceduralSeed={proceduralSeed}
        endlessStage={endlessStage}
        playerCar={playerCar}
        physicsConfig={activePhysics}
        demoNudgeSignal={demoNudgeSignal}
        cameraMode={cameraMode}
        autoPilot={autoPilot}
        muted={muted}
        raceRunId={raceRunId}
        onCountdownChange={setCountdownNum}
        onRaceFinish={handleRaceFinish}
        onEndlessStageAdvance={handleEndlessStageAdvance}
        onPhaseRequest={handlePhaseRequest}
        onCameraCycle={handleCameraCycle}
        onToggleMute={handleToggleMute}
        onToggleCleanTv={handleToggleCleanTv}
        onRestartRequest={handleRestartCurrent}
        onShuffleTrack={handleShuffleSeed}
        touchInputRef={touchInputRef}
        onCanvasTap={wakeHudControls}
        onDiagnosticsUpdate={handleDiagnosticsUpdate}
      />

      <FpsCounter registerListener={registerDiagListener} debugMode={debugMode} />
      <OfflineIndicator />

      {phase === 'title' && (
        <TitleOverlay
          selectedCourseId={courseId}
          customTrack={customTrack}
          carCount={carCount}
          startMode={startMode}
          trackLanes={defaultRacePhysics.trackLanes}
          simPace={simPace}
          playerCar={playerCar}
          hasCustomRacePhysics={hasCustomRacePhysics}
          onSelectCourse={handleSelectCourse}
          onChangeCustomTrack={handleCustomTrackChange}
          onSelectCarCount={setCarCount}
          onSelectStartMode={setStartMode}
          onSelectTrackLanes={handleSelectTrackLanes}
          onSelectPace={setSimPace}
          onShuffleSeed={handleShuffleSeed}
          onStartRace={() =>
            startNewRace({ freshSeed: false, autoPilot: false, cleanTvView: false })
          }
          onStartTvMode={startTvCartoonMode}
          onStartDemoLab={startDemoLabMode}
          onOpenGarage={() => setPhase('garage')}
        />
      )}

      {phase === 'garage' && (
        <Suspense fallback={null}>
          <GarageDrawer
            car={playerCar}
            onChange={handleCarChange}
            onBack={() => setPhase('title')}
            onRace={() => startNewRace({ freshSeed: true })}
          />
        </Suspense>
      )}

      {phase === 'playing' && (
        <RaceHud
          simMode={simMode}
          countdownNum={countdownNum}
          autoPilot={autoPilot}
          cameraMode={cameraMode}
          cleanTvView={cleanTvView}
          controlsVisible={hudControlsVisible}
          muted={muted}
          touchInputRef={touchInputRef}
          onSelectCamera={setCameraMode}
          onShuffleTrack={handleShuffleSeed}
          onToggleMute={handleToggleMute}
          onPause={() => setPhase('paused')}
          onUserInteract={wakeHudControls}
        />
      )}

      {phase === 'playing' && simMode === 'demo' && (
        <Suspense fallback={null}>
          <PhysicsLabPanel
            config={demoPhysics}
            defaultRaceConfig={defaultRacePhysics}
            factoryConfig={factoryPhysics}
            isAppliedAsRaceDefault={isDemoAppliedAsDefault}
            isSavedDefaultFactory={isSavedDefaultFactory}
            savedPresets={savedPresets}
            savedSectionPresets={savedSectionPresets}
            carCount={carCount}
            courseStyleId={courseId}
            customTrack={customTrack}
            onChangeConfig={setDemoPhysics}
            onApplyAsRaceDefault={handleApplyAsRaceDefault}
            onRevertToRaceDefault={handleRevertToRaceDefault}
            onSetSavedDefaultAsFactory={handleSetSavedDefaultAsFactory}
            onResetFactory={handleResetFactory}
            onSavePreset={handleSavePreset}
            onDeletePreset={handleDeletePreset}
            onSaveSectionPreset={handleSaveSectionPreset}
            onDeleteSectionPreset={handleDeleteSectionPreset}
            onApplyImportedSections={handleApplyImportedSections}
            onSelectCarCount={setCarCount}
            onSelectStyle={setCourseId}
            onChangeCustomTrack={handleCustomTrackChange}
            onNudgePack={handleDemoNudge}
            onRestartDemo={handleRestartCurrent}
            onExitDemo={handleReturnToTitle}
          />
        </Suspense>
      )}

      {phase === 'paused' && (
        <Suspense fallback={null}>
          <PauseModal
            courseId={courseId}
            customTrack={customTrack}
            carCount={carCount}
            trackLanes={activePhysics.trackLanes}
            startMode={startMode}
            simPace={simPace}
            autoPilot={autoPilot}
            muted={muted}
            cleanTvView={cleanTvView}
            cameraMode={cameraMode}
            cameraAxes={activePhysics}
            factoryCameraAxes={factoryPhysics}
            visualConfig={activePhysics}
            factoryVisualConfig={factoryPhysics}
            onSelectCourse={handleSelectCourse}
            onChangeCustomTrack={handleCustomTrackChange}
            onSelectCarCount={setCarCount}
            onSelectTrackLanes={handleSelectTrackLanes}
            onSelectStartMode={setStartMode}
            onSelectPace={setSimPace}
            onToggleAutoPilot={() => setAutoPilot((v) => !v)}
            onToggleMute={handleToggleMute}
            onToggleCleanTv={handleToggleCleanTv}
            onCycleCamera={handleCameraCycle}
            onChangeCameraAxes={handleChangeCameraAxes}
            onChangeVisuals={handleChangeVisuals}
            onShuffleTrack={() => {
              handleShuffleSeed();
              setPhase('playing');
            }}
            onResume={() => setPhase('playing')}
            onRestart={handleRestartCurrent}
            onOpenGarage={() => setPhase('garage')}
            onTitle={handleReturnToTitle}
          />
        </Suspense>
      )}

      {phase === 'gameover' && lastSnapshot && (
        <Suspense fallback={null}>
          <ResultsModal
            snapshot={lastSnapshot}
            hasNextCourse={true}
            onRaceAgain={() => startNewRace({ freshSeed: true })}
            onNextCourse={handleNextCourseFromResults}
            onOpenGarage={() => setPhase('garage')}
            onTitle={handleReturnToTitle}
          />
        </Suspense>
      )}
    </main>
  );
}
