import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { POSE_STRIDE } from '../../physics';
import type { CarCustomization, ChassisId, LightingMode, RacerState } from '../../types';
import {
  createCarLiveryAtlas,
  createCarLiveryTexture,
  createContactShadowTexture,
} from '../textures';
import {
  attachStandaloneLightbar,
  buildEmergencyChassisGeometry,
  type ChassisGeometrySet,
  createLightbarRig,
  isEmergencyChassis,
  updateLightbarFlashing,
} from './emergencyParts';

export interface CarVisualParams {
  metalness: number;
  roughness: number;
  clearcoat: number;
  reflectionStrength: number;
  lightingMode?: LightingMode;
  emergencyLightsEnabled?: boolean;
  allowDynamicLights?: boolean;
}

export interface CarMeshHandle {
  group: THREE.Group;
  bodyPivot: THREE.Group;
  wheels: THREE.Object3D[];
  shadowMesh: THREE.Mesh;
  exhaustFlames: THREE.Mesh[];
  taillightMat: THREE.MeshStandardMaterial;
  suspensionOffset: number;
  applyVisuals: (params: CarVisualParams) => void;
  dispose: () => void;
}

export interface CarMeshBuildOptions {
  usePhysicalPaint?: boolean;
  liverySize?: number;
  lowDetail?: boolean;
}

export interface CarPackRendererOptions {
  usePhysicalPaint?: boolean;
  liverySize?: number;
  lowDetail?: boolean;
  lodDistance?: number;
}

export interface CarPackRendererHandle {
  update: (
    racers: RacerState[],
    cameraPos: THREE.Vector3,
    dt: number,
    elapsedVisual: number,
    prevPoses?: Float32Array | null,
    interpAlpha?: number,
  ) => void;
  setContactShadowMode: (shadowsEnabled: boolean) => void;
  setPrewarmState: (active: boolean) => void;
  applyVisuals: (params: CarVisualParams) => void;
  dispose: () => void;
}

interface SharedCarAssets {
  chromeMat: THREE.MeshStandardMaterial;
  darkTrimMat: THREE.MeshStandardMaterial;
  headlightMat: THREE.MeshStandardMaterial;
  tireMat: THREE.MeshStandardMaterial;
  redlineMat: THREE.MeshStandardMaterial;
  flameMat: THREE.MeshBasicMaterial;
  flameCoreMat: THREE.MeshBasicMaterial;
  wheelBlurMat: THREE.MeshBasicMaterial;
  shadowMat: THREE.MeshBasicMaterial;
  shadowGeo: THREE.PlaneGeometry;
  taillightGeo: THREE.BoxGeometry;
  outerFlameGeo: THREE.BufferGeometry;
  coreFlameGeo: THREE.BufferGeometry;
}

interface AxleGeometrySet {
  tireGeo: THREE.BufferGeometry;
  rimGeo: THREE.BufferGeometry;
  spokeGeo: THREE.BufferGeometry;
  redlineGeo: THREE.BufferGeometry;
  wheelBlurGeo: THREE.BufferGeometry;
}

let sharedCarAssets: SharedCarAssets | null = null;
const chassisGeoCache = new Map<string, ChassisGeometrySet>();
const axleGeoCache = new Map<string, AxleGeometrySet>();

const _m4 = new THREE.Matrix4();
const _pos = new THREE.Vector3();
const _quat = new THREE.Quaternion();
const _euler = new THREE.Euler();
const _scale = new THREE.Vector3();

const _zeroMat = new THREE.Matrix4().makeScale(0, 0, 0);
const _vRight = new THREE.Vector3();
const _vUp = new THREE.Vector3();
const _vFwd = new THREE.Vector3();
const _matBasis = new THREE.Matrix4();
const _quatBase = new THREE.Quaternion();
const _quatPrev = new THREE.Quaternion();
const _quatCurr = new THREE.Quaternion();
const _quatLocal = new THREE.Quaternion();
const _eulerLocal = new THREE.Euler();
const _carMat = new THREE.Matrix4();
const _bodyLocalMat = new THREE.Matrix4();
const _bodyWorldMat = new THREE.Matrix4();
const _subLocalMat = new THREE.Matrix4();
const _subWorldMat = new THREE.Matrix4();
const _tmpColor = new THREE.Color();
const _normalTailColor = new THREE.Color(1.15, 0.14, 0.18);
const _brakeTailColor = new THREE.Color(2.35, 0.28, 0.34);
const _nightTailColor = new THREE.Color(1.95, 0.22, 0.28);
const _nightBrakeTailColor = new THREE.Color(3.2, 0.38, 0.45);

function composeTransform(
  px: number,
  py: number,
  pz: number,
  rx = 0,
  ry = 0,
  rz = 0,
  sx = 1,
  sy = 1,
  sz = 1,
): THREE.Matrix4 {
  _pos.set(px, py, pz);
  _euler.set(rx, ry, rz);
  _quat.setFromEuler(_euler);
  _scale.set(sx, sy, sz);
  return _m4.compose(_pos, _quat, _scale);
}

function prepareForMerge(
  geo: THREE.BufferGeometry,
  matrix?: THREE.Matrix4,
): THREE.BufferGeometry {
  const g = geo.index ? geo.toNonIndexed() : geo.clone();
  if (matrix) {
    g.applyMatrix4(matrix);
  }
  if (!g.attributes.normal) {
    g.computeVertexNormals();
  }
  if (!g.attributes.uv) {
    const count = g.attributes.position.count;
    g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(count * 2), 2));
  }
  for (const key of Object.keys(g.attributes)) {
    if (key !== 'position' && key !== 'normal' && key !== 'uv') {
      g.deleteAttribute(key);
    }
  }
  return g;
}

function mergePartList(parts: THREE.BufferGeometry[]): THREE.BufferGeometry {
  const merged = mergeGeometries(parts, false);
  for (const p of parts) p.dispose();
  if (!merged) {
    throw new Error('Failed to merge car geometries');
  }
  return merged;
}

function applyTopDownCarUvs(geo: THREE.BufferGeometry): void {
  const posAttr = geo.attributes.position;
  const uvArr = new Float32Array(posAttr.count * 2);
  for (let i = 0; i < posAttr.count; i++) {
    const px = posAttr.getX(i);
    const pz = posAttr.getZ(i);
    uvArr[i * 2] = Math.max(0, Math.min(1, (px + 0.35) / 0.7));
    // +Z is the front nose of the car; map +Z -> v=1 (canvas y=0) so flames originate at the nose and lick rearward
    uvArr[i * 2 + 1] = Math.max(0, Math.min(1, (pz + 0.7) / 1.4));
  }
  geo.setAttribute('uv', new THREE.BufferAttribute(uvArr, 2));
}

function createWheelBlurTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 64;
  canvas.height = 64;
  const ctx = canvas.getContext('2d')!;
  ctx.clearRect(0, 0, 64, 64);

  const cx = 32;
  const cy = 32;
  // Soft metallic radial spoke streaks + outer rim gleam
  const grad = ctx.createRadialGradient(cx, cy, 4, cx, cy, 30);
  grad.addColorStop(0, 'rgba(226, 232, 240, 0.08)');
  grad.addColorStop(0.35, 'rgba(241, 245, 249, 0.55)');
  grad.addColorStop(0.76, 'rgba(226, 232, 240, 0.42)');
  grad.addColorStop(0.94, 'rgba(255, 255, 255, 0.65)');
  grad.addColorStop(1, 'rgba(255, 255, 255, 0)');
  ctx.fillStyle = grad;
  ctx.beginPath();
  ctx.arc(cx, cy, 30, 0, Math.PI * 2);
  ctx.fill();

  for (let i = 0; i < 6; i++) {
    const a = (i / 6) * Math.PI * 2;
    ctx.strokeStyle = i % 2 === 0 ? 'rgba(15, 23, 42, 0.28)' : 'rgba(255, 255, 255, 0.35)';
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.arc(cx, cy, 18, a, a + 0.48);
    ctx.stroke();
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function getSharedCarMaterials(): SharedCarAssets {
  if (sharedCarAssets) return sharedCarAssets;

  const shadowGeo = new THREE.PlaneGeometry(0.95, 1.65);
  shadowGeo.rotateX(-Math.PI / 2);

  const taillightGeo = new THREE.BoxGeometry(0.48, 0.045, 0.04);

  const flameConeGeo = new THREE.ConeGeometry(0.06, 0.38, 8);
  flameConeGeo.rotateX(-Math.PI / 2);
  flameConeGeo.translate(0, 0, -0.19);
  const flameCoreConeGeo = new THREE.ConeGeometry(0.032, 0.24, 8);
  flameCoreConeGeo.rotateX(-Math.PI / 2);
  flameCoreConeGeo.translate(0, 0, -0.12);

  const outerFlameGeo = mergePartList([
    prepareForMerge(flameConeGeo, composeTransform(-0.14, 0, 0)),
    prepareForMerge(flameConeGeo, composeTransform(0.14, 0, 0)),
  ]);
  const coreFlameGeo = mergePartList([
    prepareForMerge(flameCoreConeGeo, composeTransform(-0.14, 0, 0)),
    prepareForMerge(flameCoreConeGeo, composeTransform(0.14, 0, 0)),
  ]);
  flameConeGeo.dispose();
  flameCoreConeGeo.dispose();

  sharedCarAssets = {
    chromeMat: new THREE.MeshStandardMaterial({
      color: 0xe2e8f0,
      metalness: 0.88,
      roughness: 0.28,
      envMapIntensity: 0.85,
    }),
    darkTrimMat: new THREE.MeshStandardMaterial({
      color: 0x181c24,
      metalness: 0.25,
      roughness: 0.65,
    }),
    headlightMat: new THREE.MeshStandardMaterial({
      color: 0xffffff,
      emissive: 0xfff8dc,
      emissiveIntensity: 1.2,
      roughness: 0.25,
    }),
    tireMat: new THREE.MeshStandardMaterial({
      color: 0x161920,
      roughness: 0.86,
      metalness: 0.06,
    }),
    redlineMat: new THREE.MeshStandardMaterial({
      color: 0xe11d48,
      roughness: 0.3,
      metalness: 0.2,
    }),
    flameMat: new THREE.MeshBasicMaterial({
      color: 0x38bdf8,
      transparent: true,
      opacity: 0.86,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
    flameCoreMat: new THREE.MeshBasicMaterial({
      color: 0xfffbeb,
      transparent: true,
      opacity: 0.95,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
    wheelBlurMat: new THREE.MeshBasicMaterial({
      map: createWheelBlurTexture(),
      transparent: true,
      opacity: 0.72,
      depthWrite: false,
      side: THREE.DoubleSide,
    }),
    shadowMat: new THREE.MeshBasicMaterial({
      map: createContactShadowTexture(),
      transparent: true,
      opacity: 0.6,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      polygonOffsetUnits: -2,
    }),
    shadowGeo,
    taillightGeo,
    outerFlameGeo,
    coreFlameGeo,
  };
  return sharedCarAssets;
}

function getAxleGeometrySet(lowDetail: boolean): AxleGeometrySet {
  const key = lowDetail ? 'low' : 'high';
  const cached = axleGeoCache.get(key);
  if (cached) return cached;

  const tireSegs = lowDetail ? 12 : 18;
  const rimSegs = lowDetail ? 10 : 14;
  const redSegs = lowDetail ? 12 : 20;

  const singleTire = new THREE.CylinderGeometry(0.165, 0.165, 0.125, tireSegs);
  singleTire.rotateZ(Math.PI / 2);
  const singleRim = new THREE.CylinderGeometry(0.11, 0.11, 0.132, rimSegs);
  singleRim.rotateZ(Math.PI / 2);
  const singleSpoke = new THREE.BoxGeometry(0.138, 0.18, 0.026);
  const singleRedRing = new THREE.TorusGeometry(0.13, 0.012, 6, redSegs);
  singleRedRing.rotateY(Math.PI / 2);
  const singleBlurDisc = new THREE.CircleGeometry(0.122, lowDetail ? 10 : 16);
  singleBlurDisc.rotateY(Math.PI / 2);

  const halfTrackX = 0.31;
  const tireParts: THREE.BufferGeometry[] = [];
  const rimParts: THREE.BufferGeometry[] = [];
  const spokeParts: THREE.BufferGeometry[] = [];
  const redParts: THREE.BufferGeometry[] = [];
  const blurParts: THREE.BufferGeometry[] = [];

  for (const side of [-1, 1]) {
    const wx = side * halfTrackX;
    tireParts.push(prepareForMerge(singleTire, composeTransform(wx, 0, 0)));
    rimParts.push(prepareForMerge(singleRim, composeTransform(wx, 0, 0)));
    spokeParts.push(prepareForMerge(singleSpoke, composeTransform(wx, 0, 0)));
    spokeParts.push(prepareForMerge(singleSpoke, composeTransform(wx, 0, 0, Math.PI / 2, 0, 0)));
    redParts.push(prepareForMerge(singleRedRing, composeTransform(wx + side * 0.064, 0, 0)));
    blurParts.push(prepareForMerge(singleBlurDisc, composeTransform(wx + side * 0.072, 0, 0)));
  }

  singleTire.dispose();
  singleRim.dispose();
  singleSpoke.dispose();
  singleRedRing.dispose();
  singleBlurDisc.dispose();

  const built: AxleGeometrySet = {
    tireGeo: mergePartList(tireParts),
    rimGeo: mergePartList(rimParts),
    spokeGeo: mergePartList(spokeParts),
    redlineGeo: mergePartList(redParts),
    wheelBlurGeo: mergePartList(blurParts),
  };
  axleGeoCache.set(key, built);
  return built;
}

function getChassisGeometrySet(chassis: ChassisId, lowDetail: boolean): ChassisGeometrySet {
  const key = `${chassis}:${lowDetail ? 'low' : 'high'}`;
  const cached = chassisGeoCache.get(key);
  if (cached) return cached;

  if (isEmergencyChassis(chassis)) {
    const built = buildEmergencyChassisGeometry(chassis, lowDetail);
    chassisGeoCache.set(key, built);
    return built;
  }

  const tempGeos: THREE.BufferGeometry[] = [];
  const regTemp = <T extends THREE.BufferGeometry>(g: T): T => {
    tempGeos.push(g);
    return g;
  };

  const paintParts: THREE.BufferGeometry[] = [];
  const glassParts: THREE.BufferGeometry[] = [];
  const darkTrimParts: THREE.BufferGeometry[] = [];
  const chromeParts: THREE.BufferGeometry[] = [];
  const accentParts: THREE.BufferGeometry[] = [];
  const headlightParts: THREE.BufferGeometry[] = [];

  const detailPaintParts: THREE.BufferGeometry[] = [];
  const detailDarkParts: THREE.BufferGeometry[] = [];
  const detailChromeParts: THREE.BufferGeometry[] = [];

  // Chrome die-cast baseplate chassis, front splitter & rear diffuser
  chromeParts.push(
    prepareForMerge(regTemp(new THREE.BoxGeometry(0.58, 0.075, 1.32)), composeTransform(0, 0.125, 0)),
  );
  darkTrimParts.push(
    prepareForMerge(regTemp(new THREE.BoxGeometry(0.62, 0.035, 0.16)), composeTransform(0, 0.095, 0.62)),
  );
  darkTrimParts.push(
    prepareForMerge(regTemp(new THREE.BoxGeometry(0.56, 0.06, 0.14)), composeTransform(0, 0.11, -0.62)),
  );

  // Sculpted Bezier-curved HotWheels lower body (smooth aerodynamic nose, waist, and rear haunches)
  const bodyShape = new THREE.Shape();
  if (chassis === 'apex-proto') {
    bodyShape.moveTo(-0.65, 0.12);
    bodyShape.lineTo(0.66, 0.12);
    bodyShape.quadraticCurveTo(0.71, 0.15, 0.67, 0.2);
    bodyShape.bezierCurveTo(0.58, 0.25, 0.38, 0.28, 0.2, 0.3);
    bodyShape.quadraticCurveTo(-0.08, 0.32, -0.36, 0.315);
    bodyShape.quadraticCurveTo(-0.56, 0.31, -0.65, 0.27);
    bodyShape.quadraticCurveTo(-0.69, 0.21, -0.65, 0.12);
  } else if (chassis === 'twin-mill') {
    bodyShape.moveTo(-0.65, 0.13);
    bodyShape.lineTo(0.66, 0.13);
    bodyShape.quadraticCurveTo(0.71, 0.18, 0.66, 0.245);
    bodyShape.bezierCurveTo(0.56, 0.295, 0.34, 0.305, 0.08, 0.3);
    bodyShape.quadraticCurveTo(-0.18, 0.295, -0.44, 0.305);
    bodyShape.quadraticCurveTo(-0.61, 0.3, -0.66, 0.255);
    bodyShape.quadraticCurveTo(-0.69, 0.19, -0.65, 0.13);
  } else {
    bodyShape.moveTo(-0.63, 0.13);
    bodyShape.lineTo(0.64, 0.13);
    bodyShape.quadraticCurveTo(0.69, 0.18, 0.64, 0.265);
    bodyShape.bezierCurveTo(0.54, 0.31, 0.34, 0.32, 0.12, 0.32);
    bodyShape.quadraticCurveTo(-0.16, 0.335, -0.46, 0.33);
    bodyShape.quadraticCurveTo(-0.61, 0.31, -0.64, 0.265);
    bodyShape.quadraticCurveTo(-0.67, 0.2, -0.63, 0.13);
  }

  const bodyWidth = chassis === 'baja-gt' ? 0.58 : 0.54;
  const extrudeGeo = regTemp(
    new THREE.ExtrudeGeometry(bodyShape, {
      depth: bodyWidth,
      curveSegments: lowDetail ? 4 : 10,
      bevelEnabled: true,
      bevelThickness: 0.036,
      bevelSize: 0.026,
      bevelSegments: lowDetail ? 1 : 4,
    }),
  );
  extrudeGeo.rotateY(-Math.PI / 2);
  extrudeGeo.translate(bodyWidth * 0.5, 0, 0);
  extrudeGeo.computeVertexNormals();
  paintParts.push(prepareForMerge(extrudeGeo));

  // Sculpted arched wheel-flare fenders (smooth extruded profile replacing boxy slabs)
  const fenderShape = new THREE.Shape();
  fenderShape.moveTo(-0.18, -0.065);
  fenderShape.quadraticCurveTo(-0.17, 0.04, -0.09, 0.075);
  fenderShape.quadraticCurveTo(0, 0.098, 0.09, 0.075);
  fenderShape.quadraticCurveTo(0.17, 0.04, 0.18, -0.065);
  fenderShape.lineTo(0.13, -0.065);
  fenderShape.quadraticCurveTo(0.1, 0.025, 0, 0.035);
  fenderShape.quadraticCurveTo(-0.1, 0.025, -0.13, -0.065);
  fenderShape.closePath();

  const fenderGeo = regTemp(
    new THREE.ExtrudeGeometry(fenderShape, {
      depth: 0.085,
      curveSegments: lowDetail ? 4 : 8,
      bevelEnabled: true,
      bevelThickness: 0.016,
      bevelSize: 0.012,
      bevelSegments: lowDetail ? 1 : 3,
    }),
  );
  fenderGeo.rotateY(-Math.PI / 2);
  fenderGeo.translate(0.0425, 0, 0);
  fenderGeo.computeVertexNormals();

  const fenderPositions: Array<[number, number, number, number]> = [
    [-0.275, 0.225, 0.41, 1.0],
    [0.275, 0.225, 0.41, 1.0],
    [-0.285, 0.24, -0.4, 1.08],
    [0.285, 0.24, -0.4, 1.08],
  ];
  for (const [fx, fy, fz, fScale] of fenderPositions) {
    paintParts.push(prepareForMerge(fenderGeo, composeTransform(fx, fy, fz, 0, 0, 0, 1, fScale, fScale)));
  }

  // Prominent curved greenhouse cabin + domed roof cap + pillars
  const cabinSpec =
    chassis === 'apex-proto'
      ? {
          cabinW: 0.4,
          roofY: 0.495,
          roofZ: -0.1,
          roofLen: 0.34,
          aZ: 0.2,
          aRotX: 0.65,
          cZ: -0.41,
          cRotX: -0.68,
          bZ: -0.1,
          frontBase: [0.35, 0.27] as [number, number],
          frontCtrl: [0.22, 0.43] as [number, number],
          roofFront: [0.06, 0.485] as [number, number],
          roofMidCtrl: [-0.1, 0.515] as [number, number],
          roofRear: [-0.26, 0.475] as [number, number],
          rearCtrl: [-0.43, 0.42] as [number, number],
          rearBase: [-0.57, 0.28] as [number, number],
        }
      : chassis === 'twin-mill'
        ? {
            cabinW: 0.42,
            roofY: 0.505,
            roofZ: -0.26,
            roofLen: 0.26,
            aZ: -0.04,
            aRotX: 0.74,
            cZ: -0.49,
            cRotX: -0.74,
            bZ: -0.26,
            frontBase: [0.07, 0.27] as [number, number],
            frontCtrl: [-0.03, 0.43] as [number, number],
            roofFront: [-0.14, 0.495] as [number, number],
            roofMidCtrl: [-0.26, 0.52] as [number, number],
            roofRear: [-0.38, 0.475] as [number, number],
            rearCtrl: [-0.51, 0.41] as [number, number],
            rearBase: [-0.61, 0.27] as [number, number],
          }
        : {
            cabinW: 0.46,
            roofY: 0.535,
            roofZ: -0.08,
            roofLen: 0.42,
            aZ: 0.23,
            aRotX: 0.72,
            cZ: -0.41,
            cRotX: -0.78,
            bZ: -0.08,
            frontBase: [0.35, 0.29] as [number, number],
            frontCtrl: [0.24, 0.46] as [number, number],
            roofFront: [0.12, 0.525] as [number, number],
            roofMidCtrl: [-0.08, 0.55] as [number, number],
            roofRear: [-0.28, 0.525] as [number, number],
            rearCtrl: [-0.43, 0.46] as [number, number],
            rearBase: [-0.55, 0.31] as [number, number],
          };

  const cabinShape = new THREE.Shape();
  cabinShape.moveTo(cabinSpec.frontBase[0], cabinSpec.frontBase[1]);
  cabinShape.quadraticCurveTo(
    cabinSpec.frontCtrl[0],
    cabinSpec.frontCtrl[1],
    cabinSpec.roofFront[0],
    cabinSpec.roofFront[1],
  );
  cabinShape.quadraticCurveTo(
    cabinSpec.roofMidCtrl[0],
    cabinSpec.roofMidCtrl[1],
    cabinSpec.roofRear[0],
    cabinSpec.roofRear[1],
  );
  cabinShape.quadraticCurveTo(
    cabinSpec.rearCtrl[0],
    cabinSpec.rearCtrl[1],
    cabinSpec.rearBase[0],
    cabinSpec.rearBase[1],
  );
  cabinShape.closePath();

  const cabinGeo = regTemp(
    new THREE.ExtrudeGeometry(cabinShape, {
      depth: cabinSpec.cabinW,
      curveSegments: lowDetail ? 4 : 8,
      bevelEnabled: true,
      bevelThickness: 0.03,
      bevelSize: 0.022,
      bevelSegments: lowDetail ? 1 : 3,
    }),
  );
  cabinGeo.rotateY(-Math.PI / 2);
  cabinGeo.translate(cabinSpec.cabinW * 0.5, 0, 0);
  cabinGeo.computeVertexNormals();
  glassParts.push(prepareForMerge(cabinGeo));

  // Contoured curved roof cap dome
  const roofShape = new THREE.Shape();
  const halfRL = cabinSpec.roofLen * 0.52;
  roofShape.moveTo(-halfRL, -0.008);
  roofShape.quadraticCurveTo(0, 0.026, halfRL, -0.008);
  roofShape.lineTo(halfRL - 0.02, -0.022);
  roofShape.quadraticCurveTo(0, 0.002, -halfRL + 0.02, -0.022);
  roofShape.closePath();

  const roofCapGeo = regTemp(
    new THREE.ExtrudeGeometry(roofShape, {
      depth: cabinSpec.cabinW + 0.018,
      curveSegments: lowDetail ? 3 : 6,
      bevelEnabled: true,
      bevelThickness: 0.012,
      bevelSize: 0.01,
      bevelSegments: lowDetail ? 1 : 2,
    }),
  );
  roofCapGeo.rotateY(-Math.PI / 2);
  roofCapGeo.translate((cabinSpec.cabinW + 0.018) * 0.5, 0, 0);
  roofCapGeo.computeVertexNormals();
  paintParts.push(prepareForMerge(roofCapGeo, composeTransform(0, cabinSpec.roofY + 0.008, cabinSpec.roofZ)));

  const pillarGeo = regTemp(new THREE.BoxGeometry(0.026, 0.23, 0.028));
  const bPillarGeo = regTemp(new THREE.BoxGeometry(0.024, 0.18, 0.026));
  const pillarSideX = cabinSpec.cabinW * 0.5 + 0.015;
  for (const side of [-1, 1]) {
    paintParts.push(
      prepareForMerge(pillarGeo, composeTransform(side * pillarSideX, 0.385, cabinSpec.aZ, cabinSpec.aRotX)),
    );
    paintParts.push(
      prepareForMerge(pillarGeo, composeTransform(side * pillarSideX, 0.385, cabinSpec.cZ, cabinSpec.cRotX)),
    );
    darkTrimParts.push(
      prepareForMerge(bPillarGeo, composeTransform(side * (pillarSideX + 0.004), 0.39, cabinSpec.bZ)),
    );
  }

  // Optional sunroof parts (instanced only for cars with hasSunroof === true)
  const bezelGeo = regTemp(
    new THREE.BoxGeometry(cabinSpec.cabinW * 0.7, 0.016, cabinSpec.roofLen * 0.68),
  );
  const sunroofGeo = regTemp(
    new THREE.BoxGeometry(cabinSpec.cabinW * 0.58, 0.02, cabinSpec.roofLen * 0.56),
  );
  const sunroofBezel = prepareForMerge(bezelGeo, composeTransform(0, cabinSpec.roofY + 0.013, cabinSpec.roofZ));
  const sunroofGlass = prepareForMerge(sunroofGeo, composeTransform(0, cabinSpec.roofY + 0.017, cabinSpec.roofZ));

  // Micro-detail layer (door shut-line seams, chrome handles, wing mirrors — culled >35m and on tv-low)
  const doorVSeamGeo = regTemp(new THREE.BoxGeometry(0.014, 0.135, 0.016));
  const doorHSeamGeo = regTemp(new THREE.BoxGeometry(0.014, 0.014, 0.44));
  const handleGeo = regTemp(new THREE.BoxGeometry(0.024, 0.018, 0.068));
  const mirrorStemGeo = regTemp(new THREE.BoxGeometry(0.045, 0.022, 0.024));
  const mirrorPodGeo = regTemp(new THREE.BoxGeometry(0.055, 0.036, 0.045));

  const doorSideX = bodyWidth * 0.5 + 0.033;
  const doorCenterZ = chassis === 'twin-mill' ? -0.14 : -0.02;
  for (const side of [-1, 1]) {
    detailDarkParts.push(
      prepareForMerge(doorVSeamGeo, composeTransform(side * doorSideX, 0.21, doorCenterZ + 0.21)),
    );
    detailDarkParts.push(
      prepareForMerge(doorVSeamGeo, composeTransform(side * doorSideX, 0.21, doorCenterZ - 0.22)),
    );
    detailDarkParts.push(
      prepareForMerge(doorHSeamGeo, composeTransform(side * doorSideX, 0.145, doorCenterZ - 0.005)),
    );
    detailChromeParts.push(
      prepareForMerge(handleGeo, composeTransform(side * (doorSideX + 0.006), 0.255, doorCenterZ - 0.11)),
    );
    detailDarkParts.push(
      prepareForMerge(mirrorStemGeo, composeTransform(side * (doorSideX + 0.018), 0.295, doorCenterZ + 0.19)),
    );
    detailPaintParts.push(
      prepareForMerge(mirrorPodGeo, composeTransform(side * (doorSideX + 0.042), 0.305, doorCenterZ + 0.18)),
    );
  }

  // Signature Chassis Hardware
  if (chassis === 'twin-mill') {
    const blowerGeo = regTemp(new THREE.BoxGeometry(0.13, 0.13, 0.32));
    const scoopGeo = regTemp(new THREE.CylinderGeometry(0.04, 0.05, 0.1, lowDetail ? 8 : 12));
    scoopGeo.rotateX(Math.PI / 2);
    for (const side of [-1, 1]) {
      chromeParts.push(prepareForMerge(blowerGeo, composeTransform(side * 0.145, 0.33, 0.34)));
      accentParts.push(prepareForMerge(scoopGeo, composeTransform(side * 0.145, 0.38, 0.46)));
    }
  } else if (chassis === 'apex-proto') {
    const finGeo = regTemp(new THREE.BoxGeometry(0.03, 0.13, 0.26));
    const wingGeo = regTemp(new THREE.BoxGeometry(0.62, 0.032, 0.15));
    const strutGeo = regTemp(new THREE.BoxGeometry(0.03, 0.14, 0.08));
    accentParts.push(prepareForMerge(finGeo, composeTransform(0, 0.42, -0.44)));
    darkTrimParts.push(prepareForMerge(wingGeo, composeTransform(0, 0.41, -0.6, 0.12)));
    for (const side of [-1, 1]) {
      chromeParts.push(prepareForMerge(strutGeo, composeTransform(side * 0.24, 0.33, -0.58)));
    }
  } else {
    const wingGeo = regTemp(new THREE.BoxGeometry(0.66, 0.038, 0.17));
    const endplateGeo = regTemp(new THREE.BoxGeometry(0.028, 0.13, 0.19));
    const strutGeo = regTemp(new THREE.BoxGeometry(0.035, 0.18, 0.07));
    const scoopGeo = regTemp(new THREE.BoxGeometry(0.16, 0.052, 0.13));

    accentParts.push(prepareForMerge(wingGeo, composeTransform(0, 0.53, -0.58, 0.14)));
    darkTrimParts.push(prepareForMerge(scoopGeo, composeTransform(0, 0.562, -0.24)));
    for (const side of [-1, 1]) {
      darkTrimParts.push(prepareForMerge(strutGeo, composeTransform(side * 0.22, 0.42, -0.56)));
      paintParts.push(prepareForMerge(endplateGeo, composeTransform(side * 0.33, 0.52, -0.58)));
    }
  }

  // Headlights and twin chrome exhaust tips
  const hlGeo = regTemp(new THREE.BoxGeometry(0.14, 0.05, 0.04));
  const exhaustGeo = regTemp(new THREE.CylinderGeometry(0.032, 0.032, 0.12, lowDetail ? 7 : 10));
  exhaustGeo.rotateX(Math.PI / 2);
  for (const side of [-1, 1]) {
    headlightParts.push(prepareForMerge(hlGeo, composeTransform(side * 0.2, 0.2, 0.66)));
    chromeParts.push(prepareForMerge(exhaustGeo, composeTransform(side * 0.14, 0.11, -0.68)));
  }

  const paintMain = mergePartList(paintParts);
  applyTopDownCarUvs(paintMain);

  const detailPaint = mergePartList(detailPaintParts);
  applyTopDownCarUvs(detailPaint);

  const built: ChassisGeometrySet = {
    paintMain,
    glassMain: mergePartList(glassParts),
    darkTrimMain: mergePartList(darkTrimParts),
    chromeMain: mergePartList(chromeParts),
    headlightMain: mergePartList(headlightParts),
    accentMain: accentParts.length > 0 ? mergePartList(accentParts) : null,
    detailPaint,
    detailDarkTrim: mergePartList(detailDarkParts),
    detailChrome: mergePartList(detailChromeParts),
    sunroofGlass,
    sunroofBezel,
  };

  for (const tg of tempGeos) tg.dispose();
  chassisGeoCache.set(key, built);
  return built;
}

function getRimHex(wheels: CarCustomization['wheels']): number {
  if (wheels === 'gold-mesh') return 0xf4b942;
  if (wheels === 'aero-disc') return 0x38bdf8;
  return 0xe2e8f0;
}

function createInstancedAtlasPaintMaterial(
  atlasTex: THREE.Texture,
  usePhysicalPaint: boolean,
): THREE.MeshStandardMaterial {
  const mat = usePhysicalPaint
    ? new THREE.MeshPhysicalMaterial({
        color: 0xffffff,
        map: atlasTex,
        metalness: 0.22,
        roughness: 0.38,
        clearcoat: 0.22,
        clearcoatRoughness: 0.32,
        envMapIntensity: 0.85,
      })
    : new THREE.MeshStandardMaterial({
        color: 0xffffff,
        map: atlasTex,
        metalness: 0.22,
        roughness: 0.4,
        envMapIntensity: 0.8,
      });

  mat.customProgramCacheKey = () => (usePhysicalPaint ? 'car-atlas-phys-v2' : 'car-atlas-std-v2');
  mat.onBeforeCompile = (shader) => {
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', '#include <common>\nattribute vec4 instanceLiveryRect;')
      .replace(
        '#include <uv_vertex>',
        `#include <uv_vertex>
        #ifdef USE_MAP
          vMapUv = instanceLiveryRect.xy + clamp( vMapUv, 0.0, 1.0 ) * instanceLiveryRect.zw;
        #endif`,
      );
  };
  return mat;
}

/**
 * Builds a single standalone 1:64 die-cast car mesh (used by the Garage Pedestal).
 * Shares cached chassis/axle BufferGeometries with the batched pack renderer.
 */
export function buildDieCastCarMesh(
  custom: CarCustomization,
  maxAniso: number,
  options: CarMeshBuildOptions = {},
): CarMeshHandle {
  const usePhysicalPaint = options.usePhysicalPaint ?? true;
  const liverySize = options.liverySize ?? 512;
  const lowDetail = options.lowDetail ?? false;

  const disposables: Array<{ dispose: () => void }> = [];
  const shared = getSharedCarMaterials();
  const chassisGeos = getChassisGeometrySet(custom.chassis, lowDetail);
  const axleGeos = getAxleGeometrySet(lowDetail);

  const root = new THREE.Group();
  const bodyPivot = new THREE.Group();
  root.add(bodyPivot);

  const liveryTex = createCarLiveryTexture(
    custom.paintHex,
    custom.accentHex,
    custom.livery,
    maxAniso,
    liverySize,
  );
  disposables.push(liveryTex);

  const paintMat = usePhysicalPaint
    ? new THREE.MeshPhysicalMaterial({
        color: 0xffffff,
        map: liveryTex,
        metalness: 0.22,
        roughness: 0.38,
        clearcoat: 0.22,
        clearcoatRoughness: 0.32,
        envMapIntensity: 0.85,
      })
    : new THREE.MeshStandardMaterial({
        color: 0xffffff,
        map: liveryTex,
        metalness: 0.22,
        roughness: 0.4,
        envMapIntensity: 0.8,
      });

  const glassMat = usePhysicalPaint
    ? new THREE.MeshPhysicalMaterial({
        color: new THREE.Color(custom.windowTintHex || '#0F1B2E'),
        metalness: 0.16,
        roughness: 0.24,
        clearcoat: 0.28,
        clearcoatRoughness: 0.24,
        envMapIntensity: 0.75,
      })
    : new THREE.MeshStandardMaterial({
        color: new THREE.Color(custom.windowTintHex || '#0F1B2E'),
        metalness: 0.2,
        roughness: 0.26,
        envMapIntensity: 0.7,
      });

  const taillightMat = new THREE.MeshStandardMaterial({
    color: 0xff1e2d,
    emissive: 0xff1e2d,
    emissiveIntensity: 1.1,
    roughness: 0.28,
  });

  const accentMat = new THREE.MeshStandardMaterial({
    color: new THREE.Color(custom.accentHex),
    metalness: 0.2,
    roughness: 0.38,
    envMapIntensity: 0.7,
  });

  const rimMat = new THREE.MeshStandardMaterial({
    color: getRimHex(custom.wheels),
    metalness: custom.wheels === 'aero-disc' ? 0.36 : 0.62,
    roughness: custom.wheels === 'aero-disc' ? 0.36 : 0.32,
    envMapIntensity: 0.8,
  });

  disposables.push(paintMat, glassMat, taillightMat, accentMat, rimMat);

  const paintMesh = new THREE.Mesh(chassisGeos.paintMain, paintMat);
  paintMesh.castShadow = true;
  paintMesh.receiveShadow = false;
  bodyPivot.add(paintMesh);

  const glassMesh = new THREE.Mesh(chassisGeos.glassMain, glassMat);
  glassMesh.castShadow = true;
  glassMesh.receiveShadow = false;
  bodyPivot.add(glassMesh);

  bodyPivot.add(new THREE.Mesh(chassisGeos.darkTrimMain, shared.darkTrimMat));
  bodyPivot.add(new THREE.Mesh(chassisGeos.chromeMain, shared.chromeMat));
  bodyPivot.add(new THREE.Mesh(chassisGeos.headlightMain, shared.headlightMat));
  if (chassisGeos.accentMain) {
    bodyPivot.add(new THREE.Mesh(chassisGeos.accentMain, accentMat));
  }

  if (!lowDetail) {
    bodyPivot.add(new THREE.Mesh(chassisGeos.detailPaint, paintMat));
    bodyPivot.add(new THREE.Mesh(chassisGeos.detailDarkTrim, shared.darkTrimMat));
    bodyPivot.add(new THREE.Mesh(chassisGeos.detailChrome, shared.chromeMat));
  }

  if (custom.hasSunroof) {
    bodyPivot.add(new THREE.Mesh(chassisGeos.sunroofBezel, shared.darkTrimMat));
    bodyPivot.add(new THREE.Mesh(chassisGeos.sunroofGlass, glassMat));
  }

  const tl = new THREE.Mesh(shared.taillightGeo, taillightMat);
  tl.position.set(0, 0.23, -0.66);
  bodyPivot.add(tl);

  const buildAxle = (y: number, z: number, scale: number) => {
    const axle = new THREE.Group();
    axle.position.set(0, y, z);
    axle.scale.setScalar(scale);
    axle.add(new THREE.Mesh(axleGeos.tireGeo, shared.tireMat));
    axle.add(new THREE.Mesh(axleGeos.rimGeo, rimMat));
    if (!lowDetail && custom.wheels !== 'aero-disc') {
      axle.add(new THREE.Mesh(axleGeos.spokeGeo, shared.tireMat));
    }
    if (custom.wheels === 'redline') {
      axle.add(new THREE.Mesh(axleGeos.redlineGeo, shared.redlineMat));
    }
    return axle;
  };

  attachStandaloneLightbar(bodyPivot, custom, disposables);

  const isMonster = custom.chassis === 'monster-truck';
  const wheelMult = isMonster ? 1.38 : 1.0;
  const frontAxle = buildAxle(isMonster ? 0.225 : 0.165, 0.41, 1.0 * wheelMult);
  const rearAxle = buildAxle(isMonster ? 0.235 : 0.18, -0.4, 1.08 * wheelMult);
  root.add(frontAxle, rearAxle);

  const shadowMesh = new THREE.Mesh(shared.shadowGeo, shared.shadowMat);
  shadowMesh.position.set(0, 0.015, 0);
  root.add(shadowMesh);

  const outerFlameMesh = new THREE.Mesh(shared.outerFlameGeo, shared.flameMat);
  outerFlameMesh.position.set(0, 0.12, -0.66);
  outerFlameMesh.visible = false;
  outerFlameMesh.add(new THREE.Mesh(shared.coreFlameGeo, shared.flameCoreMat));
  bodyPivot.add(outerFlameMesh);

  const applyVisuals = (params: CarVisualParams) => {
    paintMat.metalness = params.metalness;
    paintMat.roughness = params.roughness;
    paintMat.envMapIntensity = 0.65 + params.reflectionStrength * 0.6;
    if (paintMat instanceof THREE.MeshPhysicalMaterial) {
      paintMat.clearcoat = params.clearcoat;
      paintMat.clearcoatRoughness = Math.max(0.14, params.roughness * 0.85);
    }
    if (glassMat instanceof THREE.MeshPhysicalMaterial) {
      glassMat.clearcoat = Math.min(0.85, params.clearcoat * 1.1 + 0.1);
    }
    glassMat.envMapIntensity = 0.55 + params.reflectionStrength * 0.55;
    accentMat.metalness = Math.min(0.65, params.metalness * 0.85);
    accentMat.roughness = params.roughness;
    rimMat.envMapIntensity = 0.6 + params.reflectionStrength * 0.55;
    shared.chromeMat.envMapIntensity = 0.6 + params.reflectionStrength * 0.65;
    const isDimMode = params.lightingMode === 'sunset' || params.lightingMode === 'night';
    shared.headlightMat.emissiveIntensity = isDimMode ? 2.6 : 1.2;
    taillightMat.emissiveIntensity = isDimMode ? 2.1 : 1.1;
  };

  return {
    group: root,
    bodyPivot,
    wheels: [frontAxle, rearAxle],
    shadowMesh,
    exhaustFlames: [outerFlameMesh],
    taillightMat,
    suspensionOffset: 0,
    applyVisuals,
    dispose: () => {
      for (const d of disposables) d.dispose();
    },
  };
}

interface ChassisBatchGroup {
  racerIndices: number[];
  paintMesh: THREE.InstancedMesh;
  glassMesh: THREE.InstancedMesh;
  darkTrimMesh: THREE.InstancedMesh;
  chromeMesh: THREE.InstancedMesh;
  headlightMesh: THREE.InstancedMesh;
  accentMesh: THREE.InstancedMesh | null;
  detailPaintMesh: THREE.InstancedMesh | null;
  detailDarkMesh: THREE.InstancedMesh | null;
  detailChromeMesh: THREE.InstancedMesh | null;
  sunroofIndices: number[];
  sunroofGlassMesh: THREE.InstancedMesh | null;
  sunroofBezelMesh: THREE.InstancedMesh | null;
}

/**
 * Batched & Instanced Race Pack Renderer:
 * Groups cars sharing the same chassis (`apex-proto`, `twin-mill`, `baja-gt`) into
 * InstancedMesh batches backed by a single shared livery atlas so 12-car races draw in
 * ~24-30 draw calls instead of ~160+, while preserving individual paint, livery, accent,
 * window tint, sunroof, wheel spin, suspension squat, brake glow, flames, and 35m LODs.
 */
export function createCarPackRenderer(
  scene: THREE.Scene,
  racers: RacerState[],
  maxAniso: number,
  options: CarPackRendererOptions = {},
): CarPackRendererHandle {
  const usePhysicalPaint = options.usePhysicalPaint ?? true;
  const lowDetail = options.lowDetail ?? false;
  const lodDistance = lowDetail ? 0 : (options.lodDistance ?? 35);
  const lodDistSq = lodDistance * lodDistance;
  const targetCellSize = options.liverySize && options.liverySize <= 256 ? 128 : 256;

  const shared = getSharedCarMaterials();
  const axleGeos = getAxleGeometrySet(lowDetail);
  const packGroup = new THREE.Group();
  scene.add(packGroup);

  const disposables: Array<{ dispose: () => void }> = [];
  const reg = <T extends { dispose: () => void }>(item: T): T => {
    disposables.push(item);
    return item;
  };

  const count = racers.length;
  const liveryAtlas = createCarLiveryAtlas(
    racers.map((r) => ({
      paintHex: r.customization.paintHex,
      accentHex: r.customization.accentHex,
      livery: r.customization.livery,
    })),
    maxAniso,
    targetCellSize,
  );
  reg(liveryAtlas.texture);

  const paintAtlasMat = reg(createInstancedAtlasPaintMaterial(liveryAtlas.texture, usePhysicalPaint));
  const glassBatchMat = reg(
    usePhysicalPaint
      ? new THREE.MeshPhysicalMaterial({
          color: 0xffffff,
          metalness: 0.16,
          roughness: 0.24,
          clearcoat: 0.28,
          clearcoatRoughness: 0.24,
          envMapIntensity: 0.75,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xffffff,
          metalness: 0.2,
          roughness: 0.26,
          envMapIntensity: 0.7,
        }),
  );
  const accentBatchMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xffffff,
      metalness: 0.2,
      roughness: 0.38,
      envMapIntensity: 0.7,
    }),
  );
  const rimBatchMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xffffff,
      metalness: 0.62,
      roughness: 0.32,
      envMapIntensity: 0.8,
    }),
  );
  const taillightBatchMat = reg(
    new THREE.MeshBasicMaterial({
      color: 0xffffff,
      toneMapped: false,
    }),
  );

  const byChassis = new Map<ChassisId, number[]>();
  for (let i = 0; i < count; i++) {
    const cid = racers[i].customization.chassis;
    const list = byChassis.get(cid);
    if (list) list.push(i);
    else byChassis.set(cid, [i]);
  }

  const chassisBatches: ChassisBatchGroup[] = [];

  const createInstanced = (
    geo: THREE.BufferGeometry,
    mat: THREE.Material,
    instCount: number,
    castShadow = false,
  ): THREE.InstancedMesh => {
    const mesh = new THREE.InstancedMesh(geo, mat, instCount);
    mesh.frustumCulled = false;
    mesh.castShadow = castShadow;
    mesh.receiveShadow = false;
    packGroup.add(mesh);
    disposables.push(mesh);
    return mesh;
  };

  for (const [chassisId, racerIndices] of byChassis.entries()) {
    const geos = getChassisGeometrySet(chassisId, lowDetail);
    const batchCount = racerIndices.length;

    const liveryRects = new Float32Array(batchCount * 4);
    for (let k = 0; k < batchCount; k++) {
      const rect = liveryAtlas.rects[racerIndices[k]];
      liveryRects[k * 4] = rect.u0;
      liveryRects[k * 4 + 1] = rect.v0;
      liveryRects[k * 4 + 2] = rect.uScale;
      liveryRects[k * 4 + 3] = rect.vScale;
    }

    const paintGeoClone = reg(geos.paintMain.clone());
    paintGeoClone.setAttribute('instanceLiveryRect', new THREE.InstancedBufferAttribute(liveryRects, 4));

    const paintMesh = createInstanced(paintGeoClone, paintAtlasMat, batchCount, true);
    const glassMesh = createInstanced(geos.glassMain, glassBatchMat, batchCount, true);
    const darkTrimMesh = createInstanced(geos.darkTrimMain, shared.darkTrimMat, batchCount, false);
    const chromeMesh = createInstanced(geos.chromeMain, shared.chromeMat, batchCount, false);
    const headlightMesh = createInstanced(geos.headlightMain, shared.headlightMat, batchCount, false);
    const accentMesh = geos.accentMain
      ? createInstanced(geos.accentMain, accentBatchMat, batchCount, false)
      : null;

    for (let k = 0; k < batchCount; k++) {
      const custom = racers[racerIndices[k]].customization;
      _tmpColor.set(custom.windowTintHex || '#0F1B2E');
      glassMesh.setColorAt(k, _tmpColor);
      if (accentMesh) {
        _tmpColor.set(custom.accentHex);
        accentMesh.setColorAt(k, _tmpColor);
      }
    }
    if (glassMesh.instanceColor) glassMesh.instanceColor.needsUpdate = true;
    if (accentMesh?.instanceColor) accentMesh.instanceColor.needsUpdate = true;

    let detailPaintMesh: THREE.InstancedMesh | null = null;
    let detailDarkMesh: THREE.InstancedMesh | null = null;
    let detailChromeMesh: THREE.InstancedMesh | null = null;
    if (!lowDetail) {
      const detailPaintGeoClone = reg(geos.detailPaint.clone());
      detailPaintGeoClone.setAttribute(
        'instanceLiveryRect',
        new THREE.InstancedBufferAttribute(liveryRects.slice(), 4),
      );
      detailPaintMesh = createInstanced(detailPaintGeoClone, paintAtlasMat, batchCount, false);
      detailDarkMesh = createInstanced(geos.detailDarkTrim, shared.darkTrimMat, batchCount, false);
      detailChromeMesh = createInstanced(geos.detailChrome, shared.chromeMat, batchCount, false);
    }

    const sunroofIndices = racerIndices.filter((rIdx) => racers[rIdx].customization.hasSunroof);
    let sunroofGlassMesh: THREE.InstancedMesh | null = null;
    let sunroofBezelMesh: THREE.InstancedMesh | null = null;
    if (sunroofIndices.length > 0) {
      sunroofBezelMesh = createInstanced(
        geos.sunroofBezel,
        shared.darkTrimMat,
        sunroofIndices.length,
        false,
      );
      sunroofGlassMesh = createInstanced(
        geos.sunroofGlass,
        glassBatchMat,
        sunroofIndices.length,
        false,
      );
      for (let k = 0; k < sunroofIndices.length; k++) {
        _tmpColor.set(racers[sunroofIndices[k]].customization.windowTintHex || '#0F1B2E');
        sunroofGlassMesh.setColorAt(k, _tmpColor);
      }
      if (sunroofGlassMesh.instanceColor) sunroofGlassMesh.instanceColor.needsUpdate = true;
    }

    chassisBatches.push({
      racerIndices,
      paintMesh,
      glassMesh,
      darkTrimMesh,
      chromeMesh,
      headlightMesh,
      accentMesh,
      detailPaintMesh,
      detailDarkMesh,
      detailChromeMesh,
      sunroofIndices,
      sunroofGlassMesh,
      sunroofBezelMesh,
    });
  }

  // Pack-wide shared instanced meshes (1 draw call each across ALL 12 cars!)
  const safeCount = Math.max(1, count);
  const taillightMesh = createInstanced(shared.taillightGeo, taillightBatchMat, safeCount, false);
  const shadowMesh = createInstanced(shared.shadowGeo, shared.shadowMat, safeCount, false);
  const flameOuterMesh = createInstanced(shared.outerFlameGeo, shared.flameMat, safeCount, false);
  const flameCoreMesh = createInstanced(shared.coreFlameGeo, shared.flameCoreMat, safeCount, false);

  const tireAxleMesh = createInstanced(axleGeos.tireGeo, shared.tireMat, safeCount * 2, false);
  const rimAxleMesh = createInstanced(axleGeos.rimGeo, rimBatchMat, safeCount * 2, false);
  const wheelBlurAxleMesh = createInstanced(
    axleGeos.wheelBlurGeo,
    shared.wheelBlurMat,
    safeCount * 2,
    false,
  );
  wheelBlurAxleMesh.renderOrder = 3;

  const spokeRacerIndices: number[] = [];
  const redlineRacerIndices: number[] = [];
  for (let i = 0; i < count; i++) {
    const wType = racers[i].customization.wheels;
    if (!lowDetail && wType !== 'aero-disc') spokeRacerIndices.push(i);
    if (wType === 'redline') redlineRacerIndices.push(i);

    _tmpColor.setHex(getRimHex(wType));
    rimAxleMesh.setColorAt(i * 2, _tmpColor);
    rimAxleMesh.setColorAt(i * 2 + 1, _tmpColor);
    taillightMesh.setColorAt(i, _normalTailColor);
    flameOuterMesh.setMatrixAt(i, _zeroMat);
    flameCoreMesh.setMatrixAt(i, _zeroMat);
    wheelBlurAxleMesh.setMatrixAt(i * 2, _zeroMat);
    wheelBlurAxleMesh.setMatrixAt(i * 2 + 1, _zeroMat);
  }
  if (rimAxleMesh.instanceColor) rimAxleMesh.instanceColor.needsUpdate = true;
  if (taillightMesh.instanceColor) taillightMesh.instanceColor.needsUpdate = true;
  flameOuterMesh.instanceMatrix.needsUpdate = true;
  flameCoreMesh.instanceMatrix.needsUpdate = true;
  wheelBlurAxleMesh.instanceMatrix.needsUpdate = true;

  const spokeAxleMesh =
    spokeRacerIndices.length > 0
      ? createInstanced(axleGeos.spokeGeo, shared.tireMat, spokeRacerIndices.length * 2, false)
      : null;
  const redlineAxleMesh =
    redlineRacerIndices.length > 0
      ? createInstanced(axleGeos.redlineGeo, shared.redlineMat, redlineRacerIndices.length * 2, false)
      : null;

  // Per-racer cached body/car world matrices & suspension state (zero per-frame allocations)
  const carMatrices: THREE.Matrix4[] = Array.from({ length: safeCount }, () => new THREE.Matrix4());
  const bodyMatrices: THREE.Matrix4[] = Array.from({ length: safeCount }, () => new THREE.Matrix4());
  const showDetailFlags = new Uint8Array(safeCount);
  const visibleFlags = new Uint8Array(safeCount);
  const suspensionOffsets = new Float32Array(safeCount);
  const boostPitchOffsets = new Float32Array(safeCount);
  const wheelSpins = new Float32Array(safeCount);
  let contactShadowScale = 1.0;
  let currentLightingMode: LightingMode = 'day';
  let currentEmergencyLightsEnabled = true;
  let currentAllowDynamicLights = !lowDetail;
  const lightbarRig = createLightbarRig(scene, racers, currentAllowDynamicLights);
  disposables.push(lightbarRig);

  const setContactShadowMode = (shadowsEnabled: boolean) => {
    // Stronger, slightly wider contact shadow grounds die-cast cars cleanly when shadow maps are off (TV/mobile)
    shared.shadowMat.opacity = shadowsEnabled ? 0.56 : 0.78;
    contactShadowScale = shadowsEnabled ? 1.0 : 1.09;
  };

  const update = (
    activeRacers: RacerState[],
    cameraPos: THREE.Vector3,
    dt: number,
    elapsedVisual: number,
    prevPoses?: Float32Array | null,
    interpAlpha = 1,
  ) => {
    const activeCount = Math.min(count, activeRacers.length);
    const useInterp =
      Boolean(prevPoses && prevPoses.length >= activeCount * POSE_STRIDE) &&
      interpAlpha >= 0 &&
      interpAlpha < 0.999;
    const t = useInterp ? interpAlpha : 1;
    const invT = 1 - t;

    for (let i = 0; i < activeCount; i++) {
      const r = activeRacers[i];
      if (r.hiddenForRespawn) {
        visibleFlags[i] = 0;
        showDetailFlags[i] = 0;
        taillightMesh.setMatrixAt(i, _zeroMat);
        shadowMesh.setMatrixAt(i, _zeroMat);
        flameOuterMesh.setMatrixAt(i, _zeroMat);
        flameCoreMesh.setMatrixAt(i, _zeroMat);
        tireAxleMesh.setMatrixAt(i * 2, _zeroMat);
        tireAxleMesh.setMatrixAt(i * 2 + 1, _zeroMat);
        rimAxleMesh.setMatrixAt(i * 2, _zeroMat);
        rimAxleMesh.setMatrixAt(i * 2 + 1, _zeroMat);
        wheelBlurAxleMesh.setMatrixAt(i * 2, _zeroMat);
        wheelBlurAxleMesh.setMatrixAt(i * 2 + 1, _zeroMat);
        continue;
      }

      visibleFlags[i] = 1;

      let px = r.pos.x;
      let py = r.pos.y;
      let pz = r.pos.z;
      let wSpin = r.wheelSpin;

      // Current composed world orientation quaternion (basis * local suspension/slip Euler)
      _vRight.set(-r.right.x, -r.right.y, -r.right.z).normalize();
      _vUp.set(r.up.x, r.up.y, r.up.z).normalize();
      _vFwd.set(r.forward.x, r.forward.y, r.forward.z).normalize();
      _matBasis.makeBasis(_vRight, _vUp, _vFwd);
      _quatCurr.setFromRotationMatrix(_matBasis);
      if (
        Math.abs(r.pitchOffset) > 1e-5 ||
        Math.abs(r.yawOffset) > 1e-5 ||
        Math.abs(r.rollOffset) > 1e-5
      ) {
        _eulerLocal.set(r.pitchOffset, r.yawOffset, r.rollOffset, 'YXZ');
        _quatLocal.setFromEuler(_eulerLocal);
        _quatCurr.multiply(_quatLocal);
      }

      if (useInterp && prevPoses) {
        const o = i * POSE_STRIDE;
        px = prevPoses[o] * invT + r.pos.x * t;
        py = prevPoses[o + 1] * invT + r.pos.y * t;
        pz = prevPoses[o + 2] * invT + r.pos.z * t;
        wSpin = prevPoses[o + 15] * invT + r.wheelSpin * t;

        _vFwd.set(prevPoses[o + 3], prevPoses[o + 4], prevPoses[o + 5]);
        _vUp.set(prevPoses[o + 6], prevPoses[o + 7], prevPoses[o + 8]);
        _vRight.set(-prevPoses[o + 9], -prevPoses[o + 10], -prevPoses[o + 11]);
        if (_vFwd.lengthSq() > 1e-6 && _vUp.lengthSq() > 1e-6 && _vRight.lengthSq() > 1e-6) {
          _vFwd.normalize();
          _vUp.normalize();
          _vRight.normalize();
          _matBasis.makeBasis(_vRight, _vUp, _vFwd);
          _quatPrev.setFromRotationMatrix(_matBasis);
          const pPitch = prevPoses[o + 12];
          const pYaw = prevPoses[o + 13];
          const pRoll = prevPoses[o + 14];
          if (Math.abs(pPitch) > 1e-5 || Math.abs(pYaw) > 1e-5 || Math.abs(pRoll) > 1e-5) {
            _eulerLocal.set(pPitch, pYaw, pRoll, 'YXZ');
            _quatLocal.setFromEuler(_eulerLocal);
            _quatPrev.multiply(_quatLocal);
          }
          _quatBase.copy(_quatPrev).slerp(_quatCurr, t);
        } else {
          _quatBase.copy(_quatCurr);
        }
      } else {
        _quatBase.copy(_quatCurr);
      }

      wheelSpins[i] = wSpin;

      const dx = px - cameraPos.x;
      const dy = py - cameraPos.y;
      const dz = pz - cameraPos.z;
      const distSq = dx * dx + dy * dy + dz * dz;
      showDetailFlags[i] = !lowDetail && lodDistSq > 0 && distSq <= lodDistSq ? 1 : 0;

      const spawnScale =
        r.spawnPopTimer > 0 ? 0.55 + 0.45 * (1 - Math.min(1, r.spawnPopTimer / 0.35)) : 1;

      _pos.set(px, py, pz);
      _scale.setScalar(spawnScale);
      _carMat.compose(_pos, _quatBase, _scale);
      carMatrices[i].copy(_carMat);

      const targetSquat = -Math.min(
        0.055,
        Math.max(0, r.gForce - 1.0) * 0.011 +
          (r.justLandedImpact > 0.08 ? r.justLandedImpact * 0.065 : 0),
      );
      suspensionOffsets[i] = THREE.MathUtils.damp(suspensionOffsets[i], targetSquat, 14, dt);
      boostPitchOffsets[i] = THREE.MathUtils.damp(
        boostPitchOffsets[i],
        r.inBooster ? -0.048 : 0,
        10,
        dt,
      );

      _pos.set(0, suspensionOffsets[i], 0);
      _euler.set(boostPitchOffsets[i], 0, 0);
      _quat.setFromEuler(_euler);
      _scale.set(1, 1, 1);
      _bodyLocalMat.compose(_pos, _quat, _scale);
      _bodyWorldMat.multiplyMatrices(_carMat, _bodyLocalMat);
      bodyMatrices[i].copy(_bodyWorldMat);

      // Taillight bar
      const isMonster = r.customization.chassis === 'monster-truck';
      const wheelMult = isMonster ? 1.38 : 1.0;
      const frontY = isMonster ? 0.225 : 0.165;
      const rearY = isMonster ? 0.235 : 0.18;

      _subLocalMat.makeTranslation(0, isMonster ? 0.36 : 0.23, -0.66);
      _subWorldMat.multiplyMatrices(_bodyWorldMat, _subLocalMat);
      taillightMesh.setMatrixAt(i, _subWorldMat);
      const isBraking = r.justLandedImpact > 0.1 || r.gForce > 2.2;
      const isDimMode = currentLightingMode === 'sunset' || currentLightingMode === 'night';
      taillightMesh.setColorAt(
        i,
        isDimMode
          ? isBraking
            ? _nightBrakeTailColor
            : _nightTailColor
          : isBraking
            ? _brakeTailColor
            : _normalTailColor,
      );

      // Contact shadow
      const showShadow = !r.airborne && !r.inWater && !r.inOcean && !r.respawning;
      if (showShadow) {
        _pos.set(0, 0.015, 0);
        _quat.identity();
        _scale.set(contactShadowScale, 1, contactShadowScale);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(_carMat, _subLocalMat);
        shadowMesh.setMatrixAt(i, _subWorldMat);
      } else {
        shadowMesh.setMatrixAt(i, _zeroMat);
      }

      // Exhaust flames
      const showFlame = !r.inWater && !r.inOcean && (r.inBooster || r.speed > 26);
      if (showFlame) {
        const flameLen =
          (r.inBooster ? 1.45 : 0.72) * (0.8 + Math.sin(elapsedVisual * 34 + i * 1.7) * 0.22);
        _pos.set(0, isMonster ? 0.22 : 0.12, -0.66);
        _quat.identity();
        _scale.set(1, 1, flameLen);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(_bodyWorldMat, _subLocalMat);
        flameOuterMesh.setMatrixAt(i, _subWorldMat);
        flameCoreMesh.setMatrixAt(i, _subWorldMat);
      } else {
        flameOuterMesh.setMatrixAt(i, _zeroMat);
        flameCoreMesh.setMatrixAt(i, _zeroMat);
      }

      // Front & rear rotating axles + speed-reactive wheel blur discs
      const showWheelBlur = !r.inWater && !r.inOcean && Math.abs(r.speed) > 17.5;
      const blurScale = showWheelBlur ? Math.min(1.0, (Math.abs(r.speed) - 16.5) / 10.0) : 0;

      _euler.set(wSpin, 0, 0);
      _quat.setFromEuler(_euler);

      _pos.set(0, frontY, 0.41);
      _scale.setScalar(1.0 * wheelMult);
      _subLocalMat.compose(_pos, _quat, _scale);
      _subWorldMat.multiplyMatrices(_carMat, _subLocalMat);
      tireAxleMesh.setMatrixAt(i * 2, _subWorldMat);
      rimAxleMesh.setMatrixAt(i * 2, _subWorldMat);

      if (showWheelBlur) {
        _scale.set(1.0 * wheelMult, wheelMult * blurScale, wheelMult * blurScale);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(_carMat, _subLocalMat);
        wheelBlurAxleMesh.setMatrixAt(i * 2, _subWorldMat);
      } else {
        wheelBlurAxleMesh.setMatrixAt(i * 2, _zeroMat);
      }

      _pos.set(0, rearY, -0.4);
      _scale.setScalar(1.08 * wheelMult);
      _subLocalMat.compose(_pos, _quat, _scale);
      _subWorldMat.multiplyMatrices(_carMat, _subLocalMat);
      tireAxleMesh.setMatrixAt(i * 2 + 1, _subWorldMat);
      rimAxleMesh.setMatrixAt(i * 2 + 1, _subWorldMat);

      if (showWheelBlur) {
        _scale.set(1.08 * wheelMult, 1.08 * wheelMult * blurScale, 1.08 * wheelMult * blurScale);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(_carMat, _subLocalMat);
        wheelBlurAxleMesh.setMatrixAt(i * 2 + 1, _subWorldMat);
      } else {
        wheelBlurAxleMesh.setMatrixAt(i * 2 + 1, _zeroMat);
      }
    }

    // Update per-chassis body & micro-detail batches
    for (const batch of chassisBatches) {
      const bLen = batch.racerIndices.length;
      for (let k = 0; k < bLen; k++) {
        const rIdx = batch.racerIndices[k];
        const vis = visibleFlags[rIdx] === 1;
        const mat = vis ? bodyMatrices[rIdx] : _zeroMat;
        batch.paintMesh.setMatrixAt(k, mat);
        batch.glassMesh.setMatrixAt(k, mat);
        batch.darkTrimMesh.setMatrixAt(k, mat);
        batch.chromeMesh.setMatrixAt(k, mat);
        batch.headlightMesh.setMatrixAt(k, mat);
        batch.accentMesh?.setMatrixAt(k, mat);

        if (batch.detailPaintMesh && batch.detailDarkMesh && batch.detailChromeMesh) {
          const detMat = vis && showDetailFlags[rIdx] === 1 ? bodyMatrices[rIdx] : _zeroMat;
          batch.detailPaintMesh.setMatrixAt(k, detMat);
          batch.detailDarkMesh.setMatrixAt(k, detMat);
          batch.detailChromeMesh.setMatrixAt(k, detMat);
        }
      }
      batch.paintMesh.instanceMatrix.needsUpdate = true;
      batch.glassMesh.instanceMatrix.needsUpdate = true;
      batch.darkTrimMesh.instanceMatrix.needsUpdate = true;
      batch.chromeMesh.instanceMatrix.needsUpdate = true;
      batch.headlightMesh.instanceMatrix.needsUpdate = true;
      if (batch.accentMesh) batch.accentMesh.instanceMatrix.needsUpdate = true;
      if (batch.detailPaintMesh) batch.detailPaintMesh.instanceMatrix.needsUpdate = true;
      if (batch.detailDarkMesh) batch.detailDarkMesh.instanceMatrix.needsUpdate = true;
      if (batch.detailChromeMesh) batch.detailChromeMesh.instanceMatrix.needsUpdate = true;

      if (batch.sunroofGlassMesh && batch.sunroofBezelMesh) {
        for (let k = 0; k < batch.sunroofIndices.length; k++) {
          const rIdx = batch.sunroofIndices[k];
          const mat = visibleFlags[rIdx] === 1 ? bodyMatrices[rIdx] : _zeroMat;
          batch.sunroofGlassMesh.setMatrixAt(k, mat);
          batch.sunroofBezelMesh.setMatrixAt(k, mat);
        }
        batch.sunroofGlassMesh.instanceMatrix.needsUpdate = true;
        batch.sunroofBezelMesh.instanceMatrix.needsUpdate = true;
      }
    }

    // Update spoked wheel crosses (LOD-culled beyond 35m)
    if (spokeAxleMesh) {
      for (let k = 0; k < spokeRacerIndices.length; k++) {
        const rIdx = spokeRacerIndices[k];
        if (visibleFlags[rIdx] === 0 || showDetailFlags[rIdx] === 0) {
          spokeAxleMesh.setMatrixAt(k * 2, _zeroMat);
          spokeAxleMesh.setMatrixAt(k * 2 + 1, _zeroMat);
          continue;
        }
        const isM = activeRacers[rIdx]?.customization.chassis === 'monster-truck';
        const wMult = isM ? 1.38 : 1.0;
        _euler.set(wheelSpins[rIdx], 0, 0);
        _quat.setFromEuler(_euler);

        _pos.set(0, isM ? 0.225 : 0.165, 0.41);
        _scale.setScalar(1.0 * wMult);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(carMatrices[rIdx], _subLocalMat);
        spokeAxleMesh.setMatrixAt(k * 2, _subWorldMat);

        _pos.set(0, isM ? 0.235 : 0.18, -0.4);
        _scale.setScalar(1.08 * wMult);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(carMatrices[rIdx], _subLocalMat);
        spokeAxleMesh.setMatrixAt(k * 2 + 1, _subWorldMat);
      }
      spokeAxleMesh.instanceMatrix.needsUpdate = true;
    }

    // Update redline wheel trim rings
    if (redlineAxleMesh) {
      for (let k = 0; k < redlineRacerIndices.length; k++) {
        const rIdx = redlineRacerIndices[k];
        if (visibleFlags[rIdx] === 0) {
          redlineAxleMesh.setMatrixAt(k * 2, _zeroMat);
          redlineAxleMesh.setMatrixAt(k * 2 + 1, _zeroMat);
          continue;
        }
        const isM = activeRacers[rIdx]?.customization.chassis === 'monster-truck';
        const wMult = isM ? 1.38 : 1.0;
        _euler.set(wheelSpins[rIdx], 0, 0);
        _quat.setFromEuler(_euler);

        _pos.set(0, isM ? 0.225 : 0.165, 0.41);
        _scale.setScalar(1.0 * wMult);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(carMatrices[rIdx], _subLocalMat);
        redlineAxleMesh.setMatrixAt(k * 2, _subWorldMat);

        _pos.set(0, isM ? 0.235 : 0.18, -0.4);
        _scale.setScalar(1.08 * wMult);
        _subLocalMat.compose(_pos, _quat, _scale);
        _subWorldMat.multiplyMatrices(carMatrices[rIdx], _subLocalMat);
        redlineAxleMesh.setMatrixAt(k * 2 + 1, _subWorldMat);
      }
      redlineAxleMesh.instanceMatrix.needsUpdate = true;
    }

    updateLightbarFlashing(
      lightbarRig,
      elapsedVisual,
      activeRacers,
      bodyMatrices,
      visibleFlags,
      cameraPos,
      currentLightingMode,
      currentEmergencyLightsEnabled,
      currentAllowDynamicLights,
    );

    taillightMesh.instanceMatrix.needsUpdate = true;
    if (taillightMesh.instanceColor) taillightMesh.instanceColor.needsUpdate = true;
    shadowMesh.instanceMatrix.needsUpdate = true;
    flameOuterMesh.instanceMatrix.needsUpdate = true;
    flameCoreMesh.instanceMatrix.needsUpdate = true;
    tireAxleMesh.instanceMatrix.needsUpdate = true;
    rimAxleMesh.instanceMatrix.needsUpdate = true;
    wheelBlurAxleMesh.instanceMatrix.needsUpdate = true;
  };

  const setPrewarmState = (active: boolean) => {
    const mat = active ? _subLocalMat.makeTranslation(0, -50, 0) : _zeroMat;
    flameOuterMesh.setMatrixAt(0, mat);
    flameCoreMesh.setMatrixAt(0, mat);
    wheelBlurAxleMesh.setMatrixAt(0, mat);
    flameOuterMesh.instanceMatrix.needsUpdate = true;
    flameCoreMesh.instanceMatrix.needsUpdate = true;
    wheelBlurAxleMesh.instanceMatrix.needsUpdate = true;
  };

  const applyVisuals = (params: CarVisualParams) => {
    paintAtlasMat.metalness = params.metalness;
    paintAtlasMat.roughness = params.roughness;
    paintAtlasMat.envMapIntensity = 0.65 + params.reflectionStrength * 0.6;
    if (paintAtlasMat instanceof THREE.MeshPhysicalMaterial) {
      paintAtlasMat.clearcoat = params.clearcoat;
      paintAtlasMat.clearcoatRoughness = Math.max(0.14, params.roughness * 0.85);
    }
    if (glassBatchMat instanceof THREE.MeshPhysicalMaterial) {
      glassBatchMat.clearcoat = Math.min(0.85, params.clearcoat * 1.1 + 0.1);
    }
    glassBatchMat.envMapIntensity = 0.55 + params.reflectionStrength * 0.55;
    accentBatchMat.metalness = Math.min(0.65, params.metalness * 0.85);
    accentBatchMat.roughness = params.roughness;
    rimBatchMat.envMapIntensity = 0.6 + params.reflectionStrength * 0.55;
    shared.chromeMat.envMapIntensity = 0.6 + params.reflectionStrength * 0.65;
    currentLightingMode = params.lightingMode ?? 'day';
    if (params.emergencyLightsEnabled !== undefined) {
      currentEmergencyLightsEnabled = params.emergencyLightsEnabled;
    }
    if (params.allowDynamicLights !== undefined) {
      currentAllowDynamicLights = params.allowDynamicLights;
    }
    const isDimMode = currentLightingMode === 'sunset' || currentLightingMode === 'night';
    shared.headlightMat.emissiveIntensity = isDimMode ? 2.6 : 1.2;
  };

  const dispose = () => {
    scene.remove(packGroup);
    for (const d of disposables) d.dispose();
  };

  return { update, setContactShadowMode, setPrewarmState, applyVisuals, dispose };
}
