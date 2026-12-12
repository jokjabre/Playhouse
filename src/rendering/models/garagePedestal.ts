import * as THREE from 'three';
import type { CarCustomization } from '../../types';
import { buildDieCastCarMesh, type CarMeshHandle } from './carModel';

export interface GaragePedestalHandle {
  group: THREE.Group;
  setHeroCar: (custom: CarCustomization) => void;
  update: (dt: number, visible: boolean) => void;
  dispose: () => void;
}

export function createGaragePedestal(
  scene: THREE.Scene,
  maxAniso: number,
): GaragePedestalHandle {
  const group = new THREE.Group();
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

  group.add(pedFloat, pedBase, pedRing);
  group.position.set(-28, 0.26, -40);
  group.visible = false;
  scene.add(group);

  let heroCar: CarMeshHandle | null = null;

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
    heroCar.group.position.set(0, 0.27, 0);
    heroCar.group.scale.setScalar(1.65);
    group.add(heroCar.group);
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

  return { group, setHeroCar, update, dispose };
}
