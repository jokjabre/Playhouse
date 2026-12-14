import { useEffect, useRef, useState } from 'react';
import * as THREE from 'three';
import { SoundEngine } from '../audio/soundEngine';
import {
  createCameraDirectorState,
  initTitleCameraLook,
  resetCameraDirectorState,
  updateCamera,
} from '../camera';
import {
  createStartingGrid,
  prepareShowModeGrid,
  resolveFleetRoster,
  sortStandings,
} from '../entities';
import { createPhysicsEngineClient, EVENT_STRIDE, POSE_STRIDE } from '../physics';
import {
  appendEndlessDemoChunk,
  resolveCourse,
  sampleTrackAt,
} from '../track';
import type {
  CameraMode,
  CarCountSetting,
  CarCustomization,
  CustomCameraRig,
  CustomFleetSlot,
  CustomTrackConfig,
  FleetPresetId,
  GamePhase,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  LightingMode,
  LoopCountSetting,
  PhysicsConfig,
  RacerState,
  RaceSnapshot,
  RenderDiagnostics,
  SirenKind,
  SirenMode,
  StartMode,
  TrackCourse,
  UiTier,
  ViewportFraming,
} from '../types';
import { buildSkyOceanEnvironment } from './environment';
import { computeFramedViewport } from './framingController';
import {
  computeEffectivePixelRatio,
  createAdaptiveQualityController,
  detectGraphicsProfile,
} from './graphicsProfile';
import { createViewportInputController, type TouchDriveInput } from './inputController';
import { createCoastalLightingRig } from './lighting';
import { createCarPackRenderer, type CarPackRendererHandle } from './models/carModel';
import { createGaragePedestal } from './models/garagePedestal';
import { createParticleSystem } from './particles';
import { createDesktopPostProcessing, type PostProcessingHandle } from './postProcessing';
import { completeShowPanArrival, type RaceFlowState, stepRaceFinishFlow } from './raceFlow';
import {
  createMediaRecorderEngine,
  type RecorderStatus,
  triggerVideoDownload,
} from './recorder';
import { buildTrackMesh, type TrackMeshHandle } from './track';

export interface ViewportRecorderHandle {
  isSupported: () => boolean;
  startRecording: (fileNameBase?: string) => Promise<void>;
  stopRecording: () => Promise<void>;
  getStatus: () => RecorderStatus;
  getElapsedSec: () => number;
}

interface RaceViewportProps {
  phase: GamePhase;
  uiTier: UiTier;
  startMode: StartMode;
  courseId: string;
  customTrack: CustomTrackConfig;
  loopCount: LoopCountSetting;
  carCount: CarCountSetting;
  fleetId: FleetPresetId;
  customFleetSlots: CustomFleetSlot[];
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  lightingMode: LightingMode;
  proceduralSeed: number;
  endlessStage: number;
  playerCar: CarCustomization;
  physicsConfig: PhysicsConfig;
  demoNudgeSignal: { id: number; kind: 'drop' | 'rail-kick' | 'speed-pulse' } | null;
  audioUnlockSignal: number;
  cameraMode: CameraMode;
  customCamera: CustomCameraRig;
  viewportFraming: ViewportFraming;
  autoPilot: boolean;
  muted: boolean;
  raceRunId: number;
  graphicsQuality: GraphicsQuality | null;
  graphicsQualityRevision: number;
  onGraphicsProfileResolved?: (tier: GraphicsTier, source: GraphicsProfileSource) => void;
  recorderRef?: { current: ViewportRecorderHandle | null };
  onCountdownChange: (count: number) => void;
  onRaceFinish: (snapshot: RaceSnapshot) => void;
  onEndlessStageAdvance: () => void;
  onToggleDrawer: () => void;
  onCloseOverlay: () => void;
  onCameraCycle: () => void;
  onSelectCamera: (mode: CameraMode) => void;
  onToggleMute: () => void;
  onToggleCleanTv: () => void;
  onToggleCleanMode: () => void;
  onTogglePause: () => void;
  onRestartRequest: () => void;
  onShuffleTrack: () => void;
  onAudioUnlocked?: () => void;
  onRecorderStateChange?: (status: RecorderStatus, elapsedSec: number) => void;
  touchInputRef?: { current: TouchDriveInput };
  onCanvasTap?: () => void;
  onFpsUpdate?: (fps: number) => void;
  onDiagnosticsUpdate?: (diag: RenderDiagnostics) => void;
}

function findDominantSirenKind(focusCar: RacerState, sorted: RacerState[]): SirenKind {
  const focusKind = focusCar.customization.sirenKind;
  if (focusKind && focusKind !== 'none') return focusKind;
  for (let i = 0; i < sorted.length; i++) {
    const kind = sorted[i].customization.sirenKind;
    if (kind && kind !== 'none') return kind;
  }
  return 'none';
}

