import * as THREE from 'three';
import { POSE_STRIDE } from '../physics';
import { sampleTrackAt } from '../track';
import type {
  CameraMode,
  CustomCameraRig,
  GamePhase,
  PhysicsConfig,
  RacerState,
  TrackCourse,
  Vec3,
} from '../types';
import {
  type CameraDirectorState,
  computeLeadCompensatedPoint,
  computeSafeCameraHeight,
  type PoseInterpContext,
  stepC1CameraRig,
  stepCameraDirectorFocus,
} from './director';

export interface CameraFrameContext {
  camera: THREE.PerspectiveCamera;
  camDirector: CameraDirectorState;
  camInitialized: boolean;
  phase: GamePhase;
  cameraMode: CameraMode;
  customCamera: CustomCameraRig;
  course: TrackCourse;
  racers: RacerState[];
  sortedNow: RacerState[];
  focusCar: RacerState;
  activeShowCar: RacerState | null;
  physicsConfig: PhysicsConfig;
  titleCenter: Vec3;
  titleOrbitTime: number;
  garagePosition: Vec3;
  pointerOrbitAngle: number;
  pointerZoomOffset?: number;
  tvDirectorClock: number;
  trauma: number;
  showPanningToNext: boolean;
  dt: number;
  prevPoses?: Float32Array | null;
  interpAlpha?: number;
  racerIndexById?: ReadonlyMap<string, number>;
}

export interface CameraUpdateResult {
  camInitialized: boolean;
  focusDistToActive: number;
  camDistToTarget: number;
  lookDistToTarget: number;
}

export interface CustomRigOffset {
  localSide: number;
  localHeight: number;
  localBack: number;
}

interface CameraTargetPose {
  camX: number;
  camY: number;
  camZ: number;
  lookX: number;
  lookY: number;
  lookZ: number;
  upX: number;
  upY: number;
  upZ: number;
  fov: number;
  posDamp: number;
  lookDamp: number;
  useC1DirectorRig: boolean;
  snapCut: boolean;
}

interface GameplaySharedFrame {
  camFocus: RacerState;
  mobilePortrait: number;
  waterBlend: number;
  widthLift: number;
  spreadPull: number;
  fwdX: number;
  fwdZ: number;
  sideX: number;
  sideZ: number;
}

interface ResolvedCustomAnchor {
  posX: number;
  posY: number;
  posZ: number;
  fwdX: number;
  fwdZ: number;
  sideX: number;
  sideZ: number;
  lookTargetX: number;
  lookTargetY: number;
  lookTargetZ: number;
  s: number;
  stationary: boolean;
  snapCut: boolean;
}

// Module-level scratch state (zero per-frame GC allocations)
const _vCamTarget = new THREE.Vector3();
const _vCamLook = new THREE.Vector3();
const _vSmoothedLook = new THREE.Vector3();
const _vCamUp = new THREE.Vector3(0, 1, 0);
const _vPos = new THREE.Vector3();
const _vFwd = new THREE.Vector3();
const _vUp = new THREE.Vector3();
const _vScratchPos = new THREE.Vector3();
const _vScratchFwd = new THREE.Vector3();
const _rigOffset: CustomRigOffset = { localSide: 0, localHeight: 0, localBack: 0 };
const _customAnchor: ResolvedCustomAnchor = {
  posX: 0,
  posY: 0,
  posZ: 0,
  fwdX: 1,
  fwdZ: 0,
  sideX: 0,
  sideZ: 1,
  lookTargetX: 0,
  lookTargetY: 0,
  lookTargetZ: 0,
  s: 0,
  stationary: false,
  snapCut: false,
};

const _pose: CameraTargetPose = {
  camX: 0,
  camY: 0,
  camZ: 0,
  lookX: 0,
  lookY: 0,
  lookZ: 0,
  upX: 0,
  upY: 1,
  upZ: 0,
  fov: 46,
  posDamp: 5.5,
  lookDamp: 6.5,
  useC1DirectorRig: false,
  snapCut: false,
};

function writeCustomRigOffset(
  rig: CustomCameraRig,
  clockSec: number,
  pointerOrbitRad: number,
  zoomOffset: number,
  out: CustomRigOffset,
): void {
  const height = Math.max(1.5, rig.height);
  if (rig.motion === 'orbit') {
    const angle = clockSec * rig.orbitSpeed + pointerOrbitRad;
    const radius = Math.max(3.5, Math.hypot(rig.side, rig.back) + zoomOffset);
    out.localSide = Math.sin(angle) * radius;
    out.localHeight = height;
    out.localBack = Math.cos(angle) * radius;
    return;
  }
  out.localSide = rig.side;
  out.localHeight = height;
  out.localBack = rig.back + zoomOffset;
}

/**
 * Pure math helper computing local camera offsets for CustomCameraRig follow & orbit motions.
 * Exported for deterministic Node unit testing without WebGL.
 */
export function computeCustomRigOffset(
  rig: CustomCameraRig,
  clockSec: number,
  pointerOrbitRad: number,
  zoomOffset: number,
): CustomRigOffset {
  const out: CustomRigOffset = { localSide: 0, localHeight: 0, localBack: 0 };
  writeCustomRigOffset(rig, clockSec, pointerOrbitRad, zoomOffset, out);
  return out;
}

export function initTitleCameraLook(camera: THREE.PerspectiveCamera, titleCenter: Vec3): void {
  camera.position.set(titleCenter.x - 38, titleCenter.y + 34, titleCenter.z + 72);
  _vSmoothedLook.set(titleCenter.x - 18, titleCenter.y - 4, titleCenter.z);
  camera.lookAt(_vSmoothedLook);
}

function applyTitleCamera(ctx: CameraFrameContext): boolean {
  if (ctx.phase !== 'title') return false;

  const ang = 0.72 + Math.sin(ctx.titleOrbitTime) * 0.22 + ctx.pointerOrbitAngle;
  const dist = 82.0;
  _vCamTarget.set(
    ctx.titleCenter.x + Math.cos(ang) * dist,
    ctx.titleCenter.y + 34.0 + Math.sin(ctx.titleOrbitTime * 0.7) * 3.0,
    ctx.titleCenter.z + Math.sin(ang) * dist,
  );
  _vCamLook.set(ctx.titleCenter.x - 18.0, ctx.titleCenter.y - 6.0, ctx.titleCenter.z);

  const alpha = 1 - Math.exp(-2.8 * ctx.dt);
  ctx.camera.position.lerp(_vCamTarget, alpha);
  _vSmoothedLook.lerp(_vCamLook, alpha);
  ctx.camera.up.lerp(_vCamUp.set(0, 1, 0), alpha);
  ctx.camera.lookAt(_vSmoothedLook);
  ctx.camera.fov = THREE.MathUtils.damp(ctx.camera.fov, 44, 4, ctx.dt);
  ctx.camera.updateProjectionMatrix();
  return true;
}

