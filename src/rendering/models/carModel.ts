import * as THREE from 'three';
import type { CarCustomization } from '../../types';
import { createCarLiveryTexture, createContactShadowTexture } from '../textures';

export interface CarMeshHandle {
  group: THREE.Group;
  bodyPivot: THREE.Group;
  wheels: THREE.Object3D[];
  shadowMesh: THREE.Mesh;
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
    color: 0x0f1b2e,
    metalness: 0.2,
    roughness: 0.06,
    clearcoat: 1.0,
    envMapIntensity: 1.35,
    transparent: true,
    opacity: 0.84,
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

  // 3. Sculpted extruded side-profile silhouette unique to each chassis!
  const bodyShape = new THREE.Shape();
  if (custom.chassis === 'apex-proto') {
    // Trackmania / Le Mans hyper-prototype wedge profile
    bodyShape.moveTo(-0.66, 0.12);
    bodyShape.lineTo(0.68, 0.12);
    bodyShape.lineTo(0.66, 0.2);
    bodyShape.lineTo(0.32, 0.29);
    bodyShape.lineTo(0.05, 0.37);
    bodyShape.lineTo(-0.32, 0.36);
    bodyShape.lineTo(-0.62, 0.27);
    bodyShape.lineTo(-0.66, 0.18);
    bodyShape.closePath();
  } else if (custom.chassis === 'twin-mill') {
    // Classic HotWheels Twin-Mill muscle coupe: long sculpted hood & fastback rear
    bodyShape.moveTo(-0.66, 0.13);
    bodyShape.lineTo(0.67, 0.13);
    bodyShape.lineTo(0.67, 0.24);
    bodyShape.lineTo(0.45, 0.28);
    bodyShape.lineTo(0.02, 0.29);
    bodyShape.lineTo(-0.18, 0.38);
    bodyShape.lineTo(-0.52, 0.34);
    bodyShape.lineTo(-0.66, 0.25);
    bodyShape.closePath();
  } else {
    // Baja GT wide-body rally supercar
    bodyShape.moveTo(-0.64, 0.13);
    bodyShape.lineTo(0.65, 0.13);
    bodyShape.lineTo(0.64, 0.25);
    bodyShape.lineTo(0.34, 0.3);
    bodyShape.lineTo(0.12, 0.42);
    bodyShape.lineTo(-0.28, 0.42);
    bodyShape.lineTo(-0.56, 0.31);
    bodyShape.lineTo(-0.64, 0.24);
    bodyShape.closePath();
  }

  const bodyWidth = custom.chassis === 'baja-gt' ? 0.56 : 0.52;
  const extrudeGeo = new THREE.ExtrudeGeometry(bodyShape, {
    depth: bodyWidth,
    bevelEnabled: true,
    bevelThickness: 0.045,
    bevelSize: 0.032,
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

  // 5. Tinted wrap-around glass canopy
  const canopyGeo =
    custom.chassis === 'apex-proto'
      ? new THREE.BoxGeometry(0.36, 0.14, 0.54)
      : custom.chassis === 'twin-mill'
        ? new THREE.BoxGeometry(0.4, 0.12, 0.42)
        : new THREE.BoxGeometry(0.44, 0.15, 0.52);
  disposables.push(canopyGeo);
  const canopy = new THREE.Mesh(canopyGeo, glassMat);
  canopy.position.set(
    0,
    custom.chassis === 'baja-gt' ? 0.37 : 0.34,
    custom.chassis === 'twin-mill' ? -0.2 : -0.05,
  );
  bodyPivot.add(canopy);

  // 6. Signature Chassis Hardware (Secondary & Accent silhouettes!)
  if (custom.chassis === 'twin-mill') {
    // Iconic dual exposed chrome supercharger blowers protruding from the hood!
    const blowerGeo = new THREE.BoxGeometry(0.13, 0.13, 0.32);
    const scoopGeo = new THREE.CylinderGeometry(0.04, 0.05, 0.1, 12);
    scoopGeo.rotateX(Math.PI / 2);
    disposables.push(blowerGeo, scoopGeo);
    for (const side of [-1, 1]) {
      const blower = new THREE.Mesh(blowerGeo, chromeMat);
      blower.position.set(side * 0.145, 0.33, 0.26);
      blower.castShadow = true;
      bodyPivot.add(blower);

      const scoop = new THREE.Mesh(scoopGeo, accentMat);
      scoop.position.set(side * 0.145, 0.38, 0.38);
      bodyPivot.add(scoop);
    }
  } else if (custom.chassis === 'apex-proto') {
    // Le Mans dorsal shark fin + low sweeping GT rear wing
    const finGeo = new THREE.BoxGeometry(0.03, 0.14, 0.42);
    const wingGeo = new THREE.BoxGeometry(0.62, 0.032, 0.15);
    const strutGeo = new THREE.BoxGeometry(0.03, 0.14, 0.08);
    disposables.push(finGeo, wingGeo, strutGeo);

    const fin = new THREE.Mesh(finGeo, accentMat);
    fin.position.set(0, 0.38, -0.36);
    bodyPivot.add(fin);

    const wing = new THREE.Mesh(wingGeo, darkTrimMat);
    wing.position.set(0, 0.37, -0.6);
    wing.rotation.x = 0.12;
    bodyPivot.add(wing);

    for (const side of [-1, 1]) {
      const strut = new THREE.Mesh(strutGeo, chromeMat);
      strut.position.set(side * 0.24, 0.3, -0.58);
      bodyPivot.add(strut);
    }
  } else {
    // Baja GT: tall twin-strut spoiler + dual hood vents + roof scoop
    const wingGeo = new THREE.BoxGeometry(0.66, 0.038, 0.17);
    const endplateGeo = new THREE.BoxGeometry(0.028, 0.13, 0.19);
    const strutGeo = new THREE.BoxGeometry(0.035, 0.18, 0.07);
    const scoopGeo = new THREE.BoxGeometry(0.18, 0.06, 0.2);
    disposables.push(wingGeo, endplateGeo, strutGeo, scoopGeo);

    const wing = new THREE.Mesh(wingGeo, accentMat);
    wing.position.set(0, 0.47, -0.58);
    wing.rotation.x = 0.14;
    bodyPivot.add(wing);

    const scoop = new THREE.Mesh(scoopGeo, darkTrimMat);
    scoop.position.set(0, 0.46, 0.02);
    bodyPivot.add(scoop);

    for (const side of [-1, 1]) {
      const strut = new THREE.Mesh(strutGeo, darkTrimMat);
      strut.position.set(side * 0.22, 0.37, -0.56);
      bodyPivot.add(strut);
      const plate = new THREE.Mesh(endplateGeo, paintMat);
      plate.position.set(side * 0.33, 0.46, -0.58);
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

  return {
    group: root,
    bodyPivot,
    wheels,
    shadowMesh,
    dispose: () => {
      for (const d of disposables) {
        d.dispose();
      }
    },
  };
}
