import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { computeTrackRailGeometry, sampleTrackAt } from '../../track';
import type {
  BoosterPlacement,
  LoopPlacement,
  TrackCourse,
  TrackObstaclePlacement,
  TrackSample,
} from '../../types';
import type { SharedTrackAssets } from './trackMaterials';

export interface BoosterRollerInstance {
  mesh: THREE.InstancedMesh;
  index: number;
  baseMatrix: THREE.Matrix4;
  spinDir: number;
}

export interface AnimatedGateInstance {
  mesh: THREE.InstancedMesh;
  index: number;
  baseMatrix: THREE.Matrix4;
  centerPos: THREE.Vector3;
  rightVec: THREE.Vector3;
  obs: TrackObstaclePlacement;
}

export function buildExtrudedStripGeometry(
  samples: TrackSample[],
  wallH: number,
  buildProfile: (
    rg: ReturnType<typeof computeTrackRailGeometry>,
    sample: TrackSample,
  ) => Array<[number, number, number, number?]>,
): THREE.BufferGeometry {
  const n = samples.length;
  const sample0Profile = buildProfile(computeTrackRailGeometry(samples[0], wallH), samples[0]);
  const pLen = sample0Profile.length;
  const positions = new Float32Array(n * pLen * 3);
  const uvs = new Float32Array(n * pLen * 2);
  const colors = new Float32Array(n * pLen * 3);
  const indices: number[] = [];

  for (let i = 0; i < n; i++) {
    const sample = samples[i];
    const rg = computeTrackRailGeometry(sample, wallH);
    const profile = buildProfile(rg, sample);

    // Subtle darkening under booster canopies and at the inverted top of loops so geometry stays 3D without shadow maps
    const canopyAo = sample.isBooster ? 0.85 : 1.0;
    const loopAo = sample.isLoop && sample.normal.y < 0.2 ? 0.9 + 0.08 * Math.max(0, sample.normal.y + 1) * 0.5 : 1.0;
    const sectionAo = canopyAo * loopAo;

    for (let j = 0; j < pLen; j++) {
      const [lx, ly, uCoord, rawAo] = profile[j];
      const idx = i * pLen + j;
      positions[idx * 3] = sample.pos.x + rg.flatRight.x * lx + rg.flatUp.x * ly;
      positions[idx * 3 + 1] = sample.pos.y + rg.flatRight.y * lx + rg.flatUp.y * ly;
      positions[idx * 3 + 2] = sample.pos.z + rg.flatRight.z * lx + rg.flatUp.z * ly;
      uvs[idx * 2] = uCoord;
      uvs[idx * 2 + 1] = sample.s * 0.25;
      const ao = (rawAo ?? 1.0) * sectionAo;
      colors[idx * 3] = ao;
      colors[idx * 3 + 1] = ao;
      colors[idx * 3 + 2] = ao;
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

  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  geo.setAttribute('uv', new THREE.BufferAttribute(uvs, 2));
  geo.setAttribute('color', new THREE.BufferAttribute(colors, 3));
  geo.setIndex(indices);
  geo.computeVertexNormals();
  return geo;
}

function mergeStripBucket(
  geos: THREE.BufferGeometry[],
  regLocal: <T extends { dispose: () => void }>(item: T) => T,
): THREE.BufferGeometry | null {
  if (geos.length === 0) return null;
  if (geos.length === 1) {
    geos[0].computeBoundingSphere();
    return regLocal(geos[0]);
  }
  const merged = mergeGeometries(geos, false);
  for (const g of geos) g.dispose();
  if (!merged) {
    throw new Error('Failed to merge extruded track strips');
  }
  merged.computeBoundingSphere();
  return regLocal(merged);
}

export function buildTrackSectionGeometry(
  course: TrackCourse,
  samplesSlice: TrackSample[],
  boostersSlice: BoosterPlacement[],
  loopsSlice: LoopPlacement[],
  obstaclesSlice: TrackObstaclePlacement[],
  sStart: number,
  sEnd: number,
  assets: SharedTrackAssets,
  railHeight: number,
  withOceanPiers: boolean,
  transparentTrack: boolean,
  transparentLoops: boolean,
  transparentRails: boolean,
  lowDetail = false,
): {
  group: THREE.Group;
  rollerInstances: BoosterRollerInstance[];
  gateInstances: AnimatedGateInstance[];
  regularFloorMeshes: THREE.Mesh[];
  loopFloorMeshes: THREE.Mesh[];
  regularRailMeshes: THREE.Mesh[];
  loopRailMeshes: THREE.Mesh[];
  dispose: () => void;
} {
  const group = new THREE.Group();
  const rollerInstances: BoosterRollerInstance[] = [];
  const gateInstances: AnimatedGateInstance[] = [];
  const regularFloorMeshes: THREE.Mesh[] = [];
  const loopFloorMeshes: THREE.Mesh[] = [];
  const regularRailMeshes: THREE.Mesh[] = [];
  const loopRailMeshes: THREE.Mesh[] = [];
  const localDisposables: Array<{ dispose: () => void }> = [];
  const regLocal = <T extends { dispose: () => void }>(item: T): T => {
    localDisposables.push(item);
    return item;
  };

  const hw = course.trackHalfWidth;
  const lanes = Math.max(1, Math.min(10, course.trackLanes ?? Math.round(hw / 0.7)));
  const floorSteps = lowDetail
    ? Math.max(1, Math.min(4, Math.ceil(lanes / 2)))
    : lanes <= 2
      ? lanes * 2
      : lanes;
  const wallH = Math.max(0.25, Math.min(1.0, railHeight));
  const wallT = 0.13;
  const floorT = 0.14;
  const rimH = 0.055;

  // 1. Extruded orange U-channel track ribbon runs (split across jump gaps AND regular vs loop sub-runs,
  // then merged per material category into 1 draw call each!)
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

  const regularFloorGeos: THREE.BufferGeometry[] = [];
  const loopFloorGeos: THREE.BufferGeometry[] = [];
  const regularRailGeos: THREE.BufferGeometry[] = [];
  const loopRailGeos: THREE.BufferGeometry[] = [];
  const rimGeos: THREE.BufferGeometry[] = [];

  for (const sub of subRuns) {
    const isLoop = sub.isLoop;

    const floorGeo = buildExtrudedStripGeometry(sub.samples, wallH, (rg) => {
      const floorUnder = floorT / Math.max(0.6, Math.cos(rg.bankAngle));
      const profile: Array<[number, number, number, number?]> = [
        [rg.leftWallX - wallT, rg.leftFloorY - floorUnder, 0.02, 0.72],
      ];
      for (let k = 0; k <= floorSteps; k++) {
        const frac = k / floorSteps;
        // Rail-corner ambient occlusion: subtly darker right where deck meets side walls
        const edgeDist = Math.min(frac, 1 - frac);
        const cornerAo = edgeDist < 0.01 ? 0.78 : edgeDist < 0.26 ? 0.91 : 1.0;
        profile.push([
          rg.leftWallX + (rg.rightWallX - rg.leftWallX) * frac,
          rg.leftFloorY + (rg.rightFloorY - rg.leftFloorY) * frac,
          0.2 + 0.6 * frac,
          cornerAo,
        ]);
      }
      profile.push([rg.rightWallX + wallT, rg.rightFloorY - floorUnder, 0.98, 0.72]);
      return profile;
    });
    if (isLoop) loopFloorGeos.push(floorGeo);
    else regularFloorGeos.push(floorGeo);

    const leftWallGeo = buildExtrudedStripGeometry(sub.samples, wallH, (rg) => {
      const topBase = Math.max(rg.leftFloorY + 0.04, rg.leftTopY - rimH);
      return [
        [rg.leftWallX - wallT, rg.leftFloorY, 0.0, 0.84],
        [rg.leftWallX - wallT, topBase, 0.45, 0.98],
        [rg.leftWallX, topBase, 0.55, 1.0],
        [rg.leftWallX, rg.leftFloorY, 1.0, 0.78],
      ];
    });
    const rightWallGeo = buildExtrudedStripGeometry(sub.samples, wallH, (rg) => {
      const topBase = Math.max(rg.rightFloorY + 0.04, rg.rightTopY - rimH);
      return [
        [rg.rightWallX, rg.rightFloorY, 0.0, 0.78],
        [rg.rightWallX, topBase, 0.45, 1.0],
        [rg.rightWallX + wallT, topBase, 0.55, 0.98],
        [rg.rightWallX + wallT, rg.rightFloorY, 1.0, 0.84],
      ];
    });
    if (isLoop) loopRailGeos.push(leftWallGeo, rightWallGeo);
    else regularRailGeos.push(leftWallGeo, rightWallGeo);

    const leftRimGeo = buildExtrudedStripGeometry(sub.samples, wallH, (rg) => {
      const topBase = Math.max(rg.leftFloorY + 0.04, rg.leftTopY - rimH);
      return [
        [rg.leftWallX - wallT, topBase, 0.0, 0.86],
        [rg.leftWallX - wallT, rg.leftTopY, 0.3, 1.0],
        [rg.leftWallX, rg.leftTopY, 0.7, 1.0],
        [rg.leftWallX, topBase, 1.0, 0.86],
      ];
    });
    const rightRimGeo = buildExtrudedStripGeometry(sub.samples, wallH, (rg) => {
      const topBase = Math.max(rg.rightFloorY + 0.04, rg.rightTopY - rimH);
      return [
        [rg.rightWallX, topBase, 0.0, 0.86],
        [rg.rightWallX, rg.rightTopY, 0.3, 1.0],
        [rg.rightWallX + wallT, rg.rightTopY, 0.7, 1.0],
        [rg.rightWallX + wallT, topBase, 1.0, 0.86],
      ];
    });
    rimGeos.push(leftRimGeo, rightRimGeo);
  }

  const mergedRegFloor = mergeStripBucket(regularFloorGeos, regLocal);
  if (mergedRegFloor) {
    const floorMesh = new THREE.Mesh(mergedRegFloor, assets.trackMat);
    floorMesh.castShadow = !transparentTrack;
    floorMesh.receiveShadow = !transparentTrack;
    floorMesh.renderOrder = transparentTrack ? 2 : 0;
    group.add(floorMesh);
    regularFloorMeshes.push(floorMesh);
  }

  const mergedLoopFloor = mergeStripBucket(loopFloorGeos, regLocal);
  if (mergedLoopFloor) {
    const floorMesh = new THREE.Mesh(mergedLoopFloor, assets.loopFloorMat);
    floorMesh.castShadow = !transparentLoops;
    floorMesh.receiveShadow = !transparentLoops;
    floorMesh.renderOrder = transparentLoops ? 3 : 0;
    group.add(floorMesh);
    loopFloorMeshes.push(floorMesh);
  }

  const mergedRegRails = mergeStripBucket(regularRailGeos, regLocal);
  if (mergedRegRails) {
    const railMesh = new THREE.Mesh(mergedRegRails, assets.railMat);
    railMesh.castShadow = !transparentRails;
    railMesh.receiveShadow = !transparentRails;
    railMesh.renderOrder = transparentRails ? 4 : 0;
    group.add(railMesh);
    regularRailMeshes.push(railMesh);
  }

  const loopRailsClear = transparentLoops || transparentRails;
  const mergedLoopRails = mergeStripBucket(loopRailGeos, regLocal);
  if (mergedLoopRails) {
    const railMesh = new THREE.Mesh(mergedLoopRails, assets.loopRailMat);
    railMesh.castShadow = !loopRailsClear;
    railMesh.receiveShadow = !loopRailsClear;
    railMesh.renderOrder = loopRailsClear ? 4 : 0;
    group.add(railMesh);
    loopRailMeshes.push(railMesh);
  }

  const mergedRims = mergeStripBucket(rimGeos, regLocal);
  if (mergedRims) {
    const rimMesh = new THREE.Mesh(mergedRims, assets.railRimMat);
    rimMesh.castShadow = false;
    rimMesh.receiveShadow = true;
    group.add(rimMesh);
  }

  // 2. Blue snap-connector clips (strict half-open [sStart, sEnd) so chunked sections never duplicate boundary clips)
  const clipSamples: TrackSample[] = [];
  const firstClipS = Math.max(4, Math.ceil(sStart / 10.5) * 10.5);
  const clipEndLimit = course.isEndlessDemo ? sEnd - 1 : Math.min(sEnd, course.totalLength - 3);
  for (let s = firstClipS; s < clipEndLimit - 1e-4; s += 10.5) {
    const smp = sampleTrackAt(course, s);
    if (!smp.isGap && !smp.isBooster) {
      clipSamples.push(smp);
    }
  }
  if (clipSamples.length > 0) {
    const instClips = regLocal(
      new THREE.InstancedMesh(assets.clipGeo, assets.clipMat, clipSamples.length),
    );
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

  // 3. Motorized flywheel booster gates (instanced into 5 draw calls total!)
  if (boostersSlice.length > 0) {
    const bCount = boostersSlice.length;
    const instPods = regLocal(new THREE.InstancedMesh(assets.podGeo, assets.boosterHousingMat, bCount * 2));
    const instFrames = regLocal(
      new THREE.InstancedMesh(assets.boosterFrameGeo, assets.boosterTrimMat, bCount),
    );
    const instGlows = regLocal(new THREE.InstancedMesh(assets.glowStripGeo, assets.boostGlowMat, bCount));
    const instPads = regLocal(new THREE.InstancedMesh(assets.boosterPadGeo, assets.boosterPadMat, bCount));
    const instRollers = regLocal(
      new THREE.InstancedMesh(assets.wheelGeo, assets.rollerMat, bCount * 2),
    );

    const basis = new THREE.Matrix4();
    const localM = new THREE.Matrix4();
    const worldM = new THREE.Matrix4();
    const vX = new THREE.Vector3();
    const vY = new THREE.Vector3();
    const vZ = new THREE.Vector3();

    boostersSlice.forEach((booster, bIdx) => {
      const smp = sampleTrackAt(course, booster.sMid);
      vX.set(-smp.right.x, -smp.right.y, -smp.right.z);
      vY.set(smp.normal.x, smp.normal.y, smp.normal.z);
      vZ.set(smp.tangent.x, smp.tangent.y, smp.tangent.z);
      basis.makeBasis(vX, vY, vZ);
      basis.setPosition(smp.pos.x, smp.pos.y, smp.pos.z);

      instFrames.setMatrixAt(bIdx, basis);

      localM.makeTranslation(0, 1.54, 0);
      worldM.multiplyMatrices(basis, localM);
      instGlows.setMatrixAt(bIdx, worldM);

      localM.makeTranslation(0, 0.035, 0);
      worldM.multiplyMatrices(basis, localM);
      instPads.setMatrixAt(bIdx, worldM);

      for (let sIdx = 0; sIdx < 2; sIdx++) {
        const side = sIdx === 0 ? -1 : 1;
        const flatIdx = bIdx * 2 + sIdx;

        localM.makeTranslation(side * (hw + 0.6), 0.42, 0);
        worldM.multiplyMatrices(basis, localM);
        instPods.setMatrixAt(flatIdx, worldM);

        localM.makeTranslation(side * (hw + 0.1), 0.34, 0);
        worldM.multiplyMatrices(basis, localM);
        instRollers.setMatrixAt(flatIdx, worldM);
        rollerInstances.push({
          mesh: instRollers,
          index: flatIdx,
          baseMatrix: worldM.clone(),
          spinDir: side,
        });
      }
    });

    instPods.castShadow = true;
    instPods.instanceMatrix.needsUpdate = true;
    instPods.computeBoundingSphere();

    instFrames.instanceMatrix.needsUpdate = true;
    instFrames.computeBoundingSphere();

    instGlows.instanceMatrix.needsUpdate = true;
    instGlows.computeBoundingSphere();

    instPads.instanceMatrix.needsUpdate = true;
    instPads.computeBoundingSphere();
    instPads.renderOrder = 3;

    instRollers.instanceMatrix.needsUpdate = true;
    instRollers.computeBoundingSphere();

    group.add(instPods, instFrames, instGlows, instPads, instRollers);
  }

  // 3b. Jump takeoff lip hazard markers (single InstancedMesh per section)
  const jumpLipSamples: TrackSample[] = [];
  for (let i = 0; i < samplesSlice.length - 1; i++) {
    if (!samplesSlice[i].isGap && samplesSlice[i + 1].isGap) {
      jumpLipSamples.push(samplesSlice[i]);
    }
  }
  if (jumpLipSamples.length > 0) {
    const instLips = regLocal(
      new THREE.InstancedMesh(assets.jumpLipGeo, assets.jumpLipMat, jumpLipSamples.length),
    );
    const instBeacons = regLocal(
      new THREE.InstancedMesh(assets.jumpBeaconGeo, assets.jumpBeaconMat, jumpLipSamples.length * 2),
    );
    const m4 = new THREE.Matrix4();
    const basis = new THREE.Matrix4();
    const vX = new THREE.Vector3();
    const vY = new THREE.Vector3();
    const vZ = new THREE.Vector3();
    const vPos = new THREE.Vector3();

    jumpLipSamples.forEach((smp, idx) => {
      vX.set(-smp.right.x, -smp.right.y, -smp.right.z);
      vY.set(smp.normal.x, smp.normal.y, smp.normal.z);
      vZ.set(smp.tangent.x, smp.tangent.y, smp.tangent.z);
      basis.makeBasis(vX, vY, vZ);
      vPos.set(
        smp.pos.x + smp.normal.x * 0.035 - smp.tangent.x * 0.65,
        smp.pos.y + smp.normal.y * 0.035 - smp.tangent.y * 0.65,
        smp.pos.z + smp.normal.z * 0.035 - smp.tangent.z * 0.65,
      );
      m4.copy(basis).setPosition(vPos);
      instLips.setMatrixAt(idx, m4);

      // Twin edge beacon posts flanking the jump takeoff lip
      for (let sIdx = 0; sIdx < 2; sIdx++) {
        const side = sIdx === 0 ? -1 : 1;
        vPos.set(
          smp.pos.x + smp.right.x * side * (hw + 0.24) + smp.normal.x * 0.42 - smp.tangent.x * 0.35,
          smp.pos.y + smp.right.y * side * (hw + 0.24) + smp.normal.y * 0.42 - smp.tangent.y * 0.35,
          smp.pos.z + smp.right.z * side * (hw + 0.24) + smp.normal.z * 0.42 - smp.tangent.z * 0.35,
        );
        m4.copy(basis).setPosition(vPos);
        instBeacons.setMatrixAt(idx * 2 + sIdx, m4);
      }
    });
    instLips.instanceMatrix.needsUpdate = true;
    instLips.computeBoundingSphere();
    instLips.renderOrder = 3;
    instBeacons.instanceMatrix.needsUpdate = true;
    instBeacons.computeBoundingSphere();
    group.add(instLips, instBeacons);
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
    basePlate.castShadow = false;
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

  // 5. Sleek sky-pier supports reaching into the nearby turquoise ocean (instanced in 3 draw calls!)
  if (withOceanPiers) {
    const firstPierS = Math.max(3, Math.ceil(sStart / 18.0) * 18.0);
    const pierEndLimit = Math.min(sEnd, course.totalLength - 12);
    const pierSamples: Array<{ x: number; z: number; topY: number; totalH: number }> = [];
    for (let s = firstPierS; s < pierEndLimit - 1e-4; s += 18.0) {
      const smp = sampleTrackAt(course, s);
      if (smp.isGap || smp.isLoop) continue;
      const topY = smp.pos.y - floorT - 0.26;
      if (topY < 0.35) continue;
      pierSamples.push({ x: smp.pos.x, z: smp.pos.z, topY, totalH: topY + 5.5 });
    }
    if (pierSamples.length > 0) {
      const instCols = regLocal(
        new THREE.InstancedMesh(assets.pierColGeo, assets.pierMat, pierSamples.length),
      );
      const instFoams = regLocal(
        new THREE.InstancedMesh(assets.foamRingGeo, assets.foamRingMat, pierSamples.length),
      );
      const instCaps = regLocal(
        new THREE.InstancedMesh(assets.capGeo, assets.collarMat, pierSamples.length),
      );
      const dummy = new THREE.Object3D();

      pierSamples.forEach((p, idx) => {
        dummy.position.set(p.x, p.topY - p.totalH * 0.5, p.z);
        dummy.rotation.set(0, 0, 0);
        dummy.scale.set(1, p.totalH, 1);
        dummy.updateMatrix();
        instCols.setMatrixAt(idx, dummy.matrix);

        dummy.position.set(p.x, 0.06, p.z);
        dummy.scale.set(1, 1, 1);
        dummy.updateMatrix();
        instFoams.setMatrixAt(idx, dummy.matrix);

        dummy.position.set(p.x, p.topY - 0.12, p.z);
        dummy.updateMatrix();
        instCaps.setMatrixAt(idx, dummy.matrix);
      });
      instCols.instanceMatrix.needsUpdate = true;
      instCols.computeBoundingSphere();
      instFoams.instanceMatrix.needsUpdate = true;
      instFoams.computeBoundingSphere();
      instFoams.renderOrder = 2;
      instCaps.instanceMatrix.needsUpdate = true;
      instCaps.computeBoundingSphere();
      group.add(instCols, instFoams, instCaps);
    }
  }

  // 6. Batched track obstacles (at most 1 InstancedMesh draw call per obstacle kind per chunk!)
  if (obstaclesSlice.length > 0) {
    const pylons: TrackObstaclePlacement[] = [];
    const speedRings: TrackObstaclePlacement[] = [];
    const splitters: TrackObstaclePlacement[] = [];
    const gates: TrackObstaclePlacement[] = [];

    for (const obs of obstaclesSlice) {
      if (obs.kind === 'pylon') pylons.push(obs);
      else if (obs.kind === 'speed-ring') speedRings.push(obs);
      else if (obs.kind === 'splitter') splitters.push(obs);
      else if (obs.kind === 'gate') gates.push(obs);
    }

    const basis = new THREE.Matrix4();
    const scaleM = new THREE.Matrix4();
    const worldM = new THREE.Matrix4();
    const vX = new THREE.Vector3();
    const vY = new THREE.Vector3();
    const vZ = new THREE.Vector3();

    const buildObsBasis = (smp: TrackSample, lat: number) => {
      vX.set(-smp.right.x, -smp.right.y, -smp.right.z);
      vY.set(smp.normal.x, smp.normal.y, smp.normal.z);
      vZ.set(smp.tangent.x, smp.tangent.y, smp.tangent.z);
      basis.makeBasis(vX, vY, vZ);
      basis.setPosition(
        smp.pos.x + smp.right.x * lat + smp.normal.x * 0.02,
        smp.pos.y + smp.right.y * lat + smp.normal.y * 0.02,
        smp.pos.z + smp.right.z * lat + smp.normal.z * 0.02,
      );
    };

    if (pylons.length > 0) {
      const instPylons = regLocal(new THREE.InstancedMesh(assets.pylonGeo, assets.pylonMat, pylons.length));
      pylons.forEach((obs, idx) => {
        const smp = sampleTrackAt(course, obs.s);
        buildObsBasis(smp, obs.lateral);
        instPylons.setMatrixAt(idx, basis);
      });
      instPylons.instanceMatrix.needsUpdate = true;
      instPylons.computeBoundingSphere();
      group.add(instPylons);
    }

    if (speedRings.length > 0) {
      const instRings = regLocal(
        new THREE.InstancedMesh(assets.speedRingGeo, assets.speedRingMat, speedRings.length),
      );
      speedRings.forEach((obs, idx) => {
        const smp = sampleTrackAt(course, obs.s);
        buildObsBasis(smp, obs.lateral);
        const rScale = Math.max(0.85, Math.min(1.45, obs.radius));
        scaleM.makeScale(rScale, rScale * 1.08, 1.0);
        worldM.multiplyMatrices(basis, scaleM);
        instRings.setMatrixAt(idx, worldM);
      });
      instRings.instanceMatrix.needsUpdate = true;
      instRings.computeBoundingSphere();
      group.add(instRings);
    }

    if (splitters.length > 0) {
      const instSplitters = regLocal(
        new THREE.InstancedMesh(assets.splitterGeo, assets.splitterMat, splitters.length),
      );
      splitters.forEach((obs, idx) => {
        const smp = sampleTrackAt(course, obs.s);
        buildObsBasis(smp, obs.lateral);
        instSplitters.setMatrixAt(idx, basis);
      });
      instSplitters.instanceMatrix.needsUpdate = true;
      instSplitters.computeBoundingSphere();
      group.add(instSplitters);
    }

    if (gates.length > 0) {
      const instGates = regLocal(new THREE.InstancedMesh(assets.gateGeo, assets.gateMat, gates.length));
      gates.forEach((obs, idx) => {
        const smp = sampleTrackAt(course, obs.s);
        buildObsBasis(smp, obs.lateral);
        instGates.setMatrixAt(idx, basis);
        gateInstances.push({
          mesh: instGates,
          index: idx,
          baseMatrix: basis.clone(),
          centerPos: new THREE.Vector3(
            smp.pos.x + smp.normal.x * 0.02,
            smp.pos.y + smp.normal.y * 0.02,
            smp.pos.z + smp.normal.z * 0.02,
          ),
          rightVec: new THREE.Vector3(smp.right.x, smp.right.y, smp.right.z),
          obs,
        });
      });
      instGates.instanceMatrix.needsUpdate = true;
      instGates.computeBoundingSphere();
      if (instGates.boundingSphere) {
        instGates.boundingSphere.radius += hw;
      }
      group.add(instGates);
    }
  }

  return {
    group,
    rollerInstances,
    gateInstances,
    regularFloorMeshes,
    loopFloorMeshes,
    regularRailMeshes,
    loopRailMeshes,
    dispose: () => {
      for (const d of localDisposables) d.dispose();
    },
  };
}

export function orientGroupToSample(obj: THREE.Object3D, smp: TrackSample): void {
  obj.position.set(smp.pos.x, smp.pos.y, smp.pos.z);
  const basis = new THREE.Matrix4().makeBasis(
    new THREE.Vector3(-smp.right.x, -smp.right.y, -smp.right.z),
    new THREE.Vector3(smp.normal.x, smp.normal.y, smp.normal.z),
    new THREE.Vector3(smp.tangent.x, smp.tangent.y, smp.tangent.z),
  );
  obj.quaternion.setFromRotationMatrix(basis);
}
