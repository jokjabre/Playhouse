import * as THREE from 'three';
import { DEFAULT_PHYSICS_CONFIG, POSE_STRIDE } from '../physics';
import { sampleTrackAt } from '../track';
import type {
  CameraMode,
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
}

// Module-level scratch state (zero per-frame GC allocations)
const _vCamTarget = new THREE.Vector3();
const _vCamLook = new THREE.Vector3();
const _vSmoothedLook = new THREE.Vector3();
const _vCamUp = new THREE.Vector3(0, 1, 0);
const _vPos = new THREE.Vector3();
const _vFwd = new THREE.Vector3();
const _vUp = new THREE.Vector3();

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
};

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
  dCamSide: number;
  dCamHeight: number;
  dCamBack: number;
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
  const loopSideSign = ctx.physicsConfig.cameraSide < -0.25 ? -1 : 1;
  const sideRadius =
    (11.6 + shared.widthLift * 0.9 + Math.min(2.4, shared.spreadPull * 0.3)) *
    THREE.MathUtils.lerp(1.0, 0.88, shared.mobilePortrait);
  const sideComp = Math.cos(sweepAngle) * sideRadius * loopSideSign;
  const fwdComp = Math.sin(sweepAngle) * sideRadius * 0.68;
  const loopH =
    1.6 + Math.sin(uLoop * Math.PI) * 2.0 + shared.widthLift * 0.45 + shared.dCamHeight * 0.35;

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

