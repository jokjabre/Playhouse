import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import type {
  CarCustomization,
  ChassisId,
  LightbarKind,
  LightingMode,
  RacerState,
} from '../../types';

export type EmergencyChassisId =
  | 'police-cruiser'
  | 'fire-truck'
  | 'ambulance'
  | 'monster-truck';

export interface ChassisGeometrySet {
  paintMain: THREE.BufferGeometry;
  glassMain: THREE.BufferGeometry;
  darkTrimMain: THREE.BufferGeometry;
  chromeMain: THREE.BufferGeometry;
  headlightMain: THREE.BufferGeometry;
  accentMain: THREE.BufferGeometry | null;
  detailPaint: THREE.BufferGeometry;
  detailDarkTrim: THREE.BufferGeometry;
  detailChrome: THREE.BufferGeometry;
  sunroofGlass: THREE.BufferGeometry;
  sunroofBezel: THREE.BufferGeometry;
}

export interface LightbarRigHandle {
  group: THREE.Group;
  racerIndices: number[];
  baseMesh: THREE.InstancedMesh | null;
  leftLensMesh: THREE.InstancedMesh | null;
  rightLensMesh: THREE.InstancedMesh | null;
  pointLights: THREE.PointLight[];
  dispose: () => void;
}

const EMERGENCY_CHASSIS_SET: ReadonlySet<string> = new Set<EmergencyChassisId>([
  'police-cruiser',
  'fire-truck',
  'ambulance',
  'monster-truck',
]);

export function isEmergencyChassis(chassis: ChassisId): chassis is EmergencyChassisId {
  return EMERGENCY_CHASSIS_SET.has(chassis);
}

const LIGHTBAR_ROOF_ANCHORS: Record<ChassisId, { y: number; z: number }> = {
  'apex-proto': { y: 0.535, z: -0.06 },
  'twin-mill': { y: 0.545, z: -0.22 },
  'baja-gt': { y: 0.575, z: -0.04 },
  'police-cruiser': { y: 0.555, z: -0.04 },
  'fire-truck': { y: 0.675, z: 0.36 },
  ambulance: { y: 0.69, z: 0.2 },
  'monster-truck': { y: 0.725, z: 0.04 },
};

export function getLightbarRoofPosition(chassis: ChassisId): { y: number; z: number } {
  return LIGHTBAR_ROOF_ANCHORS[chassis] ?? LIGHTBAR_ROOF_ANCHORS['police-cruiser'];
}

const _m4 = new THREE.Matrix4();
const _pos = new THREE.Vector3();
const _quat = new THREE.Quaternion();
const _euler = new THREE.Euler();
const _scale = new THREE.Vector3();
const _localMat = new THREE.Matrix4();
const _worldMat = new THREE.Matrix4();
const _zeroMat = new THREE.Matrix4().makeScale(0, 0, 0);
const _leftColor = new THREE.Color();
const _rightColor = new THREE.Color();
const _lightPos = new THREE.Vector3();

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
  if (matrix) g.applyMatrix4(matrix);
  if (!g.attributes.normal) g.computeVertexNormals();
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
  if (parts.length === 0) {
    return new THREE.BoxGeometry(0.001, 0.001, 0.001);
  }
  const merged = mergeGeometries(parts, false);
  for (const p of parts) p.dispose();
  if (!merged) {
    throw new Error('Failed to merge emergency vehicle geometries');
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
    uvArr[i * 2 + 1] = Math.max(0, Math.min(1, (pz + 0.7) / 1.4));
  }
  geo.setAttribute('uv', new THREE.BufferAttribute(uvArr, 2));
}

interface BuilderBuckets {
  paint: THREE.BufferGeometry[];
  glass: THREE.BufferGeometry[];
  dark: THREE.BufferGeometry[];
  chrome: THREE.BufferGeometry[];
  headlight: THREE.BufferGeometry[];
  accent: THREE.BufferGeometry[];
  detailPaint: THREE.BufferGeometry[];
  detailDark: THREE.BufferGeometry[];
  detailChrome: THREE.BufferGeometry[];
  reg: <T extends THREE.BufferGeometry>(g: T) => T;
}

