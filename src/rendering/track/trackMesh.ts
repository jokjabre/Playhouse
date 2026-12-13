import * as THREE from 'three';
import { TRACK_WALL_HEIGHT } from '../../physics';
import { computeObstacleLateral, sampleTrackAt } from '../../track';
import type { TrackChunkSlice, TrackCourse } from '../../types';
import { applyAtlasRectToGeometry } from '../textures';
import {
  type AnimatedGateInstance,
  type BoosterRollerInstance,
  buildTrackSectionGeometry,
  orientGroupToSample,
} from './trackGeometry';
import { createSharedTrackAssets } from './trackMaterials';

const STATIC_CHUNK_LENGTH_M = 100;

export interface TrackChunkMeshHandle {
  chunkId: number;
  sStart: number;
  sEnd: number;
  group: THREE.Group;
  rollerInstances: BoosterRollerInstance[];
  gateInstances: AnimatedGateInstance[];
  regularFloorMeshes: THREE.Mesh[];
  loopFloorMeshes: THREE.Mesh[];
  regularRailMeshes: THREE.Mesh[];
  loopRailMeshes: THREE.Mesh[];
  dispose: () => void;
}

export interface TrackMeshOptions {
  transparentTrack?: boolean;
  transparentLoops?: boolean;
  transparentRails?: boolean;
  lowDetail?: boolean;
}

export interface TrackMeshHandle {
  group: THREE.Group;
  startLights: THREE.MeshStandardMaterial[];
  /** Append a newly generated endless demo chunk mesh onto the live scene! */
  appendChunk: (chunk: TrackChunkSlice, railHeight: number) => void;
  /** Dispose chunk meshes far behind trailing racers so endless mode runs forever at flat memory! */
  pruneBehind: (minS: number) => void;
  /** Live-toggle crystal-clear translucent plastic for track deck, loop decks, and side fences without rebuilding geometry or recompiling shaders. */
  setTransparency: (transparentTrack: boolean, transparentLoops: boolean, transparentRails: boolean) => void;
  /** Builds tiny off-screen dummy meshes referencing both opaque and clear track materials for startup renderer.compile(). */
  createPrewarmGroup: () => { group: THREE.Group; dispose: () => void };
  updateVisuals: (dt: number, elapsed: number, simScale: number, simTime?: number) => void;
  dispose: () => void;
}

const _rotPos = new THREE.Matrix4();
const _rotNeg = new THREE.Matrix4();
const _tmpRollerMat = new THREE.Matrix4();
const _tmpGateMat = new THREE.Matrix4();

