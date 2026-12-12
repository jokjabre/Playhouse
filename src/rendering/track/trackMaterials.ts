import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import {
  createBoosterChevronTexture,
  createJumpLipTexture,
  createOrangeTrackTexture,
  createTrackBumpTexture,
} from '../textures';

export interface SharedTrackAssets {
  trackBumpTex: THREE.CanvasTexture;
  trackMat: THREE.MeshStandardMaterial;
  loopFloorMat: THREE.MeshStandardMaterial;
  railMat: THREE.MeshStandardMaterial;
  loopRailMat: THREE.MeshStandardMaterial;
  railRimMat: THREE.MeshStandardMaterial;
  clipMat: THREE.MeshStandardMaterial;
  clipGeo: THREE.BoxGeometry;
  boosterHousingMat: THREE.MeshStandardMaterial;
  boosterTrimMat: THREE.MeshStandardMaterial;
  rollerMat: THREE.MeshStandardMaterial;
  boostGlowMat: THREE.MeshStandardMaterial;
  podGeo: THREE.BoxGeometry;
  boosterFrameGeo: THREE.BufferGeometry;
  wheelGeo: THREE.CylinderGeometry;
  glowStripGeo: THREE.BoxGeometry;
  clampMat: THREE.MeshStandardMaterial;
  clampAccentMat: THREE.MeshStandardMaterial;
  footGeo: THREE.CylinderGeometry;
  pierMat: THREE.MeshStandardMaterial;
  collarMat: THREE.MeshStandardMaterial;
  foamRingMat: THREE.MeshBasicMaterial;
  foamRingGeo: THREE.RingGeometry;
  capGeo: THREE.CylinderGeometry;
  pierColGeo: THREE.CylinderGeometry;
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
  mat: THREE.MeshStandardMaterial,
  transparent: boolean,
  clearOpacity: number,
  opaqueBumpMap?: THREE.Texture,
): void {
  mat.transparent = transparent;
  mat.opacity = transparent ? clearOpacity : 1.0;
  mat.depthWrite = !transparent;
  mat.roughness = transparent ? 0.16 : 0.44;
  mat.envMapIntensity = transparent ? 0.82 : 0.58;
  if (opaqueBumpMap !== undefined) {
    mat.bumpMap = transparent ? null : opaqueBumpMap;
  }
  mat.needsUpdate = true;
}

function buildBoosterFrameGeometry(hw: number): THREE.BufferGeometry {
  const stripeGeo = new THREE.BoxGeometry(0.98, 0.2, 2.8);
  const archGeo = new THREE.BoxGeometry(hw * 2 + 2.2, 0.24, 0.65);
  const postGeo = new THREE.BoxGeometry(0.24, 1.15, 0.32);

  const parts: THREE.BufferGeometry[] = [];
  for (const side of [-1, 1]) {
    const s = stripeGeo.toNonIndexed();
    s.translate(side * (hw + 0.6), 0.72, 0);
    parts.push(s);

    const p = postGeo.toNonIndexed();
    p.translate(side * (hw + 0.75), 1.15, 0);
    parts.push(p);
  }
  const a = archGeo.toNonIndexed();
  a.translate(0, 1.68, 0);
  parts.push(a);

  const merged = mergeGeometries(parts, false);
  stripeGeo.dispose();
  archGeo.dispose();
  postGeo.dispose();
  for (const p of parts) p.dispose();
  if (!merged) {
    throw new Error('Failed to merge booster frame geometry');
  }
  return merged;
}

export function createSharedTrackAssets(
  hw: number,
  lanes: number,
  maxAniso: number,
  transparentTrack: boolean,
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
    new THREE.MeshStandardMaterial({
      color: 0xffffff,
      map: trackTex,
      bumpMap: transparentTrack ? null : trackBumpTex,
      bumpScale: 0.016,
      roughness: 0.44,
      metalness: 0.03,
      envMapIntensity: 0.68,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(trackMat, transparentTrack, 0.44, trackBumpTex);

  const loopFloorMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xffffff,
      map: trackTex,
      roughness: 0.16,
      metalness: 0.03,
      envMapIntensity: 0.82,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(loopFloorMat, transparentLoops, 0.34);

  // Side guardrails / fences (FrontSide halves overdraw because inner & outer faces have outward normals)
  const railMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xd66d38,
      roughness: 0.16,
      metalness: 0.03,
      envMapIntensity: 0.82,
      side: THREE.FrontSide,
    }),
  );
  applyPlasticTransparency(railMat, transparentRails, 0.26);

  const loopRailMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xdc7742,
      roughness: 0.16,
      metalness: 0.03,
      envMapIntensity: 0.82,
      side: THREE.FrontSide,
    }),
  );
  applyPlasticTransparency(loopRailMat, transparentLoops || transparentRails, 0.26);

  // Crisp opaque muted-orange top lip along both rail crests so track silhouette stays clean
  const railRimMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xc95e28,
      roughness: 0.38,
      metalness: 0.06,
      side: THREE.FrontSide,
    }),
  );

  const clipMat = reg(new THREE.MeshStandardMaterial({ color: 0x3d6da3, roughness: 0.48, metalness: 0.06 }));
  const clipGeo = reg(new THREE.BoxGeometry(hw * 2 + 0.36, 0.22, 0.56));

  const boosterHousingMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xd4a93d, roughness: 0.46, metalness: 0.08 }),
  );
  const boosterTrimMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x1e2430, roughness: 0.58, metalness: 0.16 }),
  );
  const rollerMat = reg(new THREE.MeshStandardMaterial({ color: 0x3c83a6, roughness: 0.48, metalness: 0.12 }));
  const boostGlowMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0x7dd3fc,
      emissive: 0x0369a1,
      emissiveIntensity: 0.6,
      roughness: 0.28,
    }),
  );

  const podGeo = reg(new THREE.BoxGeometry(0.95, 1.05, 3.2));
  const boosterFrameGeo = reg(buildBoosterFrameGeometry(hw));
  const wheelGeo = reg(new THREE.CylinderGeometry(0.42, 0.42, 0.45, 14));
  const glowStripGeo = reg(new THREE.BoxGeometry(hw * 1.8, 0.1, 0.28));

  const clampMat = reg(new THREE.MeshStandardMaterial({ color: 0x3c689c, roughness: 0.46, metalness: 0.08 }));
  const clampAccentMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xd4a93d, roughness: 0.46, metalness: 0.1 }),
  );
  const footGeo = reg(new THREE.CylinderGeometry(1.15, 1.38, 0.28, 16));

  const pierMat = reg(new THREE.MeshStandardMaterial({ color: 0x4d7fb3, roughness: 0.48, metalness: 0.08 }));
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
  const pierColGeo = reg(new THREE.CylinderGeometry(0.24, 0.38, 1, 8));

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
      color: 0xdfb94a,
      emissive: 0xc26520,
      emissiveIntensity: 0.5,
      roughness: 0.35,
    }),
  );
  const jumpBeaconGeo = reg(new THREE.BoxGeometry(0.16, 0.78, 0.2));

  return {
    trackBumpTex,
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
    boosterFrameGeo,
    wheelGeo,
    glowStripGeo,
    clampMat,
    clampAccentMat,
    footGeo,
    pierMat,
    collarMat,
    foamRingMat,
    foamRingGeo,
    capGeo,
    pierColGeo,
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