function addBox(
  target: THREE.BufferGeometry[],
  reg: BuilderBuckets['reg'],
  w: number,
  h: number,
  d: number,
  x: number,
  y: number,
  z: number,
  rx = 0,
  ry = 0,
  rz = 0,
): void {
  target.push(prepareForMerge(reg(new THREE.BoxGeometry(w, h, d)), composeTransform(x, y, z, rx, ry, rz)));
}

function addBaseUnderbody(b: BuilderBuckets, yOffset = 0, width = 0.6): void {
  addBox(b.chrome, b.reg, width, 0.075, 1.32, 0, 0.125 + yOffset, 0);
  addBox(b.dark, b.reg, width + 0.04, 0.04, 0.14, 0, 0.11 + yOffset, 0.64);
  addBox(b.dark, b.reg, width, 0.06, 0.14, 0, 0.11 + yOffset, -0.64);

  const exhaustGeo = b.reg(new THREE.CylinderGeometry(0.032, 0.032, 0.12, 8));
  exhaustGeo.rotateX(Math.PI / 2);
  for (const side of [-1, 1]) {
    b.chrome.push(prepareForMerge(exhaustGeo, composeTransform(side * 0.15, 0.11 + yOffset, -0.69)));
  }
}

function buildPoliceCruiser(b: BuilderBuckets, lowDetail: boolean): { roofY: number; roofZ: number } {
  addBaseUnderbody(b, 0, 0.6);

  // Wide low-slung interceptor sedan body
  const bodyShape = new THREE.Shape();
  bodyShape.moveTo(-0.67, 0.13);
  bodyShape.lineTo(0.67, 0.13);
  bodyShape.quadraticCurveTo(0.72, 0.19, 0.67, 0.27);
  bodyShape.bezierCurveTo(0.56, 0.315, 0.32, 0.325, 0.14, 0.325);
  bodyShape.lineTo(-0.46, 0.325);
  bodyShape.quadraticCurveTo(-0.65, 0.315, -0.68, 0.26);
  bodyShape.closePath();

  const bodyGeo = b.reg(
    new THREE.ExtrudeGeometry(bodyShape, {
      depth: 0.6,
      curveSegments: lowDetail ? 4 : 8,
      bevelEnabled: true,
      bevelThickness: 0.03,
      bevelSize: 0.022,
      bevelSegments: lowDetail ? 1 : 3,
    }),
  );
  bodyGeo.rotateY(-Math.PI / 2);
  bodyGeo.translate(0.3, 0, 0);
  b.paint.push(prepareForMerge(bodyGeo));

  // Interceptor greenhouse cabin + solid roof cap
  const cabinShape = new THREE.Shape();
  cabinShape.moveTo(0.34, 0.31);
  cabinShape.lineTo(0.18, 0.515);
  cabinShape.lineTo(-0.28, 0.515);
  cabinShape.lineTo(-0.5, 0.315);
  cabinShape.closePath();

  const cabinGeo = b.reg(
    new THREE.ExtrudeGeometry(cabinShape, {
      depth: 0.48,
      curveSegments: 3,
      bevelEnabled: true,
      bevelThickness: 0.024,
      bevelSize: 0.018,
      bevelSegments: 1,
    }),
  );
  cabinGeo.rotateY(-Math.PI / 2);
  cabinGeo.translate(0.24, 0, 0);
  b.glass.push(prepareForMerge(cabinGeo));

  addBox(b.paint, b.reg, 0.51, 0.045, 0.47, 0, 0.525, -0.05);

  // Heavy front push-bar bumper (signature interceptor look)
  addBox(b.dark, b.reg, 0.42, 0.035, 0.06, 0, 0.25, 0.72);
  addBox(b.dark, b.reg, 0.42, 0.035, 0.06, 0, 0.16, 0.72);
  for (const side of [-1, 1]) {
    addBox(b.dark, b.reg, 0.045, 0.17, 0.08, side * 0.17, 0.21, 0.7);
    addBox(b.headlight, b.reg, 0.13, 0.055, 0.04, side * 0.22, 0.23, 0.68);
    addBox(b.detailPaint, b.reg, 0.055, 0.038, 0.048, side * 0.345, 0.34, 0.18);
    addBox(b.detailChrome, b.reg, 0.025, 0.018, 0.068, side * 0.335, 0.28, -0.08);
  }

  // Roof lightbar base mount
  addBox(b.dark, b.reg, 0.44, 0.028, 0.12, 0, 0.555, -0.04);
  addBox(b.accent, b.reg, 0.56, 0.022, 0.09, 0, 0.345, -0.58);

  return { roofY: 0.54, roofZ: -0.05 };
}

