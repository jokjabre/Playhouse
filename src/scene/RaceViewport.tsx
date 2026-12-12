import { useEffect, useRef, useState } from 'react';
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { SoundEngine } from '../audio/soundEngine';
import {
  activateShowCar,
  computeAutoPilotInput,
  createStartingGrid,
  DEFAULT_PHYSICS_CONFIG,
  nudgePackForTest,
  paceTimeScale,
  prepareShowModeGrid,
  resolvePackCollisions,
  sortStandings,
  speedToScaleKmh,
  stepRacerPhysics,
} from '../sim/carPhysics';
import {
  computeLeadCompensatedPoint,
  computeSafeCameraHeight,
  createCameraDirectorState,
  resetCameraDirectorState,
  stepC1CameraRig,
  stepCameraDirectorFocus,
} from '../sim/cameraDirector';
import {
  appendEndlessDemoChunk,
  createEndlessDemoCourse,
  resolveCourse,
  sampleTrackAt,
  type TrackStyle,
} from '../sim/tracks';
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
} from '../sim/types';
import { recordPersonalBest } from '../utils/storage';
import { isBackKey, isTextInputElement } from '../utils/tvNavigation';
import { buildBedroomEnvironment } from './bedroomBuilder';
import { buildDieCastCarMesh, type CarMeshHandle } from './carBuilder';
import { buildTrackMesh, type TrackMeshHandle } from './trackBuilder';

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
  touchInputRef?: { current: { steer: number; tuck: boolean; brake: boolean } };
  onCanvasTap?: () => void;
}

// Pre-allocated scratch math helpers (zero per-frame GC allocations!)
const _vPos = new THREE.Vector3();
const _vFwd = new THREE.Vector3();
const _vUp = new THREE.Vector3();
const _vRight = new THREE.Vector3();
const _vCamTarget = new THREE.Vector3();
const _vCamLook = new THREE.Vector3();
const _vSmoothedLook = new THREE.Vector3();
const _vCamUp = new THREE.Vector3(0, 1, 0);
const _matBasis = new THREE.Matrix4();
const _quatBase = new THREE.Quaternion();
const _quatLocal = new THREE.Quaternion();
const _eulerLocal = new THREE.Euler();
const _particleMat = new THREE.Matrix4();
const _particleScale = new THREE.Vector3();
const _particleQuat = new THREE.Quaternion();
const _particlePos = new THREE.Vector3();
const _particleColor = new THREE.Color();

interface ParticleSlot {
  active: boolean;
  life: number;
  maxLife: number;
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  gravity: number;
  size: number;
  hex: number;
}

