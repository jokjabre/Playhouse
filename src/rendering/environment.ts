import * as THREE from 'three';
import type { LightingMode } from '../types';

interface EnvLightingPreset {
  cloudColor: number;
  cloudEmissive: number;
  cloudEmissiveIntensity: number;
  sunDiscColor: number;
  sunHaloColor: number;
  sunDiscPos: readonly [number, number, number];
  sunHaloScale: number;
  horizonBlendHex: number;
  fogBlendHex: number;
  fogBlendAmt: number;
  oceanSpecBoost: number;
  showStars: boolean;
}

const ENV_LIGHTING_PRESETS: Record<LightingMode, EnvLightingPreset> = {
  day: {
    cloudColor: 0xffffff,
    cloudEmissive: 0xeaf6ff,
    cloudEmissiveIntensity: 0.45,
    sunDiscColor: 0xfffce8,
    sunHaloColor: 0xfff5d6,
    sunDiscPos: [260, 440, -460],
    sunHaloScale: 220,
    horizonBlendHex: 0xf6eee2,
    fogBlendHex: 0xeef6fc,
    fogBlendAmt: 0.62,
    oceanSpecBoost: 1.0,
    showStars: false,
  },
  sunset: {
    cloudColor: 0xffd2b3,
    cloudEmissive: 0xff9e68,
    cloudEmissiveIntensity: 0.5,
    sunDiscColor: 0xffb35c,
    sunHaloColor: 0xff8c42,
    sunDiscPos: [380, 150, -460],
    sunHaloScale: 290,
    horizonBlendHex: 0xffb27d,
    fogBlendHex: 0xf6b994,
    fogBlendAmt: 0.42,
    oceanSpecBoost: 1.32,
    showStars: false,
  },
  night: {
    cloudColor: 0x475e8a,
    cloudEmissive: 0x223558,
    cloudEmissiveIntensity: 0.35,
    sunDiscColor: 0xe2eeff,
    sunHaloColor: 0xb8d4ff,
    sunDiscPos: [-220, 390, -440],
    sunHaloScale: 175,
    horizonBlendHex: 0x1b2d52,
    fogBlendHex: 0x122242,
    fogBlendAmt: 0.55,
    oceanSpecBoost: 0.9,
    showStars: true,
  },
};

function createOceanSurfaceTexture(maxAniso: number): THREE.CanvasTexture {
  const size = 512;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;

  // Luminance-neutral bright coastal caustic pattern tinted live via uWaterTint uniform
  ctx.fillStyle = '#EAEAEA';
  ctx.fillRect(0, 0, size, size);

  // Soft sunlit wave caustic bands (wrapped across all 9 tile neighbors for zero seam lines!)
  for (let i = 0; i < 48; i++) {
    const cx = (i * 137 + 23) % size;
    const cy = (i * 97 + 41) % size;
    const rx = 26 + (i % 5) * 16;
    const ry = 10 + (i % 4) * 6;
    const isLight = i % 3 !== 0;
    const alpha = isLight ? 0.16 + (i % 3) * 0.05 : 0.11;
    ctx.fillStyle = isLight ? `rgba(255, 255, 255, ${alpha})` : `rgba(195, 208, 216, ${alpha})`;
    for (const ox of [-size, 0, size]) {
      for (const oy of [-size, 0, size]) {
        ctx.beginPath();
        ctx.ellipse(cx + ox, cy + oy, rx, ry, 0.22, 0, Math.PI * 2);
        ctx.fill();
      }
    }
  }

  // Crisp subtle white sunlit wave crests (exact integer harmonics over 0..size so left/right match seamlessly!)
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.26)';
  ctx.lineWidth = 2.2;
  for (let row = 0; row < 10; row++) {
    const yBase = ((row + 0.5) / 10) * size;
    ctx.beginPath();
    for (let x = 0; x <= size; x += 16) {
      const y = yBase + Math.sin((x / size) * Math.PI * 4 + row * 1.4) * 5.2;
      if (x === 0) ctx.moveTo(x, y);
      else ctx.lineTo(x, y);
    }
    ctx.stroke();
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(95, 95);
  tex.anisotropy = Math.min(8, maxAniso);
  return tex;
}

function createSunHaloTexture(): THREE.CanvasTexture {
  const size = 128;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;
  const grad = ctx.createRadialGradient(size / 2, size / 2, 2, size / 2, size / 2, size / 2);
  grad.addColorStop(0, 'rgba(255, 252, 232, 0.95)');
  grad.addColorStop(0.28, 'rgba(255, 238, 184, 0.48)');
  grad.addColorStop(0.62, 'rgba(255, 214, 145, 0.14)');
  grad.addColorStop(1, 'rgba(255, 214, 145, 0)');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, size, size);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function createSeabirdGeometry(): THREE.BufferGeometry {
  const geo = new THREE.BufferGeometry();
  // Crisp low-poly V-wing chevron glider (2 triangles, 6 vertices)
  const positions = new Float32Array([
    // Left wing
    0, 0, 0.35,
    -1.15, 0.24, -0.35,
    0, 0.04, -0.08,
    // Right wing
    0, 0, 0.35,
    0, 0.04, -0.08,
    1.15, 0.24, -0.35,
  ]);
  geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  geo.computeVertexNormals();
  return geo;
}

