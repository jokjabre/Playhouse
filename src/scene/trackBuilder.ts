import * as THREE from 'three';
import { TRACK_WALL_HEIGHT } from '../sim/carPhysics';
import { computeTrackRailGeometry, sampleTrackAt } from '../sim/tracks';
import type { BoosterPlacement, LoopPlacement, TrackChunkSlice, TrackCourse, TrackSample } from '../sim/types';
import { createCheckeredTexture, createOrangeTrackTexture } from './textures';

export interface TrackChunkMeshHandle {
  chunkId: number;
  sStart: number;
  sEnd: number;
  group: THREE.Group;
  boosterRollers: THREE.Object3D[];
  loopFloorMeshes: THREE.Mesh[];
  regularRailMeshes: THREE.Mesh[];
  loopRailMeshes: THREE.Mesh[];
  dispose: () => void;
}

export interface TrackMeshOptions {
  transparentLoops?: boolean;
  transparentRails?: boolean;
}

export interface TrackMeshHandle {
  group: THREE.Group;
  boosterRollers: THREE.Object3D[];
  startLights: THREE.MeshStandardMaterial[];
  /** Append a newly generated endless demo chunk mesh onto the live scene! */
  appendChunk: (chunk: TrackChunkSlice, railHeight: number) => void;
  /** Dispose chunk meshes far behind trailing racers so endless mode runs forever at flat memory! */
  pruneBehind: (minS: number) => void;
  /** Live-toggle crystal-clear translucent plastic for loop decks and side fences without rebuilding geometry. */
  setTransparency: (transparentLoops: boolean, transparentRails: boolean) => void;
  dispose: () => void;
}

interface SharedTrackAssets {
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
  dispose: () => void;
}