function computeDirectorFraming(
  ctx: CameraFrameContext,
  pose: CameraTargetPose,
  shared: GameplaySharedFrame,
  isBroadcast: boolean,
): void {
  const camCfg = ctx.physicsConfig;
  const smoothTrackSmp = sampleTrackAt(ctx.course, ctx.camDirector.smoothS);
  const smoothAheadSmp = sampleTrackAt(
    ctx.course,
    Math.min(ctx.course.totalLength, ctx.camDirector.smoothS + 8.5),
  );

  pose.useC1DirectorRig = true;
  pose.posDamp = isBroadcast ? 3.8 : 4.2;
  pose.lookDamp = isBroadcast ? 5.4 : 6.0;

  const camAnchor = computeLeadCompensatedPoint(ctx.camDirector, pose.posDamp, 1.45, 0.04);
  const lookAnchor = computeLeadCompensatedPoint(ctx.camDirector, pose.lookDamp, 1.55, 0.08);
  const wb = shared.waterBlend;
  const px = camAnchor.x;
  const trackBlendY = THREE.MathUtils.lerp(camAnchor.y, smoothTrackSmp.pos.y + 0.35, 0.28);
  const py = THREE.MathUtils.lerp(trackBlendY, camAnchor.y, wb);
  const pz = camAnchor.z;

  const breath = 0.5 + 0.5 * Math.sin(ctx.tvDirectorClock * 0.22);
  const jb = ctx.camDirector.jumpBlend;

  const sideBreath =
    Math.abs(camCfg.cameraSide) < 0.25
      ? 0
      : isBroadcast
        ? Math.sin(ctx.tvDirectorClock * 0.16) * 0.55
        : (breath - 0.5) * 0.85;
  const backBreath =
    Math.abs(camCfg.cameraBack) < 0.25
      ? 0
      : isBroadcast
        ? Math.cos(ctx.tvDirectorClock * 0.16) * 0.45
        : (breath - 0.5) * 0.7;
  const heightBreath = isBroadcast
    ? Math.sin(ctx.tvDirectorClock * 0.14) * 0.4
    : (breath - 0.5) * 0.7;

  const sideScale = THREE.MathUtils.lerp(1.0, isBroadcast ? 0.72 : 0.68, shared.mobilePortrait);
  const backScale = THREE.MathUtils.lerp(1.0, isBroadcast ? 1.24 : 1.16, shared.mobilePortrait);
  const heightScale = THREE.MathUtils.lerp(1.0, 1.06, shared.mobilePortrait);

  const sideSign = camCfg.cameraSide < -0.05 ? -1 : camCfg.cameraSide > 0.05 ? 1 : 0;
  const sideExtra = sideSign * (jb * 1.1 + shared.widthLift * 0.48 + shared.spreadPull * 0.28);
  const sideDist = (camCfg.cameraSide + sideBreath + sideExtra) * sideScale;

  const backSign = camCfg.cameraBack < -0.25 ? -1 : 1;
  const backExtra =
    Math.abs(camCfg.cameraBack) < 0.25
      ? 0
      : backSign * (-jb * 0.75 + shared.widthLift * 0.44 + shared.spreadPull * 0.36);
  const backDist = (camCfg.cameraBack + backBreath + backExtra) * backScale;

  const heightLift =
    Math.max(
      1.0,
      camCfg.cameraHeight + heightBreath - jb * 0.25 + shared.widthLift * 0.42 + shared.spreadPull * 0.28,
    ) * heightScale;

  const minDeckClearance = Math.max(0.85, Math.min(4.4, camCfg.cameraHeight * 0.62));
  const safeTrackCamY = computeSafeCameraHeight(
    ctx.course,
    ctx.camDirector.smoothS,
    py + heightLift,
    minDeckClearance,
  );
  const oceanCamY = Math.max(2.2, py + heightLift);
  pose.camX = px + shared.sideX * sideDist - shared.fwdX * backDist;
  pose.camY = THREE.MathUtils.lerp(safeTrackCamY, oceanCamY, wb);
  pose.camZ = pz + shared.sideZ * sideDist - shared.fwdZ * backDist;

  const baseLookShift = camCfg.cameraBack < -1.0 ? -0.9 : isBroadcast ? 2.1 : 1.7;
  const trackLookFwd = THREE.MathUtils.lerp(baseLookShift, baseLookShift * 0.7, shared.mobilePortrait);
  const lookFwdShift = THREE.MathUtils.lerp(trackLookFwd, 0.4, wb);
  const trackLookY = THREE.MathUtils.lerp(lookAnchor.y, smoothAheadSmp.pos.y, 0.18) + 0.15;
  pose.lookX = lookAnchor.x + shared.fwdX * lookFwdShift;
  pose.lookY = THREE.MathUtils.lerp(trackLookY, lookAnchor.y + 0.15, wb);
  pose.lookZ = lookAnchor.z + shared.fwdZ * lookFwdShift;
  pose.fov =
    (isBroadcast ? 39 : 43) +
    shared.mobilePortrait * (isBroadcast ? 11 : 8) +
    Math.min(4.5, ctx.camDirector.smoothSpread * 0.24);

  applyLoopCraneBlend(ctx, pose, shared, lookAnchor);
}

function applyTvCamera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame): void {
  if (ctx.cameraMode !== 'tv') return;
  computeDirectorFraming(ctx, pose, shared, false);
}

function applyBroadcastCamera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame): void {
  if (ctx.cameraMode !== 'broadcast') return;
  computeDirectorFraming(ctx, pose, shared, true);
}