function applyGarageCamera(ctx: CameraFrameContext): boolean {
  if (ctx.phase !== 'garage') return false;

  const ang = 0.58 + ctx.pointerOrbitAngle;
  _vCamTarget.set(
    ctx.garagePosition.x + Math.cos(ang) * 3.9,
    ctx.garagePosition.y + 1.55,
    ctx.garagePosition.z + Math.sin(ang) * 3.9,
  );
  _vCamLook.set(ctx.garagePosition.x, ctx.garagePosition.y + 0.18, ctx.garagePosition.z);

  const alpha = 1 - Math.exp(-7.0 * ctx.dt);
  ctx.camera.position.lerp(_vCamTarget, alpha);
  _vSmoothedLook.lerp(_vCamLook, alpha);
  ctx.camera.up.lerp(_vCamUp.set(0, 1, 0), alpha);
  ctx.camera.lookAt(_vSmoothedLook);
  ctx.camera.fov = THREE.MathUtils.damp(ctx.camera.fov, 38, 6, ctx.dt);
  ctx.camera.updateProjectionMatrix();
  return true;
}

function readInterpolatedRacer(
  ctx: CameraFrameContext,
  racer: RacerState,
  outPos: THREE.Vector3,
  outFwd: THREE.Vector3,
  outUp?: THREE.Vector3,
): void {
  const alpha = ctx.interpAlpha ?? 1;
  const idx = ctx.racerIndexById?.get(racer.id);
  const canInterp =
    Boolean(ctx.prevPoses && idx !== undefined && alpha >= 0 && alpha < 0.999) &&
    (idx as number) * POSE_STRIDE + 8 < (ctx.prevPoses as Float32Array).length;

  if (canInterp && ctx.prevPoses && idx !== undefined) {
    const o = idx * POSE_STRIDE;
    const invA = 1 - alpha;
    outPos.set(
      ctx.prevPoses[o] * invA + racer.pos.x * alpha,
      ctx.prevPoses[o + 1] * invA + racer.pos.y * alpha,
      ctx.prevPoses[o + 2] * invA + racer.pos.z * alpha,
    );
    outFwd.set(
      ctx.prevPoses[o + 3] * invA + racer.forward.x * alpha,
      ctx.prevPoses[o + 4] * invA + racer.forward.y * alpha,
      ctx.prevPoses[o + 5] * invA + racer.forward.z * alpha,
    );
    if (outFwd.lengthSq() < 1e-6) outFwd.set(racer.forward.x, racer.forward.y, racer.forward.z);
    outFwd.normalize();
    if (outUp) {
      outUp.set(
        ctx.prevPoses[o + 6] * invA + racer.up.x * alpha,
        ctx.prevPoses[o + 7] * invA + racer.up.y * alpha,
        ctx.prevPoses[o + 8] * invA + racer.up.z * alpha,
      );
      if (outUp.lengthSq() < 1e-6) outUp.set(racer.up.x, racer.up.y, racer.up.z);
      outUp.normalize();
    }
    return;
  }

  outPos.set(racer.pos.x, racer.pos.y, racer.pos.z);
  outFwd.set(racer.forward.x, racer.forward.y, racer.forward.z);
  if (outFwd.lengthSq() > 1e-6) outFwd.normalize();
  if (outUp) {
    outUp.set(racer.up.x, racer.up.y, racer.up.z);
    if (outUp.lengthSq() > 1e-6) outUp.normalize();
  }
}

function applyLoopCraneBlend(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
  lookAnchor: Vec3,
): void {
  const lb = ctx.camDirector.loopBlend;
  const loopObj =
    ctx.camDirector.lastLoopIndex >= 0 ? ctx.course.loops[ctx.camDirector.lastLoopIndex] : undefined;
  if (lb <= 0.005 || !loopObj) return;

  const uLoop = THREE.MathUtils.clamp(
    (ctx.camDirector.smoothS - loopObj.sStart) / Math.max(1, loopObj.sEnd - loopObj.sStart),
    0,
    1,
  );
  const nx = loopObj.normalAxis.x;
  const nz = loopObj.normalAxis.z;
  const ltx = loopObj.tangentEntry.x;
  const ltz = loopObj.tangentEntry.z;
  const sweepAngle = (uLoop - 0.5) * 1.05;
  const sideRadius =
    (11.6 + shared.widthLift * 0.9 + Math.min(2.4, shared.spreadPull * 0.3)) *
    THREE.MathUtils.lerp(1.0, 0.88, shared.mobilePortrait);
  const sideComp = Math.cos(sweepAngle) * sideRadius;
  const fwdComp = Math.sin(sweepAngle) * sideRadius * 0.68;
  const loopH = 1.6 + Math.sin(uLoop * Math.PI) * 2.0 + shared.widthLift * 0.45;

  const loopCamX = loopObj.center.x + nx * sideComp + ltx * fwdComp;
  const loopCamY = loopObj.center.y + loopH;
  const loopCamZ = loopObj.center.z + nz * sideComp + ltz * fwdComp;
  const loopLookX = THREE.MathUtils.lerp(loopObj.center.x, lookAnchor.x, 0.44);
  const loopLookY = THREE.MathUtils.lerp(loopObj.center.y + 0.3, lookAnchor.y, 0.44);
  const loopLookZ = THREE.MathUtils.lerp(loopObj.center.z, lookAnchor.z, 0.44);

  pose.camX = THREE.MathUtils.lerp(pose.camX, loopCamX, lb);
  pose.camY = THREE.MathUtils.lerp(pose.camY, loopCamY, lb);
  pose.camZ = THREE.MathUtils.lerp(pose.camZ, loopCamZ, lb);
  pose.lookX = THREE.MathUtils.lerp(pose.lookX, loopLookX, lb);
  pose.lookY = THREE.MathUtils.lerp(pose.lookY, loopLookY, lb);
  pose.lookZ = THREE.MathUtils.lerp(pose.lookZ, loopLookZ, lb);
  pose.fov = THREE.MathUtils.lerp(
    pose.fov,
    46 + shared.mobilePortrait * 6 + Math.min(4, ctx.camDirector.smoothSpread * 0.2),
    lb,
  );
}