const PARTICLE_COUNT = 160;
const CONFETTI_COLORS = [0xff5a0a, 0xfacc15, 0x0ea5e9, 0x22c55e, 0xf43f5e, 0xa855f7];
const SPLASH_COLORS = [0xffffff, 0xe0f2fe, 0x7dd3fc, 0x38bdf8];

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

    // 1. Detect software WebGL (SwiftShader / llvmpipe / WARP)
    const isSoftwareGl = (() => {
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
    })();

    // 2. Renderer & Crisp Open-Sky Color Pipeline
    const renderer = new THREE.WebGLRenderer({
      antialias: !isSoftwareGl,
      powerPreference: 'high-performance',
    });
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.08;
    renderer.setPixelRatio(isSoftwareGl ? 1 : Math.min(window.devicePixelRatio, 2));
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
    const handleContextRestored = () => {
      setContextLost(false);
    };
    renderer.domElement.addEventListener('webglcontextlost', handleContextLost);
    renderer.domElement.addEventListener('webglcontextrestored', handleContextRestored);

    // 3. Scene, PBR Studio Environment & Dynamic Follow-Sun Daylight Rig
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0xc5e6ff);
    scene.fog = new THREE.Fog(0xdaf0ff, 210, 760);

    const pmrem = new THREE.PMREMGenerator(renderer);
    const envTex = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
    scene.environment = envTex;
    pmrem.dispose();

    const sunKey = new THREE.DirectionalLight(0xfff9ec, 2.35);
    sunKey.position.set(45, 95, -55);
    sunKey.castShadow = !isSoftwareGl;
    sunKey.shadow.mapSize.set(1024, 1024);
    sunKey.shadow.camera.near = 4;
    sunKey.shadow.camera.far = 220;
    const sd = 52;
    sunKey.shadow.camera.left = -sd;
    sunKey.shadow.camera.right = sd;
    sunKey.shadow.camera.top = sd;
    sunKey.shadow.camera.bottom = -sd;
    sunKey.shadow.bias = -0.0005;
    sunKey.shadow.normalBias = 0.03;
    scene.add(sunKey);
    scene.add(sunKey.target);

    const hemiFill = new THREE.HemisphereLight(0xd9f0ff, 0xd4e4f2, 1.18);
    hemiFill.position.set(0, 120, 0);
    scene.add(hemiFill);

    const rimLight = new THREE.DirectionalLight(0xe0f2fe, 0.72);
    rimLight.position.set(-60, 45, 70);
    scene.add(rimLight);

    // 4. Camera (long draw distance so entire sunlit downhill sky coaster gleams cleanly!)
    const camera = new THREE.PerspectiveCamera(
      48,
      (container.clientWidth || window.innerWidth) / Math.max(1, container.clientHeight || window.innerHeight),
      0.2,
      1650,
    );

    // 5. Open-Sky Sunlit Studio Environment (zero cramped room walls!)
    const skyStudio = buildBedroomEnvironment(maxAniso);
    scene.add(skyStudio.group);

    // 6. Pooled InstancedMesh Particle System (boost sparks, water splash plumes, rising bubbles, confetti!)
    const particleGeo = new THREE.SphereGeometry(0.16, 8, 8);
    const particleMaterial = new THREE.MeshBasicMaterial({ color: 0xffffff });
    const particleMesh = new THREE.InstancedMesh(particleGeo, particleMaterial, PARTICLE_COUNT);
    particleMesh.frustumCulled = false;
    const particles: ParticleSlot[] = Array.from({ length: PARTICLE_COUNT }, () => ({
      active: false,
      life: 0,
      maxLife: 0.4,
      x: 0,
      y: -99,
      z: 0,
      vx: 0,
      vy: 0,
      vz: 0,
      gravity: 12,
      size: 0,
      hex: 0xffaa00,
    }));
    let particleCursor = 0;
    for (let i = 0; i < PARTICLE_COUNT; i++) {
      _particleMat.makeScale(0, 0, 0);
      particleMesh.setMatrixAt(i, _particleMat);
    }
    particleMesh.instanceMatrix.needsUpdate = true;
    scene.add(particleMesh);

    const spawnParticles = (
      x: number,
      y: number,
      z: number,
      vxBase: number,
      vyBase: number,
      vzBase: number,
      count: number,
      kind: number | 'confetti' | 'splash' | 'bubble',
    ) => {
      for (let i = 0; i < count; i++) {
        const slot = particles[particleCursor];
        particleCursor = (particleCursor + 1) % PARTICLE_COUNT;
        slot.active = true;
        slot.life = 0;
        if (kind === 'splash') {
          const ang = Math.random() * Math.PI * 2;
          const spd = 2.2 + Math.random() * 5.2;
          slot.maxLife = 0.75 + Math.random() * 0.55;
          slot.x = x + (Math.random() - 0.5) * 1.1;
          slot.y = y + 0.15;
          slot.z = z + (Math.random() - 0.5) * 1.1;
          slot.vx = vxBase + Math.cos(ang) * spd;
          slot.vy = vyBase + 5.0 + Math.random() * 6.5;
          slot.vz = vzBase + Math.sin(ang) * spd;
          slot.gravity = 14.5;
          slot.size = 1.2 + Math.random() * 1.1;
          slot.hex = SPLASH_COLORS[Math.floor(Math.random() * SPLASH_COLORS.length)];
        } else if (kind === 'bubble') {
          slot.maxLife = 1.1 + Math.random() * 0.9;
          slot.x = x + (Math.random() - 0.5) * 0.7;
          slot.y = y + 0.15;
          slot.z = z + (Math.random() - 0.5) * 0.7;
          slot.vx = (Math.random() - 0.5) * 0.6;
          slot.vy = 1.8 + Math.random() * 1.6;
          slot.vz = (Math.random() - 0.5) * 0.6;
          slot.gravity = -0.6; // Floats upward!
          slot.size = 0.65 + Math.random() * 0.55;
          slot.hex = 0xe0f2fe;
        } else if (kind === 'confetti') {
          slot.maxLife = 1.0 + Math.random() * 0.8;
          slot.x = x + (Math.random() - 0.5) * 2.8;
          slot.y = y + (Math.random() - 0.5) * 0.4;
          slot.z = z + (Math.random() - 0.5) * 2.8;
          slot.vx = vxBase + (Math.random() - 0.5) * 10;
          slot.vy = vyBase + Math.random() * 10;
          slot.vz = vzBase + (Math.random() - 0.5) * 10;
          slot.gravity = 10.5;
          slot.size = 1.1 + Math.random() * 0.9;
          slot.hex = CONFETTI_COLORS[Math.floor(Math.random() * CONFETTI_COLORS.length)];
        } else {
          slot.maxLife = 0.28 + Math.random() * 0.25;
          slot.x = x + (Math.random() - 0.5) * 0.3;
          slot.y = y + (Math.random() - 0.5) * 0.3;
          slot.z = z + (Math.random() - 0.5) * 0.3;
          slot.vx = vxBase + (Math.random() - 0.5) * 5;
          slot.vy = vyBase + Math.random() * 3.5;
          slot.vz = vzBase + (Math.random() - 0.5) * 5;
          slot.gravity = 12;
          slot.size = 0.7 + Math.random() * 0.7;
          slot.hex = kind;
        }
      }
    };

    // 7. Dynamic Track & Racer Handles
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
    let builtTransparentLoops = propsRef.current.physicsConfig.transparentLoops;
    let builtTransparentRails = propsRef.current.physicsConfig.transparentRails;
    let racers: RacerState[] = [];
    let carHandles = new Map<string, CarMeshHandle>();
    let garageHeroCar: CarMeshHandle | null = null;

    // Clean sunlit showcase turntable pedestal positioned off to the side
    const garageGroup = new THREE.Group();
    const pedGeo = new THREE.CylinderGeometry(1.45, 1.65, 0.26, 28);
    const pedMat = new THREE.MeshStandardMaterial({ color: 0x1e293b, roughness: 0.35, metalness: 0.4 });
    const pedRingGeo = new THREE.TorusGeometry(1.48, 0.055, 10, 32);
    pedRingGeo.rotateX(Math.PI / 2);
    const pedRingMat = new THREE.MeshStandardMaterial({ color: 0xff5a0a, roughness: 0.3 });
    const pedFloatGeo = new THREE.CylinderGeometry(2.1, 2.25, 0.35, 32);
    const pedFloatMat = new THREE.MeshStandardMaterial({ color: 0xf8fafc, roughness: 0.45, metalness: 0.1 });
    const pedFloat = new THREE.Mesh(pedFloatGeo, pedFloatMat);
    pedFloat.position.y = -0.14;
    const pedBase = new THREE.Mesh(pedGeo, pedMat);
    pedBase.position.y = 0.13;
    const pedRing = new THREE.Mesh(pedRingGeo, pedRingMat);
    pedRing.position.y = 0.27;
    garageGroup.add(pedFloat, pedBase, pedRing);
    garageGroup.position.set(-28, 0.26, -40);
    garageGroup.visible = false;
    scene.add(garageGroup);

    const rebuildGarageHero = (custom: CarCustomization) => {
      if (garageHeroCar) {
        garageGroup.remove(garageHeroCar.group);
        garageHeroCar.dispose();
        garageHeroCar = null;
      }
      garageHeroCar = buildDieCastCarMesh(custom, maxAniso);
      garageHeroCar.group.position.set(0, 0.27, 0);
      garageHeroCar.group.scale.setScalar(1.65);
      garageGroup.add(garageHeroCar.group);
    };

    const syncCarMeshesToState = () => {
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
      }
    };

    const urlParams = new URLSearchParams(window.location.search);
    const autostartMode = urlParams.get('autostart') === '1' || urlParams.get('demo') === '1';
    const previewWaterFinale = urlParams.get('water') === '1';

    let titleCenterX = 70;
    let titleCenterY = 24;
    let titleCenterZ = 0;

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
      titleCenterX = midSmp.pos.x;
      titleCenterY = midSmp.pos.y;
      titleCenterZ = midSmp.pos.z;

      if (trackHandle) {
        scene.remove(trackHandle.group);
        trackHandle.dispose();
        trackHandle = null;
      }
      builtTransparentLoops = propsRef.current.physicsConfig.transparentLoops;
      builtTransparentRails = propsRef.current.physicsConfig.transparentRails;
      trackHandle = buildTrackMesh(course, maxAniso, railHeight, {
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
    rebuildGarageHero(propsRef.current.playerCar);

    if (!isSoftwareGl) {
      renderer.compile(scene, camera);
    }

    // 8. Audio Engine & Input Hub
    const sound = new SoundEngine();
    const keysPressed = new Set<string>();
    let pointerOrbitAngle = 0;
    let isDraggingOrbit = false;
    let lastPointerX = 0;
    let pointerDownX = 0;
    let pointerDownY = 0;
    let pointerDownTime = 0;
    let pointerTravel = 0;

    const handleKeyDown = (e: KeyboardEvent) => {
      const target = e.target as HTMLElement | null;
      if (isTextInputElement(target) || target?.tagName === 'SELECT') {
        return;
      }
      sound.unlock();
      const code = e.code;
      const curPhase = propsRef.current.phase;

      if (code === 'KeyP' || code === 'MediaPlayPause' || isBackKey(e)) {
        if (curPhase === 'playing') {
          e.preventDefault();
          propsRef.current.onPhaseRequest('paused');
        } else if (curPhase === 'paused') {
          e.preventDefault();
          propsRef.current.onPhaseRequest('playing');
        } else if (curPhase === 'garage' || curPhase === 'gameover') {
          e.preventDefault();
          propsRef.current.onPhaseRequest('title');
        }
        return;
      }

      if (code === 'KeyC' && curPhase === 'playing') {
        propsRef.current.onCameraCycle();
        return;
      }
      if (code === 'KeyH' && curPhase === 'playing') {
        propsRef.current.onToggleCleanTv();
        return;
      }
      if (code === 'KeyN' && curPhase === 'playing') {
        propsRef.current.onShuffleTrack();
        return;
      }
      if (code === 'KeyM') {
        propsRef.current.onToggleMute();
        return;
      }
      if (code === 'KeyR' && (curPhase === 'playing' || curPhase === 'paused' || curPhase === 'gameover')) {
        propsRef.current.onRestartRequest();
        return;
      }

      const isManualDriveActive =
        curPhase === 'playing' && !propsRef.current.autoPilot && propsRef.current.simMode === 'race';
      const insideUiControl = Boolean(
        target?.closest('[role="dialog"], [data-hud-controls="true"], button, input, select'),
      );

      if (
        isManualDriveActive &&
        !insideUiControl &&
        ['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Space'].includes(code)
      ) {
        e.preventDefault();
        keysPressed.add(code);
        return;
      }

      if (!insideUiControl && ['KeyA', 'KeyD', 'KeyW', 'KeyS'].includes(code)) {
        keysPressed.add(code);
      }
    };

    const handleKeyUp = (e: KeyboardEvent) => {
      keysPressed.delete(e.code);
    };

    const handleWindowBlur = () => {
      keysPressed.clear();
      isDraggingOrbit = false;
    };

    const handlePointerDown = (e: PointerEvent) => {
      sound.unlock();
      isDraggingOrbit = true;
      lastPointerX = e.clientX;
      pointerDownX = e.clientX;
      pointerDownY = e.clientY;
      pointerDownTime = performance.now();
      pointerTravel = 0;
    };
    const handlePointerMove = (e: PointerEvent) => {
      if (!isDraggingOrbit) return;
      const dx = e.clientX - lastPointerX;
      lastPointerX = e.clientX;
      pointerOrbitAngle -= dx * 0.0065;
      pointerTravel = Math.max(
        pointerTravel,
        Math.hypot(e.clientX - pointerDownX, e.clientY - pointerDownY),
      );
    };
    const handlePointerUp = () => {
      if (isDraggingOrbit && pointerTravel < 10 && performance.now() - pointerDownTime < 350) {
        propsRef.current.onCanvasTap?.();
      }
      isDraggingOrbit = false;
    };

    window.addEventListener('keydown', handleKeyDown);
    window.addEventListener('keyup', handleKeyUp);
    window.addEventListener('blur', handleWindowBlur);
    document.addEventListener('visibilitychange', handleWindowBlur);
    renderer.domElement.addEventListener('pointerdown', handlePointerDown);
    window.addEventListener('pointermove', handlePointerMove);
    window.addEventListener('pointerup', handlePointerUp);

    const handleResize = () => {
      const w = container.clientWidth || window.innerWidth;
      const h = Math.max(1, container.clientHeight || window.innerHeight);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
      renderer.setSize(w, h);
    };
    const resizeObserver = new ResizeObserver(handleResize);
    resizeObserver.observe(container);

    // 9. Simulation Loop State
    let countdown = autostartMode || previewWaterFinale ? 0.15 : 1.0;
    let lastBeepInt = 4;
    let raceTime = 0;
    let showActiveIndex = 0;
    let showCarElapsed = 0;
    let showNextCarTimer = 0;
    let showPanningToNext = false;
    let showPanElapsed = 0;
    let elapsedVisual = 0;
    let finishReported = false;
    let finishHoldTimer = 0;
    let stageTransitionBanner: string | null = null;
    let trauma = 0;
    let hudAccumulator = 0;
    let bubbleAccumulator = 0;
    let camInitialized = false;
    let titleOrbitTime = 0;
    let tvDirectorClock = 0;
    const camDirector = createCameraDirectorState();
    let lastPhase: GamePhase = propsRef.current.phase;
    let lastTimestamp = performance.now();

    const resetRaceCounters = (fastEndlessStart = false) => {
      countdown = autostartMode || previewWaterFinale ? 0.15 : fastEndlessStart ? 0.55 : 1.0;
      lastBeepInt = 4;
      raceTime = 0;
      showActiveIndex = 0;
      showCarElapsed = 0;
      showNextCarTimer = 0;
      showPanningToNext = false;
      showPanElapsed = 0;
      finishReported = false;
      finishHoldTimer = 0;
      stageTransitionBanner = null;
      trauma = 0;
      camInitialized = false;
      resetCameraDirectorState(camDirector);
      keysPressed.clear();
    };

    const initCameraToTitle = () => {
      camera.position.set(titleCenterX - 38, titleCenterY + 34, titleCenterZ + 72);
      _vSmoothedLook.set(titleCenterX - 18, titleCenterY - 4, titleCenterZ);
      camera.lookAt(_vSmoothedLook);
    };
    initCameraToTitle();

    let frameId = 0;
    let disposed = false;

    function afterDraw(cb: () => void) {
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
    }

    const tick = () => {
      if (disposed) return;

      const now = performance.now();
      const rawDt = (now - lastTimestamp) / 1000;
      lastTimestamp = now;
      const dt = Math.min(Math.max(rawDt, 0.001), isSoftwareGl ? 0.28 : 0.05);
      elapsedVisual += dt;

      const p = propsRef.current;
      sound.setMuted(p.muted);

      const carSig = JSON.stringify(p.playerCar);
      const isDemo = p.simMode === 'demo';
      const customSig = p.courseId === 'custom' && !isDemo ? JSON.stringify(p.customTrack) : '';
      const courseKey = `${p.simMode}|${p.startMode}|${isDemo ? 'demo' : p.courseId}|${customSig}|${p.loopCount}|${p.carCount}|${p.proceduralSeed}|${p.endlessStage}|${p.physicsConfig.trackLanes}`;
      const courseChanged = courseKey !== activeCourseKeyRef.current;
      const runChanged = p.raceRunId !== activeRunIdRef.current;
      const carChanged = carSig !== activeCarSigRef.current;

      if (carChanged) {
        activeCarSigRef.current = carSig;
        rebuildGarageHero(p.playerCar);
      }

      // Live update upcoming demo stream style & custom mix without resetting the cars!
      if (isDemo && course.streamCursor) {
        course.streamCursor.style = p.courseId;
        course.streamCursor.customTrack = p.customTrack;
      }

      if (courseChanged || runChanged || (carChanged && p.phase !== 'playing')) {
        const wasEndlessAdvance =
          courseChanged && p.loopCount === 'endless' && p.phase === 'playing' && !isDemo && p.courseId !== 'endless-no-finish';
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
          keysPressed.clear();
        }
        lastPhase = p.phase;
      }

      // Live visual side-rail height sync if user tunes railHeight slider!
      if (Math.abs(p.physicsConfig.railHeight - builtRailHeight) > 0.035 && trackHandle) {
        builtRailHeight = p.physicsConfig.railHeight;
        builtTransparentLoops = p.physicsConfig.transparentLoops;
        builtTransparentRails = p.physicsConfig.transparentRails;
        scene.remove(trackHandle.group);
        trackHandle.dispose();
        trackHandle = buildTrackMesh(course, maxAniso, builtRailHeight, {
          transparentLoops: builtTransparentLoops,
          transparentRails: builtTransparentRails,
        });
        scene.add(trackHandle.group);
      }

      // Live clear-plastic material toggle for loop-the-loops & side guardrails (instant, zero geometry rebuild!)
      if (
        trackHandle &&
        (p.physicsConfig.transparentLoops !== builtTransparentLoops ||
          p.physicsConfig.transparentRails !== builtTransparentRails)
      ) {
        builtTransparentLoops = p.physicsConfig.transparentLoops;
        builtTransparentRails = p.physicsConfig.transparentRails;
        trackHandle.setTransparency(builtTransparentLoops, builtTransparentRails);
      }

      // Interactive Demo Lab nudge impulses (Hop Test / Rail Bump / Speed Pulse)
      if (p.demoNudgeSignal && p.demoNudgeSignal.id !== lastNudgeIdRef.current) {
        lastNudgeIdRef.current = p.demoNudgeSignal.id;
        nudgePackForTest(racers, p.demoNudgeSignal.kind);
      }

      const simScale = isDemo ? p.physicsConfig.demoTimeScale : paceTimeScale(p.simPace);

      const isShowMode = p.startMode === 'show' && !isDemo;
      const activeShowCar = isShowMode ? (racers[showActiveIndex] ?? racers[0]) : null;
      const player = racers.find((r) => r.isPlayer) ?? racers[0];
      const sortedNow = sortStandings(racers);
      const activeTvLead =
        sortedNow.find((c) => !c.inOcean && !c.hiddenForRespawn && !c.waitingToStart) ?? sortedNow[0];
      const focusCar = activeShowCar ?? ((p.autoPilot && p.cameraMode === 'tv') || isDemo ? activeTvLead : player);

      // Animate surrounding ocean shimmer/ripples + keep sky dome centered on active cars forever!
      const envFocusX = p.phase === 'title' ? titleCenterX : focusCar.pos.x;
      const envFocusZ = p.phase === 'title' ? titleCenterZ : focusCar.pos.z;
      skyStudio.update(dt, elapsedVisual, envFocusX, envFocusZ);
      if (trackHandle) {
        for (const r of trackHandle.boosterRollers) {
          const dir = (r.userData.spinDir as number) || 1;
          r.rotation.y += dir * dt * 11 * simScale;
        }
      }

      garageGroup.visible = p.phase === 'garage';
      if (p.phase === 'garage' && garageHeroCar) {
        garageHeroCar.group.rotation.y += dt * 0.52;
        for (const w of garageHeroCar.wheels) {
          w.rotation.x += dt * 1.4;
        }
      }

      if (p.phase === 'playing') {
        if (countdown > 0) {
          countdown = Math.max(0, countdown - dt);
          const beepBucket = Math.ceil(countdown * 2.8);
          if (beepBucket < lastBeepInt && beepBucket >= 0) {
            lastBeepInt = beepBucket;
            sound.playCountdownBeep(beepBucket === 0);
          }
          if (trackHandle) {
            trackHandle.startLights.forEach((mat, idx) => {
              if (countdown <= 0.01) {
                mat.color.setHex(0x22c55e);
                mat.emissive.setHex(0x22c55e);
                mat.emissiveIntensity = 2.2;
              } else if (countdown < (3 - idx) * 0.35) {
                mat.color.setHex(0xef4444);
                mat.emissive.setHex(0xef4444);
                mat.emissiveIntensity = 2.0;
              } else {
                mat.emissiveIntensity = 0.2;
              }
            });
          }
        } else {
          // On-the-fly Endless Track streaming & behind-pack mesh pruning (both Physics Lab & TV Endless Track!)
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
          if (isShowMode && !showPanningToNext) {
            showCarElapsed += simDt;
          }
          tvDirectorClock += dt;

          const touchInput = p.touchInputRef?.current;
          let manualSteer = touchInput?.steer ?? 0;
          if (keysPressed.has('KeyA') || keysPressed.has('ArrowLeft')) manualSteer -= 1;
          if (keysPressed.has('KeyD') || keysPressed.has('ArrowRight')) manualSteer += 1;
          manualSteer = Math.max(-1, Math.min(1, manualSteer));
          const manualTuck =
            Boolean(touchInput?.tuck) || keysPressed.has('KeyW') || keysPressed.has('ArrowUp');
          const manualBrake =
            Boolean(touchInput?.brake) || keysPressed.has('KeyS') || keysPressed.has('ArrowDown');

          for (let sStep = 0; sStep < subSteps; sStep++) {
            for (const r of racers) {
              if (r.waitingToStart) continue;
              const isManuallyDriven =
                !p.autoPilot && !isDemo && (isShowMode ? r === activeShowCar : r.isPlayer);
              const input = isManuallyDriven
                ? { steer: manualSteer, tuck: manualTuck, brake: manualBrake }
                : computeAutoPilotInput(r, course, racers, subDt);

              stepRacerPhysics(
                r,
                course,
                input,
                isShowMode && r === activeShowCar ? [r] : racers,
                subDt,
                isShowMode && r === activeShowCar ? showCarElapsed : raceTime,
                true,
                p.physicsConfig,
              );

              if (r.justBoosted && (r === focusCar || r.isPlayer || p.cameraMode === 'tv')) {
                if (r === focusCar) {
                  sound.playBoosterBlast();
                  trauma = Math.min(1, trauma + 0.14);
                }
                spawnParticles(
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
              if (r === focusCar && r.justLandedImpact > 0.14) {
                sound.playLandingThump(r.justLandedImpact * 0.7);
                trauma = Math.min(1, trauma + r.justLandedImpact * 0.16);
                spawnParticles(r.pos.x, r.pos.y + 0.12, r.pos.z, 0, 2.0, 0, 7, 0xfacc15);
              }
              if (r.justSplashed) {
                // Big joyful open-ocean splashdown at the finish!
                sound.playWaterSplash();
                skyStudio.triggerOceanRipple(r.pos.x, r.pos.z);
                spawnParticles(r.pos.x, 0.08, r.pos.z, 0, 1.5, 0, 24, 'splash');
              }
              if (r.justSplashedOcean) {
                skyStudio.triggerOceanRipple(r.pos.x, r.pos.z);
                if (r === focusCar || r.isPlayer || p.cameraMode === 'tv') {
                  sound.playWaterSplash();
                }
                spawnParticles(r.pos.x, 0.08, r.pos.z, 0, 1.4, 0, 22, 'splash');
              }
              if (r.justRespawned) {
                spawnParticles(r.pos.x, r.pos.y + 0.28, r.pos.z, 0, 1.8, 0, 10, 0x38bdf8);
              }
            }
            resolvePackCollisions(racers, p.physicsConfig);
          }

          // Continuous playful rising air bubbles from cars submerged in the open ocean!
          bubbleAccumulator += dt;
          if (bubbleAccumulator >= 0.12) {
            bubbleAccumulator = 0;
            for (const r of racers) {
              if ((r.inWater && r.waterAge < 5.5) || (r.inOcean && !r.hiddenForRespawn)) {
                spawnParticles(r.pos.x, r.pos.y + 0.2, r.pos.z, 0, 0.8, 0, 1, 'bubble');
              }
            }
          }

          syncCarMeshesToState();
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
          );

          // === OPEN-OCEAN SPLASHDOWN FINISH FLOW (Disabled on Infinite No-Finish Tracks!) ===
          if (!course.isEndlessDemo) {
            if (isShowMode && activeShowCar) {
              if (activeShowCar.inWater && !finishReported) {
                const isLastCar = showActiveIndex >= racers.length - 1;
                if (!isLastCar) {
                  showNextCarTimer += dt;
                  if (showNextCarTimer >= 1.6) {
                    showActiveIndex += 1;
                    showNextCarTimer = 0;
                    showCarElapsed = 0;
                    showPanningToNext = true;
                    showPanElapsed = 0;
                  }
                } else if (p.loopCount === 'endless') {
                  if (finishHoldTimer === 0) {
                    sound.playFinishFanfare(true);
                    spawnParticles(
                      course.splashZone.center.x,
                      4.2,
                      course.splashZone.center.z,
                      0,
                      5.0,
                      0,
                      28,
                      'confetti',
                    );
                  }
                  finishHoldTimer += dt;
                  if (finishHoldTimer >= 3.2) {
                    finishReported = true;
                    p.onEndlessStageAdvance();
                  }
                } else {
                  finishHoldTimer += dt;
                  if (finishHoldTimer >= 2.2) {
                    finishReported = true;
                    const sorted = sortStandings(racers);
                    const rank = sorted.findIndex((r) => r.isPlayer) + 1;
                    sound.playFinishFanfare(rank === 1);
                    const pb = recordPersonalBest(course.id, player.finishTime);
                    p.onRaceFinish({
                      courseId: course.id,
                      courseName: course.name,
                      playerRank: rank,
                      totalRacers: racers.length,
                      playerFinishTime: player.finishTime,
                      personalBestTime: pb.best,
                      isNewBest: pb.isNewBest,
                      topSpeedKmh: Math.round(speedToScaleKmh(player.topSpeed)),
                      peakGForce: Number(player.peakGForce.toFixed(1)),
                      standings: sorted.map((r) => ({
                        id: r.id,
                        name: r.name,
                        isPlayer: r.isPlayer,
                        paintHex: r.customization.paintHex,
                        finished: r.finished,
                        finishTime: r.finishTime,
                        progress: Math.min(1, r.s / Math.max(1, course.totalLength)),
                        topSpeedKmh: Math.round(speedToScaleKmh(r.topSpeed)),
                      })),
                    });
                  }
                }
              }
            } else {
              const carsInWaterNow = racers.filter((r) => r.inWater).length;
              if (p.loopCount === 'endless') {
                if (carsInWaterNow > 0 && !finishReported) {
                  if (finishHoldTimer === 0) {
                    const leader = sortStandings(racers)[0];
                    sound.playFinishFanfare(true);
                    spawnParticles(
                      course.splashZone.center.x,
                      4.2,
                      course.splashZone.center.z,
                      0,
                      5.0,
                      0,
                      28,
                      'confetti',
                    );
                    stageTransitionBanner = `Ocean Splashdown! Stage ${p.endlessStage} · ${leader.name} Leads!`;
                  }
                  finishHoldTimer += dt;
                  if (finishHoldTimer >= 4.2) {
                    finishReported = true;
                    p.onEndlessStageAdvance();
                  }
                }
              } else if (player.inWater && !finishReported) {
                if (finishHoldTimer === 0) {
                  stageTransitionBanner = 'Ocean Splashdown!';
                }
                finishHoldTimer += dt;
                if (finishHoldTimer >= 2.8) {
                  finishReported = true;
                  const sorted = sortStandings(racers);
                  const rank = sorted.findIndex((r) => r.isPlayer) + 1;
                  sound.playFinishFanfare(rank === 1);
                  const pb = recordPersonalBest(course.id, player.finishTime);
                  p.onRaceFinish({
                    courseId: course.id,
                    courseName: course.name,
                    playerRank: rank,
                    totalRacers: racers.length,
                    playerFinishTime: player.finishTime,
                    personalBestTime: pb.best,
                    isNewBest: pb.isNewBest,
                    topSpeedKmh: Math.round(speedToScaleKmh(player.topSpeed)),
                    peakGForce: Number(player.peakGForce.toFixed(1)),
                    standings: sorted.map((r) => ({
                      id: r.id,
                      name: r.name,
                      isPlayer: r.isPlayer,
                      paintHex: r.customization.paintHex,
                      finished: r.finished,
                      finishTime: r.finishTime,
                      progress: Math.min(1, r.s / Math.max(1, course.totalLength)),
                      topSpeedKmh: Math.round(speedToScaleKmh(r.topSpeed)),
                    })),
                  });
                }
              }
            }
          }
        }
      }

      // === UPDATE POOLED PARTICLES ===
      let anyParticleChanged = false;
      for (let i = 0; i < PARTICLE_COUNT; i++) {
        const pt = particles[i];
        if (!pt.active) continue;
        anyParticleChanged = true;
        pt.life += dt;
        if (pt.life >= pt.maxLife) {
          pt.active = false;
          _particleMat.makeScale(0, 0, 0);
          particleMesh.setMatrixAt(i, _particleMat);
          continue;
        }
        pt.vy -= pt.gravity * dt;
        pt.x += pt.vx * dt;
        pt.y += pt.vy * dt;
        pt.z += pt.vz * dt;
        const fade = 1 - pt.life / pt.maxLife;
        _particlePos.set(pt.x, pt.y, pt.z);
        _particleScale.setScalar(pt.size * fade);
        _particleQuat.identity();
        _particleMat.compose(_particlePos, _particleQuat, _particleScale);
        particleMesh.setMatrixAt(i, _particleMat);
        _particleColor.setHex(pt.hex);
        particleMesh.setColorAt(i, _particleColor);
      }
      if (anyParticleChanged) {
        particleMesh.instanceMatrix.needsUpdate = true;
        if (particleMesh.instanceColor) particleMesh.instanceColor.needsUpdate = true;
      }

      // === FOLLOW-SUN DYNAMIC SHADOW FRUSTUM ===
      const sunTargetPos = p.phase === 'garage' ? garageGroup.position : focusCar.pos;
      sunKey.target.position.set(sunTargetPos.x, sunTargetPos.y, sunTargetPos.z);
      sunKey.position.set(sunTargetPos.x + 42, sunTargetPos.y + 82, sunTargetPos.z - 52);
      sunKey.target.updateMatrixWorld();

      // === HIGH CINEMATIC TV DIRECTOR & CAMERA CHOREOGRAPHY ===
      trauma = Math.max(0, trauma - dt * 2.2);
      const shakeAmp = p.cameraMode === 'tv' || p.cameraMode === 'broadcast' ? 0 : trauma * trauma * 0.08;

      if (p.phase === 'title') {
        titleOrbitTime += dt * 0.1;
        const ang = 0.72 + Math.sin(titleOrbitTime) * 0.22 + pointerOrbitAngle;
        const dist = 82.0;
        _vCamTarget.set(
          titleCenterX + Math.cos(ang) * dist,
          titleCenterY + 34.0 + Math.sin(titleOrbitTime * 0.7) * 3.0,
          titleCenterZ + Math.sin(ang) * dist,
        );
        // Offset look slightly left so the downhill coaster & loops shine cleanly in the right 65% of the screen!
        _vCamLook.set(titleCenterX - 18.0, titleCenterY - 6.0, titleCenterZ);
        const alpha = 1 - Math.exp(-2.8 * dt);
        camera.position.lerp(_vCamTarget, alpha);
        _vSmoothedLook.lerp(_vCamLook, alpha);
        camera.up.lerp(_vCamUp.set(0, 1, 0), alpha);
        camera.lookAt(_vSmoothedLook);
        camera.fov = THREE.MathUtils.damp(camera.fov, 44, 4, dt);
        camera.updateProjectionMatrix();
      } else if (p.phase === 'garage') {
        const ang = 0.58 + pointerOrbitAngle;
        _vCamTarget.set(
          garageGroup.position.x + Math.cos(ang) * 3.9,
          garageGroup.position.y + 1.55,
          garageGroup.position.z + Math.sin(ang) * 3.9,
        );
        _vCamLook.set(garageGroup.position.x, garageGroup.position.y + 0.18, garageGroup.position.z);
        const alpha = 1 - Math.exp(-7.0 * dt);
        camera.position.lerp(_vCamTarget, alpha);
        _vSmoothedLook.lerp(_vCamLook, alpha);
        camera.up.lerp(_vCamUp.set(0, 1, 0), alpha);
        camera.lookAt(_vSmoothedLook);
        camera.fov = THREE.MathUtils.damp(camera.fov, 38, 6, dt);
        camera.updateProjectionMatrix();
      } else {
        // Advance smoothstep front-group tracking (always anchors cleanly on the active group closest to finish
        // with zero discrete membership snaps and silky glide if lead cars split or splash!)
        const cameraPool = activeShowCar ? [activeShowCar] : sortedNow;
        const panSlideSpeed = showPanningToNext ? Math.max(145, course.totalLength * 0.9) : 42.0;
        const leadGroup = stepCameraDirectorFocus(
          camDirector,
          course,
          cameraPool,
          dt,
          panSlideSpeed,
          showPanningToNext,
        );
        const camFocus =
          p.cameraMode === 'tv' || p.cameraMode === 'broadcast' ? leadGroup.leadCar : focusCar;
        const smp = sampleTrackAt(course, camFocus.s);
        const aheadSmp = sampleTrackAt(course, Math.min(course.totalLength, camFocus.s + 14));
        const smoothTrackSmp = sampleTrackAt(course, camDirector.smoothS);
        const smoothAheadSmp = sampleTrackAt(course, Math.min(course.totalLength, camDirector.smoothS + 8.5));
        _vPos.set(camFocus.pos.x, camFocus.pos.y, camFocus.pos.z);
        _vFwd.set(camFocus.forward.x, camFocus.forward.y, camFocus.forward.z).normalize();
        _vUp.set(camFocus.up.x, camFocus.up.y, camFocus.up.z).normalize();

        // Consistent rock-steady right-hand side vector relative to smoothed track travel (never flips!)
        const fwdX = camDirector.smoothFwdX;
        const fwdZ = camDirector.smoothFwdZ;
        const sideX = -fwdZ;
        const sideZ = fwdX;

        // Detect narrow/portrait mobile viewports so cameras tighten closer and frame cars cleanly on phones!
        const aspect = camera.aspect || 1.6;
        const mobilePortrait = THREE.MathUtils.clamp((1.05 - aspect) / 0.58, 0, 1);

        let targetFov = 46 + mobilePortrait * 6 + Math.min(6, camFocus.speed * 0.16);
        let targetUpX = 0;
        let targetUpY = 1;
        let targetUpZ = 0;
        let posDamp = 5.5;
        let lookDamp = 6.5;
        let useC1DirectorRig = false;

        const anyInWaterOrDiving =
          !course.isEndlessDemo &&
          (activeShowCar
            ? activeShowCar.inWater || activeShowCar.divingToCanister
            : racers.some((r) => r.inWater || r.divingToCanister));

        // Keep wide tracks up close and punchy (prevent wide lane counts from pushing the camera into orbit!)
        const widthLift = Math.min(1.6, Math.max(0, course.trackHalfWidth - 1.4) * 0.34);
        const spreadPull = Math.min(3.4, camDirector.smoothSpread * 0.28);

        const camCfg = p.physicsConfig;
        const dCamSide = camCfg.cameraSide - DEFAULT_PHYSICS_CONFIG.cameraSide;
        const dCamHeight = camCfg.cameraHeight - DEFAULT_PHYSICS_CONFIG.cameraHeight;
        const dCamBack = camCfg.cameraBack - DEFAULT_PHYSICS_CONFIG.cameraBack;

        if (p.cameraMode === 'tv' || p.cameraMode === 'broadcast') {
          useC1DirectorRig = true;
          const isBroadcast = p.cameraMode === 'broadcast';
          posDamp = isBroadcast ? 3.8 : 4.2;
          lookDamp = isBroadcast ? 5.4 : 6.0;

          // Velocity-compensated anchor eliminates trailing lag completely so fast cars stay dead-center!
          const camAnchor = computeLeadCompensatedPoint(camDirector, posDamp, 1.45, 0.04);
          const lookAnchor = computeLeadCompensatedPoint(camDirector, lookDamp, 1.55, 0.08);
          const px = camAnchor.x;
          const py = anyInWaterOrDiving
            ? camAnchor.y
            : THREE.MathUtils.lerp(camAnchor.y, smoothTrackSmp.pos.y + 0.35, 0.28);
          const pz = camAnchor.z;

          // User-configurable 3-axis framing (X = Side Left/Right, Y = Height Up/Down, Z = Back/Front):
          // Continuous gentle breathing drift around the user's chosen 3-axis coordinates — ZERO sudden snaps!
          const breath = 0.5 + 0.5 * Math.sin(tvDirectorClock * 0.22);
          const jb = camDirector.jumpBlend;

          const sideBreath =
            Math.abs(camCfg.cameraSide) < 0.25
              ? 0
              : isBroadcast
                ? Math.sin(tvDirectorClock * 0.16) * 0.55
                : (breath - 0.5) * 0.85;
          const backBreath =
            Math.abs(camCfg.cameraBack) < 0.25
              ? 0
              : isBroadcast
                ? Math.cos(tvDirectorClock * 0.16) * 0.45
                : (breath - 0.5) * 0.7;
          const heightBreath = isBroadcast
            ? Math.sin(tvDirectorClock * 0.14) * 0.4
            : (breath - 0.5) * 0.7;

          // On portrait mobile, frame slightly tighter laterally so the pack stays dead-center!
          const sideScale = THREE.MathUtils.lerp(1.0, isBroadcast ? 0.72 : 0.68, mobilePortrait);
          const backScale = THREE.MathUtils.lerp(1.0, isBroadcast ? 1.24 : 1.16, mobilePortrait);
          const heightScale = THREE.MathUtils.lerp(1.0, 1.06, mobilePortrait);

          const sideSign = camCfg.cameraSide < -0.05 ? -1 : camCfg.cameraSide > 0.05 ? 1 : 0;
          const sideExtra = sideSign * (jb * 1.1 + widthLift * 0.48 + spreadPull * 0.28);
          const sideDist = (camCfg.cameraSide + sideBreath + sideExtra) * sideScale;

          const backSign = camCfg.cameraBack < -0.25 ? -1 : 1;
          const backExtra =
            Math.abs(camCfg.cameraBack) < 0.25
              ? 0
              : backSign * (-jb * 0.75 + widthLift * 0.44 + spreadPull * 0.36);
          const backDist = (camCfg.cameraBack + backBreath + backExtra) * backScale;

          const heightLift =
            Math.max(
              1.0,
              camCfg.cameraHeight + heightBreath - jb * 0.25 + widthLift * 0.42 + spreadPull * 0.28,
            ) * heightScale;

          // Scale minimum track-deck clearance with user cameraHeight so low-angle presets actually lower
          // while still never letting the camera clip below the track deck!
          const minDeckClearance = Math.max(0.85, Math.min(4.4, camCfg.cameraHeight * 0.62));
          let txCam = px + sideX * sideDist - fwdX * backDist;
          let tyCam = anyInWaterOrDiving
            ? Math.max(2.2, py + heightLift)
            : computeSafeCameraHeight(
                course,
                camDirector.smoothS,
                py + heightLift,
                minDeckClearance,
              );
          let tzCam = pz + sideZ * sideDist - fwdZ * backDist;

          // Point right at the velocity-compensated front pack (flip lead slightly if viewing from the front!)
          const baseLookShift = camCfg.cameraBack < -1.0 ? -0.9 : isBroadcast ? 2.1 : 1.7;
          const lookFwdShift = anyInWaterOrDiving
            ? 0.4
            : THREE.MathUtils.lerp(baseLookShift, baseLookShift * 0.7, mobilePortrait);
          let lxCam = lookAnchor.x + fwdX * lookFwdShift;
          let lyCam = anyInWaterOrDiving
            ? lookAnchor.y + 0.15
            : THREE.MathUtils.lerp(lookAnchor.y, smoothAheadSmp.pos.y, 0.18) + 0.15;
          let lzCam = lookAnchor.z + fwdZ * lookFwdShift;

          targetFov =
            (isBroadcast ? 39 : 43) +
            mobilePortrait * (isBroadcast ? 11 : 8) +
            Math.min(4.5, camDirector.smoothSpread * 0.24);

          // Smoothly blend into close rotating open-side stunt crane shot when traversing a loop-the-loop!
          const lb = camDirector.loopBlend;
          const loopObj =
            camDirector.lastLoopIndex >= 0 ? course.loops[camDirector.lastLoopIndex] : undefined;
          if (lb > 0.005 && loopObj) {
            const uLoop = THREE.MathUtils.clamp(
              (camDirector.smoothS - loopObj.sStart) / Math.max(1, loopObj.sEnd - loopObj.sStart),
              0,
              1,
            );
            const nx = loopObj.normalAxis.x;
            const nz = loopObj.normalAxis.z;
            const ltx = loopObj.tangentEntry.x;
            const ltz = loopObj.tangentEntry.z;
            const sweepAngle = (uLoop - 0.5) * 1.05;
            const loopSideSign = camCfg.cameraSide < -0.25 ? -1 : 1;
            const sideRadius =
              (11.6 + widthLift * 0.9 + Math.min(2.4, spreadPull * 0.3)) *
              THREE.MathUtils.lerp(1.0, 0.88, mobilePortrait);
            const sideComp = Math.cos(sweepAngle) * sideRadius * loopSideSign;
            const fwdComp = Math.sin(sweepAngle) * sideRadius * 0.68;
            const loopH =
              1.6 + Math.sin(uLoop * Math.PI) * 2.0 + widthLift * 0.45 + dCamHeight * 0.35;

            const loopCamX = loopObj.center.x + nx * sideComp + ltx * fwdComp;
            const loopCamY = loopObj.center.y + loopH;
            const loopCamZ = loopObj.center.z + nz * sideComp + ltz * fwdComp;
            const loopLookX = THREE.MathUtils.lerp(loopObj.center.x, lookAnchor.x, 0.44);
            const loopLookY = THREE.MathUtils.lerp(loopObj.center.y + 0.3, lookAnchor.y, 0.44);
            const loopLookZ = THREE.MathUtils.lerp(loopObj.center.z, lookAnchor.z, 0.44);

            txCam = THREE.MathUtils.lerp(txCam, loopCamX, lb);
            tyCam = THREE.MathUtils.lerp(tyCam, loopCamY, lb);
            tzCam = THREE.MathUtils.lerp(tzCam, loopCamZ, lb);
            lxCam = THREE.MathUtils.lerp(lxCam, loopLookX, lb);
            lyCam = THREE.MathUtils.lerp(lyCam, loopLookY, lb);
            lzCam = THREE.MathUtils.lerp(lzCam, loopLookZ, lb);
            targetFov = THREE.MathUtils.lerp(
              targetFov,
              46 + mobilePortrait * 6 + Math.min(4, camDirector.smoothSpread * 0.2),
              lb,
            );
          }

          _vCamTarget.set(txCam, tyCam, tzCam);
          _vCamLook.set(lxCam, lyCam, lzCam);
        } else if (p.cameraMode === 'chase') {
          posDamp = 7.5;
          lookDamp = 10.0;
          targetFov = 46 + mobilePortrait * 7 + Math.min(6, camFocus.speed * 0.16);
          if (smp.isLoop) {
            _vCamTarget.set(
              _vPos.x - _vFwd.x * 3.6 + _vUp.x * 2.2 + smp.right.x * (3.8 + widthLift * 0.5),
              _vPos.y - _vFwd.y * 3.6 + _vUp.y * 2.2 + smp.right.y * (3.8 + widthLift * 0.5),
              _vPos.z - _vFwd.z * 3.6 + _vUp.z * 2.2 + smp.right.z * (3.8 + widthLift * 0.5),
            );
            _vCamLook.set(
              _vPos.x + _vFwd.x * 2.6 + _vUp.x * 0.3,
              _vPos.y + _vFwd.y * 2.6 + _vUp.y * 0.3,
              _vPos.z + _vFwd.z * 2.6 + _vUp.z * 0.3,
            );
            targetUpX = THREE.MathUtils.lerp(0, _vUp.x, 0.2);
            targetUpY = THREE.MathUtils.lerp(1, _vUp.y, 0.2);
            targetUpZ = THREE.MathUtils.lerp(0, _vUp.z, 0.2);
          } else {
            // Tight, elevated hero chase behind the car (also responds live to all 3 user camera axis sliders!)
            const chaseSide = dCamSide;
            const chaseBack = THREE.MathUtils.clamp(3.8 + widthLift * 0.42 + dCamBack, -14, 24);
            const chaseHeight = THREE.MathUtils.clamp(3.5 + widthLift * 0.38 + dCamHeight, 1.4, 24);
            const leadX = _vPos.x + camFocus.vel.x * (0.9 / posDamp);
            const leadY = _vPos.y + camFocus.vel.y * (0.6 / posDamp);
            const leadZ = _vPos.z + camFocus.vel.z * (0.9 / posDamp);
            const chaseOverOcean = !course.isEndlessDemo && (camFocus.divingToCanister || camFocus.inWater);
            const safeChaseY = chaseOverOcean
              ? Math.max(2.2, leadY + chaseHeight)
              : computeSafeCameraHeight(
                  course,
                  camFocus.s,
                  leadY + chaseHeight,
                  Math.max(0.85, Math.min(2.5, chaseHeight * 0.65)),
                );
            const chaseAheadBlend = chaseOverOcean ? 0 : chaseBack < -1.0 ? 0.05 : 0.34;
            _vCamTarget.set(
              leadX + sideX * chaseSide - fwdX * chaseBack,
              safeChaseY,
              leadZ + sideZ * chaseSide - fwdZ * chaseBack,
            );
            _vCamLook.set(
              THREE.MathUtils.lerp(leadX, aheadSmp.pos.x, chaseAheadBlend),
              THREE.MathUtils.lerp(leadY + 0.35, aheadSmp.pos.y + 0.25, chaseAheadBlend),
              THREE.MathUtils.lerp(leadZ, aheadSmp.pos.z, chaseAheadBlend),
            );
          }
        } else if (p.cameraMode === 'hood') {
          posDamp = 18;
          lookDamp = 20;
          targetFov = 58 + mobilePortrait * 6 + Math.min(9, camFocus.speed * 0.25);
          _vCamTarget.set(
            _vPos.x + _vFwd.x * 0.28 + _vUp.x * 0.72,
            _vPos.y + _vFwd.y * 0.28 + _vUp.y * 0.72,
            _vPos.z + _vFwd.z * 0.28 + _vUp.z * 0.72,
          );
          _vCamLook.set(
            _vPos.x + _vFwd.x * 9.0 + _vUp.x * 0.45,
            _vPos.y + _vFwd.y * 9.0 + _vUp.y * 0.45,
            _vPos.z + _vFwd.z * 9.0 + _vUp.z * 0.45,
          );
          targetUpX = _vUp.x;
          targetUpY = _vUp.y;
          targetUpZ = _vUp.z;
        } else {
          posDamp = 4.5;
          lookDamp = 6.0;
          targetFov = 44 + mobilePortrait * 6;
          const ang = 0.8 + pointerOrbitAngle + dCamSide * 0.08;
          const orbitDist = THREE.MathUtils.clamp(
            (8.2 + widthLift * 0.85 + dCamBack * 0.55) * THREE.MathUtils.lerp(1.0, 0.88, mobilePortrait),
            3.5,
            26,
          );
          const orbitHeight = THREE.MathUtils.clamp(5.0 + widthLift * 0.55 + dCamHeight * 0.7, 1.5, 24);
          _vCamTarget.set(
            _vPos.x + Math.cos(ang) * orbitDist,
            _vPos.y + orbitHeight,
            _vPos.z + Math.sin(ang) * orbitDist,
          );
          _vCamLook.set(_vPos.x, _vPos.y + 0.35, _vPos.z);
        }

        if (showPanningToNext && !useC1DirectorRig) {
          posDamp = 4.6;
          lookDamp = 5.6;
        }

        // Keep camera cleanly above the ocean surface when ocean is active!
        if (!course.isEndlessDemo) {
          _vCamTarget.y = Math.max(2.2, _vCamTarget.y);
        }

        if (shakeAmp > 0.002) {
          _vCamTarget.x += (Math.random() - 0.5) * shakeAmp;
          _vCamTarget.y += (Math.random() - 0.5) * shakeAmp;
        }

        if (useC1DirectorRig) {
          stepC1CameraRig(camDirector, _vCamTarget, _vCamLook, posDamp, lookDamp, dt);
          camera.position.set(camDirector.camPos.x, camDirector.camPos.y, camDirector.camPos.z);
          _vSmoothedLook.set(camDirector.lookPos.x, camDirector.lookPos.y, camDirector.lookPos.z);
          _vCamUp.set(targetUpX, targetUpY, targetUpZ).normalize();
          camera.up.lerp(_vCamUp, 1 - Math.exp(-3.8 * dt)).normalize();
          camInitialized = true;
        } else if (!camInitialized) {
          camera.position.copy(_vCamTarget);
          _vSmoothedLook.copy(_vCamLook);
          camera.up.set(targetUpX, targetUpY, targetUpZ).normalize();
          camDirector.midCamPos = { x: camera.position.x, y: camera.position.y, z: camera.position.z };
          camDirector.camPos = { x: camera.position.x, y: camera.position.y, z: camera.position.z };
          camDirector.midLookPos = { x: _vSmoothedLook.x, y: _vSmoothedLook.y, z: _vSmoothedLook.z };
          camDirector.lookPos = { x: _vSmoothedLook.x, y: _vSmoothedLook.y, z: _vSmoothedLook.z };
          camDirector.initialized = true;
          camInitialized = true;
        } else {
          camera.position.lerp(_vCamTarget, 1 - Math.exp(-posDamp * dt));
          _vSmoothedLook.lerp(_vCamLook, 1 - Math.exp(-lookDamp * dt));
          _vCamUp.set(targetUpX, targetUpY, targetUpZ).normalize();
          camera.up.lerp(_vCamUp, 1 - Math.exp(-4.5 * dt)).normalize();
          // Keep C1 rig synced so cycling back to TV/Broadcast glides seamlessly with zero pop!
          camDirector.midCamPos.x = camera.position.x;
          camDirector.midCamPos.y = camera.position.y;
          camDirector.midCamPos.z = camera.position.z;
          camDirector.camPos.x = camera.position.x;
          camDirector.camPos.y = camera.position.y;
          camDirector.camPos.z = camera.position.z;
          camDirector.midLookPos.x = _vSmoothedLook.x;
          camDirector.midLookPos.y = _vSmoothedLook.y;
          camDirector.midLookPos.z = _vSmoothedLook.z;
          camDirector.lookPos.x = _vSmoothedLook.x;
          camDirector.lookPos.y = _vSmoothedLook.y;
          camDirector.lookPos.z = _vSmoothedLook.z;
        }
        camera.lookAt(_vSmoothedLook);
        camera.fov = THREE.MathUtils.damp(camera.fov, targetFov, 3.6, dt);
        camera.updateProjectionMatrix();

        if (p.phase === 'playing' && showPanningToNext && activeShowCar) {
          showPanElapsed += dt;
          const camDist = camera.position.distanceTo(_vCamTarget);
          const lookDist = _vSmoothedLook.distanceTo(_vCamLook);
          const focusDist = useC1DirectorRig
            ? Math.hypot(
                camDirector.smoothPos.x - activeShowCar.pos.x,
                camDirector.smoothPos.y - activeShowCar.pos.y,
                camDirector.smoothPos.z - activeShowCar.pos.z,
              )
            : 0;
          if (
            (camDist < 1.6 && lookDist < 1.4 && focusDist < 1.2 && showPanElapsed >= 0.45) ||
            showPanElapsed >= 4.0
          ) {
            showPanningToNext = false;
            showPanElapsed = 0;
            showCarElapsed = 0;
            activateShowCar(activeShowCar);
            countdown = p.autoPilot ? 0.25 : 0.45;
            lastBeepInt = 4;
          }
        }
      }

      // === THROTTLED HUD TELEMETRY PUSH (<= 10 Hz) ===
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
          countdown,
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
          stageTransitionBanner,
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
      window.removeEventListener('keydown', handleKeyDown);
      window.removeEventListener('keyup', handleKeyUp);
      window.removeEventListener('blur', handleWindowBlur);
      document.removeEventListener('visibilitychange', handleWindowBlur);
      renderer.domElement.removeEventListener('pointerdown', handlePointerDown);
      window.removeEventListener('pointermove', handlePointerMove);
      window.removeEventListener('pointerup', handlePointerUp);
      renderer.domElement.removeEventListener('webglcontextlost', handleContextLost);
      renderer.domElement.removeEventListener('webglcontextrestored', handleContextRestored);

      sound.dispose();
      skyStudio.dispose();
      trackHandle?.dispose();
      carHandles.forEach((h) => h.dispose());
      garageHeroCar?.dispose();
      particleGeo.dispose();
      particleMaterial.dispose();
      pedFloatGeo.dispose();
      pedFloatMat.dispose();
      pedGeo.dispose();
      pedMat.dispose();
      pedRingGeo.dispose();
      pedRingMat.dispose();
      envTex.dispose();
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
