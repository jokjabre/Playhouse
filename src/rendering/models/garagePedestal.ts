import * as THREE from 'three';
import type { CarCustomization } from '../../types';
import { buildDieCastCarMesh, type CarMeshHandle, type CarVisualParams } from './carModel';

export interface GaragePedestalHandle {
  group: THREE.Group;
  setHeroCar: (custom: CarCustomization) => void;
  applyVisuals: (params: CarVisualParams) => void;
  update: (dt: number, visible: boolean) => void;
  dispose: () => void;
}

export function createGaragePedestal(
  scene: THREE.Scene,
  maxAniso: number,
): GaragePedestalHandle {
  const group = new THREE.Group();
  const pedGeo = new THREE.CylinderGeometry(1.45, 1.65, 0.26, 28);
  const pedMat = new THREE.MeshStandardMaterial({
    color: 0x1e293b,
    roughness: 0.58,
    metalness: 0.24,
    envMapIntensity: 0.55,
  });
  const pedRingGeo = new THREE.TorusGeometry(1.48, 0.055, 10, 32);
  pedRingGeo.rotateX(Math.PI / 2);
  const pedRingMat = new THREE.MeshStandardMaterial({
    color: 0xff5a0a,
    roughness: 0.52,
    envMapIntensity: 0.5,
  });
  const pedFloatGeo = new THREE.CylinderGeometry(2.1, 2.25, 0.35, 32);
  const pedFloatMat = new THREE.MeshStandardMaterial({
    color: 0xf8fafc,
    roughness: 0.62,
    metalness: 0.08,
    envMapIntensity: 0.48,
  });

  const pedFloat = new THREE.Mesh(pedFloatGeo, pedFloatMat);
  pedFloat.position.y = -0.14;
  const pedBase = new THREE.Mesh(pedGeo, pedMat);
  pedBase.position.y = 0.13;
  const pedRing = new THREE.Mesh(pedRingGeo, pedRingMat);
  pedRing.position.y = 0.27;

  group.add(pedFloat, pedBase, pedRing);
  group.position.set(-28, 0.26, -40);
  group.visible = false;
  scene.add(group);

  let heroCar: CarMeshHandle | null = null;
  let lastVisuals: CarVisualParams | null = null;

  const setHeroCar = (custom: CarCustomization) => {
    if (heroCar) {
      group.remove(heroCar.group);
      heroCar.dispose();
      heroCar = null;
    }
    heroCar = buildDieCastCarMesh(custom, maxAniso, {
      usePhysicalPaint: true,
      liverySize: 512,
    });
    if (lastVisuals) {
      heroCar.applyVisuals(lastVisuals);
    }
    heroCar.group.position.set(0, 0.27, 0);
    heroCar.group.scale.setScalar(1.65);
    group.add(heroCar.group);
  };

  const applyVisuals = (params: CarVisualParams) => {
    lastVisuals = params;
    heroCar?.applyVisuals(params);
  };

  const update = (dt: number, visible: boolean) => {
    group.visible = visible;
    if (!visible || !heroCar) return;
    heroCar.group.rotation.y += dt * 0.52;
    for (const w of heroCar.wheels) {
      w.rotation.x += dt * 1.4;
    }
  };

  const dispose = () => {
    if (heroCar) {
      group.remove(heroCar.group);
      heroCar.dispose();
      heroCar = null;
    }
    pedGeo.dispose();
    pedMat.dispose();
    pedRingGeo.dispose();
    pedRingMat.dispose();
    pedFloatGeo.dispose();
    pedFloatMat.dispose();
    scene.remove(group);
  };

  return { group, setHeroCar, applyVisuals, update, dispose };
}