function buildFireTruck(b: BuilderBuckets, lowDetail: boolean): { roofY: number; roofZ: number } {
  addBaseUnderbody(b, 0.02, 0.64);

  // Cab-over rescue engine forward cab
  addBox(b.paint, b.reg, 0.64, 0.46, 0.48, 0, 0.41, 0.42);
  // Panoramic front cab windshield & side windows
  addBox(b.glass, b.reg, 0.58, 0.19, 0.04, 0, 0.51, 0.65);
  for (const side of [-1, 1]) {
    addBox(b.glass, b.reg, 0.03, 0.17, 0.32, side * 0.315, 0.51, 0.45);
  }
  // Chrome front grille & heavy chrome bumper
  addBox(b.chrome, b.reg, 0.46, 0.16, 0.04, 0, 0.28, 0.67);
  addBox(b.chrome, b.reg, 0.68, 0.085, 0.09, 0, 0.165, 0.68);

  // Rear rescue equipment box + compartment panels
  addBox(b.paint, b.reg, 0.65, 0.42, 0.86, 0, 0.39, -0.26);
  for (const side of [-1, 1]) {
    addBox(b.chrome, b.reg, 0.025, 0.22, 0.26, side * 0.33, 0.33, -0.05);
    addBox(b.chrome, b.reg, 0.025, 0.22, 0.26, side * 0.33, 0.33, -0.38);
    addBox(b.headlight, b.reg, 0.12, 0.06, 0.04, side * 0.24, 0.26, 0.675);
    addBox(b.detailDark, b.reg, 0.04, 0.09, 0.04, side * 0.35, 0.49, 0.55);
  }

  // Signature chrome roof ladder rails & rungs
  for (const side of [-1, 1]) {
    addBox(b.chrome, b.reg, 0.04, 0.075, 0.96, side * 0.16, 0.66, -0.18);
  }
  const rungCount = lowDetail ? 4 : 7;
  for (let i = 0; i < rungCount; i++) {
    const rz = -0.58 + (i / Math.max(1, rungCount - 1)) * 0.8;
    addBox(b.chrome, b.reg, 0.3, 0.024, 0.026, 0, 0.665, rz);
  }
  addBox(b.accent, b.reg, 0.66, 0.055, 0.88, 0, 0.25, -0.26);
  addBox(b.detailChrome, b.reg, 0.22, 0.12, 0.16, 0, 0.64, -0.58);
  addBox(b.detailPaint, b.reg, 0.04, 0.04, 0.04, 0, 0.62, 0.52);

  return { roofY: 0.64, roofZ: 0.42 };
}

function buildAmbulance(b: BuilderBuckets, _lowDetail: boolean): { roofY: number; roofZ: number } {
  addBaseUnderbody(b, 0.01, 0.62);

  // Sleek van front hood + sloped windshield cab
  addBox(b.paint, b.reg, 0.6, 0.24, 0.46, 0, 0.28, 0.44);
  addBox(b.glass, b.reg, 0.54, 0.21, 0.22, 0, 0.47, 0.36, -0.34);
  addBox(b.paint, b.reg, 0.58, 0.06, 0.26, 0, 0.56, 0.25);

  // Tall boxy EMS patient module
  addBox(b.paint, b.reg, 0.66, 0.49, 0.82, 0, 0.425, -0.26);
  // High-visibility accent stripe & rear double doors
  addBox(b.accent, b.reg, 0.675, 0.085, 0.83, 0, 0.38, -0.26);
  addBox(b.accent, b.reg, 0.44, 0.03, 0.44, 0, 0.675, -0.26);

  // Rear door windows & trim
  for (const side of [-1, 1]) {
    addBox(b.glass, b.reg, 0.22, 0.16, 0.03, side * 0.15, 0.51, -0.665);
    addBox(b.headlight, b.reg, 0.13, 0.06, 0.04, side * 0.21, 0.26, 0.675);
    addBox(b.dark, b.reg, 0.025, 0.05, 0.24, side * 0.335, 0.62, -0.26);
    addBox(b.detailDark, b.reg, 0.045, 0.08, 0.035, side * 0.34, 0.44, 0.42);
    addBox(b.detailChrome, b.reg, 0.02, 0.02, 0.08, side * 0.34, 0.32, -0.58);
  }
  addBox(b.chrome, b.reg, 0.62, 0.07, 0.08, 0, 0.17, 0.67);
  addBox(b.detailPaint, b.reg, 0.04, 0.04, 0.04, 0, 0.66, 0.18);

  return { roofY: 0.67, roofZ: -0.24 };
}

