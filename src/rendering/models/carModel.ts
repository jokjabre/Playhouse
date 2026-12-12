import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import type { CarCustomization } from '../../types';
import { createCarLiveryTexture, createContactShadowTexture } from '../textures';

export interface CarMeshHandle {
  group: THREE.Group;
  bodyPivot: THREE.Group;
  wheels: THREE.Object3D[];
  shadowMesh: THREE.Mesh;
  exhaustFlames: THREE.Mesh[];
  taillightMat: THREE.MeshStandardMaterial;
  suspensionOffset: number;
  dispose: () => void;
}

export interface CarMeshBuildOptions {
  usePhysicalPaint?: boolean;
  liverySize?: number;
}

interface SharedCarAssets {
  chromeMat: THREE.MeshStandardMaterial;
  darkTrimMat: THREE.MeshStandardMaterial;
  headlightMat: THREE.MeshStandardMaterial;
  tireMat: THREE.MeshStandardMaterial;
  redlineMat: THREE.MeshStandardMaterial;
  flameMat: THREE.MeshBasicMaterial;
  flameCoreMat: THREE.MeshBasicMaterial;
  shadowMat: THREE.MeshBasicMaterial;
  shadowGeo: THREE.PlaneGeometry;
}

let sharedCarAssets: SharedCarAssets | null = null;

function getSharedCarMaterials(): SharedCarAssets {
  if (sharedCarAssets) return sharedCarAssets;

  const shadowGeo = new THREE.PlaneGeometry(0.95, 1.65);
  shadowGeo.rotateX(-Math.PI / 2);

  sharedCarAssets = {
    chromeMat: new THREE.MeshStandardMaterial({
      color: 0xe2e8f0,
      metalness: 0.95,
      roughness: 0.12,
      envMapIntensity: 1.45,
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
      roughness: 0.1,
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
  };
  return sharedCarAssets;
}

const _m4 = new THREE.Matrix4();
const _pos = new THREE.Vector3();
const _quat = new THREE.Quaternion();
const _euler = new THREE.Euler();
const _scale = new THREE.Vector3();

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
    uvArr[i * 2] = (px + 0.35) / 0.7;
    uvArr[i * 2 + 1] = (0.7 - pz) / 1.4;
  }
  geo.setAttribute('uv', new THREE.BufferAttribute(uvArr, 2));
}

function buildAxleGroup(
  wheelsType: CarCustomization['wheels'],
  halfTrackX: number,
  y: number,
  z: number,
  scale: number,
  shared: SharedCarAssets,
  rimMat: THREE.MeshStandardMaterial,
  tireGeo: THREE.BufferGeometry,
  rimGeo: THREE.BufferGeometry,
  spokeGeo: THREE.BufferGeometry,
  redRingGeo: THREE.BufferGeometry,
  disposables: Array<{ dispose: () => void }>,
): THREE.Group {
  const axle = new THREE.Group();
  axle.position.set(0, y, z);
  axle.scale.setScalar(scale);

  const darkParts: THREE.BufferGeometry[] = [];
  const rimParts: THREE.BufferGeometry[] = [];
  const redlineParts: THREE.BufferGeometry[] = [];

  for (const side of [-1, 1]) {
    const wx = side * halfTrackX;
    darkParts.push(prepareForMerge(tireGeo, composeTransform(wx, 0, 0)));
    rimParts.push(prepareForMerge(rimGeo, composeTransform(wx, 0, 0)));

    if (wheelsType !== 'aero-disc') {
      darkParts.push(prepareForMerge(spokeGeo, composeTransform(wx, 0, 0)));
      darkParts.push(prepareForMerge(spokeGeo, composeTransform(wx, 0, 0, Math.PI / 2, 0, 0)));
    }
    if (wheelsType === 'redline') {
      redlineParts.push(prepareForMerge(redRingGeo, composeTransform(wx + side * 0.064, 0, 0)));
    }
  }

  const mergedTires = mergePartList(darkParts);
  const mergedRims = mergePartList(rimParts);
  disposables.push(mergedTires, mergedRims);

  axle.add(new THREE.Mesh(mergedTires, shared.tireMat));
  axle.add(new THREE.Mesh(mergedRims, rimMat));

  if (redlineParts.length > 0) {
    const mergedRedline = mergePartList(redlineParts);
    disposables.push(mergedRedline);
    axle.add(new THREE.Mesh(mergedRedline, shared.redlineMat));
  }

  return axle;
}