/**
 * Built-in Mode 1: Auto Director
 * Calm 8s shot holds cycling across 3/4 TV, low chase, front hero, and slow orbit,
 * with smooth airborne, loop, and splashdown framing.
 */
function applyAutoDirectorCamera(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
): void {
  if (ctx.cameraMode !== 'auto') return;

  const dir = ctx.camDirector;
  const t = ctx.tvDirectorClock;
  const shotDuration = 8.0;
  dir.actionShotTimer += ctx.dt;
  if (dir.actionShotTimer >= shotDuration) {
    dir.actionShotTimer = 0;
    dir.actionShotIndex = (dir.actionShotIndex + 1) % 4;
  }

  const shot = dir.actionShotIndex;
  let targetYaw = 0.85; // 0 = directly behind, PI = directly in front
  let targetDist = 11.4;
  let targetHeight = 7.6;
  let targetFov = 44 + shared.mobilePortrait * 7;

  if (shot === 0) {
    // Classic 3/4 TV showcase hold
    targetYaw = 0.88;
    targetDist = 11.4 + shared.widthLift * 0.5 + shared.spreadPull * 0.3;
    targetHeight = 7.8 + shared.widthLift * 0.4 + shared.spreadPull * 0.25;
    targetFov = 43 + shared.mobilePortrait * 8;
  } else if (shot === 1) {
    // Low dynamic chase
    targetYaw = 0.22;
    targetDist = 6.2 + shared.widthLift * 0.35;
    targetHeight = 2.6 + shared.widthLift * 0.25;
    targetFov = 48 + shared.mobilePortrait * 6 + Math.min(4, shared.camFocus.speed * 0.08);
  } else if (shot === 2) {
    // Front 3/4 reverse hero angle looking back at oncoming cars
    targetYaw = Math.PI - 0.42;
    targetDist = 9.8 + shared.widthLift * 0.35;
    targetHeight = 3.2 + shared.widthLift * 0.25;
    targetFov = 42 + shared.mobilePortrait * 6;
  } else {
    // Slow scenic orbit
    targetYaw = t * 0.42 + ctx.pointerOrbitAngle;
    targetDist = 9.4 + shared.widthLift * 0.5;
    targetHeight = 4.6 + Math.sin(t * 0.28) * 1.6;
    targetFov = 44 + shared.mobilePortrait * 6;
  }

  // Smooth airborne framing on jumps
  const jb = dir.jumpBlend;
  if (jb > 0.005) {
    targetYaw = THREE.MathUtils.lerp(targetYaw, 1.05 + Math.sin(t * 0.4) * 0.3, jb);
    targetDist = THREE.MathUtils.lerp(targetDist, 9.6, jb);
    targetHeight = THREE.MathUtils.lerp(targetHeight, 3.8, jb);
    targetFov = THREE.MathUtils.lerp(targetFov, 44 + shared.mobilePortrait * 6, jb);
  }

  // Smooth splashdown framing on ocean finale
  const wb = shared.waterBlend;
  if (wb > 0.005) {
    targetDist = THREE.MathUtils.lerp(targetDist, 10.8, wb);
    targetHeight = THREE.MathUtils.lerp(targetHeight, 5.2, wb);
  }

  const morphAlpha = 1 - Math.exp(-1.6 * ctx.dt);
  const dYaw = Math.atan2(
    Math.sin(targetYaw - dir.actionYawOffset),
    Math.cos(targetYaw - dir.actionYawOffset),
  );
  dir.actionYawOffset += dYaw * morphAlpha;
  dir.actionDist = THREE.MathUtils.lerp(dir.actionDist, targetDist, morphAlpha);
  dir.actionHeight = THREE.MathUtils.lerp(dir.actionHeight, targetHeight, morphAlpha);
  dir.actionFov = THREE.MathUtils.lerp(dir.actionFov, targetFov, morphAlpha);

  pose.useC1DirectorRig = true;
  pose.posDamp = 4.8;
  pose.lookDamp = 6.2;

  const camAnchor = computeLeadCompensatedPoint(dir, pose.posDamp, 1.45, 0.04);
  const lookAnchor = computeLeadCompensatedPoint(dir, pose.lookDamp, 1.55, 0.08);
  const dist = dir.actionDist * THREE.MathUtils.lerp(1.0, 0.88, shared.mobilePortrait);
  const backComp = Math.cos(dir.actionYawOffset) * dist;
  const sideComp = Math.sin(dir.actionYawOffset) * dist;

  const desiredY = camAnchor.y + dir.actionHeight;
  const safeTrackY = computeSafeCameraHeight(
    ctx.course,
    dir.smoothS,
    desiredY,
    Math.max(0.85, Math.min(3.5, dir.actionHeight * 0.5)),
  );
  const oceanY = Math.max(2.4, desiredY);

  pose.fov = dir.actionFov + Math.min(4.0, dir.smoothSpread * 0.2);
  pose.camX = camAnchor.x - shared.fwdX * backComp + shared.sideX * sideComp;
  pose.camY = THREE.MathUtils.lerp(safeTrackY, oceanY, wb);
  pose.camZ = camAnchor.z - shared.fwdZ * backComp + shared.sideZ * sideComp;
  pose.lookX = lookAnchor.x + shared.fwdX * THREE.MathUtils.lerp(1.2, 0.3, wb);
  pose.lookY = lookAnchor.y + 0.3;
  pose.lookZ = lookAnchor.z + shared.fwdZ * THREE.MathUtils.lerp(1.2, 0.3, wb);

  applyLoopCraneBlend(ctx, pose, shared, lookAnchor);
}

/**
 * Built-in Mode 2: TV 3/4
 * Fixed iconic 3/4 elevated HotWheels showcase angle (side: 9.5, height: 8.5, back: 6.5)
 * scaled by track width & pack spread — zero hidden physicsConfig camera offsets.
 */