function buildMonsterTruck(b: BuilderBuckets, lowDetail: boolean): { roofY: number; roofZ: number } {
  // Raised high-clearance chassis & suspension lift frame
  addBaseUnderbody(b, 0.11, 0.56);
  addBox(b.dark, b.reg, 0.44, 0.1, 0.96, 0, 0.24, 0);

  // Raised muscular pickup body (hood + cab + open bed)
  addBox(b.paint, b.reg, 0.64, 0.21, 1.32, 0, 0.4, 0);
  // Raised pickup cab greenhouse + roof
  addBox(b.glass, b.reg, 0.54, 0.19, 0.44, 0, 0.58, 0.04);
  addBox(b.paint, b.reg, 0.57, 0.055, 0.42, 0, 0.68, 0.04);
  // Open truck bed floor recess
  addBox(b.dark, b.reg, 0.52, 0.04, 0.42, 0, 0.505, -0.4);

  // Chrome rollbar & roof light rack in the pickup bed
  const barGeo = b.reg(new THREE.CylinderGeometry(0.028, 0.028, 0.26, lowDetail ? 6 : 10));
  for (const side of [-1, 1]) {
    b.chrome.push(prepareForMerge(barGeo, composeTransform(side * 0.24, 0.6, -0.24)));
    b.chrome.push(prepareForMerge(barGeo, composeTransform(side * 0.24, 0.58, -0.34, 0.55)));
    addBox(b.headlight, b.reg, 0.14, 0.065, 0.04, side * 0.22, 0.42, 0.67);
    // Lifted fender flares
    addBox(b.accent, b.reg, 0.07, 0.09, 0.36, side * 0.34, 0.37, 0.41);
    addBox(b.accent, b.reg, 0.07, 0.09, 0.36, side * 0.34, 0.37, -0.4);
    addBox(b.detailChrome, b.reg, 0.035, 0.025, 0.32, side * 0.33, 0.27, 0.0);
    addBox(b.detailDark, b.reg, 0.04, 0.06, 0.04, side * 0.35, 0.54, 0.22);
  }
  const crossBarGeo = b.reg(new THREE.CylinderGeometry(0.028, 0.028, 0.52, lowDetail ? 6 : 10));
  crossBarGeo.rotateZ(Math.PI / 2);
  b.chrome.push(prepareForMerge(crossBarGeo, composeTransform(0, 0.72, -0.24)));

  // Chunky front chrome grille & supercharger blower hood scoop
  addBox(b.chrome, b.reg, 0.58, 0.12, 0.06, 0, 0.34, 0.67);
  addBox(b.chrome, b.reg, 0.22, 0.1, 0.22, 0, 0.54, 0.42);
  addBox(b.detailPaint, b.reg, 0.04, 0.04, 0.04, 0, 0.69, 0.04);

  return { roofY: 0.71, roofZ: 0.04 };
}

const EMERGENCY_BUILDERS: Record<
  EmergencyChassisId,
  (b: BuilderBuckets, lowDetail: boolean) => { roofY: number; roofZ: number }
> = {
  'police-cruiser': buildPoliceCruiser,
  'fire-truck': buildFireTruck,
  ambulance: buildAmbulance,
  'monster-truck': buildMonsterTruck,
};

