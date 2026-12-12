import * as THREE from 'three';
import {
  createBoosterChevronTexture,
  createJumpLipTexture,
  createOrangeTrackTexture,
  createTrackBumpTexture,
} from '../textures';

export interface SharedTrackAssets {
  trackMat: THREE.MeshPhysicalMaterial;
  loopFloorMat: THREE.MeshPhysicalMaterial;
  railMat: THREE.MeshPhysicalMaterial;
  loopRailMat: THREE.MeshPhysicalMaterial;
  railRimMat: THREE.MeshPhysicalMaterial;
  clipMat: THREE.MeshStandardMaterial;
  clipGeo: THREE.BoxGeometry;
  boosterHousingMat: THREE.MeshStandardMaterial;
  boosterTrimMat: THREE.MeshStandardMaterial;
  rollerMat: THREE.MeshStandardMaterial;
  boostGlowMat: THREE.MeshStandardMaterial;
  podGeo: THREE.BoxGeometry;
  stripeGeo: THREE.BoxGeometry;
  wheelGeo: THREE.CylinderGeometry;
  archGeo: THREE.BoxGeometry;
  glowStripGeo: THREE.BoxGeometry;
  postGeo: THREE.BoxGeometry;
  clampMat: THREE.MeshStandardMaterial;
  clampAccentMat: THREE.MeshStandardMaterial;
  footGeo: THREE.CylinderGeometry;
  pierMat: THREE.MeshStandardMaterial;
  collarMat: THREE.MeshStandardMaterial;
  foamRingMat: THREE.MeshBasicMaterial;
  foamRingGeo: THREE.RingGeometry;
  capGeo: THREE.CylinderGeometry;
  boosterPadTex: THREE.CanvasTexture;
  boosterPadMat: THREE.MeshBasicMaterial;
  boosterPadGeo: THREE.PlaneGeometry;
  jumpLipMat: THREE.MeshStandardMaterial;
  jumpLipGeo: THREE.PlaneGeometry;
  jumpBeaconMat: THREE.MeshStandardMaterial;
  jumpBeaconGeo: THREE.BoxGeometry;
  dispose: () => void;
}

export function applyPlasticTransparency(
  mat: THREE.MeshPhysicalMaterial,
  transparent: boolean,
  clearOpacity: number,
): void {
  mat.transparent = transparent;
  mat.opacity = transparent ? clearOpacity : 1.0;
  mat.depthWrite = !transparent;
  mat.roughness = transparent ? 0.1 : 0.24;
  mat.clearcoat = transparent ? 1.0 : 0.55;
  mat.clearcoatRoughness = transparent ? 0.06 : 0.2;
  mat.needsUpdate = true;
}

