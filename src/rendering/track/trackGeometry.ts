import * as THREE from 'three';
import { computeTrackRailGeometry, sampleTrackAt } from '../../track';
import type { BoosterPlacement, LoopPlacement, TrackCourse, TrackSample } from '../../types';
import type { SharedTrackAssets } from './trackMaterials';

export function buildExtrudedStrip(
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

export function buildTrackSectionGeometry(
  course: TrackCourse,
  samplesSlice: TrackSample[],
  boostersSlice: BoosterPlacement[],
  loopsSlice: LoopPlacement[],
  sStart: number,
  sEnd: number,
  assets: SharedTrackAssets,
  railHeight: number,
  withOceanPiers: boolean,
  transparentTrack: boolean,
  transparentLoops: boolean,
  transparentRails: boolean,
): {
  group: THREE.Group;
  boosterRollers: THREE.Object3D[];
  regularFloorMeshes: THREE.Mesh[];
  loopFloorMeshes: THREE.Mesh[];
  regularRailMeshes: THREE.Mesh[];
  loopRailMeshes: THREE.Mesh[];
  dispose: () => void;
} {
  const group = new THREE.Group();
  const boosterRollers: THREE.Object3D[] = [];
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
  const floorSteps = lanes <= 2 ? lanes * 2 : lanes;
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

    // A) Track Floor Deck (subdivided across lanes so white lane dividers ride continuous spline edges!)
    const floorMesh = buildExtrudedStrip(
      sub.samples,
      wallH,
      (rg) => {
        const floorUnder = floorT / Math.max(0.6, Math.cos(rg.bankAngle));
        const profile: Array<[number, number, number]> = [
          [rg.leftWallX - wallT, rg.leftFloorY - floorUnder, 0.02],
        ];
        for (let k = 0; k <= floorSteps; k++) {
          const frac = k / floorSteps;
          profile.push([
            rg.leftWallX + (rg.rightWallX - rg.leftWallX) * frac,
            rg.leftFloorY + (rg.rightFloorY - rg.leftFloorY) * frac,
            0.2 + 0.6 * frac,
          ]);
        }
        profile.push([rg.rightWallX + wallT, rg.rightFloorY - floorUnder, 0.98]);
        return profile;
      },
      isLoop ? assets.loopFloorMat : assets.trackMat,
      regLocal,
    );
    floorMesh.castShadow = isLoop ? !transparentLoops : !transparentTrack;
    floorMesh.receiveShadow = true;
    floorMesh.renderOrder = isLoop ? (transparentLoops ? 3 : 0) : transparentTrack ? 2 : 0;
    group.add(floorMesh);
    if (isLoop) loopFloorMeshes.push(floorMesh);
    else regularFloorMeshes.push(floorMesh);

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

    const floorPad = new THREE.Mesh(assets.boosterPadGeo, assets.boosterPadMat);
    floorPad.position.set(0, 0.035, 0);
    floorPad.renderOrder = 3;
    bGroup.add(floorPad);

    for (const side of [-1, 1]) {
      const post = new THREE.Mesh(assets.postGeo, assets.boosterTrimMat);
      post.position.set(side * (hw + 0.75), 1.15, 0);
      bGroup.add(post);
    }

    group.add(bGroup);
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

  // 5. Sleek sky-pier supports reaching into the nearby turquoise ocean (instanced in 3 draw calls!)
  if (withOceanPiers) {
    const firstPierS = Math.max(3, Math.ceil(sStart / 18.0) * 18.0);
    const pierEndLimit = Math.min(sEnd, course.totalLength - 12);
    const pierSamples: Array<{ x: number; z: number; topY: number; totalH: number }> = [];
    for (let s = firstPierS; s < pierEndLimit; s += 18.0) {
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

  return {
    group,
    boosterRollers,
    regularFloorMeshes,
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

export function orientGroupToSample(obj: THREE.Object3D, smp: TrackSample): void {
  obj.position.set(smp.pos.x, smp.pos.y, smp.pos.z);
  const basis = new THREE.Matrix4().makeBasis(
    new THREE.Vector3(-smp.right.x, -smp.right.y, -smp.right.z),
    new THREE.Vector3(smp.normal.x, smp.normal.y, smp.normal.z),
    new THREE.Vector3(smp.tangent.x, smp.tangent.y, smp.tangent.z),
  );
  obj.quaternion.setFromRotationMatrix(basis);
}