function applyTvCamera(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
): void {
  if (ctx.cameraMode !== 'tv') return;

  const smoothTrackSmp = sampleTrackAt(ctx.course, ctx.camDirector.smoothS);
  const smoothAheadSmp = sampleTrackAt(
    ctx.course,
    Math.min(ctx.course.totalLength, ctx.camDirector.smoothS + 8.5),
  );

  pose.useC1DirectorRig = true;
  pose.posDamp = 4.2;
  pose.lookDamp = 6.0;

  const camAnchor = computeLeadCompensatedPoint(ctx.camDirector, pose.posDamp, 1.45, 0.04);
  const lookAnchor = computeLeadCompensatedPoint(ctx.camDirector, pose.lookDamp, 1.55, 0.08);
  const wb = shared.waterBlend;
  const jb = ctx.camDirector.jumpBlend;

  const px = camAnchor.x;
  const trackBlendY = THREE.MathUtils.lerp(camAnchor.y, smoothTrackSmp.pos.y + 0.35, 0.28);
  const py = THREE.MathUtils.lerp(trackBlendY, camAnchor.y, wb);
  const pz = camAnchor.z;

  const sideScale = THREE.MathUtils.lerp(1.0, 0.7, shared.mobilePortrait);
  const backScale = THREE.MathUtils.lerp(1.0, 1.18, shared.mobilePortrait);
  const heightScale = THREE.MathUtils.lerp(1.0, 1.06, shared.mobilePortrait);

  const sideDist =
    (9.5 + jb * 1.0 + shared.widthLift * 0.55 + shared.spreadPull * 0.32) * sideScale;
  const backDist =
    (6.5 - jb * 0.7 + shared.widthLift * 0.45 + shared.spreadPull * 0.36) * backScale;
  const heightLift =
    Math.max(1.5, 8.5 - jb * 0.25 + shared.widthLift * 0.42 + shared.spreadPull * 0.28) *
    heightScale;

  const safeTrackCamY = computeSafeCameraHeight(
    ctx.course,
    ctx.camDirector.smoothS,
    py + heightLift,
    3.6,
  );
  const oceanCamY = Math.max(2.4, py + heightLift);

  pose.camX = px + shared.sideX * sideDist - shared.fwdX * backDist;
  pose.camY = THREE.MathUtils.lerp(safeTrackCamY, oceanCamY, wb);
  pose.camZ = pz + shared.sideZ * sideDist - shared.fwdZ * backDist;

  const trackLookFwd = THREE.MathUtils.lerp(1.8, 1.25, shared.mobilePortrait);
  const lookFwdShift = THREE.MathUtils.lerp(trackLookFwd, 0.4, wb);
  const trackLookY = THREE.MathUtils.lerp(lookAnchor.y, smoothAheadSmp.pos.y, 0.18) + 0.15;
  pose.lookX = lookAnchor.x + shared.fwdX * lookFwdShift;
  pose.lookY = THREE.MathUtils.lerp(trackLookY, lookAnchor.y + 0.15, wb);
  pose.lookZ = lookAnchor.z + shared.fwdZ * lookFwdShift;
  pose.fov =
    43 + shared.mobilePortrait * 8 + Math.min(4.5, ctx.camDirector.smoothSpread * 0.24);

  applyLoopCraneBlend(ctx, pose, shared, lookAnchor);
}

/**
 * Built-in Mode 3: Chase
 * Pure dynamic behind-car chase (back: 4.2, height: 3.4).
 */
function applyChaseCamera(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
): void {
  if (ctx.cameraMode !== 'chase') return;

  const { camFocus, mobilePortrait, widthLift, fwdX, fwdZ, waterBlend } = shared;
  const smp = sampleTrackAt(ctx.course, camFocus.s);
  const aheadSmp = sampleTrackAt(ctx.course, Math.min(ctx.course.totalLength, camFocus.s + 14));

  pose.posDamp = 7.5;
  pose.lookDamp = 10.0;
  pose.fov = 46 + mobilePortrait * 7 + Math.min(6, camFocus.speed * 0.16);

  const chaseBack = 4.2 + widthLift * 0.42;
  const chaseHeight = 3.4 + widthLift * 0.35;
  const leadX = _vPos.x + camFocus.vel.x * (0.9 / pose.posDamp);
  const leadY = _vPos.y + camFocus.vel.y * (0.6 / pose.posDamp);
  const leadZ = _vPos.z + camFocus.vel.z * (0.9 / pose.posDamp);

  const safeTrackChaseY = computeSafeCameraHeight(
    ctx.course,
    camFocus.s,
    leadY + chaseHeight,
    Math.max(0.85, Math.min(2.4, chaseHeight * 0.6)),
  );
  const oceanChaseY = Math.max(2.2, leadY + chaseHeight);
  const chaseAheadBlend = THREE.MathUtils.lerp(0.34, 0, waterBlend);

  pose.camX = leadX - fwdX * chaseBack;
  pose.camY = THREE.MathUtils.lerp(safeTrackChaseY, oceanChaseY, waterBlend);
  pose.camZ = leadZ - fwdZ * chaseBack;
  pose.lookX = THREE.MathUtils.lerp(leadX, aheadSmp.pos.x, chaseAheadBlend);
  pose.lookY = THREE.MathUtils.lerp(leadY + 0.35, aheadSmp.pos.y + 0.25, chaseAheadBlend);
  pose.lookZ = THREE.MathUtils.lerp(leadZ, aheadSmp.pos.z, chaseAheadBlend);

  const lb = ctx.camDirector.loopBlend;
  if (lb > 0.005) {
    const loopCamX =
      _vPos.x - _vFwd.x * 3.6 + _vUp.x * 2.2 + smp.right.x * (3.8 + widthLift * 0.5);
    const loopCamY =
      _vPos.y - _vFwd.y * 3.6 + _vUp.y * 2.2 + smp.right.y * (3.8 + widthLift * 0.5);
    const loopCamZ =
      _vPos.z - _vFwd.z * 3.6 + _vUp.z * 2.2 + smp.right.z * (3.8 + widthLift * 0.5);
    const loopLookX = _vPos.x + _vFwd.x * 2.6 + _vUp.x * 0.3;
    const loopLookY = _vPos.y + _vFwd.y * 2.6 + _vUp.y * 0.3;
    const loopLookZ = _vPos.z + _vFwd.z * 2.6 + _vUp.z * 0.3;
    pose.camX = THREE.MathUtils.lerp(pose.camX, loopCamX, lb);
    pose.camY = THREE.MathUtils.lerp(pose.camY, loopCamY, lb);
    pose.camZ = THREE.MathUtils.lerp(pose.camZ, loopCamZ, lb);
    pose.lookX = THREE.MathUtils.lerp(pose.lookX, loopLookX, lb);
    pose.lookY = THREE.MathUtils.lerp(pose.lookY, loopLookY, lb);
    pose.lookZ = THREE.MathUtils.lerp(pose.lookZ, loopLookZ, lb);
    pose.upX = THREE.MathUtils.lerp(0, _vUp.x, 0.2 * lb);
    pose.upY = THREE.MathUtils.lerp(1, _vUp.y, 0.2 * lb);
    pose.upZ = THREE.MathUtils.lerp(0, _vUp.z, 0.2 * lb);
  }
}