export function createSharedTrackAssets(
  hw: number,
  lanes: number,
  maxAniso: number,
  transparentLoops: boolean,
  transparentRails: boolean,
): SharedTrackAssets {
  const disposables: Array<{ dispose: () => void }> = [];
  const reg = <T extends { dispose: () => void }>(item: T): T => {
    disposables.push(item);
    return item;
  };

  const trackTex = reg(createOrangeTrackTexture(maxAniso, lanes));
  const trackBumpTex = reg(createTrackBumpTexture(maxAniso));
  const trackMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xffffff,
      map: trackTex,
      bumpMap: trackBumpTex,
      bumpScale: 0.035,
      roughness: 0.22,
      metalness: 0.04,
      clearcoat: 0.65,
      clearcoatRoughness: 0.16,
      envMapIntensity: 1.15,
      side: THREE.DoubleSide,
    }),
  );

  // Clear polycarbonate orange plastic option for loop-the-loops (keeps subtle lane guide texture!)
  const loopFloorMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xffffff,
      map: trackTex,
      roughness: 0.09,
      metalness: 0.04,
      clearcoat: 1.0,
      clearcoatRoughness: 0.05,
      envMapIntensity: 1.25,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(loopFloorMat, transparentLoops, 0.34);

  // Side guardrails / fences (glossy orange solid OR crystal-clear tinted orange plastic!)
  const railMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xff6e1f,
      roughness: 0.11,
      metalness: 0.04,
      clearcoat: 1.0,
      clearcoatRoughness: 0.05,
      envMapIntensity: 1.2,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(railMat, transparentRails, 0.26);

  const loopRailMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xff7b2e,
      roughness: 0.11,
      metalness: 0.04,
      clearcoat: 1.0,
      clearcoatRoughness: 0.05,
      envMapIntensity: 1.2,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(loopRailMat, transparentLoops || transparentRails, 0.26);

  // Crisp opaque orange top lip along both rail crests so track silhouette stays razor-sharp even with clear fences!
  const railRimMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xff5a0a,
      roughness: 0.2,
      metalness: 0.06,
      clearcoat: 0.78,
      clearcoatRoughness: 0.14,
      envMapIntensity: 1.2,
      side: THREE.DoubleSide,
    }),
  );

  const clipMat = reg(new THREE.MeshStandardMaterial({ color: 0x1a6fe3, roughness: 0.3, metalness: 0.08 }));
  const clipGeo = reg(new THREE.BoxGeometry(hw * 2 + 0.36, 0.22, 0.56));

  const boosterHousingMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xfacc15, roughness: 0.32, metalness: 0.12 }),
  );
  const boosterTrimMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x181c24, roughness: 0.52, metalness: 0.2 }),
  );
  const rollerMat = reg(new THREE.MeshStandardMaterial({ color: 0x0ea5e9, roughness: 0.42, metalness: 0.15 }));
  const boostGlowMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0x38bdf8,
      emissive: 0x0284c7,
      emissiveIntensity: 0.95,
      roughness: 0.2,
    }),
  );

  const podGeo = reg(new THREE.BoxGeometry(0.95, 1.05, 3.2));
  const stripeGeo = reg(new THREE.BoxGeometry(0.98, 0.2, 2.8));
  const wheelGeo = reg(new THREE.CylinderGeometry(0.42, 0.42, 0.45, 14));
  const archGeo = reg(new THREE.BoxGeometry(hw * 2 + 2.2, 0.24, 0.65));
  const glowStripGeo = reg(new THREE.BoxGeometry(hw * 1.8, 0.1, 0.28));
  const postGeo = reg(new THREE.BoxGeometry(0.24, 1.15, 0.32));

  const clampMat = reg(new THREE.MeshStandardMaterial({ color: 0x1d4ed8, roughness: 0.36, metalness: 0.12 }));
  const clampAccentMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xfacc15, roughness: 0.34, metalness: 0.14 }),
  );
  const footGeo = reg(new THREE.CylinderGeometry(1.15, 1.38, 0.28, 16));

  const pierMat = reg(new THREE.MeshStandardMaterial({ color: 0x3b82f6, roughness: 0.4, metalness: 0.12 }));
  const collarMat = reg(new THREE.MeshStandardMaterial({ color: 0xe2e8f0, roughness: 0.32, metalness: 0.22 }));
  const foamRingMat = reg(
    new THREE.MeshBasicMaterial({
      color: 0xffffff,
      transparent: true,
      opacity: 0.62,
      depthWrite: false,
      side: THREE.DoubleSide,
    }),
  );
  const foamRingGeo = reg(new THREE.RingGeometry(0.42, 0.92, 18));
  foamRingGeo.rotateX(-Math.PI / 2);
  const capGeo = reg(new THREE.CylinderGeometry(0.48, 0.32, 0.36, 12));

  const boosterPadTex = reg(createBoosterChevronTexture(maxAniso));
  const boosterPadMat = reg(
    new THREE.MeshBasicMaterial({
      map: boosterPadTex,
      transparent: true,
      opacity: 0.55,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      side: THREE.DoubleSide,
    }),
  );
  const boosterPadGeo = reg(new THREE.PlaneGeometry(hw * 1.72, 4.2));
  boosterPadGeo.rotateX(-Math.PI / 2);
  boosterPadGeo.rotateY(Math.PI);

  const jumpLipTex = reg(createJumpLipTexture(maxAniso));
  const jumpLipMat = reg(
    new THREE.MeshStandardMaterial({
      map: jumpLipTex,
      roughness: 0.35,
      metalness: 0.08,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      side: THREE.DoubleSide,
    }),
  );
  const jumpLipGeo = reg(new THREE.PlaneGeometry(hw * 1.85, 1.35));
  jumpLipGeo.rotateX(-Math.PI / 2);
  jumpLipGeo.rotateY(Math.PI);

  const jumpBeaconMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xfacc15,
      emissive: 0xf97316,
      emissiveIntensity: 0.95,
      roughness: 0.25,
    }),
  );
  const jumpBeaconGeo = reg(new THREE.BoxGeometry(0.16, 0.78, 0.2));

  return {
    trackMat,
    loopFloorMat,
    railMat,
    loopRailMat,
    railRimMat,
    clipMat,
    clipGeo,
    boosterHousingMat,
    boosterTrimMat,
    rollerMat,
    boostGlowMat,
    podGeo,
    stripeGeo,
    wheelGeo,
    archGeo,
    glowStripGeo,
    postGeo,
    clampMat,
    clampAccentMat,
    footGeo,
    pierMat,
    collarMat,
    foamRingMat,
    foamRingGeo,
    capGeo,
    boosterPadTex,
    boosterPadMat,
    boosterPadGeo,
    jumpLipMat,
    jumpLipGeo,
    jumpBeaconMat,
    jumpBeaconGeo,
    dispose: () => {
      for (const d of disposables) d.dispose();
    },
  };
}