export function buildEmergencyChassisGeometry(
  chassis: EmergencyChassisId,
  lowDetail = false,
): ChassisGeometrySet {
  const tempGeos: THREE.BufferGeometry[] = [];
  const buckets: BuilderBuckets = {
    paint: [],
    glass: [],
    dark: [],
    chrome: [],
    headlight: [],
    accent: [],
    detailPaint: [],
    detailDark: [],
    detailChrome: [],
    reg: <T extends THREE.BufferGeometry>(g: T): T => {
      tempGeos.push(g);
      return g;
    },
  };

  const roof = EMERGENCY_BUILDERS[chassis](buckets, lowDetail);

  const paintMain = mergePartList(buckets.paint);
  applyTopDownCarUvs(paintMain);

  const detailPaint = mergePartList(buckets.detailPaint);
  applyTopDownCarUvs(detailPaint);

  const sunroofBezel = prepareForMerge(
    buckets.reg(new THREE.BoxGeometry(0.28, 0.014, 0.22)),
    composeTransform(0, roof.roofY + 0.01, roof.roofZ),
  );
  const sunroofGlass = prepareForMerge(
    buckets.reg(new THREE.BoxGeometry(0.22, 0.018, 0.18)),
    composeTransform(0, roof.roofY + 0.014, roof.roofZ),
  );

  const result: ChassisGeometrySet = {
    paintMain,
    glassMain: mergePartList(buckets.glass),
    darkTrimMain: mergePartList(buckets.dark),
    chromeMain: mergePartList(buckets.chrome),
    headlightMain: mergePartList(buckets.headlight),
    accentMain: buckets.accent.length > 0 ? mergePartList(buckets.accent) : null,
    detailPaint,
    detailDarkTrim: mergePartList(buckets.detailDark),
    detailChrome: mergePartList(buckets.detailChrome),
    sunroofGlass,
    sunroofBezel,
  };

  for (const tg of tempGeos) tg.dispose();
  return result;
}

const LIGHTBAR_COLOR_TABLE: Record<
  Exclude<LightbarKind, 'none'>,
  { leftHex: number; rightHex: number; doublePulse?: boolean }
> = {
  'police-rb': { leftHex: 0xff1e38, rightHex: 0x1d7bff },
  'fire-red': { leftHex: 0xff2424, rightHex: 0xfff5e6 },
  'ambulance-rbw': { leftHex: 0xff1e38, rightHex: 0x93c5fd },
  'amber-hazard': { leftHex: 0xffaa00, rightHex: 0xffc83d, doublePulse: true },
};

export function createLightbarRig(
  scene: THREE.Scene,
  racers: RacerState[],
  allowDynamicLights: boolean,
): LightbarRigHandle {
  const group = new THREE.Group();
  scene.add(group);
  const disposables: Array<{ dispose: () => void }> = [];

  const racerIndices: number[] = [];
  for (let i = 0; i < racers.length; i++) {
    const lb = racers[i].customization.lightbar;
    if (lb && lb !== 'none') {
      racerIndices.push(i);
    }
  }

  let baseMesh: THREE.InstancedMesh | null = null;
  let leftLensMesh: THREE.InstancedMesh | null = null;
  let rightLensMesh: THREE.InstancedMesh | null = null;

  if (racerIndices.length > 0) {
    const baseGeo = new THREE.BoxGeometry(0.42, 0.036, 0.11);
    const lensGeo = new THREE.BoxGeometry(0.185, 0.058, 0.105);
    const baseMat = new THREE.MeshStandardMaterial({
      color: 0x181c24,
      metalness: 0.35,
      roughness: 0.55,
    });
    const lensMat = new THREE.MeshBasicMaterial({
      color: 0xffffff,
      toneMapped: false,
    });
    disposables.push(baseGeo, lensGeo, baseMat, lensMat);

    baseMesh = new THREE.InstancedMesh(baseGeo, baseMat, racerIndices.length);
    leftLensMesh = new THREE.InstancedMesh(lensGeo, lensMat, racerIndices.length);
    rightLensMesh = new THREE.InstancedMesh(lensGeo, lensMat, racerIndices.length);
    baseMesh.frustumCulled = false;
    leftLensMesh.frustumCulled = false;
    rightLensMesh.frustumCulled = false;

    for (let k = 0; k < racerIndices.length; k++) {
      baseMesh.setMatrixAt(k, _zeroMat);
      leftLensMesh.setMatrixAt(k, _zeroMat);
      rightLensMesh.setMatrixAt(k, _zeroMat);
      leftLensMesh.setColorAt(k, _leftColor.setHex(0xff1e38));
      rightLensMesh.setColorAt(k, _rightColor.setHex(0x1d7bff));
    }
    baseMesh.instanceMatrix.needsUpdate = true;
    leftLensMesh.instanceMatrix.needsUpdate = true;
    rightLensMesh.instanceMatrix.needsUpdate = true;
    if (leftLensMesh.instanceColor) leftLensMesh.instanceColor.needsUpdate = true;
    if (rightLensMesh.instanceColor) rightLensMesh.instanceColor.needsUpdate = true;

    group.add(baseMesh, leftLensMesh, rightLensMesh);
    disposables.push(baseMesh, leftLensMesh, rightLensMesh);
  }

  const pointLights: THREE.PointLight[] = [];
  if (allowDynamicLights && racerIndices.length > 0) {
    for (let i = 0; i < 2; i++) {
      const light = new THREE.PointLight(0xff1e38, 0, 15, 1.5);
      light.visible = false;
      group.add(light);
      pointLights.push(light);
    }
  }

  return {
    group,
    racerIndices,
    baseMesh,
    leftLensMesh,
    rightLensMesh,
    pointLights,
    dispose: () => {
      scene.remove(group);
      for (const d of disposables) d.dispose();
    },
  };
}