/**
 * Builds a sharp, multi-part 1:64 die-cast HotWheels car THREE.Group with
 * material-batched geometry merging (~10-12 draw calls per car instead of ~58).
 * Local coordinates: +Z is FORWARD, +Y is UP, +X is LEFT.
 */
export function buildDieCastCarMesh(
  custom: CarCustomization,
  maxAniso: number,
  options: CarMeshBuildOptions = {},
): CarMeshHandle {
  const usePhysicalPaint = options.usePhysicalPaint ?? true;
  const liverySize = options.liverySize ?? 512;

  const disposables: Array<{ dispose: () => void }> = [];
  const tempGeos: THREE.BufferGeometry[] = [];
  const regTemp = <T extends THREE.BufferGeometry>(g: T): T => {
    tempGeos.push(g);
    return g;
  };

  const shared = getSharedCarMaterials();
  const root = new THREE.Group();
  const bodyPivot = new THREE.Group();
  root.add(bodyPivot);

  // 1. Per-car unique materials (livery paint, window tint, accent, taillight, wheel rim)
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
        metalness: 0.74,
        roughness: 0.18,
        clearcoat: 1.0,
        clearcoatRoughness: 0.05,
        envMapIntensity: 1.55,
      })
    : new THREE.MeshStandardMaterial({
        color: 0xffffff,
        map: liveryTex,
        metalness: 0.72,
        roughness: 0.18,
        envMapIntensity: 1.45,
      });

  const glassMat = usePhysicalPaint
    ? new THREE.MeshPhysicalMaterial({
        color: new THREE.Color(custom.windowTintHex || '#0F1B2E'),
        metalness: 0.34,
        roughness: 0.05,
        clearcoat: 1.0,
        clearcoatRoughness: 0.03,
        envMapIntensity: 1.85,
      })
    : new THREE.MeshStandardMaterial({
        color: new THREE.Color(custom.windowTintHex || '#0F1B2E'),
        metalness: 0.42,
        roughness: 0.08,
        envMapIntensity: 1.65,
      });

  const taillightMat = new THREE.MeshStandardMaterial({
    color: 0xff1e2d,
    emissive: 0xff1e2d,
    emissiveIntensity: 1.1,
    roughness: 0.2,
  });

  const accentMat = new THREE.MeshStandardMaterial({
    color: new THREE.Color(custom.accentHex),
    metalness: 0.45,
    roughness: 0.28,
  });

  const rimColor =
    custom.wheels === 'gold-mesh'
      ? 0xf4b942
      : custom.wheels === 'aero-disc'
        ? 0x38bdf8
        : 0xe2e8f0;
  const rimMat = new THREE.MeshStandardMaterial({
    color: rimColor,
    metalness: custom.wheels === 'aero-disc' ? 0.65 : 0.94,
    roughness: custom.wheels === 'aero-disc' ? 0.22 : 0.15,
  });

  disposables.push(paintMat, glassMat, taillightMat, accentMat, rimMat);

  // Geometry buckets merged by material at the end
  const paintParts: THREE.BufferGeometry[] = [];
  const glassParts: THREE.BufferGeometry[] = [];
  const darkTrimParts: THREE.BufferGeometry[] = [];
  const chromeParts: THREE.BufferGeometry[] = [];
  const accentParts: THREE.BufferGeometry[] = [];
  const headlightParts: THREE.BufferGeometry[] = [];

  // 2. Chrome die-cast baseplate chassis, front splitter & rear diffuser
  chromeParts.push(
    prepareForMerge(regTemp(new THREE.BoxGeometry(0.58, 0.075, 1.32)), composeTransform(0, 0.125, 0)),
  );
  darkTrimParts.push(
    prepareForMerge(regTemp(new THREE.BoxGeometry(0.62, 0.035, 0.16)), composeTransform(0, 0.095, 0.62)),
  );
  darkTrimParts.push(
    prepareForMerge(regTemp(new THREE.BoxGeometry(0.56, 0.06, 0.14)), composeTransform(0, 0.11, -0.62)),
  );

  // 3. Sculpted two-tier HotWheels lower body
  const bodyShape = new THREE.Shape();
  if (custom.chassis === 'apex-proto') {
    bodyShape.moveTo(-0.66, 0.12);
    bodyShape.lineTo(0.68, 0.12);
    bodyShape.lineTo(0.67, 0.2);
    bodyShape.lineTo(0.48, 0.26);
    bodyShape.lineTo(0.2, 0.3);
    bodyShape.lineTo(-0.36, 0.31);
    bodyShape.lineTo(-0.64, 0.28);
    bodyShape.lineTo(-0.66, 0.18);
    bodyShape.closePath();
  } else if (custom.chassis === 'twin-mill') {
    bodyShape.moveTo(-0.66, 0.13);
    bodyShape.lineTo(0.67, 0.13);
    bodyShape.lineTo(0.67, 0.25);
    bodyShape.lineTo(0.44, 0.29);
    bodyShape.lineTo(-0.42, 0.3);
    bodyShape.lineTo(-0.64, 0.27);
    bodyShape.lineTo(-0.66, 0.19);
    bodyShape.closePath();
  } else {
    bodyShape.moveTo(-0.64, 0.13);
    bodyShape.lineTo(0.65, 0.13);
    bodyShape.lineTo(0.64, 0.27);
    bodyShape.lineTo(0.44, 0.31);
    bodyShape.lineTo(-0.44, 0.33);
    bodyShape.lineTo(-0.62, 0.29);
    bodyShape.lineTo(-0.64, 0.2);
    bodyShape.closePath();
  }

  const bodyWidth = custom.chassis === 'baja-gt' ? 0.58 : 0.54;
  const extrudeGeo = regTemp(
    new THREE.ExtrudeGeometry(bodyShape, {
      depth: bodyWidth,
      bevelEnabled: true,
      bevelThickness: 0.032,
      bevelSize: 0.022,
      bevelSegments: 2,
    }),
  );
  extrudeGeo.rotateY(-Math.PI / 2);
  extrudeGeo.translate(bodyWidth * 0.5, 0, 0);
  extrudeGeo.computeVertexNormals();
  paintParts.push(prepareForMerge(extrudeGeo));

  // 4. Sculpted flared fender arches
  const fenderGeo = regTemp(new THREE.BoxGeometry(0.11, 0.14, 0.34));
  const fenderPositions: Array<[number, number, number]> = [
    [-0.27, 0.21, 0.4],
    [0.27, 0.21, 0.4],
    [-0.28, 0.22, -0.4],
    [0.28, 0.22, -0.4],
  ];
  for (const [fx, fy, fz] of fenderPositions) {
    paintParts.push(prepareForMerge(fenderGeo, composeTransform(fx, fy, fz)));
  }

  // 5. Prominent two-tier greenhouse cabin + roof cap + pillars + optional sunroof
  const cabinSpec =
    custom.chassis === 'apex-proto'
      ? {
          cabinW: 0.4,
          roofY: 0.495,
          roofZ: -0.1,
          roofLen: 0.32,
          aZ: 0.2,
          aRotX: 0.65,
          cZ: -0.41,
          cRotX: -0.68,
          bZ: -0.1,
          pts: [
            [0.34, 0.27],
            [0.06, 0.48],
            [-0.26, 0.47],
            [-0.56, 0.28],
          ] as Array<[number, number]>,
        }
      : custom.chassis === 'twin-mill'
        ? {
            cabinW: 0.42,
            roofY: 0.505,
            roofZ: -0.26,
            roofLen: 0.24,
            aZ: -0.04,
            aRotX: 0.74,
            cZ: -0.49,
            cRotX: -0.74,
            bZ: -0.26,
            pts: [
              [0.06, 0.27],
              [-0.14, 0.49],
              [-0.38, 0.47],
              [-0.6, 0.27],
            ] as Array<[number, number]>,
          }
        : {
            cabinW: 0.46,
            roofY: 0.535,
            roofZ: -0.08,
            roofLen: 0.4,
            aZ: 0.23,
            aRotX: 0.72,
            cZ: -0.41,
            cRotX: -0.78,
            bZ: -0.08,
            pts: [
              [0.34, 0.29],
              [0.12, 0.52],
              [-0.28, 0.52],
              [-0.54, 0.31],
            ] as Array<[number, number]>,
          };

  const cabinShape = new THREE.Shape();
  cabinShape.moveTo(cabinSpec.pts[0][0], cabinSpec.pts[0][1]);
  for (let i = 1; i < cabinSpec.pts.length; i++) {
    cabinShape.lineTo(cabinSpec.pts[i][0], cabinSpec.pts[i][1]);
  }
  cabinShape.closePath();

  const cabinGeo = regTemp(
    new THREE.ExtrudeGeometry(cabinShape, {
      depth: cabinSpec.cabinW,
      bevelEnabled: true,
      bevelThickness: 0.026,
      bevelSize: 0.02,
      bevelSegments: 2,
    }),
  );
  cabinGeo.rotateY(-Math.PI / 2);
  cabinGeo.translate(cabinSpec.cabinW * 0.5, 0, 0);
  cabinGeo.computeVertexNormals();
  glassParts.push(prepareForMerge(cabinGeo));

  const roofCapGeo = regTemp(new THREE.BoxGeometry(cabinSpec.cabinW + 0.024, 0.03, cabinSpec.roofLen));
  paintParts.push(prepareForMerge(roofCapGeo, composeTransform(0, cabinSpec.roofY, cabinSpec.roofZ)));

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

  if (custom.hasSunroof) {
    const bezelGeo = regTemp(
      new THREE.BoxGeometry(cabinSpec.cabinW * 0.7, 0.016, cabinSpec.roofLen * 0.68),
    );
    const sunroofGeo = regTemp(
      new THREE.BoxGeometry(cabinSpec.cabinW * 0.58, 0.02, cabinSpec.roofLen * 0.56),
    );
    darkTrimParts.push(
      prepareForMerge(bezelGeo, composeTransform(0, cabinSpec.roofY + 0.013, cabinSpec.roofZ)),
    );
    glassParts.push(
      prepareForMerge(sunroofGeo, composeTransform(0, cabinSpec.roofY + 0.017, cabinSpec.roofZ)),
    );
  }

  // 5b. Sculpted side doors, shut-line seams, chrome handles & wing mirrors
  const doorVSeamGeo = regTemp(new THREE.BoxGeometry(0.014, 0.135, 0.016));
  const doorHSeamGeo = regTemp(new THREE.BoxGeometry(0.014, 0.014, 0.44));
  const handleGeo = regTemp(new THREE.BoxGeometry(0.024, 0.018, 0.068));
  const mirrorStemGeo = regTemp(new THREE.BoxGeometry(0.045, 0.022, 0.024));
  const mirrorPodGeo = regTemp(new THREE.BoxGeometry(0.055, 0.036, 0.045));

  const doorSideX = bodyWidth * 0.5 + 0.033;
  const doorCenterZ = custom.chassis === 'twin-mill' ? -0.14 : -0.02;
  for (const side of [-1, 1]) {
    darkTrimParts.push(
      prepareForMerge(doorVSeamGeo, composeTransform(side * doorSideX, 0.21, doorCenterZ + 0.21)),
    );
    darkTrimParts.push(
      prepareForMerge(doorVSeamGeo, composeTransform(side * doorSideX, 0.21, doorCenterZ - 0.22)),
    );
    darkTrimParts.push(
      prepareForMerge(doorHSeamGeo, composeTransform(side * doorSideX, 0.145, doorCenterZ - 0.005)),
    );
    chromeParts.push(
      prepareForMerge(handleGeo, composeTransform(side * (doorSideX + 0.006), 0.255, doorCenterZ - 0.11)),
    );
    darkTrimParts.push(
      prepareForMerge(mirrorStemGeo, composeTransform(side * (doorSideX + 0.018), 0.295, doorCenterZ + 0.19)),
    );
    paintParts.push(
      prepareForMerge(mirrorPodGeo, composeTransform(side * (doorSideX + 0.042), 0.305, doorCenterZ + 0.18)),
    );
  }

  // 6. Signature Chassis Hardware
  if (custom.chassis === 'twin-mill') {
    const blowerGeo = regTemp(new THREE.BoxGeometry(0.13, 0.13, 0.32));
    const scoopGeo = regTemp(new THREE.CylinderGeometry(0.04, 0.05, 0.1, 12));
    scoopGeo.rotateX(Math.PI / 2);
    for (const side of [-1, 1]) {
      chromeParts.push(prepareForMerge(blowerGeo, composeTransform(side * 0.145, 0.33, 0.34)));
      accentParts.push(prepareForMerge(scoopGeo, composeTransform(side * 0.145, 0.38, 0.46)));
    }
  } else if (custom.chassis === 'apex-proto') {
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
    const scoopGeo = regTemp(new THREE.BoxGeometry(0.18, 0.06, 0.2));

    accentParts.push(prepareForMerge(wingGeo, composeTransform(0, 0.53, -0.58, 0.14)));
    darkTrimParts.push(
      prepareForMerge(
        scoopGeo,
        composeTransform(
          0,
          0.562,
          custom.hasSunroof ? -0.24 : -0.04,
          0,
          0,
          0,
          custom.hasSunroof ? 0.8 : 1,
          custom.hasSunroof ? 0.75 : 1,
          custom.hasSunroof ? 0.55 : 1,
        ),
      ),
    );
    for (const side of [-1, 1]) {
      darkTrimParts.push(prepareForMerge(strutGeo, composeTransform(side * 0.22, 0.42, -0.56)));
      paintParts.push(prepareForMerge(endplateGeo, composeTransform(side * 0.33, 0.52, -0.58)));
    }
  }

  // 7. Crisp headlights, rear taillight bar, and twin chrome exhaust tips
  const hlGeo = regTemp(new THREE.BoxGeometry(0.14, 0.05, 0.04));
  const exhaustGeo = regTemp(new THREE.CylinderGeometry(0.032, 0.032, 0.12, 10));
  exhaustGeo.rotateX(Math.PI / 2);
  for (const side of [-1, 1]) {
    headlightParts.push(prepareForMerge(hlGeo, composeTransform(side * 0.2, 0.2, 0.66)));
    chromeParts.push(prepareForMerge(exhaustGeo, composeTransform(side * 0.14, 0.11, -0.68)));
  }

  const tlGeo = new THREE.BoxGeometry(0.48, 0.045, 0.04);
  disposables.push(tlGeo);
  const tl = new THREE.Mesh(tlGeo, taillightMat);
  tl.position.set(0, 0.23, -0.66);
  bodyPivot.add(tl);

  // Merge static body buckets into 1 draw call per material
  const mergedPaintGeo = mergePartList(paintParts);
  applyTopDownCarUvs(mergedPaintGeo);
  disposables.push(mergedPaintGeo);
  const paintMesh = new THREE.Mesh(mergedPaintGeo, paintMat);
  paintMesh.castShadow = true;
  paintMesh.receiveShadow = true;
  bodyPivot.add(paintMesh);

  const mergedGlassGeo = mergePartList(glassParts);
  disposables.push(mergedGlassGeo);
  const glassMesh = new THREE.Mesh(mergedGlassGeo, glassMat);
  glassMesh.castShadow = true;
  glassMesh.receiveShadow = true;
  bodyPivot.add(glassMesh);

  const mergedDarkGeo = mergePartList(darkTrimParts);
  disposables.push(mergedDarkGeo);
  bodyPivot.add(new THREE.Mesh(mergedDarkGeo, shared.darkTrimMat));

  const mergedChromeGeo = mergePartList(chromeParts);
  disposables.push(mergedChromeGeo);
  bodyPivot.add(new THREE.Mesh(mergedChromeGeo, shared.chromeMat));

  const mergedHeadlightGeo = mergePartList(headlightParts);
  disposables.push(mergedHeadlightGeo);
  bodyPivot.add(new THREE.Mesh(mergedHeadlightGeo, shared.headlightMat));

  if (accentParts.length > 0) {
    const mergedAccentGeo = mergePartList(accentParts);
    disposables.push(mergedAccentGeo);
    bodyPivot.add(new THREE.Mesh(mergedAccentGeo, accentMat));
  }

  // 8. Two rotating axle groups (merged left+right tires, rims, and optional redline rings)
  const tireGeo = regTemp(new THREE.CylinderGeometry(0.165, 0.165, 0.125, 18));
  tireGeo.rotateZ(Math.PI / 2);
  const rimGeo = regTemp(new THREE.CylinderGeometry(0.11, 0.11, 0.132, 14));
  rimGeo.rotateZ(Math.PI / 2);
  const spokeGeo = regTemp(new THREE.BoxGeometry(0.138, 0.18, 0.026));
  const redRingGeo = regTemp(new THREE.TorusGeometry(0.13, 0.012, 8, 20));
  redRingGeo.rotateY(Math.PI / 2);

  const frontAxle = buildAxleGroup(
    custom.wheels,
    0.31,
    0.165,
    0.41,
    1.0,
    shared,
    rimMat,
    tireGeo,
    rimGeo,
    spokeGeo,
    redRingGeo,
    disposables,
  );
  const rearAxle = buildAxleGroup(
    custom.wheels,
    0.32,
    0.18,
    -0.4,
    1.08,
    shared,
    rimMat,
    tireGeo,
    rimGeo,
    spokeGeo,
    redRingGeo,
    disposables,
  );
  root.add(frontAxle, rearAxle);
  const wheels: THREE.Object3D[] = [frontAxle, rearAxle];

  // 9. Shared Contact Shadow Plane
  const shadowMesh = new THREE.Mesh(shared.shadowGeo, shared.shadowMat);
  shadowMesh.position.set(0, 0.015, 0);
  root.add(shadowMesh);

  // 10. Merged dual-layer additive rear exhaust flame cones (scaled along Z)
  const flameConeGeo = regTemp(new THREE.ConeGeometry(0.06, 0.38, 8));
  flameConeGeo.rotateX(-Math.PI / 2);
  flameConeGeo.translate(0, 0, -0.19);
  const flameCoreConeGeo = regTemp(new THREE.ConeGeometry(0.032, 0.24, 8));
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
  disposables.push(outerFlameGeo, coreFlameGeo);

  const outerFlameMesh = new THREE.Mesh(outerFlameGeo, shared.flameMat);
  outerFlameMesh.position.set(0, 0.12, -0.66);
  outerFlameMesh.visible = false;
  outerFlameMesh.add(new THREE.Mesh(coreFlameGeo, shared.flameCoreMat));
  bodyPivot.add(outerFlameMesh);

  for (const tg of tempGeos) tg.dispose();

  return {
    group: root,
    bodyPivot,
    wheels,
    shadowMesh,
    exhaustFlames: [outerFlameMesh],
    taillightMat,
    suspensionOffset: 0,
    dispose: () => {
      for (const d of disposables) {
        d.dispose();
      }
    },
  };
}