/**
 * Built-in Mode 4: Front Hero
 * Pure front 3/4 reverse hero angle (side: 4.2, height: 3.2, back: -9.0)
 * looking back at oncoming cars, headlights, and emergency lightbars.
 */
function applyFrontHeroCamera(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
): void {
  if (ctx.cameraMode !== 'front') return;

  pose.useC1DirectorRig = true;
  pose.posDamp = 4.6;
  pose.lookDamp = 6.5;

  const camAnchor = computeLeadCompensatedPoint(ctx.camDirector, pose.posDamp, 1.45, 0.05);
  const lookAnchor = computeLeadCompensatedPoint(ctx.camDirector, pose.lookDamp, 1.55, 0.08);
  const wb = shared.waterBlend;

  const sideScale = THREE.MathUtils.lerp(1.0, 0.72, shared.mobilePortrait);
  const sideDist = (4.2 + shared.widthLift * 0.35 + shared.spreadPull * 0.22) * sideScale;
  const backDist = -(9.0 + shared.widthLift * 0.4 + shared.spreadPull * 0.3);
  const heightLift = 3.2 + shared.widthLift * 0.28 + shared.spreadPull * 0.18;

  const safeTrackCamY = computeSafeCameraHeight(
    ctx.course,
    Math.min(ctx.course.totalLength, ctx.camDirector.smoothS + 8),
    camAnchor.y + heightLift,
    1.8,
  );
  const oceanCamY = Math.max(2.2, camAnchor.y + heightLift);

  pose.camX = camAnchor.x + shared.sideX * sideDist - shared.fwdX * backDist;
  pose.camY = THREE.MathUtils.lerp(safeTrackCamY, oceanCamY, wb);
  pose.camZ = camAnchor.z + shared.sideZ * sideDist - shared.fwdZ * backDist;

  // Look slightly behind the nose of the lead group so pursuing cars frame nicely behind the leader
  pose.lookX = lookAnchor.x - shared.fwdX * THREE.MathUtils.lerp(1.1, 0.3, wb);
  pose.lookY = lookAnchor.y + 0.3;
  pose.lookZ = lookAnchor.z - shared.fwdZ * THREE.MathUtils.lerp(1.1, 0.3, wb);
  pose.fov = 42 + shared.mobilePortrait * 7 + Math.min(4.0, ctx.camDirector.smoothSpread * 0.22);

  applyLoopCraneBlend(ctx, pose, shared, lookAnchor);
}

function pickNextFlybyAnchor(ctx: CameraFrameContext, camFocus: RacerState): void {
  const dir = ctx.camDirector;
  const remaining = Math.max(0, ctx.course.totalLength - camFocus.s);
  const lookAhead = remaining > 12 ? Math.min(remaining - 2, 30 + (dir.flybyCutIndex % 3) * 6) : 0;
  const anchorS = THREE.MathUtils.clamp(camFocus.s + lookAhead, 0, ctx.course.totalLength);
  const smp = sampleTrackAt(ctx.course, anchorS);
  const pattern = dir.flybyCutIndex % 4;
  const halfW = ctx.course.trackHalfWidth;

  let sideOffset = (halfW + 3.4) * (pattern % 2 === 0 ? 1 : -1);
  let heightOffset = 2.6;
  if (pattern === 1 && smp.pos.y > 4.5) {
    sideOffset = -(halfW * 0.6 + 1.5);
    heightOffset = -2.2;
  } else if (pattern === 2) {
    sideOffset = -(halfW + 4.0);
    heightOffset = 6.2;
  } else if (pattern === 3 && smp.pos.y > 4.8) {
    sideOffset = 0.6;
    heightOffset = -2.0;
  }

  dir.flybyAnchorS = anchorS;
  dir.flybyAnchorPos.x = smp.pos.x + smp.right.x * sideOffset;
  dir.flybyAnchorPos.y = Math.max(2.4, smp.pos.y + heightOffset);
  dir.flybyAnchorPos.z = smp.pos.z + smp.right.z * sideOffset;
  dir.flybyAnchorActive = true;
  dir.flybyCutIndex += 1;
}

/**
 * Built-in Mode 5: Flyby
 * Stationary track-side pass-by hops ahead of the pack with smooth telephoto tracking.
 */
function applyFlybyCamera(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
): void {
  if (ctx.cameraMode !== 'flyby') return;

  const dir = ctx.camDirector;
  const camFocus = shared.camFocus;
  const dx = _vPos.x - dir.flybyAnchorPos.x;
  const dy = _vPos.y - dir.flybyAnchorPos.y;
  const dz = _vPos.z - dir.flybyAnchorPos.z;
  const distSq = dx * dx + dy * dy + dz * dz;

  const needNewAnchor =
    !dir.flybyAnchorActive ||
    camFocus.s < dir.flybyAnchorS - 80 ||
    camFocus.s > dir.flybyAnchorS + 16 ||
    distSq > 68 * 68;

  if (needNewAnchor) {
    pickNextFlybyAnchor(ctx, camFocus);
    pose.snapCut = true;
  }

  const dist = Math.hypot(
    _vPos.x - dir.flybyAnchorPos.x,
    _vPos.y - dir.flybyAnchorPos.y,
    _vPos.z - dir.flybyAnchorPos.z,
  );
  const closeBlend = 1 - THREE.MathUtils.clamp((dist - 6) / 30, 0, 1);
  pose.useC1DirectorRig = true;
  pose.posDamp = 30;
  pose.lookDamp = 7.5;
  pose.fov = THREE.MathUtils.lerp(32, 50, closeBlend) + shared.mobilePortrait * 6;
  pose.camX = dir.flybyAnchorPos.x;
  pose.camY = dir.flybyAnchorPos.y;
  pose.camZ = dir.flybyAnchorPos.z;
  pose.lookX = _vPos.x;
  pose.lookY = _vPos.y + 0.35;
  pose.lookZ = _vPos.z;
}