export function RaceViewport(props: RaceViewportProps) {
  const mountRef = useRef<HTMLDivElement | null>(null);
  const [contextLost, setContextLost] = useState(false);

  const propsRef = useRef(props);
  propsRef.current = props;

  const activeCourseKeyRef = useRef('');
  const activeRunIdRef = useRef(props.raceRunId);
  const activeCarSigRef = useRef(JSON.stringify(props.playerCar));
  const lastNudgeIdRef = useRef(props.demoNudgeSignal?.id ?? 0);
  const lastAudioUnlockSignalRef = useRef(props.audioUnlockSignal);

  useEffect(() => {
    const container = mountRef.current;
    if (!container) return;

    activeRunIdRef.current = propsRef.current.raceRunId;
    activeCarSigRef.current = JSON.stringify(propsRef.current.playerCar);
    lastNudgeIdRef.current = propsRef.current.demoNudgeSignal?.id ?? 0;
    lastAudioUnlockSignalRef.current = propsRef.current.audioUnlockSignal;

    const profile = detectGraphicsProfile(window.location.search, {
      savedQuality: propsRef.current.graphicsQuality,
      ignoreUrlOverride: propsRef.current.graphicsQualityRevision > 0,
    });
    propsRef.current.onGraphicsProfileResolved?.(profile.tier, profile.source);
    let dynamicScale = 1.0;

    const renderer = new THREE.WebGLRenderer({
      antialias: profile.antialias,
      powerPreference: 'high-performance',
      precision: profile.precision,
      stencil: false,
    });
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.LinearToneMapping;
    renderer.toneMappingExposure = propsRef.current.physicsConfig.visualExposure;
    const initContainerW = container.clientWidth || window.innerWidth;
    const initContainerH = Math.max(1, container.clientHeight || window.innerHeight);
    const initRect = computeFramedViewport(
      initContainerW,
      initContainerH,
      propsRef.current.viewportFraming,
    );
    const initPr = computeEffectivePixelRatio(profile, initRect.width, dynamicScale);
    renderer.setPixelRatio(initPr);
    renderer.shadowMap.enabled = profile.shadowsEnabled;
    renderer.shadowMap.type = profile.tier === 'high' ? THREE.PCFSoftShadowMap : THREE.PCFShadowMap;
    renderer.setSize(initRect.width, initRect.height, false);
    renderer.domElement.style.display = 'block';
    renderer.domElement.style.position = 'absolute';
    renderer.domElement.style.width = `${initRect.width}px`;
    renderer.domElement.style.height = `${initRect.height}px`;
    renderer.domElement.style.left = `${initRect.offsetX}px`;
    renderer.domElement.style.top = `${initRect.offsetY}px`;
    renderer.domElement.style.touchAction = 'none';
    container.appendChild(renderer.domElement);

    const maxAniso = Math.min(profile.maxAnisotropy, renderer.capabilities.getMaxAnisotropy());
    const handleContextLost = (e: Event) => {
      e.preventDefault();
      setContextLost(true);
    };
    const handleContextRestored = () => setContextLost(false);
    renderer.domElement.addEventListener('webglcontextlost', handleContextLost);
    renderer.domElement.addEventListener('webglcontextrestored', handleContextRestored);

    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0xc5e6ff);
    scene.fog = new THREE.Fog(0xdaf0ff, 210, 760);

    const lightingRig = createCoastalLightingRig(renderer, scene, profile);

    const camera = new THREE.PerspectiveCamera(48, initRect.aspect, 0.2, 1650);

    const skyStudio = buildSkyOceanEnvironment(maxAniso, { lowPower: profile.oceanLowPower });
    scene.add(skyStudio.group);
    const particles = createParticleSystem(scene);
    const garagePedestal = createGaragePedestal(scene, maxAniso);

    const postProcessing: PostProcessingHandle | null = profile.postProcessingEnabled
      ? createDesktopPostProcessing(renderer, scene, camera, initRect.width, initRect.height, initPr)
      : null;

    let course: TrackCourse = resolveCourse(
      propsRef.current.courseId,
      propsRef.current.loopCount,
      propsRef.current.proceduralSeed,
      propsRef.current.endlessStage,
      propsRef.current.physicsConfig.trackLanes,
      propsRef.current.customTrack,
    );
    let trackHandle: TrackMeshHandle | null = null;
    let builtRailHeight = propsRef.current.physicsConfig.railHeight;
    let builtTransparentTrack = propsRef.current.physicsConfig.transparentTrack;
    let builtTransparentLoops = propsRef.current.physicsConfig.transparentLoops;
    let builtTransparentRails = propsRef.current.physicsConfig.transparentRails;
    let racers: RacerState[] = [];
    const racerIndexById = new Map<string, number>();
    let carPackRenderer: CarPackRendererHandle | null = null;
    let lastPrevPoses: Float32Array | null = null;
    let lastInterpAlpha = 1;
    let elapsedVisual = 0;

    const urlParams = new URLSearchParams(window.location.search);
    const preferWorker = urlParams.get('worker') === '1' && !profile.isSoftwareGl;
    const physicsEngine = createPhysicsEngineClient({ preferWorker });

    let lastVisualSig = '';
    const applyAllVisuals = (
      cfg: PhysicsConfig,
      lightingMode: LightingMode,
      emergencyLightsEnabled: boolean,
      force = false,
    ) => {
      const sig = `${cfg.visualExposure}|${cfg.visualSunIntensity}|${cfg.visualAmbientIntensity}|${cfg.visualReflection}|${cfg.visualCarMetalness}|${cfg.visualCarRoughness}|${cfg.visualCarClearcoat}|${cfg.visualTrackOpacity}|${cfg.visualBloom}|${cfg.visualTrackColor}|${cfg.visualOceanColor}|${cfg.visualSkyColor}|${lightingMode}|${emergencyLightsEnabled ? 1 : 0}`;
      if (!force && sig === lastVisualSig) return;
      lastVisualSig = sig;

      renderer.toneMappingExposure = cfg.visualExposure;
      lightingRig.applyVisuals({
        sunIntensity: cfg.visualSunIntensity,
        ambientIntensity: cfg.visualAmbientIntensity,
        reflectionStrength: cfg.visualReflection,
        skyColorHex: cfg.visualSkyColor,
        lightingMode,
      });
      const envColors = skyStudio.applyVisuals({
        oceanColorHex: cfg.visualOceanColor,
        skyColorHex: cfg.visualSkyColor,
        reflectionStrength: cfg.visualReflection,
        lightingMode,
      });
      if (scene.background instanceof THREE.Color) {
        scene.background.copy(envColors.bgColor);
      } else {
        scene.background = envColors.bgColor.clone();
      }
      if (scene.fog instanceof THREE.Fog) {
        scene.fog.color.copy(envColors.fogColor);
      }
      const carVisuals = {
        metalness: cfg.visualCarMetalness,
        roughness: cfg.visualCarRoughness,
        clearcoat: cfg.visualCarClearcoat,
        reflectionStrength: cfg.visualReflection,
        lightingMode,
        emergencyLightsEnabled,
        allowDynamicLights: profile.tier === 'high',
      };
      carPackRenderer?.applyVisuals(carVisuals);
      garagePedestal.applyVisuals(carVisuals);
      trackHandle?.applyVisuals({
        trackColorHex: cfg.visualTrackColor,
        trackOpacity: cfg.visualTrackOpacity,
        reflectionStrength: cfg.visualReflection,
        fogColor: envColors.fogColor,
      });
      postProcessing?.setBloomStrength(cfg.visualBloom);
      postProcessing?.setLightingMode(lightingMode);
    };

    const syncCarMeshesToState = (dt = 0.016, prevPoses?: Float32Array | null, alpha = 1) => {
      carPackRenderer?.update(racers, camera.position, dt, elapsedVisual, prevPoses, alpha);
    };

    const previewWaterFinale = urlParams.get('water') === '1';
    let titleCenter = { x: 70, y: 24, z: 0 };

    const rebuildCourseAndRacers = (
      startMode: StartMode,
      courseId: string,
      loopCount: LoopCountSetting,
      carCount: CarCountSetting,
      fleetId: FleetPresetId,
      customFleetSlots: CustomFleetSlot[],
      autoPilot: boolean,
      seed: number,
      stage: number,
      custom: CarCustomization,
      railHeight: number,
      trackLanes: number,
      customTrack: CustomTrackConfig,
    ) => {
      course = resolveCourse(courseId, loopCount, seed, stage, trackLanes, customTrack);
      skyStudio.setOceanVisible(true);
      skyStudio.setCoastalDecorVisible(!course.isEndlessDemo);
      builtRailHeight = railHeight;

      const midSmp = sampleTrackAt(course, course.totalLength * 0.36);
      titleCenter = { x: midSmp.pos.x, y: midSmp.pos.y, z: midSmp.pos.z };

      if (trackHandle) {
        scene.remove(trackHandle.group);
        trackHandle.dispose();
        trackHandle = null;
      }
      builtTransparentTrack = propsRef.current.physicsConfig.transparentTrack;
      builtTransparentLoops = propsRef.current.physicsConfig.transparentLoops;
      builtTransparentRails = propsRef.current.physicsConfig.transparentRails;
      trackHandle = buildTrackMesh(course, maxAniso, railHeight, {
        transparentTrack: builtTransparentTrack,
        transparentLoops: builtTransparentLoops,
        transparentRails: builtTransparentRails,
        lowDetail: profile.lowDetailGeometry,
      });
      scene.add(trackHandle.group);

      if (carPackRenderer) {
        carPackRenderer.dispose();
        carPackRenderer = null;
      }

      const roster = resolveFleetRoster(fleetId, carCount, customFleetSlots, custom, !autoPilot);
      racers = createStartingGrid(course, custom, carCount, {
        randomizeStats: true,
        roster,
      });
      if (startMode === 'show') {
        racers = prepareShowModeGrid(racers);
      }

      if (previewWaterFinale && !course.isEndlessDemo) {
        const finalePool = startMode === 'show' ? racers.slice(0, 1) : racers;
        finalePool.forEach((r, idx) => {
          const startS = Math.max(2, course.totalLength - 20 - idx * 2.1);
          const smp = sampleTrackAt(course, startS);
          r.s = startS;
          r.speed = 16.5;
          r.pos = {
            x: smp.pos.x + smp.right.x * r.lateral + smp.normal.x * 0.04,
            y: smp.pos.y + smp.right.y * r.lateral + smp.normal.y * 0.04,
            z: smp.pos.z + smp.right.z * r.lateral + smp.normal.z * 0.04,
          };
          r.forward = { ...smp.tangent };
          r.up = { ...smp.normal };
          r.right = { ...smp.right };
        });
      }

      racerIndexById.clear();
      for (let i = 0; i < racers.length; i++) {
        racerIndexById.set(racers[i].id, i);
      }
      carPackRenderer = createCarPackRenderer(scene, racers, maxAniso, {
        usePhysicalPaint: profile.usePhysicalCarPaint,
        liverySize: profile.carLiverySize,
        lowDetail: profile.lowDetailGeometry,
        lodDistance: profile.lodDistance,
      });
      carPackRenderer.setContactShadowMode(renderer.shadowMap.enabled);
      applyAllVisuals(
        propsRef.current.physicsConfig,
        propsRef.current.lightingMode,
        propsRef.current.emergencyLightsEnabled,
        true,
      );
      physicsEngine.init(course, racers);
      lastPrevPoses = null;
      lastInterpAlpha = 1;
      syncCarMeshesToState();
    };

    const initialProps = propsRef.current;
    const initCustomFleetSig =
      initialProps.fleetId === 'custom' ? JSON.stringify(initialProps.customFleetSlots) : '';
    const initCustomTrackSig =
      initialProps.courseId === 'custom' ? JSON.stringify(initialProps.customTrack) : '';
    activeCourseKeyRef.current = `${initialProps.startMode}|${initialProps.courseId}|${initCustomTrackSig}|${initialProps.loopCount}|${initialProps.carCount}|${initialProps.fleetId}|${initCustomFleetSig}|${initialProps.autoPilot ? 1 : 0}|${initialProps.proceduralSeed}|${initialProps.endlessStage}|${initialProps.physicsConfig.trackLanes}`;

    rebuildCourseAndRacers(
      initialProps.startMode,
      initialProps.courseId,
      initialProps.loopCount,
      initialProps.carCount,
      initialProps.fleetId,
      initialProps.customFleetSlots,
      initialProps.autoPilot,
      initialProps.proceduralSeed,
      initialProps.endlessStage,
      initialProps.playerCar,
      initialProps.physicsConfig.railHeight,
      initialProps.physicsConfig.trackLanes,
      initialProps.customTrack,
    );
    garagePedestal.setHeroCar(initialProps.playerCar);

    if (!profile.isSoftwareGl) {
      particles.setPrewarmState(true);
      skyStudio.setPrewarmState(true);
      const activePack = carPackRenderer as CarPackRendererHandle | null;
      activePack?.setPrewarmState(true);
      const activeTrackHandle = trackHandle as TrackMeshHandle | null;
      const trackPrewarm = activeTrackHandle?.createPrewarmGroup() ?? null;
      if (trackPrewarm) scene.add(trackPrewarm.group);

      renderer.compile(scene, camera);

      if (trackPrewarm) {
        scene.remove(trackPrewarm.group);
        trackPrewarm.dispose();
      }
      activePack?.setPrewarmState(false);
      particles.setPrewarmState(false);
      skyStudio.setPrewarmState(false);
    }

    const sound = new SoundEngine();
    let audioUnlocked = false;
    const unlockAudio = () => {
      sound.unlock();
      if (!audioUnlocked) {
        audioUnlocked = true;
        propsRef.current.onAudioUnlocked?.();
      }
    };
    if (propsRef.current.graphicsQualityRevision > 0 && !propsRef.current.muted) {
      unlockAudio();
    }

    const recorderEngine = createMediaRecorderEngine();
    let lastReportedRecSec = -1;

    const bindRecorderHandle = () => {
      if (!propsRef.current.recorderRef) return;
      propsRef.current.recorderRef.current = {
        isSupported: () => recorderEngine.isSupported(),
        getStatus: () => recorderEngine.getStatus(),
        getElapsedSec: () => recorderEngine.getElapsedSec(),
        startRecording: async (fileNameBase?: string) => {
          unlockAudio();
          const audioStream = sound.getMasterAudioStream();
          await recorderEngine.start({
            canvas: renderer.domElement,
            audioStream,
            targetFps: 60,
            fileNameBase,
          });
          lastReportedRecSec = 0;
          propsRef.current.onRecorderStateChange?.('recording', 0);
        },
        stopRecording: async () => {
          if (recorderEngine.getStatus() !== 'recording') return;
          propsRef.current.onRecorderStateChange?.(
            'finalizing',
            Math.floor(recorderEngine.getElapsedSec()),
          );
          try {
            const result = await recorderEngine.stop();
            triggerVideoDownload(result.blob, result.suggestedFilename);
          } finally {
            lastReportedRecSec = -1;
            propsRef.current.onRecorderStateChange?.('idle', 0);
          }
        },
      };
    };
    bindRecorderHandle();

    let currentDominantSiren: SirenKind = 'none';

    const inputCtrl = createViewportInputController(renderer.domElement, () => ({
      phase: propsRef.current.phase,
      uiTier: propsRef.current.uiTier,
      autoPilot: propsRef.current.autoPilot,
      touchInput: propsRef.current.touchInputRef?.current,
      onToggleDrawer: propsRef.current.onToggleDrawer,
      onCloseOverlay: propsRef.current.onCloseOverlay,
      onCameraCycle: propsRef.current.onCameraCycle,
      onSelectCamera: propsRef.current.onSelectCamera,
      onToggleCleanTv: propsRef.current.onToggleCleanTv,
      onToggleCleanMode: propsRef.current.onToggleCleanMode,
      onTogglePause: propsRef.current.onTogglePause,
      onShuffleTrack: propsRef.current.onShuffleTrack,
      onToggleMute: propsRef.current.onToggleMute,
      onRestartRequest: propsRef.current.onRestartRequest,
      onPulseSiren: () => {
        if (currentDominantSiren !== 'none') {
          sound.triggerSmartSiren(currentDominantSiren);
        }
      },
      onCanvasTap: propsRef.current.onCanvasTap,
      onUnlockAudio: unlockAudio,
    }));

    let appliedFraming: ViewportFraming = propsRef.current.viewportFraming;
    const handleResize = () => {
      const containerW = container.clientWidth || window.innerWidth;
      const containerH = Math.max(1, container.clientHeight || window.innerHeight);
      const rect = computeFramedViewport(
        containerW,
        containerH,
        propsRef.current.viewportFraming,
      );
      appliedFraming = propsRef.current.viewportFraming;
      const pr = computeEffectivePixelRatio(profile, rect.width, dynamicScale);
      camera.aspect = rect.aspect;
      camera.updateProjectionMatrix();
      renderer.setPixelRatio(pr);
      renderer.setSize(rect.width, rect.height, false);
      renderer.domElement.style.width = `${rect.width}px`;
      renderer.domElement.style.height = `${rect.height}px`;
      renderer.domElement.style.left = `${rect.offsetX}px`;
      renderer.domElement.style.top = `${rect.offsetY}px`;
      postProcessing?.setSize(rect.width, rect.height, pr);
    };
    const resizeObserver = new ResizeObserver(handleResize);
    resizeObserver.observe(container);

    const adaptiveQuality = createAdaptiveQualityController(profile, {
      setPostProcessingEnabled: (enabled) => postProcessing?.setEnabled(enabled),
      setShadowsEnabled: (enabled) => {
        lightingRig.setShadowsEnabled(enabled);
        const activePack = carPackRenderer as CarPackRendererHandle | null;
        activePack?.setContactShadowMode(enabled);
      },
      setOceanLowPower: (lowPower) => skyStudio.setLowPowerMode(lowPower),
      setDynamicScale: (scale) => {
        dynamicScale = scale;
        handleResize();
      },
    });

    const flow: RaceFlowState = {
      showActiveIndex: 0,
      showCarElapsed: 0,
      showNextCarTimer: 0,
      showPanningToNext: false,
      showPanElapsed: 0,
      finishReported: false,
      finishHoldTimer: 0,
      allSplashedHoldTimer: 0,
      stageTransitionBanner: null,
      countdown: propsRef.current.autoPilot || previewWaterFinale ? 0.2 : 1.0,
      lastBeepInt: 4,
    };

    let raceTime = 0;
    let trauma = 0;
    let bubbleAccumulator = 0;
    let fpsFrames = 0;
    let fpsElapsed = 0;
    let lastCountdownNum = -1;
    let wasFocusAirborne = false;
    let lastLeadRacerId = '';
    let camInitialized = false;
    let titleOrbitTime = 0;
    let tvDirectorClock = 0;
    const camDirector = createCameraDirectorState();
    const isSpectatorFollowMode = (mode: CameraMode) =>
      mode === 'auto' || mode === 'tv' || mode === 'front' || mode === 'flyby' || mode === 'custom';
    let lastPhase: GamePhase = propsRef.current.phase;
    let lastTimestamp = performance.now();
    let lastPlayerCarRef = propsRef.current.playerCar;
    let cachedCarSig = JSON.stringify(lastPlayerCarRef);
    let lastCustomTrackRef = propsRef.current.customTrack;
    let cachedCustomSig = JSON.stringify(lastCustomTrackRef);
    let lastCustomFleetRef = propsRef.current.customFleetSlots;
    let cachedCustomFleetSig = JSON.stringify(lastCustomFleetRef);

    const resetRaceCounters = (fastEndlessStart = false) => {
      flow.countdown =
        propsRef.current.autoPilot || previewWaterFinale ? 0.2 : fastEndlessStart ? 0.55 : 1.0;
      flow.lastBeepInt = 4;
      flow.showActiveIndex = 0;
      flow.showCarElapsed = 0;
      flow.showNextCarTimer = 0;
      flow.showPanningToNext = false;
      flow.showPanElapsed = 0;
      flow.finishReported = false;
      flow.finishHoldTimer = 0;
      flow.allSplashedHoldTimer = 0;
      flow.stageTransitionBanner = null;
      raceTime = 0;
      trauma = 0;
      lastLeadRacerId = '';
      camInitialized = false;
      resetCameraDirectorState(camDirector);
      inputCtrl.clearKeys();
    };

    initTitleCameraLook(camera, titleCenter);

    let frameId = 0;
    let disposed = false;

    const afterDraw = (cb: () => void) => {
      const gl = renderer.getContext() as WebGL2RenderingContext;
      const sync = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0);
      gl.flush();
      const poll = () => {
        if (disposed) {
          if (sync) gl.deleteSync(sync);
          return;
        }
        const state = sync && gl.getSyncParameter(sync, gl.SYNC_STATUS);
        if (state === gl.UNSIGNALED) {
          frameId = window.setTimeout(poll, 5);
        } else {
          if (sync) gl.deleteSync(sync);
          frameId = window.setTimeout(cb, 16);
        }
      };
      frameId = window.setTimeout(poll, 5);
    };

    const minFrameMs = !profile.isSoftwareGl && profile.maxFps > 0 ? 1000 / profile.maxFps : 0;
    const paceToleranceMs = profile.maxFps >= 58 ? 2.0 : 0.75;
    const SNAP_INTERVALS = [1 / 240, 1 / 165, 1 / 144, 1 / 120, 1 / 90, 1 / 75, 1 / 60, 1 / 30];
    let lastRafTime = performance.now();
    let frameBudgetMs = minFrameMs;
    let lockedInterval = 0;
    let lockStreak = 0;

    const stabilizeFrameDt = (rawSeconds: number): number => {
      if (profile.isSoftwareGl || rawSeconds <= 0.002 || rawSeconds > 0.045) {
        lockStreak = 0;
        return rawSeconds;
      }
      if (lockedInterval > 0 && Math.abs(rawSeconds - lockedInterval) <= lockedInterval * 0.22) {
        return lockedInterval;
      }
      let bestInterval = 0;
      let bestRelErr = Infinity;
      for (let i = 0; i < SNAP_INTERVALS.length; i++) {
        const candidate = SNAP_INTERVALS[i];
        const relErr = Math.abs(rawSeconds - candidate) / candidate;
        if (relErr < bestRelErr) {
          bestRelErr = relErr;
          bestInterval = candidate;
        }
      }
      if (bestRelErr <= 0.16) {
        if (bestInterval === lockedInterval) {
          lockStreak += 1;
        } else {
          lockedInterval = bestInterval;
          lockStreak = 1;
        }
        return lockStreak >= 2 ? lockedInterval : rawSeconds;
      }
      lockStreak = 0;
      return rawSeconds;
    };

    const tick = (rafTimestamp?: number) => {
      if (disposed) return;

      const now = typeof rafTimestamp === 'number' ? rafTimestamp : performance.now();
      if (minFrameMs > 0) {
        const rafDelta = Math.min(100, Math.max(0, now - lastRafTime));
        lastRafTime = now;
        frameBudgetMs += rafDelta;
        if (frameBudgetMs < minFrameMs - paceToleranceMs) {
          frameId = requestAnimationFrame(tick);
          return;
        }
        frameBudgetMs = Math.min(Math.max(0, frameBudgetMs - minFrameMs), minFrameMs);
      }

      const rawDt = Math.max(0, (now - lastTimestamp) / 1000);
      lastTimestamp = now;
      const clampedRawDt = Math.min(Math.max(rawDt, 0.001), profile.isSoftwareGl ? 0.28 : 0.05);
      const dt = stabilizeFrameDt(clampedRawDt);
      elapsedVisual += dt;

      if (rawDt <= 0.25) {
        fpsFrames += 1;
        fpsElapsed += Math.max(0.001, rawDt);
      }
      if (fpsElapsed >= 0.5) {
        const measuredFps = Math.round(fpsFrames / fpsElapsed);
        fpsFrames = 0;
        fpsElapsed = 0;
        adaptiveQuality.recordFrameWindow(measuredFps);
        propsRef.current.onFpsUpdate?.(measuredFps);
        propsRef.current.onDiagnosticsUpdate?.({
          fps: measuredFps,
          tier: profile.tier,
          isWebGl2: profile.isWebGl2,
          gpuRenderer: profile.gpuRenderer,
          canvasWidth: renderer.domElement.width,
          canvasHeight: renderer.domElement.height,
          drawCalls: renderer.info.render.calls,
          triangles: renderer.info.render.triangles,
          maxFps: profile.maxFps,
        });
      }

      const p = propsRef.current;
      if (p.viewportFraming !== appliedFraming) {
        handleResize();
      }
      if (recorderEngine.getStatus() === 'recording') {
        const recSec = Math.floor(recorderEngine.getElapsedSec());
        if (recSec !== lastReportedRecSec) {
          lastReportedRecSec = recSec;
          p.onRecorderStateChange?.('recording', recSec);
        }
      }
      sound.setMuted(p.muted);
      sound.setSirenMode(p.sirenMode);

      if (p.audioUnlockSignal !== lastAudioUnlockSignalRef.current) {
        lastAudioUnlockSignalRef.current = p.audioUnlockSignal;
        unlockAudio();
      }

      if (p.playerCar !== lastPlayerCarRef) {
        lastPlayerCarRef = p.playerCar;
        cachedCarSig = JSON.stringify(p.playerCar);
      }
      if (p.customTrack !== lastCustomTrackRef) {
        lastCustomTrackRef = p.customTrack;
        cachedCustomSig = JSON.stringify(p.customTrack);
      }
      if (p.customFleetSlots !== lastCustomFleetRef) {
        lastCustomFleetRef = p.customFleetSlots;
        cachedCustomFleetSig = JSON.stringify(p.customFleetSlots);
      }
      const carSig = cachedCarSig;
      const customSig = p.courseId === 'custom' ? cachedCustomSig : '';
      const customFleetSig = p.fleetId === 'custom' ? cachedCustomFleetSig : '';
      const courseKey = `${p.startMode}|${p.courseId}|${customSig}|${p.loopCount}|${p.carCount}|${p.fleetId}|${customFleetSig}|${p.autoPilot ? 1 : 0}|${p.proceduralSeed}|${p.endlessStage}|${p.physicsConfig.trackLanes}`;
      const courseChanged = courseKey !== activeCourseKeyRef.current;
      const runChanged = p.raceRunId !== activeRunIdRef.current;
      const carChanged = carSig !== activeCarSigRef.current;

      if (carChanged) {
        activeCarSigRef.current = carSig;
        garagePedestal.setHeroCar(p.playerCar);
      }

      if (courseChanged || runChanged || (carChanged && p.phase !== 'playing')) {
        const wasEndlessAdvance =
          courseChanged &&
          p.loopCount === 'endless' &&
          p.phase === 'playing' &&
          p.courseId !== 'endless-no-finish';
        activeCourseKeyRef.current = courseKey;
        activeRunIdRef.current = p.raceRunId;
        rebuildCourseAndRacers(
          p.startMode,
          p.courseId,
          p.loopCount,
          p.carCount,
          p.fleetId,
          p.customFleetSlots,
          p.autoPilot,
          p.proceduralSeed,
          p.endlessStage,
          p.playerCar,
          p.physicsConfig.railHeight,
          p.physicsConfig.trackLanes,
          p.customTrack,
        );
        resetRaceCounters(wasEndlessAdvance);
      }

      if (p.phase !== lastPhase) {
        if (p.phase === 'playing' && (lastPhase === 'title' || lastPhase === 'garage' || lastPhase === 'gameover')) {
          rebuildCourseAndRacers(
            p.startMode,
            p.courseId,
            p.loopCount,
            p.carCount,
            p.fleetId,
            p.customFleetSlots,
            p.autoPilot,
            p.proceduralSeed,
            p.endlessStage,
            p.playerCar,
            p.physicsConfig.railHeight,
            p.physicsConfig.trackLanes,
            p.customTrack,
          );
          resetRaceCounters(false);
        }
        if (p.phase !== 'playing') {
          sound.silenceContinuous();
          inputCtrl.clearKeys();
        }
        lastPhase = p.phase;
      }

      if (Math.abs(p.physicsConfig.railHeight - builtRailHeight) > 0.035 && trackHandle) {
        builtRailHeight = p.physicsConfig.railHeight;
        builtTransparentTrack = p.physicsConfig.transparentTrack;
        builtTransparentLoops = p.physicsConfig.transparentLoops;
        builtTransparentRails = p.physicsConfig.transparentRails;
        scene.remove(trackHandle.group);
        trackHandle.dispose();
        trackHandle = buildTrackMesh(course, maxAniso, builtRailHeight, {
          transparentTrack: builtTransparentTrack,
          transparentLoops: builtTransparentLoops,
          transparentRails: builtTransparentRails,
          lowDetail: profile.lowDetailGeometry,
        });
        scene.add(trackHandle.group);
        applyAllVisuals(p.physicsConfig, p.lightingMode, p.emergencyLightsEnabled, true);
      }

      if (
        trackHandle &&
        (p.physicsConfig.transparentTrack !== builtTransparentTrack ||
          p.physicsConfig.transparentLoops !== builtTransparentLoops ||
          p.physicsConfig.transparentRails !== builtTransparentRails)
      ) {
        builtTransparentTrack = p.physicsConfig.transparentTrack;
        builtTransparentLoops = p.physicsConfig.transparentLoops;
        builtTransparentRails = p.physicsConfig.transparentRails;
        trackHandle.setTransparency(builtTransparentTrack, builtTransparentLoops, builtTransparentRails);
      }

      applyAllVisuals(p.physicsConfig, p.lightingMode, p.emergencyLightsEnabled, false);

      if (p.demoNudgeSignal && p.demoNudgeSignal.id !== lastNudgeIdRef.current) {
        lastNudgeIdRef.current = p.demoNudgeSignal.id;
        physicsEngine.nudge(racers, p.demoNudgeSignal.kind);
      }

      const isShowMode = p.startMode === 'show';
      const activeShowCar = isShowMode ? (racers[flow.showActiveIndex] ?? racers[0]) : null;
      const player = racers.find((r) => r.isPlayer) ?? racers[0];
      const sortedNow = sortStandings(racers);
      const activeTvLead =
        sortedNow.find((c) => !c.inOcean && !c.hiddenForRespawn && !c.waitingToStart) ?? sortedNow[0];
      const focusCar =
        activeShowCar ??
        (p.autoPilot && isSpectatorFollowMode(p.cameraMode) ? activeTvLead : player);

      currentDominantSiren = findDominantSirenKind(focusCar, sortedNow);

      const effectiveSimScale = p.physicsConfig.simSpeed;

      trackHandle?.updateVisuals(dt, elapsedVisual, effectiveSimScale, raceTime);
      garagePedestal.update(dt, p.phase === 'garage');

      if (p.phase === 'playing') {
        if (flow.countdown > 0) {
          flow.countdown = Math.max(0, flow.countdown - dt);
          const beepBucket = Math.ceil(flow.countdown * 2.8);
          if (beepBucket < flow.lastBeepInt && beepBucket >= 0) {
            flow.lastBeepInt = beepBucket;
            sound.playCountdownBeep(beepBucket === 0);
          }
          if (trackHandle) {
            trackHandle.startLights.forEach((mat, idx) => {
              if (flow.countdown <= 0.01) {
                mat.color.setHex(0x22c55e);
                mat.emissive.setHex(0x22c55e);
                mat.emissiveIntensity = 2.2;
              } else if (flow.countdown < (3 - idx) * 0.35) {
                mat.color.setHex(0xef4444);
                mat.emissive.setHex(0xef4444);
                mat.emissiveIntensity = 2.0;
              } else {
                mat.emissiveIntensity = 0.2;
              }
            });
          }
        } else {
          if (course.isEndlessDemo) {
            const leaderS = sortedNow[0]?.s ?? 0;
            const trailingS = sortedNow[sortedNow.length - 1]?.s ?? 0;
            let guardChunk = 0;
            while (leaderS > course.totalLength - 195 && guardChunk < 3) {
              guardChunk++;
              const nextChunk = appendEndlessDemoChunk(course);
              if (nextChunk) {
                if (trackHandle) {
                  trackHandle.appendChunk(nextChunk, p.physicsConfig.railHeight);
                }
                physicsEngine.appendChunk(course, nextChunk);
              }
            }
            trackHandle?.pruneBehind(trailingS - 95);
          }

          const simDt = dt * effectiveSimScale;
          const prevRaceTime = raceTime;
          const prevShowCarElapsed = flow.showCarElapsed;
          raceTime += simDt;
          if (isShowMode && !flow.showPanningToNext) {
            flow.showCarElapsed += simDt;
          }
          tvDirectorClock += dt;

          const manualDrive = inputCtrl.getManualDriveInput();
          const stepRes = physicsEngine.step(racers, course, {
            simDt,
            physicsConfig: p.physicsConfig,
            manualDrive,
            autoPilot: p.autoPilot,
            isDemo: Boolean(course.isEndlessDemo),
            isShowMode,
            showActiveIndex: flow.showActiveIndex,
            raceTime: prevRaceTime,
            showCarElapsed: prevShowCarElapsed,
          });
          lastPrevPoses = stepRes.prevPoses;
          lastInterpAlpha = stepRes.alpha;

          const evBuf = stepRes.events;
          if (evBuf.length >= racers.length * EVENT_STRIDE) {
            for (let i = 0; i < racers.length; i++) {
              const r = racers[i];
              const eo = i * EVENT_STRIDE;
              const evBoosted = evBuf[eo] > 0.5;
              const evLanded = evBuf[eo + 1];
              const evSplashed = evBuf[eo + 2] > 0.5;
              const evSplashedOcean = evBuf[eo + 3] > 0.5;
              const evRespawned = evBuf[eo + 4] > 0.5;
              const evWallScrub = evBuf[eo + 5];
              const evInBooster = evBuf[eo + 6] > 0.5;

              if (evBoosted && (r === focusCar || r.isPlayer || isSpectatorFollowMode(p.cameraMode))) {
                if (r === focusCar) {
                  sound.playBoosterBlast();
                  trauma = Math.min(1, trauma + 0.14);
                }
                const sirenKind = r.customization.sirenKind;
                if (sirenKind && sirenKind !== 'none') {
                  sound.triggerSmartSiren(sirenKind);
                }
                particles.spawn(
                  r.pos.x,
                  r.pos.y + 0.25,
                  r.pos.z,
                  -r.forward.x * 5,
                  -r.forward.y * 5 + 1.5,
                  -r.forward.z * 5,
                  7,
                  0x38bdf8,
                );
              }
              if (evLanded > 0.14) {
                particles.spawnLandingDust(r.pos, r.up, r.right, evLanded);
                if (evLanded > 0.24) {
                  particles.spawnTireSmoke(r.pos, r.up, r.right, evLanded);
                  particles.spawnSkidMark(r.pos, r.forward, r.up, r.right, evLanded);
                }
                if (r === focusCar) {
                  sound.playLandingThump(evLanded * 0.7);
                  trauma = Math.min(1, trauma + evLanded * 0.16);
                  particles.spawn(r.pos.x, r.pos.y + 0.12, r.pos.z, 0, 2.0, 0, 7, 0xfacc15);
                }
              }
              if (evSplashed) {
                sound.playWaterSplash();
                skyStudio.triggerOceanRipple(r.pos.x, r.pos.z);
                particles.spawnOceanSpray(r.pos, Math.max(15, r.speed));
              }
              if (evSplashedOcean) {
                skyStudio.triggerOceanRipple(r.pos.x, r.pos.z);
                if (r === focusCar || r.isPlayer || isSpectatorFollowMode(p.cameraMode)) {
                  sound.playWaterSplash();
                }
                particles.spawnOceanSpray(r.pos, Math.max(14, r.speed));
              }
              if (evRespawned) {
                particles.spawn(r.pos.x, r.pos.y + 0.28, r.pos.z, 0, 1.8, 0, 10, 0x38bdf8);
              }
              if (evInBooster && (r === focusCar || Math.random() < 0.45)) {
                particles.spawnBoostTrail(r.pos, r.forward);
              }
              if (evWallScrub > 0.25 && !r.airborne) {
                particles.spawnWallSparks(r.pos, r.right, r.lateral >= 0 ? 1 : -1);
                if (evWallScrub > 0.42 && Math.random() < 0.4) {
                  particles.spawnTireSmoke(r.pos, r.up, r.right, evWallScrub * 0.75);
                  particles.spawnSkidMark(r.pos, r.forward, r.up, r.right, evWallScrub * 0.7);
                }
              }
            }
          }

          if (!wasFocusAirborne && focusCar.airborne && focusCar.speed > 18) {
            sound.playJumpWhoosh();
            const focusSiren = focusCar.customization.sirenKind;
            if (focusSiren && focusSiren !== 'none') {
              sound.triggerSmartSiren(focusSiren);
            }
          }
          wasFocusAirborne = focusCar.airborne;

          // Lead change emergency smart siren trigger
          if (activeTvLead && activeTvLead.id !== lastLeadRacerId) {
            lastLeadRacerId = activeTvLead.id;
            const leadSiren = activeTvLead.customization.sirenKind;
            if (leadSiren && leadSiren !== 'none') {
              sound.triggerSmartSiren(leadSiren);
            }
          }

          bubbleAccumulator += dt;
          if (bubbleAccumulator >= 0.12) {
            bubbleAccumulator = 0;
            for (const r of racers) {
              if ((r.inWater && r.waterAge < 5.5) || (r.inOcean && !r.hiddenForRespawn)) {
                particles.spawn(r.pos.x, r.pos.y + 0.2, r.pos.z, 0, 0.8, 0, 1, 'bubble');
              }
            }
          }

          syncCarMeshesToState(dt, lastPrevPoses, lastInterpAlpha);
          sound.updateRolling(
            focusCar.speed,
            focusCar.airborne ||
              focusCar.inWater ||
              focusCar.inOcean ||
              focusCar.hiddenForRespawn ||
              focusCar.divingToOcean ||
              focusCar.respawning,
            focusCar.gForce,
            true,
            focusCar.wallScrub,
          );

          stepRaceFinishFlow({
            flow,
            course,
            racers,
            player,
            activeShowCar,
            isShowMode,
            loopCount: p.loopCount,
            endlessStage: p.endlessStage,
            autoPilot: p.autoPilot,
            dt,
            sound,
            particles,
            onEndlessStageAdvance: p.onEndlessStageAdvance,
            onRaceFinish: p.onRaceFinish,
          });
        }
      }

      sound.updateSiren(
        dt,
        p.phase === 'playing' && flow.countdown <= 0,
        currentDominantSiren,
        focusCar.speed,
      );

      particles.update(dt);

      trauma = Math.max(0, trauma - dt * 2.2);
      if (p.phase === 'title') {
        titleOrbitTime += dt * 0.1;
      }

      const postSortedNow = p.phase === 'playing' && flow.countdown <= 0 ? sortStandings(racers) : sortedNow;
      const postTvLead =
        postSortedNow.find((c) => !c.inOcean && !c.hiddenForRespawn && !c.waitingToStart) ??
        postSortedNow[0];
      const postFocusCar =
        activeShowCar ??
        (p.autoPilot && isSpectatorFollowMode(p.cameraMode) ? postTvLead : player);

      const camResult = updateCamera({
        camera,
        camDirector,
        camInitialized,
        phase: p.phase,
        cameraMode: p.cameraMode,
        customCamera: p.customCamera,
        course,
        racers,
        sortedNow: postSortedNow,
        focusCar: postFocusCar,
        activeShowCar,
        physicsConfig: p.physicsConfig,
        titleCenter,
        titleOrbitTime,
        garagePosition: garagePedestal.group.position,
        pointerOrbitAngle: inputCtrl.getPointerOrbitAngle(),
        pointerZoomOffset: inputCtrl.getPointerZoomOffset(),
        tvDirectorClock,
        trauma,
        showPanningToNext: flow.showPanningToNext,
        dt,
        prevPoses: lastPrevPoses,
        interpAlpha: lastInterpAlpha,
        racerIndexById,
      });
      camInitialized = camResult.camInitialized;

      const envFocusX = p.phase === 'title' ? titleCenter.x : camera.position.x;
      const envFocusZ = p.phase === 'title' ? titleCenter.z : camera.position.z;
      skyStudio.update(dt, elapsedVisual, envFocusX, envFocusZ);

      if (p.phase === 'garage') {
        lightingRig.updateSunTarget(
          garagePedestal.group.position.x,
          garagePedestal.group.position.y,
          garagePedestal.group.position.z,
        );
      } else if (p.phase === 'title') {
        lightingRig.updateSunTarget(titleCenter.x, titleCenter.y, titleCenter.z);
      } else if (p.cameraMode === 'tv' || p.cameraMode === 'auto' || p.cameraMode === 'front') {
        lightingRig.updateSunTarget(camDirector.lookPos.x, camDirector.lookPos.y, camDirector.lookPos.z);
      } else {
        const fIdx = racerIndexById.get(postFocusCar.id) ?? -1;
        if (lastPrevPoses && fIdx >= 0 && (fIdx + 1) * POSE_STRIDE <= lastPrevPoses.length) {
          const po = fIdx * POSE_STRIDE;
          const a = Math.max(0, Math.min(1, lastInterpAlpha));
          const sx = lastPrevPoses[po] + (postFocusCar.pos.x - lastPrevPoses[po]) * a;
          const sy = lastPrevPoses[po + 1] + (postFocusCar.pos.y - lastPrevPoses[po + 1]) * a;
          const sz = lastPrevPoses[po + 2] + (postFocusCar.pos.z - lastPrevPoses[po + 2]) * a;
          lightingRig.updateSunTarget(sx, sy, sz);
        } else {
          lightingRig.updateSunTarget(postFocusCar.pos.x, postFocusCar.pos.y, postFocusCar.pos.z);
        }
      }

      if (p.phase === 'playing' && flow.showPanningToNext && activeShowCar) {
        flow.showPanElapsed += dt;
        const arrived =
          camResult.camDistToTarget < 1.6 &&
          camResult.lookDistToTarget < 1.4 &&
          camResult.focusDistToActive < 1.2 &&
          flow.showPanElapsed >= 0.45;
        if (arrived || flow.showPanElapsed >= 4.0) {
          completeShowPanArrival(flow, activeShowCar, p.autoPilot);
          physicsEngine.activateShowCar(racers, flow.showActiveIndex);
        }
      }

      const nextCountdownNum =
        p.phase === 'playing' && !course.isEndlessDemo && flow.countdown > 0.02
          ? Math.ceil(flow.countdown * 2.8)
          : 0;
      if (nextCountdownNum !== lastCountdownNum) {
        lastCountdownNum = nextCountdownNum;
        p.onCountdownChange(nextCountdownNum);
      }

      if (postProcessing && !profile.isSoftwareGl) {
        postProcessing.render();
      } else {
        renderer.render(scene, camera);
      }
      if (profile.isSoftwareGl) {
        afterDraw(() => tick());
      } else {
        frameId = requestAnimationFrame(tick);
      }
    };

    tick();

    return () => {
      disposed = true;
      cancelAnimationFrame(frameId);
      window.clearTimeout(frameId);
      resizeObserver.disconnect();
      inputCtrl.dispose();
      recorderEngine.dispose();
      if (propsRef.current.recorderRef) {
        propsRef.current.recorderRef.current = null;
      }
      physicsEngine.dispose();
      renderer.domElement.removeEventListener('webglcontextlost', handleContextLost);
      renderer.domElement.removeEventListener('webglcontextrestored', handleContextRestored);

      sound.dispose();
      skyStudio.dispose();
      trackHandle?.dispose();
      carPackRenderer?.dispose();
      garagePedestal.dispose();
      particles.dispose();
      lightingRig.dispose();
      postProcessing?.dispose();
      renderer.dispose();
      if (renderer.domElement.parentNode === container) {
        container.removeChild(renderer.domElement);
      }
    };
  }, [props.graphicsQualityRevision]);

  const isCroppedFrame = props.viewportFraming !== 'fill';

  return (
    <div
      data-framing={props.viewportFraming}
      className={`fixed inset-0 overflow-hidden ${isCroppedFrame ? 'bg-black' : 'bg-[#C5E6FF]'}`}
    >
      <div
        ref={mountRef}
        data-testid="race-canvas-mount"
        className="relative w-full h-full"
      />
      {contextLost && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-[#0F172A]/90 text-white p-6">
          <div className="max-w-sm text-center">
            <h2 className="text-xl font-bold mb-2">Graphics Context Restoring</h2>
            <p className="text-sm text-slate-300">
              WebGL context was interrupted. Reloading the 3D track renderer automatically.
            </p>
          </div>
        </div>
      )}
    </div>
  );
}