interface CloudCluster {
  x: number;
  y: number;
  z: number;
  scale: number;
  yaw: number;
  driftSpeed: number;
}

const CLOUD_PUFFS: ReadonlyArray<[number, number, number, number]> = [
  [0, 0, 0, 1.0],
  [-0.95, -0.18, 0.15, 0.72],
  [0.95, -0.15, -0.1, 0.78],
  [0.35, 0.35, 0.1, 0.68],
  [-0.4, 0.28, -0.15, 0.62],
];

const CLOUD_CLUSTERS: ReadonlyArray<CloudCluster> = [
  { x: -230, y: 92, z: -170, scale: 14, yaw: 0.0, driftSpeed: 1.6 },
  { x: -95, y: 108, z: -195, scale: 17, yaw: 0.75, driftSpeed: 1.3 },
  { x: 50, y: 88, z: -210, scale: 16, yaw: 1.5, driftSpeed: 1.8 },
  { x: 210, y: 102, z: -185, scale: 19, yaw: 2.25, driftSpeed: 1.4 },
  { x: 350, y: 96, z: -110, scale: 17, yaw: 3.0, driftSpeed: 1.5 },
  { x: 375, y: 105, z: 55, scale: 18, yaw: 3.75, driftSpeed: 1.2 },
  { x: 260, y: 90, z: 185, scale: 16, yaw: 4.5, driftSpeed: 1.7 },
  { x: 100, y: 110, z: 215, scale: 18, yaw: 5.25, driftSpeed: 1.35 },
  { x: -60, y: 95, z: 195, scale: 15, yaw: 0.4, driftSpeed: 1.65 },
  { x: -215, y: 98, z: 170, scale: 16, yaw: 1.15, driftSpeed: 1.45 },
  { x: -320, y: 94, z: 70, scale: 15, yaw: 1.9, driftSpeed: 1.55 },
  { x: -335, y: 105, z: -75, scale: 15, yaw: 2.65, driftSpeed: 1.25 },
  { x: -10, y: 142, z: -110, scale: 14, yaw: 3.4, driftSpeed: 1.9 },
  { x: 160, y: 136, z: 95, scale: 15, yaw: 4.15, driftSpeed: 1.75 },
  { x: -280, y: 128, z: -240, scale: 19, yaw: 4.9, driftSpeed: 1.2 },
  { x: 295, y: 124, z: -235, scale: 17, yaw: 5.65, driftSpeed: 1.4 },
  { x: 320, y: 132, z: 245, scale: 18, yaw: 0.85, driftSpeed: 1.5 },
  { x: -255, y: 126, z: 260, scale: 16, yaw: 2.1, driftSpeed: 1.6 },
];

const _cloudDummy = new THREE.Object3D();
const _puffOffset = new THREE.Vector3();
const _boatDummy = new THREE.Object3D();
const _birdDummy = new THREE.Object3D();

const SAILBOAT_SPECS: ReadonlyArray<{ x: number; z: number; yaw: number; scale: number; phase: number }> = [
  { x: 265, z: -220, yaw: 0.6, scale: 1.0, phase: 0.0 },
  { x: -210, z: -270, yaw: 1.9, scale: 0.9, phase: 1.4 },
  { x: 340, z: 185, yaw: 2.8, scale: 1.15, phase: 2.7 },
  { x: -275, z: 215, yaw: 0.2, scale: 0.95, phase: 3.9 },
  { x: 115, z: -340, yaw: 4.1, scale: 1.05, phase: 5.1 },
  { x: -95, z: 310, yaw: 5.3, scale: 0.85, phase: 1.8 },
];

const SEABIRD_COUNT = 12;

export interface SkyOceanEnvironmentOptions {
  lowPower?: boolean;
}

export interface EnvironmentVisualParams {
  oceanColorHex: string;
  skyColorHex: string;
  reflectionStrength: number;
  lightingMode?: LightingMode;
}

export interface SkyOceanEnvironmentHandle {
  group: THREE.Group;
  setOceanVisible: (visible: boolean) => void;
  setCoastalDecorVisible: (visible: boolean) => void;
  setLowPowerMode: (lowPower: boolean) => void;
  setPrewarmState: (active: boolean) => void;
  applyVisuals: (params: EnvironmentVisualParams) => { fogColor: THREE.Color; bgColor: THREE.Color };
  triggerOceanRipple: (worldX: number, worldZ: number) => void;
  update: (dt: number, elapsed: number, focusX?: number, focusZ?: number) => void;
  dispose: () => void;
}