/**
 * Built-in Mode 6: Hood
 * First-person hood/bumper camera attached directly to the focus car.
 */
function applyHoodCamera(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
): void {
  if (ctx.cameraMode !== 'hood') return;

  pose.posDamp = 18;
  pose.lookDamp = 20;
  pose.fov = 58 + shared.mobilePortrait * 6 + Math.min(9, shared.camFocus.speed * 0.25);
  pose.camX = _vPos.x + _vFwd.x * 0.28 + _vUp.x * 0.72;
  pose.camY = _vPos.y + _vFwd.y * 0.28 + _vUp.y * 0.72;
  pose.camZ = _vPos.z + _vFwd.z * 0.28 + _vUp.z * 0.72;
  pose.lookX = _vPos.x + _vFwd.x * 9.0 + _vUp.x * 0.45;
  pose.lookY = _vPos.y + _vFwd.y * 9.0 + _vUp.y * 0.45;
  pose.lookZ = _vPos.z + _vFwd.z * 9.0 + _vUp.z * 0.45;
  pose.upX = _vUp.x;
  pose.upY = _vUp.y;
  pose.upZ = _vUp.z;
}

function resolveStationaryTrackSide(
  ctx: CameraFrameContext,
  refS: number,
  sideOffset: number,
  heightOffset: number,
): boolean {
  const dir = ctx.camDirector;
  const needReanchor =
    !dir.customTrackAnchorActive ||
    refS > dir.customTrackAnchorS + 18 ||
    refS < dir.customTrackAnchorS - 80;

  if (!needReanchor) return false;

  const remaining = Math.max(0, ctx.course.totalLength - refS);
  const lookAhead = remaining > 14 ? Math.min(remaining - 2, 26) : 0;
  const anchorS = THREE.MathUtils.clamp(refS + lookAhead, 0, ctx.course.totalLength);
  const smp = sampleTrackAt(ctx.course, anchorS);
  const signedSide = Math.abs(sideOffset) < 1.2 ? ctx.course.trackHalfWidth + 3.5 : sideOffset;

  dir.customTrackAnchorS = anchorS;
  dir.customTrackAnchorPos.x = smp.pos.x + smp.right.x * signedSide;
  dir.customTrackAnchorPos.y = Math.max(2.0, smp.pos.y + Math.max(1.5, heightOffset));
  dir.customTrackAnchorPos.z = smp.pos.z + smp.right.z * signedSide;
  dir.customTrackAnchorActive = true;
  return true;
}

function resolveCustomAnchor(
  ctx: CameraFrameContext,
  shared: GameplaySharedFrame,
  rig: CustomCameraRig,
  out: ResolvedCustomAnchor,
): void {
  out.stationary = false;
  out.snapCut = false;

  if (rig.anchor === 'pack') {
    const camAnchor = computeLeadCompensatedPoint(ctx.camDirector, 5.2, 1.45, 0.04);
    out.posX = camAnchor.x;
    out.posY = camAnchor.y;
    out.posZ = camAnchor.z;
    out.fwdX = shared.fwdX;
    out.fwdZ = shared.fwdZ;
    out.sideX = shared.sideX;
    out.sideZ = shared.sideZ;
    out.lookTargetX = camAnchor.x;
    out.lookTargetY = camAnchor.y;
    out.lookTargetZ = camAnchor.z;
    out.s = ctx.camDirector.smoothS;
    return;
  }

  if (rig.anchor === 'lead-car' || rig.anchor === 'player-car') {
    const targetCar =
      rig.anchor === 'lead-car'
        ? (ctx.sortedNow[0] ?? shared.camFocus)
        : (ctx.racers.find((r) => r.isPlayer) ?? ctx.focusCar);
    readInterpolatedRacer(ctx, targetCar, _vScratchPos, _vScratchFwd);
    const hLen = Math.hypot(_vScratchFwd.x, _vScratchFwd.z);
    const fx = hLen > 0.15 ? _vScratchFwd.x / hLen : shared.fwdX;
    const fz = hLen > 0.15 ? _vScratchFwd.z / hLen : shared.fwdZ;

    out.posX = _vScratchPos.x;
    out.posY = _vScratchPos.y;
    out.posZ = _vScratchPos.z;
    out.fwdX = fx;
    out.fwdZ = fz;
    out.sideX = -fz;
    out.sideZ = fx;
    out.lookTargetX = _vScratchPos.x;
    out.lookTargetY = _vScratchPos.y;
    out.lookTargetZ = _vScratchPos.z;
    out.s = targetCar.s;
    return;
  }

  // 'track-side': stationary track sample ahead of pack, re-anchoring smoothly when pack passes > 18m
  const reanchored = resolveStationaryTrackSide(
    ctx,
    ctx.camDirector.smoothS,
    rig.side,
    rig.height,
  );
  const dir = ctx.camDirector;
  out.posX = dir.customTrackAnchorPos.x;
  out.posY = dir.customTrackAnchorPos.y;
  out.posZ = dir.customTrackAnchorPos.z;
  out.fwdX = shared.fwdX;
  out.fwdZ = shared.fwdZ;
  out.sideX = shared.sideX;
  out.sideZ = shared.sideZ;
  out.lookTargetX = dir.smoothPos.x;
  out.lookTargetY = dir.smoothPos.y;
  out.lookTargetZ = dir.smoothPos.z;
  out.s = dir.smoothS;
  out.stationary = true;
  out.snapCut = reanchored;
}

