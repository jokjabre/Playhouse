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
  paceTimeScale,
  prepareShowModeGrid,
  sortStandings,
  speedToScaleKmh,
} from '../entities';
import {
  computeAutoPilotInput,
  nudgePackForTest,
  resolvePackCollisions,
  stepRacerPhysics,
} from '../physics';
import {
  appendEndlessDemoChunk,
  createEndlessDemoCourse,
  resolveCourse,
  sampleTrackAt,
  type TrackStyle,
} from '../track';
import type {
  CameraMode,
  CarCountSetting,
  CarCustomization,
  CustomTrackConfig,
  GamePhase,
  HudTelemetry,
  LoopCountSetting,
  PhysicsConfig,
  RacerState,
  RaceSnapshot,
  SimMode,
  SimPace,
  StartMode,
  TrackCourse,
} from '../types';
import { buildSkyOceanEnvironment } from './environment';
import { createViewportInputController, type TouchDriveInput } from './inputController';
import { createCoastalLightingRig } from './lighting';
import { buildDieCastCarMesh, type CarMeshHandle } from './models/carModel';
import { createGaragePedestal } from './models/garagePedestal';
import { createParticleSystem } from './particles';
import { completeShowPanArrival, type RaceFlowState, stepRaceFinishFlow } from './raceFlow';
import { buildTrackMesh, type TrackMeshHandle } from './track';

interface RaceViewportProps {
  phase: GamePhase;
  simMode: SimMode;
  startMode: StartMode;
  courseId: string;
  customTrack: CustomTrackConfig;
  loopCount: LoopCountSetting;
  carCount: CarCountSetting;
  simPace: SimPace;
  proceduralSeed: number;
  endlessStage: number;
  playerCar: CarCustomization;
  physicsConfig: PhysicsConfig;
  demoNudgeSignal: { id: number; kind: 'drop' | 'rail-kick' | 'speed-pulse' } | null;
  cameraMode: CameraMode;
  autoPilot: boolean;
  muted: boolean;
  raceRunId: number;
  onTelemetry: (t: HudTelemetry) => void;
  onRaceFinish: (snapshot: RaceSnapshot) => void;
  onEndlessStageAdvance: () => void;
  onPhaseRequest: (next: GamePhase) => void;
  onCameraCycle: () => void;
  onToggleMute: () => void;
  onToggleCleanTv: () => void;
  onRestartRequest: () => void;
  onShuffleTrack: () => void;
  touchInputRef?: { current: TouchDriveInput };
  onCanvasTap?: () => void;
  onFpsUpdate?: (fps: number) => void;
}

const _vFwd = new THREE.Vector3();
const _vUp = new THREE.Vector3();
const _vRight = new THREE.Vector3();
const _matBasis = new THREE.Matrix4();
const _quatBase = new THREE.Quaternion();
const _quatLocal = new THREE.Quaternion();
const _eulerLocal = new THREE.Euler();

function detectSoftwareWebGl(): boolean {
  try {
    const probe = document.createElement('canvas').getContext('webgl2');
    if (!probe) return true;
    const ext = probe.getExtension('WEBGL_debug_renderer_info');
    const param = ext ? ext.UNMASKED_RENDERER_WEBGL : probe.RENDERER;
    const gpu = String(probe.getParameter(param));
    probe.getExtension('WEBGL_lose_context')?.loseContext();
    return /SwiftShader|llvmpipe|softpipe|Software|Basic Render/i.test(gpu);
  } catch {
    return true;
  }
}