export function updateLightbarFlashing(
  rig: LightbarRigHandle,
  elapsedVisual: number,
  racers: RacerState[],
  bodyMatrices: THREE.Matrix4[],
  visibleFlags: Uint8Array,
  cameraPos: THREE.Vector3,
  lightingMode: LightingMode,
  emergencyLightsEnabled: boolean,
  allowDynamicLights: boolean,
): void {
  const { racerIndices, baseMesh, leftLensMesh, rightLensMesh, pointLights } = rig;
  if (racerIndices.length === 0 || !baseMesh || !leftLensMesh || !rightLensMesh) {
    return;
  }

  const activeIntensity = !emergencyLightsEnabled
    ? 0
    : lightingMode === 'day'
      ? 1.8
      : 3.4;

  // Track top-2 closest active emergency racers for pooled PointLights (zero allocations)
  let bestIdx0 = -1;
  let bestDist0 = Infinity;
  let bestIdx1 = -1;
  let bestDist1 = Infinity;

  for (let k = 0; k < racerIndices.length; k++) {
    const rIdx = racerIndices[k];
    const r = racers[rIdx];
    const lb = r?.customization.lightbar;
    if (!r || !lb || lb === 'none' || visibleFlags[rIdx] === 0) {
      baseMesh.setMatrixAt(k, _zeroMat);
      leftLensMesh.setMatrixAt(k, _zeroMat);
      rightLensMesh.setMatrixAt(k, _zeroMat);
      continue;
    }

    const anchor = getLightbarRoofPosition(r.customization.chassis);
    const bodyMat = bodyMatrices[rIdx];

    _localMat.makeTranslation(0, anchor.y, anchor.z);
    _worldMat.multiplyMatrices(bodyMat, _localMat);
    baseMesh.setMatrixAt(k, _worldMat);

    _localMat.makeTranslation(-0.105, anchor.y + 0.032, anchor.z);
    _worldMat.multiplyMatrices(bodyMat, _localMat);
    leftLensMesh.setMatrixAt(k, _worldMat);

    _localMat.makeTranslation(0.105, anchor.y + 0.032, anchor.z);
    _worldMat.multiplyMatrices(bodyMat, _localMat);
    rightLensMesh.setMatrixAt(k, _worldMat);

    const spec = LIGHTBAR_COLOR_TABLE[lb];
    const phaseWave = Math.sin(elapsedVisual * 18 + k * 0.9);
    const leftOn = spec.doublePulse
      ? Math.sin(elapsedVisual * 16 + k * 0.7) > 0.1
      : phaseWave > 0;
    const rightOn = spec.doublePulse ? leftOn : !leftOn;

    if (!emergencyLightsEnabled) {
      _leftColor.setHex(spec.leftHex).multiplyScalar(0.28);
      _rightColor.setHex(spec.rightHex).multiplyScalar(0.28);
    } else {
      const dimScale = lightingMode === 'day' ? 0.32 : 0.22;
      _leftColor.setHex(spec.leftHex).multiplyScalar(leftOn ? activeIntensity : dimScale);
      _rightColor.setHex(spec.rightHex).multiplyScalar(rightOn ? activeIntensity : dimScale);
    }
    leftLensMesh.setColorAt(k, _leftColor);
    rightLensMesh.setColorAt(k, _rightColor);

    if (emergencyLightsEnabled && allowDynamicLights && pointLights.length > 0) {
      const dx = r.pos.x - cameraPos.x;
      const dy = r.pos.y - cameraPos.y;
      const dz = r.pos.z - cameraPos.z;
      const distSq = dx * dx + dy * dy + dz * dz;
      if (distSq < bestDist0) {
        bestDist1 = bestDist0;
        bestIdx1 = bestIdx0;
        bestDist0 = distSq;
        bestIdx0 = k;
      } else if (distSq < bestDist1) {
        bestDist1 = distSq;
        bestIdx1 = k;
      }
    }
  }

  baseMesh.instanceMatrix.needsUpdate = true;
  leftLensMesh.instanceMatrix.needsUpdate = true;
  rightLensMesh.instanceMatrix.needsUpdate = true;
  if (leftLensMesh.instanceColor) leftLensMesh.instanceColor.needsUpdate = true;
  if (rightLensMesh.instanceColor) rightLensMesh.instanceColor.needsUpdate = true;

  const dynIntensity = lightingMode === 'night' ? 9.5 : lightingMode === 'sunset' ? 5.5 : 2.2;
  for (let p = 0; p < pointLights.length; p++) {
    const light = pointLights[p];
    const slotK = p === 0 ? bestIdx0 : bestIdx1;
    if (!emergencyLightsEnabled || !allowDynamicLights || slotK < 0) {
      light.visible = false;
      light.intensity = 0;
      continue;
    }
    const rIdx = racerIndices[slotK];
    const r = racers[rIdx];
    const lb = r.customization.lightbar;
    if (!lb || lb === 'none') {
      light.visible = false;
      continue;
    }
    const spec = LIGHTBAR_COLOR_TABLE[lb];
    const anchor = getLightbarRoofPosition(r.customization.chassis);
    _lightPos.set(0, anchor.y + 0.35, anchor.z).applyMatrix4(bodyMatrices[rIdx]);
    light.position.copy(_lightPos);
    const leftPhase = Math.sin(elapsedVisual * 18 + slotK * 0.9) > 0;
    light.color.setHex(leftPhase ? spec.leftHex : spec.rightHex);
    light.intensity = dynIntensity;
    light.visible = true;
  }
}