function applyCustomMotion(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
  rig: CustomCameraRig,
  anchor: ResolvedCustomAnchor,
): void {
  const zoomOffset = ctx.pointerZoomOffset ?? 0;
  pose.useC1DirectorRig = true;
  pose.fov = rig.fov;

  if (rig.motion === 'pass-by' || anchor.stationary) {
    if (!anchor.stationary) {
      const reanchored = resolveStationaryTrackSide(ctx, anchor.s, rig.side, rig.height);
      if (reanchored) pose.snapCut = true;
      pose.camX = ctx.camDirector.customTrackAnchorPos.x;
      pose.camY = ctx.camDirector.customTrackAnchorPos.y;
      pose.camZ = ctx.camDirector.customTrackAnchorPos.z;
    } else {
      pose.camX = anchor.posX;
      pose.camY = anchor.posY;
      pose.camZ = anchor.posZ;
      if (anchor.snapCut) pose.snapCut = true;
    }

    const dist = Math.hypot(
      anchor.lookTargetX - pose.camX,
      anchor.lookTargetY - pose.camY,
      anchor.lookTargetZ - pose.camZ,
    );
    const teleBlend = THREE.MathUtils.clamp((dist - 10) / 36, 0, 1);
    pose.posDamp = 24;
    pose.lookDamp = 7.5;
    pose.lookX = anchor.lookTargetX + anchor.fwdX * rig.lookAhead * 0.25;
    pose.lookY = anchor.lookTargetY + 0.35;
    pose.lookZ = anchor.lookTargetZ + anchor.fwdZ * rig.lookAhead * 0.25;
    pose.fov = THREE.MathUtils.clamp(rig.fov - teleBlend * 10, 28, 78);
    return;
  }

  writeCustomRigOffset(rig, ctx.tvDirectorClock, ctx.pointerOrbitAngle, zoomOffset, _rigOffset);

  if (rig.motion === 'orbit') {
    pose.posDamp = 6.2;
    pose.lookDamp = 7.2;
    const desiredY = anchor.posY + _rigOffset.localHeight;
    const safeY = computeSafeCameraHeight(
      ctx.course,
      anchor.s,
      desiredY,
      Math.max(0.85, Math.min(2.8, _rigOffset.localHeight * 0.45)),
    );
    pose.camX = anchor.posX + anchor.sideX * _rigOffset.localSide - anchor.fwdX * _rigOffset.localBack;
    pose.camY = THREE.MathUtils.lerp(safeY, Math.max(2.2, desiredY), shared.waterBlend);
    pose.camZ = anchor.posZ + anchor.sideZ * _rigOffset.localSide - anchor.fwdZ * _rigOffset.localBack;
    pose.lookX = anchor.lookTargetX + anchor.fwdX * rig.lookAhead * 0.35;
    pose.lookY = anchor.lookTargetY + 0.35;
    pose.lookZ = anchor.lookTargetZ + anchor.fwdZ * rig.lookAhead * 0.35;
    return;
  }

  // 'follow'
  pose.posDamp = 5.2;
  pose.lookDamp = 6.8;
  const desiredY = anchor.posY + _rigOffset.localHeight;
  const safeY = computeSafeCameraHeight(
    ctx.course,
    anchor.s,
    desiredY,
    Math.max(0.85, Math.min(3.2, _rigOffset.localHeight * 0.5)),
  );
  pose.camX = anchor.posX + anchor.sideX * _rigOffset.localSide - anchor.fwdX * _rigOffset.localBack;
  pose.camY = THREE.MathUtils.lerp(safeY, Math.max(2.2, desiredY), shared.waterBlend);
  pose.camZ = anchor.posZ + anchor.sideZ * _rigOffset.localSide - anchor.fwdZ * _rigOffset.localBack;
  pose.lookX = anchor.lookTargetX + anchor.fwdX * rig.lookAhead;
  pose.lookY = anchor.lookTargetY + 0.35;
  pose.lookZ = anchor.lookTargetZ + anchor.fwdZ * rig.lookAhead;
}

/**
 * Mode 7: Composable Custom Rig
 * Driven by CustomCameraRig (anchor, motion, side, height, back, fov, orbitSpeed, lookAhead)
 * plus live pointer drag orbit and wheel zoom offset.
 */
function applyCustomRigCamera(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
): void {
  if (ctx.cameraMode !== 'custom') return;
  resolveCustomAnchor(ctx, shared, ctx.customCamera, _customAnchor);
  applyCustomMotion(ctx, pose, shared, ctx.customCamera, _customAnchor);
}

function applyCameraRigSmoothing(ctx: CameraFrameContext, pose: CameraTargetPose): boolean {
  const { camera, camDirector, dt } = ctx;
  _vCamTarget.set(pose.camX, pose.camY, pose.camZ);
  _vCamLook.set(pose.lookX, pose.lookY, pose.lookZ);

  if (pose.useC1DirectorRig) {
    if (pose.snapCut) {
      camDirector.initialized = false;
    }
    stepC1CameraRig(camDirector, _vCamTarget, _vCamLook, pose.posDamp, pose.lookDamp, dt);
    camera.position.set(camDirector.camPos.x, camDirector.camPos.y, camDirector.camPos.z);
    _vSmoothedLook.set(camDirector.lookPos.x, camDirector.lookPos.y, camDirector.lookPos.z);
    _vCamUp.set(pose.upX, pose.upY, pose.upZ).normalize();
    camera.up.lerp(_vCamUp, 1 - Math.exp(-3.8 * dt)).normalize();
    return true;
  }

  if (!ctx.camInitialized || pose.snapCut) {
    camera.position.copy(_vCamTarget);
    _vSmoothedLook.copy(_vCamLook);
    camera.up.set(pose.upX, pose.upY, pose.upZ).normalize();
    camDirector.midCamPos = { x: camera.position.x, y: camera.position.y, z: camera.position.z };
    camDirector.camPos = { x: camera.position.x, y: camera.position.y, z: camera.position.z };
    camDirector.midLookPos = { x: _vSmoothedLook.x, y: _vSmoothedLook.y, z: _vSmoothedLook.z };
    camDirector.lookPos = { x: _vSmoothedLook.x, y: _vSmoothedLook.y, z: _vSmoothedLook.z };
    camDirector.initialized = true;
    return true;
  }

  camera.position.lerp(_vCamTarget, 1 - Math.exp(-pose.posDamp * dt));
  _vSmoothedLook.lerp(_vCamLook, 1 - Math.exp(-pose.lookDamp * dt));
  _vCamUp.set(pose.upX, pose.upY, pose.upZ).normalize();
  camera.up.lerp(_vCamUp, 1 - Math.exp(-4.5 * dt)).normalize();

  camDirector.midCamPos = { x: camera.position.x, y: camera.position.y, z: camera.position.z };
  camDirector.camPos = { x: camera.position.x, y: camera.position.y, z: camera.position.z };
  camDirector.midLookPos = { x: _vSmoothedLook.x, y: _vSmoothedLook.y, z: _vSmoothedLook.z };
  camDirector.lookPos = { x: _vSmoothedLook.x, y: _vSmoothedLook.y, z: _vSmoothedLook.z };
  return true;
}