export function buildTrackMesh(
  course: TrackCourse,
  maxAniso: number,
  railHeight = TRACK_WALL_HEIGHT,
  options: TrackMeshOptions = {},
): TrackMeshHandle {
  const group = new THREE.Group();
  const rollerInstances: BoosterRollerInstance[] = [];
  const gateInstances: AnimatedGateInstance[] = [];
  const startLights: THREE.MeshStandardMaterial[] = [];
  const regularFloorMeshes: THREE.Mesh[] = [];
  const loopFloorMeshes: THREE.Mesh[] = [];
  const regularRailMeshes: THREE.Mesh[] = [];
  const loopRailMeshes: THREE.Mesh[] = [];
  const disposables: Array<{ dispose: () => void }> = [];
  const reg = <T extends { dispose: () => void }>(item: T): T => {
    disposables.push(item);
    return item;
  };

  let curTransparentTrack = Boolean(options.transparentTrack ?? true);
  let curTransparentLoops = Boolean(options.transparentLoops ?? true);
  let curTransparentRails = Boolean(options.transparentRails ?? true);
  const lowDetail = Boolean(options.lowDetail ?? false);
  let rollerAngle = 0;

  const hw = course.trackHalfWidth;
  const lanes = Math.max(1, Math.min(10, course.trackLanes ?? Math.round(hw / 0.7)));
  const assets = createSharedTrackAssets(
    hw,
    lanes,
    maxAniso,
    curTransparentTrack,
    curTransparentLoops,
    curTransparentRails,
    lowDetail,
  );
  disposables.push(assets);

  const chunkHandles: TrackChunkMeshHandle[] = [];
  const withOceanPiers = !course.isEndlessDemo;

  const removeFromList = <T,>(arr: T[], items: T[]) => {
    for (const item of items) {
      const idx = arr.indexOf(item);
      if (idx >= 0) arr.splice(idx, 1);
    }
  };

  const setTransparency = (
    transparentTrack: boolean,
    transparentLoops: boolean,
    transparentRails: boolean,
  ) => {
    curTransparentTrack = transparentTrack;
    curTransparentLoops = transparentLoops;
    curTransparentRails = transparentRails;
    const loopRailsClear = transparentLoops || transparentRails;

    assets.trackMat = transparentTrack ? assets.trackClearMat : assets.trackOpaqueMat;
    assets.loopFloorMat = transparentLoops ? assets.loopFloorClearMat : assets.loopFloorOpaqueMat;
    assets.railMat = transparentRails ? assets.railClearMat : assets.railOpaqueMat;
    assets.loopRailMat = loopRailsClear ? assets.loopRailClearMat : assets.loopRailOpaqueMat;

    for (const m of regularFloorMeshes) {
      m.material = assets.trackMat;
      m.castShadow = !transparentTrack;
      m.receiveShadow = !transparentTrack;
      m.renderOrder = transparentTrack ? 2 : 0;
    }
    for (const m of loopFloorMeshes) {
      m.material = assets.loopFloorMat;
      m.castShadow = !transparentLoops;
      m.receiveShadow = !transparentLoops;
      m.renderOrder = transparentLoops ? 3 : 0;
    }
    for (const m of regularRailMeshes) {
      m.material = assets.railMat;
      m.castShadow = !transparentRails;
      m.receiveShadow = !transparentRails;
      m.renderOrder = transparentRails ? 4 : 0;
    }
    for (const m of loopRailMeshes) {
      m.material = assets.loopRailMat;
      m.castShadow = !loopRailsClear;
      m.receiveShadow = !loopRailsClear;
      m.renderOrder = loopRailsClear ? 4 : 0;
    }
  };

  const createPrewarmGroup = () => {
    const prewarmGroup = new THREE.Group();
    const dummyGeo = new THREE.PlaneGeometry(0.01, 0.01);
    const dummyColors = new Float32Array(dummyGeo.attributes.position.count * 3);
    dummyColors.fill(1.0);
    dummyGeo.setAttribute('color', new THREE.BufferAttribute(dummyColors, 3));
    const materials = [
      assets.trackOpaqueMat,
      assets.trackClearMat,
      assets.loopFloorOpaqueMat,
      assets.loopFloorClearMat,
      assets.railOpaqueMat,
      assets.railClearMat,
      assets.loopRailOpaqueMat,
      assets.loopRailClearMat,
      assets.boosterPadMat,
      assets.boostGlowMat,
      assets.foamRingMat,
      assets.speedRingMat,
      assets.pylonMat,
      assets.splitterMat,
      assets.gateMat,
    ];
    for (const mat of materials) {
      const m = new THREE.Mesh(dummyGeo, mat);
      m.position.set(0, -100, 0);
      m.frustumCulled = false;
      prewarmGroup.add(m);
    }
    return {
      group: prewarmGroup,
      dispose: () => {
        dummyGeo.dispose();
      },
    };
  };

  const appendChunk = (chunk: TrackChunkSlice, activeRailHeight: number) => {
    const sliceSamples = course.samples.slice(chunk.sampleStartIndex, chunk.sampleEndIndex + 1);
    const sliceBoosters = course.boosters.slice(chunk.boosterStartIndex, chunk.boosterEndIndex);
    const sliceLoops = course.loops.slice(chunk.loopStartIndex, chunk.loopEndIndex);
    const obsStart = chunk.obstacleStartIndex ?? 0;
    const obsEnd = chunk.obstacleEndIndex ?? 0;
    const sliceObstacles =
      course.obstacles && obsEnd > obsStart ? course.obstacles.slice(obsStart, obsEnd) : [];
    const built = buildTrackSectionGeometry(
      course,
      sliceSamples,
      sliceBoosters,
      sliceLoops,
      sliceObstacles,
      chunk.sStart,
      chunk.sEnd,
      assets,
      activeRailHeight,
      withOceanPiers,
      curTransparentTrack,
      curTransparentLoops,
      curTransparentRails,
      lowDetail,
    );
    group.add(built.group);
    for (const r of built.rollerInstances) rollerInstances.push(r);
    for (const g of built.gateInstances) gateInstances.push(g);
    for (const m of built.regularFloorMeshes) regularFloorMeshes.push(m);
    for (const m of built.loopFloorMeshes) loopFloorMeshes.push(m);
    for (const m of built.regularRailMeshes) regularRailMeshes.push(m);
    for (const m of built.loopRailMeshes) loopRailMeshes.push(m);
    chunkHandles.push({
      chunkId: chunk.id,
      sStart: chunk.sStart,
      sEnd: chunk.sEnd,
      group: built.group,
      rollerInstances: built.rollerInstances,
      gateInstances: built.gateInstances,
      regularFloorMeshes: built.regularFloorMeshes,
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
      removeFromList(rollerInstances, old.rollerInstances);
      removeFromList(gateInstances, old.gateInstances);
      removeFromList(regularFloorMeshes, old.regularFloorMeshes);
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
    // Split regular race tracks into ~100m spatial chunks so Three.js frustum-culls off-screen geometry
    const totalSamples = course.samples.length;
    const allObstacles = course.obstacles ?? [];
    let startIdx = 0;
    let chunkId = 0;
    while (startIdx < totalSamples - 1) {
      const sStart = course.samples[startIdx].s;
      const targetSEnd = sStart + STATIC_CHUNK_LENGTH_M;
      let endIdx = startIdx + 1;
      while (endIdx < totalSamples - 1 && course.samples[endIdx].s < targetSEnd) {
        endIdx++;
      }
      const isLastChunk = endIdx >= totalSamples - 1;
      const sEnd = isLastChunk ? course.totalLength : course.samples[endIdx].s;

      const sliceSamples = course.samples.slice(startIdx, endIdx + 1);
      const sliceBoosters = course.boosters.filter((b) =>
        isLastChunk ? b.sMid >= sStart && b.sMid <= sEnd : b.sMid >= sStart && b.sMid < sEnd,
      );
      const sliceLoops = course.loops.filter((l) =>
        isLastChunk ? l.sStart >= sStart && l.sStart <= sEnd : l.sStart >= sStart && l.sStart < sEnd,
      );
      const sliceObstacles = allObstacles.filter((o) =>
        isLastChunk ? o.s >= sStart && o.s <= sEnd : o.s >= sStart && o.s < sEnd,
      );

      const built = buildTrackSectionGeometry(
        course,
        sliceSamples,
        sliceBoosters,
        sliceLoops,
        sliceObstacles,
        sStart,
        sEnd,
        assets,
        railHeight,
        true,
        curTransparentTrack,
        curTransparentLoops,
        curTransparentRails,
        lowDetail,
      );
      group.add(built.group);
      for (const r of built.rollerInstances) rollerInstances.push(r);
      for (const g of built.gateInstances) gateInstances.push(g);
      for (const m of built.regularFloorMeshes) regularFloorMeshes.push(m);
      for (const m of built.loopFloorMeshes) loopFloorMeshes.push(m);
      for (const m of built.regularRailMeshes) regularRailMeshes.push(m);
      for (const m of built.loopRailMeshes) loopRailMeshes.push(m);
      chunkHandles.push({
        chunkId: chunkId++,
        sStart,
        sEnd,
        group: built.group,
        rollerInstances: built.rollerInstances,
        gateInstances: built.gateInstances,
        regularFloorMeshes: built.regularFloorMeshes,
        loopFloorMeshes: built.loopFloorMeshes,
        regularRailMeshes: built.regularRailMeshes,
        loopRailMeshes: built.loopRailMeshes,
        dispose: built.dispose,
      });

      if (isLastChunk) break;
      // 1-sample overlap keeps extruded ribbon vertices & normals seamless across chunk boundaries
      startIdx = endIdx;
    }
  }

  // === START DROP GATE WITH 3 COUNTDOWN LIGHTS ===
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

  // === FINISH DIVE ARCH & OPEN-OCEAN SPLASHDOWN BUOYS ===
  if (!course.isEndlessDemo) {
    const diveArchSmp = sampleTrackAt(course, course.totalLength - 3.6);
    const diveGroup = new THREE.Group();
    orientGroupToSample(diveGroup, diveArchSmp);

    const diveBannerGeo = reg(new THREE.BoxGeometry(hw * 2 + 1.05, 1.02, 0.48));
    applyAtlasRectToGeometry(diveBannerGeo, assets.checkeredUvRect);
    for (const side of [-1, 1]) {
      const pillar = new THREE.Mesh(reg(new THREE.BoxGeometry(0.36, 3.4, 0.44)), gantryMat);
      pillar.position.set(side * (hw + 0.34), 1.6, 0);
      pillar.castShadow = true;
      diveGroup.add(pillar);
    }
    const diveBanner = new THREE.Mesh(diveBannerGeo, assets.checkeredMat);
    diveBanner.position.set(0, 3.0, 0);
    diveBanner.castShadow = true;
    diveGroup.add(diveBanner);
    group.add(diveGroup);

    const sz = course.splashZone;
    const sideX = -sz.entryForward.z;
    const sideZ = sz.entryForward.x;
    const buoyOrangeMat = reg(new THREE.MeshStandardMaterial({ color: 0xd46732, roughness: 0.38, metalness: 0.06 }));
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
    startLights,
    appendChunk,
    pruneBehind,
    setTransparency,
    createPrewarmGroup,
    updateVisuals: (dt: number, elapsed: number, simScale: number, simTime = elapsed) => {
      assets.boostGlowMat.emissiveIntensity = 0.6 + Math.sin(elapsed * 4.0) * 0.18;
      assets.speedRingMat.emissiveIntensity = 1.2 + Math.sin(elapsed * 5.2) * 0.35;
      assets.boosterPadTex.offset.y = -(elapsed * 0.24) % 1;
      assets.jumpBeaconMat.emissiveIntensity = 0.5 + Math.sin(elapsed * 4.5) * 0.2;
      assets.foamRingMat.opacity = 0.38 + Math.sin(elapsed * 2.2) * 0.12;

      if (rollerInstances.length > 0) {
        rollerAngle = (rollerAngle + dt * 11 * simScale) % (Math.PI * 2);
        _rotPos.makeRotationY(rollerAngle);
        _rotNeg.makeRotationY(-rollerAngle);

        let prevMesh: THREE.InstancedMesh | null = null;
        for (const r of rollerInstances) {
          _tmpRollerMat.multiplyMatrices(r.baseMatrix, r.spinDir >= 0 ? _rotPos : _rotNeg);
          r.mesh.setMatrixAt(r.index, _tmpRollerMat);
          if (r.mesh !== prevMesh) {
            r.mesh.instanceMatrix.needsUpdate = true;
            prevMesh = r.mesh;
          }
        }
      }

      if (gateInstances.length > 0) {
        let prevGateMesh: THREE.InstancedMesh | null = null;
        for (const g of gateInstances) {
          const lat = computeObstacleLateral(g.obs, simTime);
          _tmpGateMat.copy(g.baseMatrix);
          _tmpGateMat.setPosition(
            g.centerPos.x + g.rightVec.x * lat,
            g.centerPos.y + g.rightVec.y * lat,
            g.centerPos.z + g.rightVec.z * lat,
          );
          g.mesh.setMatrixAt(g.index, _tmpGateMat);
          if (g.mesh !== prevGateMesh) {
            g.mesh.instanceMatrix.needsUpdate = true;
            prevGateMesh = g.mesh;
          }
        }
      }
    },
    dispose: () => {
      for (const ch of chunkHandles) ch.dispose();
      for (const d of disposables) d.dispose();
    },
  };
}