export function RaceViewport(props: RaceViewportProps) {
  const mountRef = useRef<HTMLDivElement | null>(null);
  const [contextLost, setContextLost] = useState(false);

  const propsRef = useRef(props);
  propsRef.current = props;

  const activeCourseKeyRef = useRef(
    `${props.simMode}|${props.startMode}|${props.simMode === 'demo' ? 'demo' : props.courseId}|${props.courseId === 'custom' && props.simMode !== 'demo' ? JSON.stringify(props.customTrack) : ''}|${props.loopCount}|${props.carCount}|${props.proceduralSeed}|${props.endlessStage}|${props.physicsConfig.trackLanes}`,
  );
  const activeRunIdRef = useRef(props.raceRunId);
  const activeCarSigRef = useRef(JSON.stringify(props.playerCar));
  const lastNudgeIdRef = useRef(props.demoNudgeSignal?.id ?? 0);

  useEffect(() => {
    const container = mountRef.current;
    if (!container) return;

    const isSoftwareGl = detectSoftwareWebGl();
    const renderer = new THREE.WebGLRenderer({
      antialias: !isSoftwareGl,
      powerPreference: 'high-performance',
    });
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.08;
    renderer.setPixelRatio(isSoftwareGl ? 1 : Math.min(window.devicePixelRatio, 1.75));
    renderer.shadowMap.enabled = !isSoftwareGl;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    renderer.setSize(container.clientWidth || window.innerWidth, container.clientHeight || window.innerHeight);
    renderer.domElement.style.display = 'block';
    renderer.domElement.style.width = '100%';
    renderer.domElement.style.height = '100%';
    renderer.domElement.style.touchAction = 'none';
    container.appendChild(renderer.domElement);

    const maxAniso = renderer.capabilities.getMaxAnisotropy();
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

    const lightingRig = createCoastalLightingRig(renderer, scene, isSoftwareGl);

    const camera = new THREE.PerspectiveCamera(
      48,
      (container.clientWidth || window.innerWidth) / Math.max(1, container.clientHeight || window.innerHeight),
      0.2,
      1650,
    );

    const skyStudio = buildSkyOceanEnvironment(maxAniso);
    scene.add(skyStudio.group);
    const particles = createParticleSystem(scene);
    const garagePedestal = createGaragePedestal(scene, maxAniso);

    let course: TrackCourse =
      propsRef.current.simMode === 'demo'
        ? createEndlessDemoCourse(
            propsRef.current.proceduralSeed,
            propsRef.current.courseId as TrackStyle,
            propsRef.current.physicsConfig.trackLanes,
            propsRef.current.customTrack,
          )
        : resolveCourse(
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
    const carHandles = new Map<string, CarMeshHandle>();

    const syncCarMeshesToState = (dt = 0.016) => {
      for (const r of racers) {
        const h = carHandles.get(r.id);
        if (!h) continue;
        h.group.visible = !r.hiddenForRespawn;
        if (r.hiddenForRespawn) continue;

        h.group.position.set(r.pos.x, r.pos.y, r.pos.z);
        const spawnScale =
          r.spawnPopTimer > 0 ? 0.55 + 0.45 * (1 - Math.min(1, r.spawnPopTimer / 0.35)) : 1;
        h.group.scale.setScalar(spawnScale);

        _vRight.set(-r.right.x, -r.right.y, -r.right.z).normalize();
        _vUp.set(r.up.x, r.up.y, r.up.z).normalize();
        _vFwd.set(r.forward.x, r.forward.y, r.forward.z).normalize();
        _matBasis.makeBasis(_vRight, _vUp, _vFwd);
        _quatBase.setFromRotationMatrix(_matBasis);

        _eulerLocal.set(r.pitchOffset, r.yawOffset, r.rollOffset, 'YXZ');
        _quatLocal.setFromEuler(_eulerLocal);
        h.group.quaternion.copy(_quatBase).multiply(_quatLocal);

        for (const w of h.wheels) {
          w.rotation.x = r.wheelSpin;
        }
        h.shadowMesh.visible =
          !r.airborne && !r.inWater && !r.inOcean && !r.respawning && !r.hiddenForRespawn;

        const targetSquat = -Math.min(
          0.055,
          Math.max(0, r.gForce - 1.0) * 0.011 +
            (r.justLandedImpact > 0.08 ? r.justLandedImpact * 0.065 : 0),
        );
        h.suspensionOffset = THREE.MathUtils.damp(h.suspensionOffset, targetSquat, 14, dt);
        h.bodyPivot.position.y = h.suspensionOffset;
        h.bodyPivot.rotation.x = THREE.MathUtils.damp(
          h.bodyPivot.rotation.x,
          r.inBooster ? -0.048 : 0,
          10,
          dt,
        );
        h.taillightMat.emissiveIntensity =
          r.justLandedImpact > 0.1 || r.gForce > 2.2 ? 2.4 : 1.15;

        const showFlame =
          !r.hiddenForRespawn &&
          !r.inWater &&
          !r.inOcean &&
          (r.inBooster || r.speed > 26);
        const flameLen = showFlame
          ? (r.inBooster ? 1.45 : 0.72) * (0.8 + Math.sin(elapsedVisual * 42 + r.s) * 0.25)
          : 0;
        for (const flame of h.exhaustFlames) {
          flame.visible = showFlame;
          if (showFlame) {
            flame.scale.set(1, flameLen, 1);
          }
        }
      }
    };

    const urlParams = new URLSearchParams(window.location.search);
    const autostartMode = urlParams.get('autostart') === '1' || urlParams.get('demo') === '1';
    const previewWaterFinale = urlParams.get('water') === '1';
    let titleCenter = { x: 70, y: 24, z: 0 };

    const rebuildCourseAndRacers = (
      simMode: SimMode,
      startMode: StartMode,
      courseId: string,
      loopCount: LoopCountSetting,
      carCount: CarCountSetting,
      seed: number,
      stage: number,
      custom: CarCustomization,
      railHeight: number,
      trackLanes: number,
      customTrack: CustomTrackConfig,
    ) => {
      course =
        simMode === 'demo'
          ? createEndlessDemoCourse(seed, courseId as TrackStyle, trackLanes, customTrack)
          : resolveCourse(courseId, loopCount, seed, stage, trackLanes, customTrack);
      skyStudio.setOceanVisible(!course.isEndlessDemo);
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
      });
      scene.add(trackHandle.group);

      carHandles.forEach((h) => {
        scene.remove(h.group);
        h.dispose();
      });
      carHandles.clear();

      racers = createStartingGrid(course, custom, carCount, { randomizeStats: true });
      if (startMode === 'show' && simMode !== 'demo') {
        racers = prepareShowModeGrid(racers);
      }

      if (previewWaterFinale && !course.isEndlessDemo) {
        const finalePool = startMode === 'show' && simMode !== 'demo' ? racers.slice(0, 1) : racers;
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

      for (const r of racers) {
        const handle = buildDieCastCarMesh(r.customization, maxAniso);
        scene.add(handle.group);
        carHandles.set(r.id, handle);
      }
      syncCarMeshesToState();
    };

    rebuildCourseAndRacers(
      propsRef.current.simMode,
      propsRef.current.startMode,
      propsRef.current.courseId,
      propsRef.current.loopCount,
      propsRef.current.carCount,
      propsRef.current.proceduralSeed,
      propsRef.current.endlessStage,
      propsRef.current.playerCar,
      propsRef.current.physicsConfig.railHeight,
      propsRef.current.physicsConfig.trackLanes,
      propsRef.current.customTrack,
    );
    garagePedestal.setHeroCar(propsRef.current.playerCar);

    if (!isSoftwareGl) {
      renderer.compile(scene, camera);
    }

    const sound = new SoundEngine();
    const inputCtrl = createViewportInputController(renderer.domElement, () => ({
      phase: propsRef.current.phase,
      autoPilot: propsRef.current.autoPilot,
      simMode: propsRef.current.simMode,
      touchInput: propsRef.current.touchInputRef?.current,
      onPhaseRequest: propsRef.current.onPhaseRequest,
      onCameraCycle: propsRef.current.onCameraCycle,
      onToggleCleanTv: propsRef.current.onToggleCleanTv,
      onShuffleTrack: propsRef.current.onShuffleTrack,
      onToggleMute: propsRef.current.onToggleMute,
      onRestartRequest: propsRef.current.onRestartRequest,
      onCanvasTap: propsRef.current.onCanvasTap,
      onUnlockAudio: () => sound.unlock(),
    }));

    const handleResize = () => {
      const w = container.clientWidth || window.innerWidth;
      const h = Math.max(1, container.clientHeight || window.innerHeight);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
      renderer.setSize(w, h);
    };
    const resizeObserver = new ResizeObserver(handleResize);
    resizeObserver.observe(container);

    const flow: RaceFlowState = {
      showActiveIndex: 0,
      showCarElapsed: 0,
      showNextCarTimer: 0,
      showPanningToNext: false,
      showPanElapsed: 0,
      finishReported: false,
      finishHoldTimer: 0,
      stageTransitionBanner: null,
      countdown: autostartMode || previewWaterFinale ? 0.15 : 1.0,
      lastBeepInt: 4,
    };

    let raceTime = 0;
    let elapsedVisual = 0;
    let trauma = 0;
    let hudAccumulator = 0;
    let bubbleAccumulator = 0;
    let fpsFrames = 0;
    let fpsElapsed = 0;
    let wasFocusAirborne = false;
    let camInitialized = false;
    let titleOrbitTime = 0;
    let tvDirectorClock = 0;
    const camDirector = createCameraDirectorState();
    let lastPhase: GamePhase = propsRef.current.phase;
    let lastTimestamp = performance.now();
    let lastPlayerCarRef = propsRef.current.playerCar;
    let cachedCarSig = JSON.stringify(lastPlayerCarRef);
    let lastCustomTrackRef = propsRef.current.customTrack;
    let cachedCustomSig = JSON.stringify(lastCustomTrackRef);

    const resetRaceCounters = (fastEndlessStart = false) => {
      flow.countdown = autostartMode || previewWaterFinale ? 0.15 : fastEndlessStart ? 0.55 : 1.0;
      flow.lastBeepInt = 4;
      flow.showActiveIndex = 0;
      flow.showCarElapsed = 0;
      flow.showNextCarTimer = 0;
      flow.showPanningToNext = false;
      flow.showPanElapsed = 0;
      flow.finishReported = false;
      flow.finishHoldTimer = 0;
      flow.stageTransitionBanner = null;
      raceTime = 0;
      trauma = 0;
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
          frameId = window.setTimeout(cb, 80);
        }
      };
      frameId = window.setTimeout(poll, 5);
    };

    const tick = () => {
      if (disposed) return;

      const now = performance.now();
      const rawDt = (now - lastTimestamp) / 1000;
      lastTimestamp = now;
      const dt = Math.min(Math.max(rawDt, 0.001), isSoftwareGl ? 0.28 : 0.05);
      elapsedVisual += dt;

      fpsFrames += 1;
      fpsElapsed += Math.max(0.001, rawDt);
      if (fpsElapsed >= 0.5) {
        const measuredFps = Math.round(fpsFrames / fpsElapsed);
        fpsFrames = 0;
        fpsElapsed = 0;
        propsRef.current.onFpsUpdate?.(measuredFps);
      }

      const p = propsRef.current;
      sound.setMuted(p.muted);

      if (p.playerCar !== lastPlayerCarRef) {
        lastPlayerCarRef = p.playerCar;
        cachedCarSig = JSON.stringify(p.playerCar);
      }
      if (p.customTrack !== lastCustomTrackRef) {
        lastCustomTrackRef = p.customTrack;
        cachedCustomSig = JSON.stringify(p.customTrack);
      }
      const carSig = cachedCarSig;
      const isDemo = p.simMode === 'demo';
      const customSig = p.courseId === 'custom' && !isDemo ? cachedCustomSig : '';
      const courseKey = `${p.simMode}|${p.startMode}|${isDemo ? 'demo' : p.courseId}|${customSig}|${p.loopCount}|${p.carCount}|${p.proceduralSeed}|${p.endlessStage}|${p.physicsConfig.trackLanes}`;
      const courseChanged = courseKey !== activeCourseKeyRef.current;
      const runChanged = p.raceRunId !== activeRunIdRef.current;
      const carChanged = carSig !== activeCarSigRef.current;

      if (carChanged) {
        activeCarSigRef.current = carSig;
        garagePedestal.setHeroCar(p.playerCar);
      }
      if (isDemo && course.streamCursor) {
        course.streamCursor.style = p.courseId;
        course.streamCursor.customTrack = p.customTrack;
      }

      if (courseChanged || runChanged || (carChanged && p.phase !== 'playing')) {
        const wasEndlessAdvance =
          courseChanged &&
          p.loopCount === 'endless' &&
          p.phase === 'playing' &&
          !isDemo &&
          p.courseId !== 'endless-no-finish';
        activeCourseKeyRef.current = courseKey;
        activeRunIdRef.current = p.raceRunId;
        rebuildCourseAndRacers(
          p.simMode,
          p.startMode,
          p.courseId,
          p.loopCount,
          p.carCount,
          p.proceduralSeed,
          p.endlessStage,
          p.playerCar,
          p.physicsConfig.railHeight,
          p.physicsConfig.trackLanes,
          p.customTrack,
        );
        resetRaceCounters(wasEndlessAdvance || isDemo);
      }

      if (p.phase !== lastPhase) {
        if (p.phase === 'playing' && (lastPhase === 'title' || lastPhase === 'garage' || lastPhase === 'gameover')) {
          rebuildCourseAndRacers(
            p.simMode,
            p.startMode,
            p.courseId,
            p.loopCount,
            p.carCount,
            p.proceduralSeed,
            p.endlessStage,
            p.playerCar,
            p.physicsConfig.railHeight,
            p.physicsConfig.trackLanes,
            p.customTrack,
          );
          resetRaceCounters(isDemo);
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
        });
        scene.add(trackHandle.group);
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

      if (p.demoNudgeSignal && p.demoNudgeSignal.id !== lastNudgeIdRef.current) {
        lastNudgeIdRef.current = p.demoNudgeSignal.id;
        nudgePackForTest(racers, p.demoNudgeSignal.kind);
      }

      const simScale = isDemo ? p.physicsConfig.demoTimeScale : paceTimeScale(p.simPace);
      const isShowMode = p.startMode === 'show' && !isDemo;
      const activeShowCar = isShowMode ? (racers[flow.showActiveIndex] ?? racers[0]) : null;
      const player = racers.find((r) => r.isPlayer) ?? racers[0];
      const sortedNow = sortStandings(racers);
      const activeTvLead =
        sortedNow.find((c) => !c.inOcean && !c.hiddenForRespawn && !c.waitingToStart) ?? sortedNow[0];
      const focusCar = activeShowCar ?? ((p.autoPilot && p.cameraMode === 'tv') || isDemo ? activeTvLead : player);

      const envFocusX = p.phase === 'title' ? titleCenter.x : focusCar.pos.x;
      const envFocusZ = p.phase === 'title' ? titleCenter.z : focusCar.pos.z;
      skyStudio.update(dt, elapsedVisual, envFocusX, envFocusZ);
      if (trackHandle) {
        for (const r of trackHandle.boosterRollers) {
          const dir = (r.userData.spinDir as number) || 1;
          r.rotation.y += dir * dt * 11 * simScale;
        }
      }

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
              if (nextChunk && trackHandle) {
                trackHandle.appendChunk(nextChunk, p.physicsConfig.railHeight);
              }
            }
            trackHandle?.pruneBehind(trailingS - 95);
          }

          const simDt = dt * simScale;
          const subSteps = Math.max(2, Math.min(18, Math.ceil(simDt / 0.018)));
          const subDt = simDt / subSteps;
          raceTime += simDt;
          if (isShowMode && !flow.showPanningToNext) {
            flow.showCarElapsed += simDt;
          }
          tvDirectorClock += dt;

          const manualDrive = inputCtrl.getManualDriveInput();
          for (let sStep = 0; sStep < subSteps; sStep++) {
            for (const r of racers) {
              if (r.waitingToStart) continue;
              const isManuallyDriven =
                !p.autoPilot && !isDemo && (isShowMode ? r === activeShowCar : r.isPlayer);
              const input = isManuallyDriven
                ? manualDrive
                : computeAutoPilotInput(r, course, racers, subDt);

              stepRacerPhysics(
                r,
                course,
                input,
                isShowMode && r === activeShowCar ? [r] : racers,
                subDt,
                isShowMode && r === activeShowCar ? flow.showCarElapsed : raceTime,
                true,
                p.physicsConfig,
              );

              if (r.justBoosted && (r === focusCar || r.isPlayer || p.cameraMode === 'tv')) {
                if (r === focusCar) {
                  sound.playBoosterBlast();
                  trauma = Math.min(1, trauma + 0.14);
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
              if (r.justLandedImpact > 0.14) {
                particles.spawnLandingDust(r.pos, r.up, r.right, r.justLandedImpact);
                if (r === focusCar) {
                  sound.playLandingThump(r.justLandedImpact * 0.7);
                  trauma = Math.min(1, trauma + r.justLandedImpact * 0.16);
                  particles.spawn(r.pos.x, r.pos.y + 0.12, r.pos.z, 0, 2.0, 0, 7, 0xfacc15);
                }
              }
              if (r.justSplashed) {
                sound.playWaterSplash();
                skyStudio.triggerOceanRipple(r.pos.x, r.pos.z);
                particles.spawn(r.pos.x, 0.08, r.pos.z, 0, 1.5, 0, 24, 'splash');
              }
              if (r.justSplashedOcean) {
                skyStudio.triggerOceanRipple(r.pos.x, r.pos.z);
                if (r === focusCar || r.isPlayer || p.cameraMode === 'tv') {
                  sound.playWaterSplash();
                }
                particles.spawn(r.pos.x, 0.08, r.pos.z, 0, 1.4, 0, 22, 'splash');
              }
              if (r.justRespawned) {
                particles.spawn(r.pos.x, r.pos.y + 0.28, r.pos.z, 0, 1.8, 0, 10, 0x38bdf8);
              }
              if (r.inBooster && r.speed > 8 && sStep === 0 && (r === focusCar || Math.random() < 0.45)) {
                particles.spawnBoostTrail(r.pos, r.forward);
              }
              if (r.wallScrub > 0.25 && sStep === 0 && !r.airborne) {
                particles.spawnWallSparks(r.pos, r.right, r.lateral >= 0 ? 1 : -1);
              }
            }
            resolvePackCollisions(racers, p.physicsConfig);
          }

          if (!wasFocusAirborne && focusCar.airborne && focusCar.speed > 18) {
            sound.playJumpWhoosh();
          }
          wasFocusAirborne = focusCar.airborne;

          bubbleAccumulator += dt;
          if (bubbleAccumulator >= 0.12) {
            bubbleAccumulator = 0;
            for (const r of racers) {
              if ((r.inWater && r.waterAge < 5.5) || (r.inOcean && !r.hiddenForRespawn)) {
                particles.spawn(r.pos.x, r.pos.y + 0.2, r.pos.z, 0, 0.8, 0, 1, 'bubble');
              }
            }
          }

          syncCarMeshesToState(dt);
          sound.updateRolling(
            focusCar.speed,
            focusCar.airborne ||
              focusCar.inWater ||
              focusCar.inOcean ||
              focusCar.hiddenForRespawn ||
              focusCar.divingToCanister ||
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

      particles.update(dt);
      trackHandle?.updateGlow(elapsedVisual);

      const sunTargetPos = p.phase === 'garage' ? garagePedestal.group.position : focusCar.pos;
      lightingRig.updateSunTarget(sunTargetPos.x, sunTargetPos.y, sunTargetPos.z);

      trauma = Math.max(0, trauma - dt * 2.2);
      if (p.phase === 'title') {
        titleOrbitTime += dt * 0.1;
      }

      const camResult = updateCamera({
        camera,
        camDirector,
        camInitialized,
        phase: p.phase,
        cameraMode: p.cameraMode,
        course,
        racers,
        sortedNow,
        focusCar,
        activeShowCar,
        physicsConfig: p.physicsConfig,
        titleCenter,
        titleOrbitTime,
        garagePosition: garagePedestal.group.position,
        pointerOrbitAngle: inputCtrl.getPointerOrbitAngle(),
        tvDirectorClock,
        trauma,
        showPanningToNext: flow.showPanningToNext,
        dt,
      });
      camInitialized = camResult.camInitialized;

      if (p.phase === 'playing' && flow.showPanningToNext && activeShowCar) {
        flow.showPanElapsed += dt;
        const arrived =
          camResult.camDistToTarget < 1.6 &&
          camResult.lookDistToTarget < 1.4 &&
          camResult.focusDistToActive < 1.2 &&
          flow.showPanElapsed >= 0.45;
        if (arrived || flow.showPanElapsed >= 4.0) {
          completeShowPanArrival(flow, activeShowCar, p.autoPilot);
        }
      }

      hudAccumulator += dt;
      if (hudAccumulator >= 0.085) {
        hudAccumulator = 0;
        const sorted = sortStandings(racers);
        const rank = sorted.findIndex((r) => r.isPlayer) + 1;
        const curSample = sampleTrackAt(course, focusCar.s);
        const loopsCleared = course.loops.filter((lp) => focusCar.s >= lp.sEnd).length;
        const carsInWater = racers.filter((r) => r.inWater).length;

        p.onTelemetry({
          phase: p.phase,
          countdown: flow.countdown,
          raceTime,
          rank,
          totalRacers: racers.length,
          progress: course.isEndlessDemo ? 0 : Math.min(1, focusCar.s / Math.max(1, course.totalLength)),
          distanceMeters: Math.round(focusCar.s),
          speedKmh: Math.round(speedToScaleKmh(focusCar.speed)),
          speedRealMs: Number((focusCar.speed * 0.1).toFixed(1)),
          gForce: Number(focusCar.gForce.toFixed(1)),
          airborne: focusCar.airborne || focusCar.divingToCanister,
          inLoop: curSample.isLoop,
          inBooster: focusCar.inBooster,
          inWater: focusCar.inWater,
          respawning: focusCar.respawning,
          carsInWater,
          drafting: focusCar.drafting,
          kineticCharge: focusCar.kineticCharge,
          autoPilot: p.autoPilot,
          loopsCleared,
          totalLoopsInTrack: course.loopCount,
          endlessStage: p.endlessStage,
          stageTransitionBanner: flow.stageTransitionBanner,
          standings: sorted.map((r) => ({
            id: r.id,
            name: r.name,
            isPlayer: r.isPlayer,
            paintHex: r.customization.paintHex,
            progress: Math.min(1, r.s / Math.max(1, course.totalLength)),
            finished: r.finished,
          })),
        });
      }

      renderer.render(scene, camera);
      if (isSoftwareGl) {
        afterDraw(tick);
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
      renderer.domElement.removeEventListener('webglcontextlost', handleContextLost);
      renderer.domElement.removeEventListener('webglcontextrestored', handleContextRestored);

      sound.dispose();
      skyStudio.dispose();
      trackHandle?.dispose();
      carHandles.forEach((h) => h.dispose());
      garagePedestal.dispose();
      particles.dispose();
      lightingRig.dispose();
      renderer.dispose();
      if (renderer.domElement.parentNode === container) {
        container.removeChild(renderer.domElement);
      }
    };
  }, []);

  return (
    <div className="fixed inset-0 overflow-hidden bg-[#C5E6FF]">
      <div
        ref={mountRef}
        data-testid="race-canvas-mount"
        className="w-full h-full"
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