export function updateCamera(ctx: CameraFrameContext): CameraUpdateResult {
  if (applyTitleCamera(ctx) || applyGarageCamera(ctx)) {
    return {
      camInitialized: ctx.camInitialized,
      focusDistToActive: 0,
      camDistToTarget: 0,
      lookDistToTarget: 0,
    };
  }

  const isPackMode =
    ctx.cameraMode === 'tv' ||
    ctx.cameraMode === 'auto' ||
    ctx.cameraMode === 'front' ||
    (ctx.cameraMode === 'custom' &&
      (ctx.customCamera.anchor === 'pack' || ctx.customCamera.anchor === 'track-side'));

  const cameraPool = ctx.activeShowCar
    ? [ctx.activeShowCar]
    : !isPackMode && ctx.focusCar.isPlayer && ctx.focusCar.s < (ctx.sortedNow[0]?.s ?? 0) - 2
      ? [ctx.focusCar]
      : ctx.sortedNow;
  const panSlideSpeed = ctx.showPanningToNext ? Math.max(145, ctx.course.totalLength * 0.9) : 85.0;
  const interpCtx: PoseInterpContext | undefined =
    ctx.prevPoses && ctx.racerIndexById
      ? {
          prevPoses: ctx.prevPoses,
          interpAlpha: ctx.interpAlpha ?? 1,
          racerIndexById: ctx.racerIndexById,
        }
      : undefined;
  const leadGroup = stepCameraDirectorFocus(
    ctx.camDirector,
    ctx.course,
    cameraPool,
    ctx.dt,
    panSlideSpeed,
    ctx.showPanningToNext,
    interpCtx,
  );

  const camFocus =
    ctx.cameraMode === 'tv' || ctx.cameraMode === 'auto' || ctx.cameraMode === 'front'
      ? leadGroup.leadCar
      : ctx.focusCar;
  readInterpolatedRacer(ctx, camFocus, _vPos, _vFwd, _vUp);

  const anyInWaterOrDiving =
    !ctx.course.isEndlessDemo &&
    (ctx.activeShowCar
      ? ctx.activeShowCar.inWater || ctx.activeShowCar.divingToOcean
      : ctx.racers.some((r) => r.inWater || r.divingToOcean));
  ctx.camDirector.waterBlend = THREE.MathUtils.lerp(
    ctx.camDirector.waterBlend,
    anyInWaterOrDiving ? 1 : 0,
    1 - Math.exp(-3.4 * ctx.dt),
  );

  const aspect = ctx.camera.aspect || 1.6;
  const mobilePortrait = THREE.MathUtils.clamp((1.05 - aspect) / 0.58, 0, 1);
  const shared: GameplaySharedFrame = {
    camFocus,
    mobilePortrait,
    waterBlend: ctx.camDirector.waterBlend,
    widthLift: Math.min(1.6, Math.max(0, ctx.course.trackHalfWidth - 1.4) * 0.34),
    spreadPull: Math.min(3.4, ctx.camDirector.smoothSpread * 0.28),
    fwdX: ctx.camDirector.smoothFwdX,
    fwdZ: ctx.camDirector.smoothFwdZ,
    sideX: -ctx.camDirector.smoothFwdZ,
    sideZ: ctx.camDirector.smoothFwdX,
  };

  _pose.upX = 0;
  _pose.upY = 1;
  _pose.upZ = 0;
  _pose.fov =
    46 +
    mobilePortrait * 6 +
    Math.min(6, camFocus.speed * 0.16) +
    (camFocus.inBooster ? 3.5 : 0);
  _pose.posDamp = 5.5;
  _pose.lookDamp = 6.5;
  _pose.useC1DirectorRig = false;
  _pose.snapCut = false;

  applyAutoDirectorCamera(ctx, _pose, shared);
  applyTvCamera(ctx, _pose, shared);
  applyChaseCamera(ctx, _pose, shared);
  applyFrontHeroCamera(ctx, _pose, shared);
  applyFlybyCamera(ctx, _pose, shared);
  applyHoodCamera(ctx, _pose, shared);
  applyCustomRigCamera(ctx, _pose, shared);

  if (ctx.showPanningToNext && !_pose.useC1DirectorRig) {
    _pose.posDamp = 4.6;
    _pose.lookDamp = 5.6;
  }

  if (!ctx.course.isEndlessDemo) {
    _pose.camY = Math.max(2.2, _pose.camY);
  }

  const nextInitialized = applyCameraRigSmoothing(ctx, _pose);
  ctx.camera.lookAt(_vSmoothedLook);
  const nextFov = THREE.MathUtils.damp(ctx.camera.fov, _pose.fov, 3.6, ctx.dt);
  if (Math.abs(nextFov - ctx.camera.fov) > 1e-4) {
    ctx.camera.fov = nextFov;
    ctx.camera.updateProjectionMatrix();
  }

  const focusDistToActive =
    _pose.useC1DirectorRig && ctx.activeShowCar
      ? Math.hypot(
          ctx.camDirector.smoothPos.x - ctx.activeShowCar.pos.x,
          ctx.camDirector.smoothPos.y - ctx.activeShowCar.pos.y,
          ctx.camDirector.smoothPos.z - ctx.activeShowCar.pos.z,
        )
      : 0;

  return {
    camInitialized: nextInitialized,
    focusDistToActive,
    camDistToTarget: ctx.camera.position.distanceTo(_vCamTarget),
    lookDistToTarget: _vSmoothedLook.distanceTo(_vCamLook),
  };
}
