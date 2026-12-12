import * as THREE from 'three';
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

let sharedContactShadowTex: THREE.CanvasTexture | null = null;
function getContactShadowTexture(): THREE.CanvasTexture {
  if (!sharedContactShadowTex) {
    sharedContactShadowTex = createContactShadowTexture();
  }
  return sharedContactShadowTex;
}

/**
 * Builds a sharp, multi-part (10-12 distinct parts) 1:64 die-cast HotWheels car THREE.Group.
 * Local coordinates: +Z is FORWARD, +Y is UP, +X is LEFT (matching Three.js lookAt/matrix basis).
 * Bottom of tires rests strictly at y = 0 for exact track contact.
 */
export function buildDieCastCarMesh(
  custom: CarCustomization,
  maxAniso: number,
): CarMeshHandle {
  const disposables: Array<{ dispose: () => void }> = [];
  const root = new THREE.Group();
  const bodyPivot = new THREE.Group();
  root.add(bodyPivot);

  // 1. Spectraflame clearcoat metallic die-cast body material
  const liveryTex = createCarLiveryTexture(
    custom.paintHex,
    custom.accentHex,
    custom.livery,
    maxAniso,
  );
  disposables.push(liveryTex);

  const paintMat = new THREE.MeshPhysicalMaterial({
    color: 0xffffff,
    map: liveryTex,
    metalness: 0.74,
    roughness: 0.18,
    clearcoat: 1.0,
    clearcoatRoughness: 0.05,
    envMapIntensity: 1.55,
  });

  const chromeMat = new THREE.MeshStandardMaterial({
    color: 0xe2e8f0,
    metalness: 0.95,
    roughness: 0.12,
    envMapIntensity: 1.45,
  });

  const darkTrimMat = new THREE.MeshStandardMaterial({
    color: 0x181c24,
    metalness: 0.25,
    roughness: 0.65,
  });

  const glassMat = new THREE.MeshPhysicalMaterial({
    color: new THREE.Color(custom.windowTintHex || '#0F1B2E'),
    metalness: 0.34,
    roughness: 0.05,
    clearcoat: 1.0,
    clearcoatRoughness: 0.03,
    envMapIntensity: 1.85,
  });

  const headlightMat = new THREE.MeshStandardMaterial({
    color: 0xffffff,
    emissive: 0xfff8dc,
    emissiveIntensity: 1.2,
    roughness: 0.1,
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

  disposables.push(paintMat, chromeMat, darkTrimMat, glassMat, headlightMat, taillightMat, accentMat);

  // 2. Chrome die-cast baseplate chassis (every real HotWheels has a stamped metal underside!)
  const baseGeo = new THREE.BoxGeometry(0.58, 0.075, 1.32);
  disposables.push(baseGeo);
  const baseMesh = new THREE.Mesh(baseGeo, chromeMat);
  baseMesh.position.set(0, 0.125, 0);
  baseMesh.castShadow = true;
  bodyPivot.add(baseMesh);

  // Front aerodynamic splitter & rear diffuser
  const splitterGeo = new THREE.BoxGeometry(0.62, 0.035, 0.16);
  disposables.push(splitterGeo);
  const splitter = new THREE.Mesh(splitterGeo, darkTrimMat);
  splitter.position.set(0, 0.095, 0.62);
  bodyPivot.add(splitter);

  const diffuserGeo = new THREE.BoxGeometry(0.56, 0.06, 0.14);
  disposables.push(diffuserGeo);
  const diffuser = new THREE.Mesh(diffuserGeo, darkTrimMat);
  diffuser.position.set(0, 0.11, -0.62);
  bodyPivot.add(diffuser);

  // 3. Sculpted two-tier HotWheels casting: muscular lower body + taller beveled greenhouse cabin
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
  const extrudeGeo = new THREE.ExtrudeGeometry(bodyShape, {
    depth: bodyWidth,
    bevelEnabled: true,
    bevelThickness: 0.032,
    bevelSize: 0.022,
    bevelSegments: 2,
  });
  // ExtrudeGeometry extrudes along +Z from XY shape; rotate so X becomes +Z (forward) and depth centers on X!
  extrudeGeo.rotateY(-Math.PI / 2);
  extrudeGeo.translate(bodyWidth * 0.5, 0, 0);

  // Project clean top-down planar UVs so stripes/flames/checkers align sharply along car length!
  const posAttr = extrudeGeo.attributes.position;
  const uvArr = new Float32Array(posAttr.count * 2);
  for (let i = 0; i < posAttr.count; i++) {
    const px = posAttr.getX(i);
    const pz = posAttr.getZ(i);
    uvArr[i * 2] = (px + 0.35) / 0.7;
    uvArr[i * 2 + 1] = (0.7 - pz) / 1.4;
  }
  extrudeGeo.setAttribute('uv', new THREE.BufferAttribute(uvArr, 2));
  extrudeGeo.computeVertexNormals();
  disposables.push(extrudeGeo);

  const mainBody = new THREE.Mesh(extrudeGeo, paintMat);
  mainBody.castShadow = true;
  mainBody.receiveShadow = true;
  bodyPivot.add(mainBody);

  // 4. Sculpted flared fender arches (adds rich die-cast width and shoulder silhouette!)
  const fenderGeo = new THREE.BoxGeometry(0.11, 0.14, 0.34);
  disposables.push(fenderGeo);
  const fenderPositions: Array<[number, number, number]> = [
    [-0.27, 0.21, 0.4],
    [0.27, 0.21, 0.4],
    [-0.28, 0.22, -0.4],
    [0.28, 0.22, -0.4],
  ];
  for (const [fx, fy, fz] of fenderPositions) {
    const fender = new THREE.Mesh(fenderGeo, paintMat);
    fender.position.set(fx, fy, fz);
    fender.castShadow = true;
    bodyPivot.add(fender);
  }

  // 5. Prominent two-tier greenhouse cabin (seamless glossy tinted front/rear windshields + side windows)
  const cabinShape = new THREE.Shape();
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

  cabinShape.moveTo(cabinSpec.pts[0][0], cabinSpec.pts[0][1]);
  for (let i = 1; i < cabinSpec.pts.length; i++) {
    cabinShape.lineTo(cabinSpec.pts[i][0], cabinSpec.pts[i][1]);
  }
  cabinShape.closePath();

  const cabinGeo = new THREE.ExtrudeGeometry(cabinShape, {
    depth: cabinSpec.cabinW,
    bevelEnabled: true,
    bevelThickness: 0.026,
    bevelSize: 0.02,
    bevelSegments: 2,
  });
  cabinGeo.rotateY(-Math.PI / 2);
  cabinGeo.translate(cabinSpec.cabinW * 0.5, 0, 0);
  cabinGeo.computeVertexNormals();

  const roofCapGeo = new THREE.BoxGeometry(cabinSpec.cabinW + 0.024, 0.03, cabinSpec.roofLen);
  const pillarGeo = new THREE.BoxGeometry(0.026, 0.23, 0.028);
  const bPillarGeo = new THREE.BoxGeometry(0.024, 0.18, 0.026);
  disposables.push(cabinGeo, roofCapGeo, pillarGeo, bPillarGeo);

  const cabinMesh = new THREE.Mesh(cabinGeo, glassMat);
  cabinMesh.castShadow = true;
  cabinMesh.receiveShadow = true;
  bodyPivot.add(cabinMesh);

  const roofCap = new THREE.Mesh(roofCapGeo, paintMat);
  roofCap.position.set(0, cabinSpec.roofY, cabinSpec.roofZ);
  roofCap.castShadow = true;
  bodyPivot.add(roofCap);

  const pillarSideX = cabinSpec.cabinW * 0.5 + 0.015;
  for (const side of [-1, 1]) {
    const aPillar = new THREE.Mesh(pillarGeo, paintMat);
    aPillar.position.set(side * pillarSideX, 0.385, cabinSpec.aZ);
    aPillar.rotation.x = cabinSpec.aRotX;
    bodyPivot.add(aPillar);

    const cPillar = new THREE.Mesh(pillarGeo, paintMat);
    cPillar.position.set(side * pillarSideX, 0.385, cabinSpec.cZ);
    cPillar.rotation.x = cabinSpec.cRotX;
    bodyPivot.add(cPillar);

    const bPillar = new THREE.Mesh(bPillarGeo, darkTrimMat);
    bPillar.position.set(side * (pillarSideX + 0.004), 0.39, cabinSpec.bZ);
    bodyPivot.add(bPillar);
  }

  if (custom.hasSunroof) {
    const bezelGeo = new THREE.BoxGeometry(cabinSpec.cabinW * 0.7, 0.016, cabinSpec.roofLen * 0.68);
    const sunroofGeo = new THREE.BoxGeometry(cabinSpec.cabinW * 0.58, 0.02, cabinSpec.roofLen * 0.56);
    disposables.push(bezelGeo, sunroofGeo);

    const bezel = new THREE.Mesh(bezelGeo, darkTrimMat);
    bezel.position.set(0, cabinSpec.roofY + 0.013, cabinSpec.roofZ);
    bodyPivot.add(bezel);

    const sunroof = new THREE.Mesh(sunroofGeo, glassMat);
    sunroof.position.set(0, cabinSpec.roofY + 0.017, cabinSpec.roofZ);
    bodyPivot.add(sunroof);
  }

  // 5b. Sculpted side doors, shut-line seams, chrome handles & wing mirrors
  const doorVSeamGeo = new THREE.BoxGeometry(0.014, 0.135, 0.016);
  const doorHSeamGeo = new THREE.BoxGeometry(0.014, 0.014, 0.44);
  const handleGeo = new THREE.BoxGeometry(0.024, 0.018, 0.068);
  const mirrorStemGeo = new THREE.BoxGeometry(0.045, 0.022, 0.024);
  const mirrorPodGeo = new THREE.BoxGeometry(0.055, 0.036, 0.045);
  disposables.push(doorVSeamGeo, doorHSeamGeo, handleGeo, mirrorStemGeo, mirrorPodGeo);

  const doorSideX = bodyWidth * 0.5 + 0.033;
  const doorCenterZ = custom.chassis === 'twin-mill' ? -0.14 : -0.02;
  for (const side of [-1, 1]) {
    const frontSeam = new THREE.Mesh(doorVSeamGeo, darkTrimMat);
    frontSeam.position.set(side * doorSideX, 0.21, doorCenterZ + 0.21);
    bodyPivot.add(frontSeam);

    const rearSeam = new THREE.Mesh(doorVSeamGeo, darkTrimMat);
    rearSeam.position.set(side * doorSideX, 0.21, doorCenterZ - 0.22);
    bodyPivot.add(rearSeam);

    const sillSeam = new THREE.Mesh(doorHSeamGeo, darkTrimMat);
    sillSeam.position.set(side * doorSideX, 0.145, doorCenterZ - 0.005);
    bodyPivot.add(sillSeam);

    const handle = new THREE.Mesh(handleGeo, chromeMat);
    handle.position.set(side * (doorSideX + 0.006), 0.255, doorCenterZ - 0.11);
    bodyPivot.add(handle);

    const stem = new THREE.Mesh(mirrorStemGeo, darkTrimMat);
    stem.position.set(side * (doorSideX + 0.018), 0.295, doorCenterZ + 0.19);
    bodyPivot.add(stem);

    const mirror = new THREE.Mesh(mirrorPodGeo, paintMat);
    mirror.position.set(side * (doorSideX + 0.042), 0.305, doorCenterZ + 0.18);
    bodyPivot.add(mirror);
  }

  // 6. Signature Chassis Hardware (Secondary & Accent silhouettes!)
  if (custom.chassis === 'twin-mill') {
    // Iconic dual exposed chrome supercharger blowers protruding from the hood!
    const blowerGeo = new THREE.BoxGeometry(0.13, 0.13, 0.32);
    const scoopGeo = new THREE.CylinderGeometry(0.04, 0.05, 0.1, 12);
    scoopGeo.rotateX(Math.PI / 2);
    disposables.push(blowerGeo, scoopGeo);
    for (const side of [-1, 1]) {
      const blower = new THREE.Mesh(blowerGeo, chromeMat);
      blower.position.set(side * 0.145, 0.33, 0.34);
      blower.castShadow = true;
      bodyPivot.add(blower);

      const scoop = new THREE.Mesh(scoopGeo, accentMat);
      scoop.position.set(side * 0.145, 0.38, 0.46);
      bodyPivot.add(scoop);
    }
  } else if (custom.chassis === 'apex-proto') {
    // Le Mans dorsal shark fin + low sweeping GT rear wing
    const finGeo = new THREE.BoxGeometry(0.03, 0.13, 0.26);
    const wingGeo = new THREE.BoxGeometry(0.62, 0.032, 0.15);
    const strutGeo = new THREE.BoxGeometry(0.03, 0.14, 0.08);
    disposables.push(finGeo, wingGeo, strutGeo);

    const fin = new THREE.Mesh(finGeo, accentMat);
    fin.position.set(0, 0.42, -0.44);
    bodyPivot.add(fin);

    const wing = new THREE.Mesh(wingGeo, darkTrimMat);
    wing.position.set(0, 0.41, -0.6);
    wing.rotation.x = 0.12;
    bodyPivot.add(wing);

    for (const side of [-1, 1]) {
      const strut = new THREE.Mesh(strutGeo, chromeMat);
      strut.position.set(side * 0.24, 0.33, -0.58);
      bodyPivot.add(strut);
    }
  } else {
    // Baja GT: tall twin-strut spoiler + roof scoop
    const wingGeo = new THREE.BoxGeometry(0.66, 0.038, 0.17);
    const endplateGeo = new THREE.BoxGeometry(0.028, 0.13, 0.19);
    const strutGeo = new THREE.BoxGeometry(0.035, 0.18, 0.07);
    const scoopGeo = new THREE.BoxGeometry(0.18, 0.06, 0.2);
    disposables.push(wingGeo, endplateGeo, strutGeo, scoopGeo);

    const wing = new THREE.Mesh(wingGeo, accentMat);
    wing.position.set(0, 0.53, -0.58);
    wing.rotation.x = 0.14;
    bodyPivot.add(wing);

    const scoop = new THREE.Mesh(scoopGeo, darkTrimMat);
    scoop.position.set(0, 0.562, custom.hasSunroof ? -0.24 : -0.04);
    if (custom.hasSunroof) scoop.scale.set(0.8, 0.75, 0.55);
    bodyPivot.add(scoop);

    for (const side of [-1, 1]) {
      const strut = new THREE.Mesh(strutGeo, darkTrimMat);
      strut.position.set(side * 0.22, 0.42, -0.56);
      bodyPivot.add(strut);
      const plate = new THREE.Mesh(endplateGeo, paintMat);
      plate.position.set(side * 0.33, 0.52, -0.58);
      bodyPivot.add(plate);
    }
  }

  // 7. Crisp headlights, rear taillight bar, and twin chrome exhaust tips
  const hlGeo = new THREE.BoxGeometry(0.14, 0.05, 0.04);
  const tlGeo = new THREE.BoxGeometry(0.48, 0.045, 0.04);
  const exhaustGeo = new THREE.CylinderGeometry(0.032, 0.032, 0.12, 10);
  exhaustGeo.rotateX(Math.PI / 2);
  disposables.push(hlGeo, tlGeo, exhaustGeo);

  for (const side of [-1, 1]) {
    const hl = new THREE.Mesh(hlGeo, headlightMat);
    hl.position.set(side * 0.2, 0.2, 0.66);
    bodyPivot.add(hl);

    const ex = new THREE.Mesh(exhaustGeo, chromeMat);
    ex.position.set(side * 0.14, 0.11, -0.68);
    bodyPivot.add(ex);
  }
  const tl = new THREE.Mesh(tlGeo, taillightMat);
  tl.position.set(0, 0.23, -0.66);
  bodyPivot.add(tl);

  // 8. Four Detailed Multi-Part Wheels (matte rubber tire + metallic rim + optional Redline ring!)
  const tireMat = new THREE.MeshStandardMaterial({
    color: 0x161920,
    roughness: 0.86,
    metalness: 0.06,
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
  const redlineMat = new THREE.MeshStandardMaterial({
    color: 0xe11d48,
    roughness: 0.3,
    metalness: 0.2,
  });
  disposables.push(tireMat, rimMat, redlineMat);

  const tireGeo = new THREE.CylinderGeometry(0.165, 0.165, 0.125, 18);
  tireGeo.rotateZ(Math.PI / 2);
  const rimGeo = new THREE.CylinderGeometry(0.11, 0.11, 0.132, 14);
  rimGeo.rotateZ(Math.PI / 2);
  const spokeGeo = new THREE.BoxGeometry(0.138, 0.18, 0.026);
  const redRingGeo = new THREE.TorusGeometry(0.13, 0.012, 8, 20);
  redRingGeo.rotateY(Math.PI / 2);
  disposables.push(tireGeo, rimGeo, spokeGeo, redRingGeo);

  const wheels: THREE.Object3D[] = [];
  const wheelCoords: Array<[number, number, number, number]> = [
    [-0.31, 0.165, 0.41, 1.0],
    [0.31, 0.165, 0.41, 1.0],
    [-0.32, 0.18, -0.4, 1.08], // Classic HotWheels slightly meatier rear wheels!
    [0.32, 0.18, -0.4, 1.08],
  ];

  for (const [wx, wy, wz, sc] of wheelCoords) {
    const wheelGroup = new THREE.Group();
    wheelGroup.position.set(wx, wy, wz);
    wheelGroup.scale.setScalar(sc);

    const tire = new THREE.Mesh(tireGeo, tireMat);
    tire.castShadow = true;
    wheelGroup.add(tire);

    const rim = new THREE.Mesh(rimGeo, rimMat);
    wheelGroup.add(rim);

    // Spoke cross pattern (makes wheel rotation visibly crisp!)
    if (custom.wheels !== 'aero-disc') {
      const sp1 = new THREE.Mesh(spokeGeo, darkTrimMat);
      wheelGroup.add(sp1);
      const sp2 = new THREE.Mesh(spokeGeo, darkTrimMat);
      sp2.rotation.x = Math.PI / 2;
      wheelGroup.add(sp2);
    }

    if (custom.wheels === 'redline') {
      const ringOut = new THREE.Mesh(redRingGeo, redlineMat);
      ringOut.position.x = wx > 0 ? 0.064 : -0.064;
      wheelGroup.add(ringOut);
    }

    root.add(wheelGroup);
    wheels.push(wheelGroup);
  }

  // 9. Soft Contact Shadow Plane directly under car for razor-sharp Trackmania grounding
  const shadowGeo = new THREE.PlaneGeometry(0.95, 1.65);
  shadowGeo.rotateX(-Math.PI / 2);
  const shadowMat = new THREE.MeshBasicMaterial({
    map: getContactShadowTexture(),
    transparent: true,
    opacity: 0.6,
    depthWrite: false,
    polygonOffset: true,
    polygonOffsetFactor: -2,
    polygonOffsetUnits: -2,
  });
  disposables.push(shadowGeo, shadowMat);
  const shadowMesh = new THREE.Mesh(shadowGeo, shadowMat);
  shadowMesh.position.set(0, 0.015, 0);
  root.add(shadowMesh);

  // 10. Dual-layer additive rear exhaust flame cones (outer cyan-orange + hot white-gold core)
  const flameGeo = new THREE.ConeGeometry(0.06, 0.38, 8);
  flameGeo.rotateX(-Math.PI / 2);
  flameGeo.translate(0, 0, -0.19);
  const flameMat = new THREE.MeshBasicMaterial({
    color: 0x38bdf8,
    transparent: true,
    opacity: 0.86,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  });
  const flameCoreGeo = new THREE.ConeGeometry(0.032, 0.24, 8);
  flameCoreGeo.rotateX(-Math.PI / 2);
  flameCoreGeo.translate(0, 0, -0.12);
  const flameCoreMat = new THREE.MeshBasicMaterial({
    color: 0xfffbeb,
    transparent: true,
    opacity: 0.95,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  });
  disposables.push(flameGeo, flameMat, flameCoreGeo, flameCoreMat);
  const exhaustFlames: THREE.Mesh[] = [];
  for (const side of [-1, 1]) {
    const flame = new THREE.Mesh(flameGeo, flameMat);
    flame.position.set(side * 0.14, 0.12, -0.66);
    flame.visible = false;
    const core = new THREE.Mesh(flameCoreGeo, flameCoreMat);
    flame.add(core);
    bodyPivot.add(flame);
    exhaustFlames.push(flame);
  }

  return {
    group: root,
    bodyPivot,
    wheels,
    shadowMesh,
    exhaustFlames,
    taillightMat,
    suspensionOffset: 0,
    dispose: () => {
      for (const d of disposables) {
        d.dispose();
      }
    },
  };
}