function applyChaseCamera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame): void {
  if (ctx.cameraMode !== 'chase') return;

  const { camFocus, mobilePortrait, widthLift, fwdX, fwdZ, sideX, sideZ, dCamSide, dCamHeight, dCamBack, waterBlend } = shared;
  const smp = sampleTrackAt(ctx.course, camFocus.s);
  const aheadSmp = sampleTrackAt(ctx.course, Math.min(ctx.course.totalLength, camFocus.s + 14));

  pose.posDamp = 7.5;
  pose.lookDamp = 10.0;
  pose.fov = 46 + mobilePortrait * 7 + Math.min(6, camFocus.speed * 0.16);

  const chaseSide = dCamSide;
  const chaseBack = THREE.MathUtils.clamp(3.8 + widthLift * 0.42 + dCamBack, -14, 24);
  const chaseHeight = THREE.MathUtils.clamp(3.5 + widthLift * 0.38 + dCamHeight, 1.4, 24);
  const leadX = _vPos.x + camFocus.vel.x * (0.9 / pose.posDamp);
  const leadY = _vPos.y + camFocus.vel.y * (0.6 / pose.posDamp);
  const leadZ = _vPos.z + camFocus.vel.z * (0.9 / pose.posDamp);
  const safeTrackChaseY = computeSafeCameraHeight(
    ctx.course,
    camFocus.s,
    leadY + chaseHeight,
    Math.max(0.85, Math.min(2.5, chaseHeight * 0.65)),
  );
  const oceanChaseY = Math.max(2.2, leadY + chaseHeight);
  const safeChaseY = THREE.MathUtils.lerp(safeTrackChaseY, oceanChaseY, waterBlend);
  const baseAheadBlend = chaseBack < -1.0 ? 0.05 : 0.34;
  const chaseAheadBlend = THREE.MathUtils.lerp(baseAheadBlend, 0, waterBlend);

  pose.camX = leadX + sideX * chaseSide - fwdX * chaseBack;
  pose.camY = safeChaseY;
  pose.camZ = leadZ + sideZ * chaseSide - fwdZ * chaseBack;
  pose.lookX = THREE.MathUtils.lerp(leadX, aheadSmp.pos.x, chaseAheadBlend);
  pose.lookY = THREE.MathUtils.lerp(leadY + 0.35, aheadSmp.pos.y + 0.25, chaseAheadBlend);
  pose.lookZ = THREE.MathUtils.lerp(leadZ, aheadSmp.pos.z, chaseAheadBlend);

  // Smoothly blend into side-view loop framing instead of snapping on a boolean isLoop toggle
  const lb = ctx.camDirector.loopBlend;
  if (lb > 0.005) {
    const loopCamX = _vPos.x - _vFwd.x * 3.6 + _vUp.x * 2.2 + smp.right.x * (3.8 + widthLift * 0.5);
    const loopCamY = _vPos.y - _vFwd.y * 3.6 + _vUp.y * 2.2 + smp.right.y * (3.8 + widthLift * 0.5);
    const loopCamZ = _vPos.z - _vFwd.z * 3.6 + _vUp.z * 2.2 + smp.right.z * (3.8 + widthLift * 0.5);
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

function applyHoodCamera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame): void {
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

function applyOrbitCamera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame): void {
  if (ctx.cameraMode !== 'orbit') return;

  pose.posDamp = 4.5;
  pose.lookDamp = 6.0;
  pose.fov = 44 + shared.mobilePortrait * 6;
  const ang = 0.8 + ctx.pointerOrbitAngle + shared.dCamSide * 0.08;
  const orbitDist = THREE.MathUtils.clamp(
    (8.2 + shared.widthLift * 0.85 + shared.dCamBack * 0.55) *
      THREE.MathUtils.lerp(1.0, 0.88, shared.mobilePortrait),
    3.5,
    26,
  );
  const orbitHeight = THREE.MathUtils.clamp(
    5.0 + shared.widthLift * 0.55 + shared.dCamHeight * 0.7,
    1.5,
    24,
  );

  pose.camX = _vPos.x + Math.cos(ang) * orbitDist;
  pose.camY = _vPos.y + orbitHeight;
  pose.camZ = _vPos.z + Math.sin(ang) * orbitDist;
  pose.lookX = _vPos.x;
  pose.lookY = _vPos.y + 0.35;
  pose.lookZ = _vPos.z;
}

function applyCameraRigSmoothing(ctx: CameraFrameContext, pose: CameraTargetPose): boolean {
  const { camera, camDirector, dt } = ctx;
  _vCamTarget.set(pose.camX, pose.camY, pose.camZ);
  _vCamLook.set(pose.lookX, pose.lookY, pose.lookZ);

  if (pose.useC1DirectorRig) {
    stepC1CameraRig(camDirector, _vCamTarget, _vCamLook, pose.posDamp, pose.lookDamp, dt);
    camera.position.set(camDirector.camPos.x, camDirector.camPos.y, camDirector.camPos.z);
    _vSmoothedLook.set(camDirector.lookPos.x, camDirector.lookPos.y, camDirector.lookPos.z);
    _vCamUp.set(pose.upX, pose.upY, pose.upZ).normalize();
    camera.up.lerp(_vCamUp, 1 - Math.exp(-3.8 * dt)).normalize();
    return true;
  }

  if (!ctx.camInitialized) {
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

  const cameraPool = ctx.activeShowCar ? [ctx.activeShowCar] : ctx.sortedNow;
  const panSlideSpeed = ctx.showPanningToNext ? Math.max(145, ctx.course.totalLength * 0.9) : 42.0;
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
    ctx.cameraMode === 'tv' || ctx.cameraMode === 'broadcast' ? leadGroup.leadCar : ctx.focusCar;
  const alpha = ctx.interpAlpha ?? 1;
  const focusIdx = ctx.racerIndexById?.get(camFocus.id);
  const canInterpFocus =
    Boolean(ctx.prevPoses && focusIdx !== undefined && alpha >= 0 && alpha < 0.999) &&
    (focusIdx as number) * POSE_STRIDE + 8 < (ctx.prevPoses as Float32Array).length;
  if (canInterpFocus && ctx.prevPoses && focusIdx !== undefined) {
    const o = focusIdx * POSE_STRIDE;
    const invA = 1 - alpha;
    _vPos.set(
      ctx.prevPoses[o] * invA + camFocus.pos.x * alpha,
      ctx.prevPoses[o + 1] * invA + camFocus.pos.y * alpha,
      ctx.prevPoses[o + 2] * invA + camFocus.pos.z * alpha,
    );
    _vFwd.set(
      ctx.prevPoses[o + 3] * invA + camFocus.forward.x * alpha,
      ctx.prevPoses[o + 4] * invA + camFocus.forward.y * alpha,
      ctx.prevPoses[o + 5] * invA + camFocus.forward.z * alpha,
    );
    if (_vFwd.lengthSq() < 1e-6) _vFwd.set(camFocus.forward.x, camFocus.forward.y, camFocus.forward.z);
    _vFwd.normalize();
    _vUp.set(
      ctx.prevPoses[o + 6] * invA + camFocus.up.x * alpha,
      ctx.prevPoses[o + 7] * invA + camFocus.up.y * alpha,
      ctx.prevPoses[o + 8] * invA + camFocus.up.z * alpha,
    );
    if (_vUp.lengthSq() < 1e-6) _vUp.set(camFocus.up.x, camFocus.up.y, camFocus.up.z);
    _vUp.normalize();
  } else {
    _vPos.set(camFocus.pos.x, camFocus.pos.y, camFocus.pos.z);
    _vFwd.set(camFocus.forward.x, camFocus.forward.y, camFocus.forward.z).normalize();
    _vUp.set(camFocus.up.x, camFocus.up.y, camFocus.up.z).normalize();
  }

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
    dCamSide: ctx.physicsConfig.cameraSide - DEFAULT_PHYSICS_CONFIG.cameraSide,
    dCamHeight: ctx.physicsConfig.cameraHeight - DEFAULT_PHYSICS_CONFIG.cameraHeight,
    dCamBack: ctx.physicsConfig.cameraBack - DEFAULT_PHYSICS_CONFIG.cameraBack,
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

  applyTvCamera(ctx, _pose, shared);
  applyBroadcastCamera(ctx, _pose, shared);
  applyChaseCamera(ctx, _pose, shared);
  applyHoodCamera(ctx, _pose, shared);
  applyOrbitCamera(ctx, _pose, shared);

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