/**
 * Constructs a bright, open-sky sunlit Trackmania-inspired coastal ocean environment.
 * - In normal Race / TV Mode: sparkling turquoise ocean sits at Y = 0 with distant coastal islands.
 * - In Endless Demo Track Mode: ocean & islands are hidden for a clean, infinite sky-studio sandbox.
 */
export function buildSkyOceanEnvironment(
  maxAniso: number,
  options: SkyOceanEnvironmentOptions = {},
): SkyOceanEnvironmentHandle {
  const group = new THREE.Group();
  const disposables: Array<{ dispose: () => void }> = [];
  const track = <T extends { dispose: () => void }>(item: T): T => {
    disposables.push(item);
    return item;
  };

  const oceanGroup = new THREE.Group();
  group.add(oceanGroup);

  // === 1. DEEP TURQUOISE SEABED PLANE (Y = -5.5) ===
  const seabedGeo = track(new THREE.PlaneGeometry(2400, 2400));
  seabedGeo.rotateX(-Math.PI / 2);
  const seabedMat = track(
    new THREE.MeshBasicMaterial({
      color: 0x0b6fa0,
      fog: true,
    }),
  );
  const seabedMesh = new THREE.Mesh(seabedGeo, seabedMat);
  seabedMesh.position.set(160, -5.5, 0);
  oceanGroup.add(seabedMesh);

  // === 2. SUNLIT SHIMMERING OCEAN SURFACE (Y = 0) — Lean Custom Coastal ShaderMaterial ===
  const oceanTex = track(createOceanSurfaceTexture(maxAniso));
  const oceanGeo = track(new THREE.PlaneGeometry(2400, 2400));
  oceanGeo.rotateX(-Math.PI / 2);

  const oceanUniforms = {
    uMap: { value: oceanTex },
    uTime: { value: 0 },
    uUvOffset: { value: new THREE.Vector2(0, 0) },
    uSunDir: { value: new THREE.Vector3(68, 105, 54).normalize() },
    uWaterTint: { value: new THREE.Color('#35AEE0') },
    uSkyReflect: { value: new THREE.Color('#CBEAF9') },
    uReflectStrength: { value: 0.45 },
    uFogColor: { value: new THREE.Color('#E3F1FA') },
    uFogNear: { value: 210.0 },
    uFogFar: { value: 760.0 },
    uLowPower: { value: options.lowPower ? 1.0 : 0.0 },
    uOpacity: { value: options.lowPower ? 1.0 : 0.94 },
  };

  const oceanMat = track(
    new THREE.ShaderMaterial({
      uniforms: oceanUniforms,
      vertexShader: `
        varying vec2 vUv;
        varying vec3 vWorldPos;
        varying float vFogDepth;
        void main() {
          vUv = uv;
          vec4 worldPos = modelMatrix * vec4(position, 1.0);
          vWorldPos = worldPos.xyz;
          vec4 mvPos = viewMatrix * worldPos;
          vFogDepth = -mvPos.z;
          gl_Position = projectionMatrix * mvPos;
        }
      `,
      fragmentShader: `
        uniform sampler2D uMap;
        uniform float uTime;
        uniform vec2 uUvOffset;
        uniform vec3 uSunDir;
        uniform vec3 uWaterTint;
        uniform vec3 uSkyReflect;
        uniform float uReflectStrength;
        uniform vec3 uFogColor;
        uniform float uFogNear;
        uniform float uFogFar;
        uniform float uLowPower;
        uniform float uOpacity;
        varying vec2 vUv;
        varying vec3 vWorldPos;
        varying float vFogDepth;

        void main() {
          // Sample both wave layers directly in continuous world-space XZ so moving the ocean plane
          // under the camera NEVER causes sliding or modulo UV wrap-around snaps!
          const float TILE_A = 95.0 / 2400.0;
          const float TILE_B = 72.0 / 2400.0;
          vec2 worldXZ = vec2(vWorldPos.x, -vWorldPos.z);
          vec2 uvA = worldXZ * TILE_A + vec2(uTime * 0.025, uTime * 0.014);
          vec3 baseSample = texture2D(uMap, uvA).rgb;

          vec3 N = vec3(0.0, 1.0, 0.0);
          if (uLowPower < 0.5) {
            vec2 uvB = worldXZ * TILE_B + vec2(-uTime * 0.014, uTime * 0.011);
            vec3 waveSample = texture2D(uMap, uvB).rgb;
            baseSample = mix(baseSample, waveSample * 1.05, 0.3);
            float wx = sin(vWorldPos.x * 0.22 + uTime * 1.45) * 0.055 + (waveSample.b - 0.5) * 0.14;
            float wz = cos(vWorldPos.z * 0.19 - uTime * 1.25) * 0.055 + (baseSample.g - 0.5) * 0.14;
            N = normalize(vec3(wx, 1.0, wz));
          } else {
            float wx = sin(vWorldPos.x * 0.16 + uTime * 1.1) * 0.035;
            float wz = cos(vWorldPos.z * 0.16 - uTime * 1.0) * 0.035;
            N = normalize(vec3(wx, 1.0, wz));
          }

          vec3 V = normalize(cameraPosition - vWorldPos);
          float ndotv = clamp(dot(N, V), 0.0, 1.0);
          float fresnel = pow(1.0 - ndotv, 2.8);

          vec3 tintedWater = baseSample * uWaterTint * 1.16;
          vec3 waterCol = mix(tintedWater, uSkyReflect, fresnel * clamp(0.2 + uReflectStrength * 0.3, 0.1, 0.6));

          vec3 H = normalize(uSunDir + V);
          float specPower = mix(36.0, 24.0, uLowPower);
          float spec = pow(max(dot(N, H), 0.0), specPower) * mix(0.18, 0.12, uLowPower) * (0.3 + uReflectStrength * 0.85);
          waterCol += vec3(1.0, 0.98, 0.92) * spec;

          float fogFactor = smoothstep(uFogNear, uFogFar, vFogDepth);
          waterCol = mix(waterCol, uFogColor, fogFactor);

          gl_FragColor = vec4(waterCol, uOpacity);
          #include <tonemapping_fragment>
          #include <colorspace_fragment>
        }
      `,
      transparent: !options.lowPower,
      depthWrite: Boolean(options.lowPower),
    }),
  );
  const oceanMesh = new THREE.Mesh(oceanGeo, oceanMat);
  oceanMesh.position.set(160, 0, 0);
  oceanMesh.renderOrder = 1;
  oceanGroup.add(oceanMesh);

  // === 2c. INSTANCED COASTAL SAILBOATS & GLIDING SEABIRDS (GPU parent transforms, zero per-frame uploads) ===
  const coastalDecorGroup = new THREE.Group();
  oceanGroup.add(coastalDecorGroup);

  const boatGroup = new THREE.Group();
  coastalDecorGroup.add(boatGroup);

  const hullGeo = track(new THREE.BoxGeometry(1.8, 0.75, 4.6));
  const sailGeo = track(new THREE.ConeGeometry(1.5, 4.8, 3));
  const hullMat = track(
    new THREE.MeshStandardMaterial({ color: 0xf8fafc, roughness: 0.55, metalness: 0.06, envMapIntensity: 0.5 }),
  );
  const sailMat = track(new THREE.MeshStandardMaterial({ color: 0xfff3d6, roughness: 0.65, side: THREE.DoubleSide }));
  const boatHullInst = new THREE.InstancedMesh(hullGeo, hullMat, SAILBOAT_SPECS.length);
  const boatSailInst = new THREE.InstancedMesh(sailGeo, sailMat, SAILBOAT_SPECS.length);
  boatHullInst.frustumCulled = false;
  boatSailInst.frustumCulled = false;
  boatGroup.add(boatHullInst, boatSailInst);

  for (let i = 0; i < SAILBOAT_SPECS.length; i++) {
    const b = SAILBOAT_SPECS[i];
    const roll = Math.sin(b.phase) * 0.05;

    _boatDummy.position.set(b.x, 0.32, b.z);
    _boatDummy.rotation.set(0, b.yaw, roll);
    _boatDummy.scale.setScalar(b.scale);
    _boatDummy.updateMatrix();
    boatHullInst.setMatrixAt(i, _boatDummy.matrix);

    _boatDummy.position.set(b.x, 3.05, b.z);
    _boatDummy.scale.set(b.scale * 0.42, b.scale, b.scale * 1.15);
    _boatDummy.updateMatrix();
    boatSailInst.setMatrixAt(i, _boatDummy.matrix);
  }
  boatHullInst.instanceMatrix.needsUpdate = true;
  boatSailInst.instanceMatrix.needsUpdate = true;

  const birdOrbitGroup = new THREE.Group();
  birdOrbitGroup.position.set(120, 0, -40);
  oceanGroup.add(birdOrbitGroup);

  const birdGeo = track(createSeabirdGeometry());
  const birdMat = track(
    new THREE.MeshBasicMaterial({ color: 0xf8fafc, side: THREE.DoubleSide, fog: true }),
  );
  const birdInst = new THREE.InstancedMesh(birdGeo, birdMat, SEABIRD_COUNT);
  birdInst.frustumCulled = false;
  birdOrbitGroup.add(birdInst);

  for (let i = 0; i < SEABIRD_COUNT; i++) {
    const orbitRadius = 115 + (i % 4) * 42;
    const angle = (i * Math.PI * 2) / SEABIRD_COUNT;
    const cx = Math.cos(angle) * orbitRadius;
    const cz = Math.sin(angle) * orbitRadius;
    const cy = 44 + (i % 3) * 11;

    _birdDummy.position.set(cx, cy, cz);
    _birdDummy.rotation.set(0, -angle, Math.sin(i) * 0.12);
    _birdDummy.scale.setScalar(1.35 + (i % 2) * 0.35);
    _birdDummy.updateMatrix();
    birdInst.setMatrixAt(i, _birdDummy.matrix);
  }
  birdInst.instanceMatrix.needsUpdate = true;

  // === 3. DISTANT LOW-POLY COASTAL ISLANDS FOR HORIZON DEPTH ===
  const islandPeakGeo = track(new THREE.ConeGeometry(1, 1, 7));
  const islandShoreGeo = track(new THREE.CylinderGeometry(1.12, 1.24, 0.16, 8));
  const islandFoliageMat = track(
    new THREE.MeshStandardMaterial({ color: 0x4f9c74, roughness: 0.85, metalness: 0.02 }),
  );
  const islandRockMat = track(
    new THREE.MeshStandardMaterial({ color: 0x768c89, roughness: 0.9, metalness: 0.03 }),
  );
  const islandSandMat = track(
    new THREE.MeshStandardMaterial({ color: 0xe6d4ae, roughness: 0.88, metalness: 0.0 }),
  );
  const islandSpecs: Array<{ x: number; z: number; radius: number; height: number; yaw: number }> = [
    { x: 440, z: -360, radius: 58, height: 42, yaw: 0.4 },
    { x: -340, z: -420, radius: 74, height: 56, yaw: 1.2 },
    { x: 520, z: 290, radius: 64, height: 48, yaw: 2.3 },
    { x: -410, z: 340, radius: 52, height: 34, yaw: 0.9 },
    { x: 90, z: -510, radius: 86, height: 64, yaw: 1.85 },
  ];
  const islandShoreInst = new THREE.InstancedMesh(islandShoreGeo, islandSandMat, islandSpecs.length);
  const islandFoliageInst = new THREE.InstancedMesh(islandPeakGeo, islandFoliageMat, islandSpecs.length);
  const islandRockInst = new THREE.InstancedMesh(islandPeakGeo, islandRockMat, islandSpecs.length);
  islandShoreInst.frustumCulled = false;
  islandFoliageInst.frustumCulled = false;
  islandRockInst.frustumCulled = false;

  islandSpecs.forEach((spec, idx) => {
    const cosY = Math.cos(spec.yaw);
    const sinY = Math.sin(spec.yaw);

    _boatDummy.position.set(spec.x, 0.25, spec.z);
    _boatDummy.rotation.set(0, spec.yaw, 0);
    _boatDummy.scale.set(spec.radius, spec.radius * 0.24, spec.radius * 0.84);
    _boatDummy.updateMatrix();
    islandShoreInst.setMatrixAt(idx, _boatDummy.matrix);

    _boatDummy.position.set(spec.x, spec.height * 0.5 - 0.35, spec.z);
    _boatDummy.scale.set(spec.radius * 0.82, spec.height, spec.radius * 0.72);
    _boatDummy.updateMatrix();
    islandFoliageInst.setMatrixAt(idx, _boatDummy.matrix);

    const lx = spec.radius * 0.36;
    const lz = -spec.radius * 0.14;
    _boatDummy.position.set(
      spec.x + lx * cosY + lz * sinY,
      spec.height * 0.3 - 0.35,
      spec.z - lx * sinY + lz * cosY,
    );
    _boatDummy.scale.set(spec.radius * 0.46, spec.height * 0.62, spec.radius * 0.44);
    _boatDummy.updateMatrix();
    islandRockInst.setMatrixAt(idx, _boatDummy.matrix);
  });
  islandShoreInst.instanceMatrix.needsUpdate = true;
  islandFoliageInst.instanceMatrix.needsUpdate = true;
  islandRockInst.instanceMatrix.needsUpdate = true;
  coastalDecorGroup.add(islandShoreInst, islandFoliageInst, islandRockInst);

  // === 4. POOLED EXPANDING WHITE OCEAN SPLASH RIPPLE RINGS (Y = 0.06) ===
  const rippleGeo = track(new THREE.RingGeometry(0.55, 1.05, 32));
  rippleGeo.rotateX(-Math.PI / 2);
  const oceanRipples: Array<{ mesh: THREE.Mesh; mat: THREE.MeshBasicMaterial; age: number; active: boolean }> = [];
  for (let i = 0; i < 10; i++) {
    const rMat = track(
      new THREE.MeshBasicMaterial({
        color: 0xffffff,
        transparent: true,
        opacity: 0,
        depthWrite: false,
        side: THREE.DoubleSide,
      }),
    );
    const rMesh = new THREE.Mesh(rippleGeo, rMat);
    rMesh.position.set(0, 0.06 + i * 0.004, 0);
    rMesh.visible = false;
    rMesh.renderOrder = 2;
    oceanGroup.add(rMesh);
    oceanRipples.push({ mesh: rMesh, mat: rMat, age: 0, active: false });
  }
  let rippleCursor = 0;

  // === 5. GRADIENT SUNNY SKY DOME & CLOUDS (follows focus XZ so Endless Demo Mode never leaves the sky!) ===
  const skyGroup = new THREE.Group();
  group.add(skyGroup);

  const skyGeo = track(new THREE.SphereGeometry(1150, 32, 20));
  const posAttr = skyGeo.attributes.position;
  const skyColorAttr = new THREE.BufferAttribute(new Float32Array(posAttr.count * 3), 3);
  skyGeo.setAttribute('color', skyColorAttr);

  const lowerSkyColor = new THREE.Color();
  const horizonColor = new THREE.Color();
  const midSkyColor = new THREE.Color();
  const zenithColor = new THREE.Color();
  const warmSandHorizon = new THREE.Color(0xf6eee2);
  const paleMist = new THREE.Color(0xeef6fc);
  const sunWarmTint = new THREE.Color(0xfff4d6);
  const sunDir = new THREE.Vector3(260, 440, -460).normalize();
  const vertDir = new THREE.Vector3();
  const tmpColor = new THREE.Color();
  const outFogColor = new THREE.Color();
  const outBgColor = new THREE.Color();
  const _hsl = { h: 0, s: 0, l: 0 };

  const paintSkyDome = (skyColorHex: string, mode: LightingMode = 'day') => {
    const preset = ENV_LIGHTING_PRESETS[mode];
    midSkyColor.set(skyColorHex);
    zenithColor.copy(midSkyColor);
    zenithColor.getHSL(_hsl);
    const zenithDrop = mode === 'night' ? 0.08 : 0.14;
    zenithColor.setHSL(_hsl.h, Math.min(1, _hsl.s * 1.06), Math.max(0.06, _hsl.l - zenithDrop));
    warmSandHorizon.setHex(preset.horizonBlendHex);
    paleMist.setHex(preset.fogBlendHex);
    horizonColor.copy(midSkyColor).lerp(warmSandHorizon, mode === 'sunset' ? 0.58 : 0.42);
    lowerSkyColor.copy(midSkyColor).lerp(paleMist, 0.52);

    const arr = skyColorAttr.array as Float32Array;
    for (let i = 0; i < posAttr.count; i++) {
      const vx = posAttr.getX(i);
      const vy = posAttr.getY(i);
      const vz = posAttr.getZ(i);
      if (vy < 0) {
        const belowT = Math.min(1, -vy / 450);
        tmpColor.lerpColors(horizonColor, lowerSkyColor, belowT);
      } else {
        const t = Math.max(0, Math.min(1, vy / 1150));
        if (t < 0.24) {
          tmpColor.lerpColors(horizonColor, midSkyColor, t / 0.24);
        } else {
          tmpColor.lerpColors(midSkyColor, zenithColor, (t - 0.24) / 0.76);
        }
        vertDir.set(vx, vy, vz).normalize();
        const sunAlign = Math.max(0, vertDir.dot(sunDir));
        if (sunAlign > 0.15 && mode !== 'night') {
          tmpColor.lerp(sunWarmTint, Math.pow(sunAlign, 2.4) * (mode === 'sunset' ? 0.36 : 0.24));
        }
      }
      arr[i * 3] = tmpColor.r;
      arr[i * 3 + 1] = tmpColor.g;
      arr[i * 3 + 2] = tmpColor.b;
    }
    skyColorAttr.needsUpdate = true;

    outFogColor.copy(midSkyColor).lerp(paleMist, preset.fogBlendAmt);
    outBgColor.copy(midSkyColor).lerp(paleMist, preset.fogBlendAmt * 0.65);
  };
  paintSkyDome('#9CD0F5', 'day');

  const skyMat = track(
    new THREE.MeshBasicMaterial({
      vertexColors: true,
      side: THREE.BackSide,
      fog: false,
    }),
  );
  const skyDome = new THREE.Mesh(skyGeo, skyMat);
  skyGroup.add(skyDome);

  // === 5b. LIGHTWEIGHT NIGHT STARFIELD DOME (~280 stars, zero texture) ===
  const starCount = 280;
  const starPositions = new Float32Array(starCount * 3);
  let starSeed = 1337;
  const nextStarRand = () => {
    starSeed = (starSeed * 1664525 + 1013904223) >>> 0;
    return starSeed / 4294967296;
  };
  for (let i = 0; i < starCount; i++) {
    const theta = nextStarRand() * Math.PI * 2;
    const elev = 0.14 + nextStarRand() * 0.84;
    const rHoriz = Math.sqrt(Math.max(0, 1 - elev * elev));
    const radius = 420;
    starPositions[i * 3] = Math.cos(theta) * rHoriz * radius;
    starPositions[i * 3 + 1] = elev * radius;
    starPositions[i * 3 + 2] = Math.sin(theta) * rHoriz * radius;
  }
  const starGeo = track(new THREE.BufferGeometry());
  starGeo.setAttribute('position', new THREE.BufferAttribute(starPositions, 3));
  const starMat = track(
    new THREE.PointsMaterial({
      color: 0xeef5ff,
      size: 2.2,
      sizeAttenuation: false,
      transparent: true,
      opacity: 0.88,
      depthWrite: false,
      fog: false,
    }),
  );
  const starField = new THREE.Points(starGeo, starMat);
  starField.visible = false;
  starField.frustumCulled = false;
  skyGroup.add(starField);

  // === 6. BRIGHT SUNLIGHT DISC + SOFT ADDITIVE HALO IN UPPER SKY ===
  const sunDiscMat = track(new THREE.MeshBasicMaterial({ color: 0xfffce8, fog: false }));
  const sunDisc = new THREE.Mesh(
    track(new THREE.SphereGeometry(26, 12, 8)),
    sunDiscMat,
  );
  sunDisc.position.set(260, 440, -460);
  skyGroup.add(sunDisc);

  const sunHaloTex = track(createSunHaloTexture());
  const sunHaloMat = track(
    new THREE.SpriteMaterial({
      map: sunHaloTex,
      color: 0xfff5d6,
      transparent: true,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      fog: false,
    }),
  );
  const sunHalo = new THREE.Sprite(sunHaloMat);
  sunHalo.position.copy(sunDisc.position);
  sunHalo.scale.set(220, 220, 1);
  skyGroup.add(sunHalo);

  // === 7. INSTANCED FLUFFY DAYLIGHT CLOUDS (single draw call, zero per-frame matrix uploads!) ===
  const cloudMat = track(
    new THREE.MeshLambertMaterial({
      color: 0xffffff,
      emissive: 0xeaf6ff,
      emissiveIntensity: 0.45,
      fog: true,
    }),
  );
  const puffGeo = track(new THREE.SphereGeometry(1, 14, 12));
  const totalPuffs = CLOUD_CLUSTERS.length * CLOUD_PUFFS.length;
  const cloudInstanced = new THREE.InstancedMesh(puffGeo, cloudMat, totalPuffs);
  cloudInstanced.frustumCulled = false;
  skyGroup.add(cloudInstanced);

  const updateCloudInstances = (elapsed: number) => {
    let instanceIdx = 0;
    for (let c = 0; c < CLOUD_CLUSTERS.length; c++) {
      const cluster = CLOUD_CLUSTERS[c];
      // Gentle wrap-around drift in [-420, 420]
      const rawX = cluster.x + elapsed * cluster.driftSpeed + 420;
      const wrappedX = ((rawX % 840) + 840) % 840 - 420;
      const cosYaw = Math.cos(cluster.yaw);
      const sinYaw = Math.sin(cluster.yaw);

      for (let p = 0; p < CLOUD_PUFFS.length; p++) {
        const [px, py, pz, pr] = CLOUD_PUFFS[p];
        const lx = px * cluster.scale;
        const ly = py * cluster.scale * 0.65;
        const lz = pz * cluster.scale;

        _puffOffset.set(lx * cosYaw + lz * sinYaw, ly, -lx * sinYaw + lz * cosYaw);
        _cloudDummy.position.set(
          wrappedX + _puffOffset.x,
          cluster.y + _puffOffset.y,
          cluster.z + _puffOffset.z,
        );
        _cloudDummy.rotation.set(0, cluster.yaw, 0);
        _cloudDummy.scale.set(
          pr * cluster.scale,
          pr * cluster.scale * 0.62,
          pr * cluster.scale * 0.78,
        );
        _cloudDummy.updateMatrix();
        cloudInstanced.setMatrixAt(instanceIdx++, _cloudDummy.matrix);
      }
    }
    cloudInstanced.instanceMatrix.needsUpdate = true;
  };
  updateCloudInstances(0);

  skyGroup.position.set(160, 0, 0);

  let isLowPower = Boolean(options.lowPower);
  const applyOceanPowerMode = (lowPower: boolean) => {
    isLowPower = lowPower;
    seabedMesh.visible = !lowPower;
    oceanUniforms.uLowPower.value = lowPower ? 1.0 : 0.0;
    oceanUniforms.uOpacity.value = lowPower ? 1.0 : 0.94;
    const prevTransparent = oceanMat.transparent;
    oceanMat.transparent = !lowPower;
    oceanMat.depthWrite = lowPower;
    if (prevTransparent !== oceanMat.transparent) {
      oceanMat.needsUpdate = true;
    }
  };
  applyOceanPowerMode(isLowPower);

  return {
    group,
    setOceanVisible: (visible: boolean) => {
      oceanGroup.visible = visible;
    },
    setCoastalDecorVisible: (visible: boolean) => {
      coastalDecorGroup.visible = visible;
    },
    setLowPowerMode: (lowPower: boolean) => {
      if (lowPower === isLowPower) return;
      applyOceanPowerMode(lowPower);
    },
    setPrewarmState: (active: boolean) => {
      const slot = oceanRipples[0];
      if (!slot || slot.active) return;
      if (active) {
        slot.mesh.position.set(0, -50, 0);
        slot.mat.opacity = 0.01;
        slot.mesh.visible = true;
      } else {
        slot.mesh.visible = false;
        slot.mat.opacity = 0;
      }
    },
    applyVisuals: (params: EnvironmentVisualParams) => {
      const mode: LightingMode = params.lightingMode ?? 'day';
      const preset = ENV_LIGHTING_PRESETS[mode];

      sunDisc.position.set(preset.sunDiscPos[0], preset.sunDiscPos[1], preset.sunDiscPos[2]);
      sunHalo.position.copy(sunDisc.position);
      sunHalo.scale.set(preset.sunHaloScale, preset.sunHaloScale, 1);
      sunDiscMat.color.setHex(preset.sunDiscColor);
      sunHaloMat.color.setHex(preset.sunHaloColor);
      sunDir.copy(sunDisc.position).normalize();

      cloudMat.color.setHex(preset.cloudColor);
      cloudMat.emissive.setHex(preset.cloudEmissive);
      cloudMat.emissiveIntensity = preset.cloudEmissiveIntensity;
      starField.visible = preset.showStars;

      paintSkyDome(params.skyColorHex, mode);
      oceanUniforms.uSunDir.value.copy(sunDir);
      oceanUniforms.uWaterTint.value.set(params.oceanColorHex);
      oceanUniforms.uSkyReflect.value.copy(outFogColor);
      oceanUniforms.uReflectStrength.value = params.reflectionStrength * preset.oceanSpecBoost;
      oceanUniforms.uFogColor.value.copy(outFogColor);
      seabedMat.color.set(params.oceanColorHex).multiplyScalar(mode === 'night' ? 0.55 : 0.82);
      return { fogColor: outFogColor, bgColor: outBgColor };
    },
    triggerOceanRipple: (worldX: number, worldZ: number) => {
      if (!oceanGroup.visible) return;
      const slot = oceanRipples[rippleCursor];
      rippleCursor = (rippleCursor + 1) % oceanRipples.length;
      slot.active = true;
      slot.age = 0;
      slot.mesh.position.set(worldX, 0.07, worldZ);
      slot.mesh.scale.setScalar(0.6);
      slot.mat.opacity = 0.9;
      slot.mesh.visible = true;
    },
    update: (dt: number, elapsed: number, focusX?: number, focusZ?: number) => {
      oceanUniforms.uTime.value = elapsed;
      if (focusX !== undefined && focusZ !== undefined) {
        skyGroup.position.set(focusX, 0, focusZ);
        if (oceanGroup.visible) {
          seabedMesh.position.set(focusX, -5.5, focusZ);
          oceanMesh.position.set(focusX, 0, focusZ);
          if (!coastalDecorGroup.visible) {
            birdOrbitGroup.position.x = focusX;
            birdOrbitGroup.position.z = focusZ;
          }
        }
      }

      if (oceanGroup.visible) {
        oceanMesh.position.y = Math.sin(elapsed * 1.1) * 0.04;
        if (coastalDecorGroup.visible) {
          boatGroup.position.y = Math.sin(elapsed * 1.3) * 0.12;
        }
        birdOrbitGroup.rotation.y = elapsed * 0.1;
        birdOrbitGroup.position.y = Math.sin(elapsed * 1.4) * 1.2;
      }

      cloudInstanced.rotation.y = elapsed * 0.0045;

      for (const ring of oceanRipples) {
        if (!ring.active) continue;
        ring.age += dt;
        const t = ring.age / 1.45;
        if (t >= 1) {
          ring.active = false;
          ring.mesh.visible = false;
        } else {
          ring.mesh.scale.setScalar(0.6 + t * 5.8);
          ring.mat.opacity = (1 - t) * 0.85;
        }
      }
    },
    dispose: () => {
      cloudInstanced.dispose();
      boatHullInst.dispose();
      boatSailInst.dispose();
      birdInst.dispose();
      islandShoreInst.dispose();
      islandFoliageInst.dispose();
      islandRockInst.dispose();
      for (const d of disposables) d.dispose();
    },
  };
}