export function attachStandaloneLightbar(
  bodyPivot: THREE.Group,
  custom: CarCustomization,
  disposables: Array<{ dispose: () => void }>,
): void {
  const lb = custom.lightbar;
  if (!lb || lb === 'none') return;
  const spec = LIGHTBAR_COLOR_TABLE[lb];
  const anchor = getLightbarRoofPosition(custom.chassis);

  const baseGeo = new THREE.BoxGeometry(0.42, 0.036, 0.11);
  const lensGeo = new THREE.BoxGeometry(0.185, 0.058, 0.105);
  const baseMat = new THREE.MeshStandardMaterial({ color: 0x181c24, roughness: 0.55, metalness: 0.35 });
  const leftMat = new THREE.MeshStandardMaterial({
    color: spec.leftHex,
    emissive: spec.leftHex,
    emissiveIntensity: 1.8,
    roughness: 0.2,
  });
  const rightMat = new THREE.MeshStandardMaterial({
    color: spec.rightHex,
    emissive: spec.rightHex,
    emissiveIntensity: 1.8,
    roughness: 0.2,
  });
  disposables.push(baseGeo, lensGeo, baseMat, leftMat, rightMat);

  const baseMesh = new THREE.Mesh(baseGeo, baseMat);
  baseMesh.position.set(0, anchor.y, anchor.z);
  const leftMesh = new THREE.Mesh(lensGeo, leftMat);
  leftMesh.position.set(-0.105, anchor.y + 0.032, anchor.z);
  const rightMesh = new THREE.Mesh(lensGeo, rightMat);
  rightMesh.position.set(0.105, anchor.y + 0.032, anchor.z);
  bodyPivot.add(baseMesh, leftMesh, rightMesh);
}