function applyPlasticTransparency(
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

function createSharedTrackAssets(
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
  const trackMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xffffff,
      map: trackTex,
      roughness: 0.25,
      metalness: 0.04,
      clearcoat: 0.55,
      clearcoatRoughness: 0.2,
      side: THREE.DoubleSide,
    }),
  );

  // Clear polycarbonate orange plastic option for loop-the-loops (keeps subtle lane guide texture!)
  const loopFloorMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xffffff,
      map: trackTex,
      roughness: 0.1,
      metalness: 0.04,
      clearcoat: 1.0,
      clearcoatRoughness: 0.06,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(loopFloorMat, transparentLoops, 0.34);

  // Side guardrails / fences (glossy orange solid OR crystal-clear tinted orange plastic!)
  const railMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xff6e1f,
      roughness: 0.12,
      metalness: 0.04,
      clearcoat: 1.0,
      clearcoatRoughness: 0.06,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(railMat, transparentRails, 0.26);

  const loopRailMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xff7b2e,
      roughness: 0.12,
      metalness: 0.04,
      clearcoat: 1.0,
      clearcoatRoughness: 0.06,
      side: THREE.DoubleSide,
    }),
  );
  applyPlasticTransparency(loopRailMat, transparentLoops || transparentRails, 0.26);

  // Crisp opaque orange top lip along both rail crests so track silhouette stays razor-sharp even with clear fences!
  const railRimMat = reg(
    new THREE.MeshPhysicalMaterial({
      color: 0xff5a0a,
      roughness: 0.22,
      metalness: 0.06,
      clearcoat: 0.72,
      clearcoatRoughness: 0.16,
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
    dispose: () => {
      for (const d of disposables) d.dispose();
    },
  };
}

function buildExtrudedStrip(
  samples: TrackSample[],
  wallH: number,
  buildProfile: (rg: ReturnType<typeof computeTrackRailGeometry>) => Array<[number, number, number]>,
  material: THREE.Material,
  regLocal: <T extends { dispose: () => void }>(item: T) => T,
): THREE.Mesh {
  const n = samples.length;
  const sample0Profile = buildProfile(computeTrackRailGeometry(samples[0], wallH));
  const pLen = sample0Profile.length;
  const positions = new Float32Array(n * pLen * 3);
  const uvs = new Float32Array(n * pLen * 2);
  const indices: number[] = [];

  for (let i = 0; i < n; i++) {
    const sample = samples[i];
    const rg = computeTrackRailGeometry(sample, wallH);
    const profile = buildProfile(rg);

    for (let j = 0; j < pLen; j++) {
      const [lx, ly, uCoord] = profile[j];
      const idx = i * pLen + j;
      positions[idx * 3] = sample.pos.x + rg.flatRight.x * lx + rg.flatUp.x * ly;
      positions[idx * 3 + 1] = sample.pos.y + rg.flatRight.y * lx + rg.flatUp.y * ly;
      positions[idx * 3 + 2] = sample.pos.z + rg.flatRight.z * lx + rg.flatUp.z * ly;
      uvs[idx * 2] = uCoord;
      uvs[idx * 2 + 1] = sample.s * 0.25;
    }

    if (i < n - 1) {
      for (let j = 0; j < pLen - 1; j++) {
        const a = i * pLen + j;
        const b = (i + 1) * pLen + j;
        const c = (i + 1) * pLen + (j + 1);
        const d = i * pLen + (j + 1);
        indices.push(a, b, d);
        indices.push(b, c, d);
      }
    }
  }

  const geo = regLocal(new THREE.BufferGeometry());
  geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  geo.setAttribute('uv', new THREE.BufferAttribute(uvs, 2));
  geo.setIndex(indices);
  geo.computeVertexNormals();

  return new THREE.Mesh(geo, material);
}

function buildTrackSectionGeometry(
  course: TrackCourse,
  samplesSlice: TrackSample[],
  boostersSlice: BoosterPlacement[],
  loopsSlice: LoopPlacement[],
  sStart: number,
  sEnd: number,
  assets: SharedTrackAssets,
  railHeight: number,
  withOceanPiers: boolean,
  transparentLoops: boolean,
  transparentRails: boolean,
): {
  group: THREE.Group;
  boosterRollers: THREE.Object3D[];
  loopFloorMeshes: THREE.Mesh[];
  regularRailMeshes: THREE.Mesh[];
  loopRailMeshes: THREE.Mesh[];
  dispose: () => void;
} {
  const group = new THREE.Group();
  const boosterRollers: THREE.Object3D[] = [];
  const loopFloorMeshes: THREE.Mesh[] = [];
  const regularRailMeshes: THREE.Mesh[] = [];
  const loopRailMeshes: THREE.Mesh[] = [];
  const localDisposables: Array<{ dispose: () => void }> = [];
  const regLocal = <T extends { dispose: () => void }>(item: T): T => {
    localDisposables.push(item);
    return item;
  };

  const hw = course.trackHalfWidth;
  const wallH = Math.max(0.25, Math.min(1.0, railHeight));
  const wallT = 0.13;
  const floorT = 0.14;
  const rimH = 0.055;

  // 1. Extruded orange U-channel track ribbon runs (split across jump gaps AND split into regular vs loop sub-runs)
  // Separating floor, side guardrails, and crisp solid top rail rims allows live clear-plastic switching!
  const runs: TrackSample[][] = [];
  let currentRun: TrackSample[] = [];
  for (const s of samplesSlice) {
    if (s.isGap) {
      if (currentRun.length >= 2) runs.push(currentRun);
      currentRun = [];
    } else {
      currentRun.push(s);
    }
  }
  if (currentRun.length >= 2) runs.push(currentRun);

  const subRuns: Array<{ isLoop: boolean; samples: TrackSample[] }> = [];
  for (const run of runs) {
    let segIsLoop = run[0].isLoop;
    let seg: TrackSample[] = [run[0]];
    for (let i = 1; i < run.length; i++) {
      const s = run[i];
      if (s.isLoop !== segIsLoop) {
        // Overlap boundary sample by 1 for zero visual seam!
        seg.push(s);
        if (seg.length >= 2) subRuns.push({ isLoop: segIsLoop, samples: seg });
        segIsLoop = s.isLoop;
        seg = [run[i - 1], s];
      } else {
        seg.push(s);
      }
    }
    if (seg.length >= 2) subRuns.push({ isLoop: segIsLoop, samples: seg });
  }

  for (const sub of subRuns) {
    const isLoop = sub.isLoop;

    // A) Track Floor Deck (solid glossy orange on regular track, toggleable clear polycarbonate on loops!)
    const floorMesh = buildExtrudedStrip(
      sub.samples,
      wallH,
      (rg) => {
        const floorUnder = floorT / Math.max(0.6, Math.cos(rg.bankAngle));
        return [
          [rg.leftWallX - wallT, rg.leftFloorY - floorUnder, 0.0],
          [rg.leftWallX, rg.leftFloorY, 0.2],
          [rg.rightWallX, rg.rightFloorY, 0.8],
          [rg.rightWallX + wallT, rg.rightFloorY - floorUnder, 1.0],
          [rg.leftWallX - wallT, rg.leftFloorY - floorUnder, 0.0],
        ];
      },
      isLoop ? assets.loopFloorMat : assets.trackMat,
      regLocal,
    );
    floorMesh.castShadow = isLoop ? !transparentLoops : true;
    floorMesh.receiveShadow = true;
    floorMesh.renderOrder = isLoop && transparentLoops ? 3 : 0;
    group.add(floorMesh);
    if (isLoop) loopFloorMeshes.push(floorMesh);

    // B) Left & Right Side Fences / Guardrails (upright & level on banked turns, toggleable clear plastic!)
    const railIsClear = isLoop ? transparentLoops || transparentRails : transparentRails;
    const railMat = isLoop ? assets.loopRailMat : assets.railMat;

    const leftWallMesh = buildExtrudedStrip(
      sub.samples,
      wallH,
      (rg) => {
        const topBase = Math.max(rg.leftFloorY + 0.04, rg.leftTopY - rimH);
        return [
          [rg.leftWallX - wallT, rg.leftFloorY, 0.0],
          [rg.leftWallX - wallT, topBase, 0.45],
          [rg.leftWallX, topBase, 0.55],
          [rg.leftWallX, rg.leftFloorY, 1.0],
        ];
      },
      railMat,
      regLocal,
    );
    leftWallMesh.castShadow = !railIsClear;
    leftWallMesh.receiveShadow = !railIsClear;
    leftWallMesh.renderOrder = railIsClear ? 4 : 0;
    group.add(leftWallMesh);

    const rightWallMesh = buildExtrudedStrip(
      sub.samples,
      wallH,
      (rg) => {
        const topBase = Math.max(rg.rightFloorY + 0.04, rg.rightTopY - rimH);
        return [
          [rg.rightWallX, rg.rightFloorY, 0.0],
          [rg.rightWallX, topBase, 0.45],
          [rg.rightWallX + wallT, topBase, 0.55],
          [rg.rightWallX + wallT, rg.rightFloorY, 1.0],
        ];
      },
      railMat,
      regLocal,
    );
    rightWallMesh.castShadow = !railIsClear;
    rightWallMesh.receiveShadow = !railIsClear;
    rightWallMesh.renderOrder = railIsClear ? 4 : 0;
    group.add(rightWallMesh);

    if (isLoop) {
      loopRailMeshes.push(leftWallMesh, rightWallMesh);
    } else {
      regularRailMeshes.push(leftWallMesh, rightWallMesh);
    }

    // C) Crisp Solid Top Rim Cap along both rail crests (keeps track boundaries super readable even with clear fences!)
    const leftRimMesh = buildExtrudedStrip(
      sub.samples,
      wallH,
      (rg) => {
        const topBase = Math.max(rg.leftFloorY + 0.04, rg.leftTopY - rimH);
        return [
          [rg.leftWallX - wallT, topBase, 0.0],
          [rg.leftWallX - wallT, rg.leftTopY, 0.3],
          [rg.leftWallX, rg.leftTopY, 0.7],
          [rg.leftWallX, topBase, 1.0],
        ];
      },
      assets.railRimMat,
      regLocal,
    );
    leftRimMesh.castShadow = false;
    leftRimMesh.receiveShadow = true;
    group.add(leftRimMesh);

    const rightRimMesh = buildExtrudedStrip(
      sub.samples,
      wallH,
      (rg) => {
        const topBase = Math.max(rg.rightFloorY + 0.04, rg.rightTopY - rimH);
        return [
          [rg.rightWallX, topBase, 0.0],
          [rg.rightWallX, rg.rightTopY, 0.3],
          [rg.rightWallX + wallT, rg.rightTopY, 0.7],
          [rg.rightWallX + wallT, topBase, 1.0],
        ];
      },
      assets.railRimMat,
      regLocal,
    );
    rightRimMesh.castShadow = false;
    rightRimMesh.receiveShadow = true;
    group.add(rightRimMesh);
  }

  // 2. Blue snap-connector clips
  const clipSamples: TrackSample[] = [];
  const firstClipS = Math.max(4, Math.ceil(sStart / 10.5) * 10.5);
  const clipEndLimit = course.isEndlessDemo ? sEnd - 1 : Math.min(sEnd, course.totalLength - 3);
  for (let s = firstClipS; s < clipEndLimit; s += 10.5) {
    const smp = sampleTrackAt(course, s);
    if (!smp.isGap && !smp.isBooster) {
      clipSamples.push(smp);
    }
  }
  if (clipSamples.length > 0) {
    const instClips = new THREE.InstancedMesh(assets.clipGeo, assets.clipMat, clipSamples.length);
    const m4 = new THREE.Matrix4();
    const basis = new THREE.Matrix4();
    const vX = new THREE.Vector3();
    const vY = new THREE.Vector3();
    const vZ = new THREE.Vector3();
    const vPos = new THREE.Vector3();

    clipSamples.forEach((smp, idx) => {
      const widthScale = 1 / Math.max(0.65, Math.cos(smp.isLoop ? 0 : smp.bankAngle));
      vX.set(-smp.right.x * widthScale, -smp.right.y * widthScale, -smp.right.z * widthScale);
      vY.set(smp.normal.x, smp.normal.y, smp.normal.z);
      vZ.set(smp.tangent.x, smp.tangent.y, smp.tangent.z);
      basis.makeBasis(vX, vY, vZ);
      vPos.set(
        smp.pos.x - smp.normal.x * 0.16,
        smp.pos.y - smp.normal.y * 0.16,
        smp.pos.z - smp.normal.z * 0.16,
      );
      m4.copy(basis).setPosition(vPos);
      instClips.setMatrixAt(idx, m4);
    });
    instClips.instanceMatrix.needsUpdate = true;
    instClips.computeBoundingSphere();
    group.add(instClips);
  }

  // 3. Motorized flywheel booster gates
  for (const booster of boostersSlice) {
    const smp = sampleTrackAt(course, booster.sMid);
    const bGroup = new THREE.Group();
    orientGroupToSample(bGroup, smp);

    for (const side of [-1, 1]) {
      const pod = new THREE.Mesh(assets.podGeo, assets.boosterHousingMat);
      pod.position.set(side * (hw + 0.6), 0.42, 0);
      pod.castShadow = true;
      bGroup.add(pod);

      const stripe = new THREE.Mesh(assets.stripeGeo, assets.boosterTrimMat);
      stripe.position.set(side * (hw + 0.6), 0.72, 0);
      bGroup.add(stripe);

      const roller = new THREE.Mesh(assets.wheelGeo, assets.rollerMat);
      roller.position.set(side * (hw + 0.1), 0.34, 0);
      roller.userData.spinDir = side;
      bGroup.add(roller);
      boosterRollers.push(roller);
    }

    const arch = new THREE.Mesh(assets.archGeo, assets.boosterTrimMat);
    arch.position.set(0, 1.68, 0);
    bGroup.add(arch);

    const glowStrip = new THREE.Mesh(assets.glowStripGeo, assets.boostGlowMat);
    glowStrip.position.set(0, 1.54, 0);
    bGroup.add(glowStrip);

    for (const side of [-1, 1]) {
      const post = new THREE.Mesh(assets.postGeo, assets.boosterTrimMat);
      post.position.set(side * (hw + 0.75), 1.15, 0);
      bGroup.add(post);
    }

    group.add(bGroup);
  }

  // 4. Loop-de-loop base clamps & supports
  for (const lp of loopsSlice) {
    const startSmp = sampleTrackAt(course, lp.sStart);
    const lGroup = new THREE.Group();
    orientGroupToSample(lGroup, startSmp);

    const localShift = -lp.lateralShift;

    const basePlate = new THREE.Mesh(
      regLocal(new THREE.BoxGeometry(Math.abs(localShift) + hw * 2 + 1.4, 0.3, 3.6)),
      assets.clampMat,
    );
    basePlate.position.set(localShift * 0.5, -0.28, 0);
    basePlate.castShadow = true;
    basePlate.receiveShadow = true;
    lGroup.add(basePlate);

    if (withOceanPiers) {
      const seabedDepth = 5.5;
      const clearanceBelow = Math.max(0.5, startSmp.pos.y - 0.35 + seabedDepth);
      const pier = new THREE.Mesh(
        regLocal(new THREE.CylinderGeometry(0.32, 0.5, clearanceBelow, 12)),
        assets.clampMat,
      );
      pier.position.set(localShift * 0.5, -0.35 - clearanceBelow * 0.5, 0);
      lGroup.add(pier);

      const pierFoot = new THREE.Mesh(assets.footGeo, assets.clampMat);
      pierFoot.position.set(localShift * 0.5, -startSmp.pos.y + 0.08, 0);
      lGroup.add(pierFoot);
    }

    const strutH = lp.radius * 2 + 0.28;
    const strut = new THREE.Mesh(
      regLocal(new THREE.CylinderGeometry(0.14, 0.18, strutH, 10)),
      assets.clampMat,
    );
    strut.position.set(localShift * 0.5, lp.radius - 0.1, 0);
    lGroup.add(strut);

    const topClamp = new THREE.Mesh(
      regLocal(new THREE.BoxGeometry(Math.abs(localShift) + 0.85, 0.26, 0.68)),
      assets.clampAccentMat,
    );
    topClamp.position.set(localShift * 0.5, lp.radius * 2 + 0.22, 0);
    lGroup.add(topClamp);

    group.add(lGroup);
  }

  // 5. Sleek sky-pier supports reaching into the nearby turquoise ocean (only in ocean race mode!)
  if (withOceanPiers) {
    const firstPierS = Math.max(3, Math.ceil(sStart / 18.0) * 18.0);
    const pierEndLimit = Math.min(sEnd, course.totalLength - 12);
    for (let s = firstPierS; s < pierEndLimit; s += 18.0) {
      const smp = sampleTrackAt(course, s);
      if (smp.isGap || smp.isLoop) continue;

      const topY = smp.pos.y - floorT - 0.26;
      const totalPierH = topY + 5.5;
      if (topY < 0.35) continue;

      const col = new THREE.Mesh(
        regLocal(new THREE.CylinderGeometry(0.24, 0.38, totalPierH, 10)),
        assets.pierMat,
      );
      col.position.set(smp.pos.x, topY - totalPierH * 0.5, smp.pos.z);
      group.add(col);

      // Crisp white waterline foam ring where pier meets the sunlit ocean surface (Y = 0.06)
      const foam = new THREE.Mesh(assets.foamRingGeo, assets.foamRingMat);
      foam.position.set(smp.pos.x, 0.06, smp.pos.z);
      foam.renderOrder = 2;
      group.add(foam);

      const cap = new THREE.Mesh(assets.capGeo, assets.collarMat);
      cap.position.set(smp.pos.x, topY - 0.12, smp.pos.z);
      group.add(cap);
    }
  }

  return {
    group,
    boosterRollers,
    loopFloorMeshes,
    regularRailMeshes,
    loopRailMeshes,
    dispose: () => {
      for (const d of localDisposables) d.dispose();
    },
  };
}

/**
 * Generates the glossy orange HotWheels U-channel coaster mesh,
 * blue snap-connector clips, motorized dual-roller boosters, open-sky loop supports,
 * ocean piers, start gate, and open-ocean finish buoys (no canister!).
 * Also supports incremental on-the-fly chunk streaming & pruning for Endless Demo Track Mode,
 * and live crystal-clear plastic toggling for loop-the-loops and side guardrails!
 */
export function buildTrackMesh(
  course: TrackCourse,
  maxAniso: number,
  railHeight = TRACK_WALL_HEIGHT,
  options: TrackMeshOptions = {},
): TrackMeshHandle {
  const group = new THREE.Group();
  const boosterRollers: THREE.Object3D[] = [];
  const startLights: THREE.MeshStandardMaterial[] = [];
  const loopFloorMeshes: THREE.Mesh[] = [];
  const regularRailMeshes: THREE.Mesh[] = [];
  const loopRailMeshes: THREE.Mesh[] = [];
  const disposables: Array<{ dispose: () => void }> = [];
  const reg = <T extends { dispose: () => void }>(item: T): T => {
    disposables.push(item);
    return item;
  };

  let curTransparentLoops = Boolean(options.transparentLoops ?? true);
  let curTransparentRails = Boolean(options.transparentRails ?? true);

  const hw = course.trackHalfWidth;
  const lanes = Math.max(1, Math.min(10, course.trackLanes ?? Math.round(hw / 0.7)));
  const assets = createSharedTrackAssets(hw, lanes, maxAniso, curTransparentLoops, curTransparentRails);
  disposables.push(assets);

  const chunkHandles: TrackChunkMeshHandle[] = [];
  const withOceanPiers = !course.isEndlessDemo;

  const removeFromList = <T,>(arr: T[], items: T[]) => {
    for (const item of items) {
      const idx = arr.indexOf(item);
      if (idx >= 0) arr.splice(idx, 1);
    }
  };

  const setTransparency = (transparentLoops: boolean, transparentRails: boolean) => {
    curTransparentLoops = transparentLoops;
    curTransparentRails = transparentRails;
    applyPlasticTransparency(assets.loopFloorMat, transparentLoops, 0.34);
    applyPlasticTransparency(assets.railMat, transparentRails, 0.26);
    const loopRailsClear = transparentLoops || transparentRails;
    applyPlasticTransparency(assets.loopRailMat, loopRailsClear, 0.26);

    for (const m of loopFloorMeshes) {
      m.castShadow = !transparentLoops;
      m.renderOrder = transparentLoops ? 3 : 0;
    }
    for (const m of regularRailMeshes) {
      m.castShadow = !transparentRails;
      m.receiveShadow = !transparentRails;
      m.renderOrder = transparentRails ? 4 : 0;
    }
    for (const m of loopRailMeshes) {
      m.castShadow = !loopRailsClear;
      m.receiveShadow = !loopRailsClear;
      m.renderOrder = loopRailsClear ? 4 : 0;
    }
  };

  const appendChunk = (chunk: TrackChunkSlice, activeRailHeight: number) => {
    const sliceSamples = course.samples.slice(chunk.sampleStartIndex, chunk.sampleEndIndex + 1);
    const sliceBoosters = course.boosters.slice(chunk.boosterStartIndex, chunk.boosterEndIndex);
    const sliceLoops = course.loops.slice(chunk.loopStartIndex, chunk.loopEndIndex);
    const built = buildTrackSectionGeometry(
      course,
      sliceSamples,
      sliceBoosters,
      sliceLoops,
      chunk.sStart,
      chunk.sEnd,
      assets,
      activeRailHeight,
      withOceanPiers,
      curTransparentLoops,
      curTransparentRails,
    );
    group.add(built.group);
    for (const r of built.boosterRollers) boosterRollers.push(r);
    for (const m of built.loopFloorMeshes) loopFloorMeshes.push(m);
    for (const m of built.regularRailMeshes) regularRailMeshes.push(m);
    for (const m of built.loopRailMeshes) loopRailMeshes.push(m);
    chunkHandles.push({
      chunkId: chunk.id,
      sStart: chunk.sStart,
      sEnd: chunk.sEnd,
      group: built.group,
      boosterRollers: built.boosterRollers,
      loopFloorMeshes: built.loopFloorMeshes,
      regularRailMeshes: built.regularRailMeshes,
      loopRailMeshes: built.loopRailMeshes,
      dispose: built.dispose,
    });
  };

  const pruneBehind = (minS: number) => {
    while (chunkHandles.length > 3 && chunkHandles[0].sEnd < minS) {
      const old = chunkHandles.shift()!;
      group.remove(old.group);
      removeFromList(boosterRollers, old.boosterRollers);
      removeFromList(loopFloorMeshes, old.loopFloorMeshes);
      removeFromList(regularRailMeshes, old.regularRailMeshes);
      removeFromList(loopRailMeshes, old.loopRailMeshes);
      old.dispose();
    }
  };

  if (course.isEndlessDemo && course.chunks) {
    for (const chunk of course.chunks) {
      appendChunk(chunk, railHeight);
    }
  } else {
    const builtFull = buildTrackSectionGeometry(
      course,
      course.samples,
      course.boosters,
      course.loops,
      0,
      course.totalLength,
      assets,
      railHeight,
      true,
      curTransparentLoops,
      curTransparentRails,
    );
    group.add(builtFull.group);
    for (const r of builtFull.boosterRollers) boosterRollers.push(r);
    for (const m of builtFull.loopFloorMeshes) loopFloorMeshes.push(m);
    for (const m of builtFull.regularRailMeshes) regularRailMeshes.push(m);
    for (const m of builtFull.loopRailMeshes) loopRailMeshes.push(m);
    disposables.push(builtFull);
  }

  // === START DROP GATE WITH 3 COUNTDOWN LIGHTS (Cleanly ahead of 1..12-car launch grid!) ===
  const startSmp = sampleTrackAt(course, course.startGateS ?? 12.6);
  const startGroup = new THREE.Group();
  orientGroupToSample(startGroup, startSmp);

  const gantryMat = reg(new THREE.MeshStandardMaterial({ color: 0x1e293b, roughness: 0.42, metalness: 0.25 }));
  for (const side of [-1, 1]) {
    const pillar = new THREE.Mesh(reg(new THREE.BoxGeometry(0.32, 2.7, 0.4)), gantryMat);
    pillar.position.set(side * (hw + 0.3), 1.25, 0);
    pillar.castShadow = true;
    startGroup.add(pillar);
  }
  const startHeader = new THREE.Mesh(reg(new THREE.BoxGeometry(hw * 2 + 0.9, 0.6, 0.46)), gantryMat);
  startHeader.position.set(0, 2.55, 0);
  startHeader.castShadow = true;
  startGroup.add(startHeader);

  const lampSpacing = Math.min(0.85, Math.max(0.45, hw * 0.45));
  for (let l = 0; l < 3; l++) {
    const lMat = reg(
      new THREE.MeshStandardMaterial({
        color: 0xef4444,
        emissive: 0xef4444,
        emissiveIntensity: 0.2,
        roughness: 0.2,
      }),
    );
    startLights.push(lMat);
    const lamp = new THREE.Mesh(reg(new THREE.SphereGeometry(0.16, 12, 12)), lMat);
    lamp.position.set((l - 1) * lampSpacing, 2.55, -0.24);
    startGroup.add(lamp);
  }
  group.add(startGroup);

  // === FINISH DIVE ARCH & OPEN-OCEAN SPLASHDOWN BUOYS (Only in normal races — NO finish & NO water in Demo Mode!) ===
  if (!course.isEndlessDemo) {
    const diveArchSmp = sampleTrackAt(course, course.totalLength - 3.6);
    const diveGroup = new THREE.Group();
    orientGroupToSample(diveGroup, diveArchSmp);

    const checkTex = reg(createCheckeredTexture(maxAniso));
    const checkMat = reg(new THREE.MeshStandardMaterial({ color: 0xffffff, map: checkTex, roughness: 0.35 }));
    for (const side of [-1, 1]) {
      const pillar = new THREE.Mesh(reg(new THREE.BoxGeometry(0.36, 3.4, 0.44)), gantryMat);
      pillar.position.set(side * (hw + 0.34), 1.6, 0);
      pillar.castShadow = true;
      diveGroup.add(pillar);
    }
    const diveBanner = new THREE.Mesh(reg(new THREE.BoxGeometry(hw * 2 + 1.05, 1.02, 0.48)), checkMat);
    diveBanner.position.set(0, 3.0, 0);
    diveBanner.castShadow = true;
    diveGroup.add(diveBanner);
    group.add(diveGroup);

    // Pair of crisp floating racing buoys framing the open-ocean splashdown zone (NO container/canister!)
    const sz = course.splashZone;
    const sideX = -sz.entryForward.z;
    const sideZ = sz.entryForward.x;
    const buoyOrangeMat = reg(new THREE.MeshStandardMaterial({ color: 0xff5a0a, roughness: 0.28, metalness: 0.08 }));
    const buoyWhiteMat = reg(new THREE.MeshStandardMaterial({ color: 0xf8fafc, roughness: 0.32, metalness: 0.06 }));
    const buoyBaseGeo = reg(new THREE.CylinderGeometry(0.85, 0.95, 0.65, 18));
    const buoyTopGeo = reg(new THREE.ConeGeometry(0.68, 1.25, 18));
    const buoyFoamGeo = reg(new THREE.RingGeometry(0.95, 1.65, 24));
    buoyFoamGeo.rotateX(-Math.PI / 2);

    const buoySpan = Math.max(6.2, hw + 4.8);
    for (const side of [-1, 1]) {
      const bx = sz.center.x + sideX * side * buoySpan + sz.entryForward.x * 1.5;
      const bz = sz.center.z + sideZ * side * buoySpan + sz.entryForward.z * 1.5;

      const buoyBase = new THREE.Mesh(buoyBaseGeo, buoyWhiteMat);
      buoyBase.position.set(bx, 0.18, bz);
      buoyBase.castShadow = true;
      group.add(buoyBase);

      const buoyTop = new THREE.Mesh(buoyTopGeo, buoyOrangeMat);
      buoyTop.position.set(bx, 1.1, bz);
      buoyTop.castShadow = true;
      group.add(buoyTop);

      const buoyFoam = new THREE.Mesh(buoyFoamGeo, assets.foamRingMat);
      buoyFoam.position.set(bx, 0.06, bz);
      buoyFoam.renderOrder = 2;
      group.add(buoyFoam);
    }
  }

  return {
    group,
    boosterRollers,
    startLights,
    appendChunk,
    pruneBehind,
    setTransparency,
    dispose: () => {
      for (const ch of chunkHandles) ch.dispose();
      for (const d of disposables) d.dispose();
    },
  };
}

function orientGroupToSample(obj: THREE.Object3D, smp: TrackSample): void {
  obj.position.set(smp.pos.x, smp.pos.y, smp.pos.z);
  const basis = new THREE.Matrix4().makeBasis(
    new THREE.Vector3(-smp.right.x, -smp.right.y, -smp.right.z),
    new THREE.Vector3(smp.normal.x, smp.normal.y, smp.normal.z),
    new THREE.Vector3(smp.tangent.x, smp.tangent.y, smp.tangent.z),
  );
  obj.quaternion.setFromRotationMatrix(basis);
}
