import * as THREE from 'three';
import type { Vec3 } from '../types';

interface ParticleSlot {
  active: boolean;
  life: number;
  maxLife: number;
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  gravity: number;
  size: number;
  stretch: number;
  hex: number;
}

const PARTICLE_COUNT = 340;
const SKID_POOL_COUNT = 96;
const CONFETTI_COLORS = [0xff5a0a, 0xfacc15, 0x0ea5e9, 0x22c55e, 0xf43f5e, 0xa855f7];
const SPLASH_COLORS = [0xffffff, 0xe0f2fe, 0x7dd3fc, 0x38bdf8];
const BOOST_COLORS = [0x38bdf8, 0x7dd3fc, 0xfacc15, 0xfb923c];
const SPARK_COLORS = [0xfef08a, 0xfacc15, 0xfb923c, 0xffffff];
const DUST_COLORS = [0xfef3c7, 0xfde68a, 0xfdba74, 0xe2e8f0];
const SMOKE_COLORS = [0xe2e8f0, 0xcbd5e1, 0xf1f5f9, 0xdbeafe];

const _particleMat = new THREE.Matrix4();
const _particleScale = new THREE.Vector3();
const _particleQuat = new THREE.Quaternion();
const _particlePos = new THREE.Vector3();
const _particleColor = new THREE.Color();
const _velDir = new THREE.Vector3();
const _upAxis = new THREE.Vector3(0, 1, 0);
const _skidBasis = new THREE.Matrix4();
const _skidRight = new THREE.Vector3();
const _skidUp = new THREE.Vector3();
const _skidFwd = new THREE.Vector3();

function createSkidMarkTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 64;
  canvas.height = 64;
  const ctx = canvas.getContext('2d')!;
  ctx.clearRect(0, 0, 64, 64);

  // Dual tire rubber tracks with soft longitudinal fade
  const grad = ctx.createLinearGradient(0, 0, 0, 64);
  grad.addColorStop(0, 'rgba(15, 23, 42, 0)');
  grad.addColorStop(0.22, 'rgba(15, 23, 42, 0.52)');
  grad.addColorStop(0.78, 'rgba(15, 23, 42, 0.52)');
  grad.addColorStop(1, 'rgba(15, 23, 42, 0)');

  ctx.fillStyle = grad;
  ctx.fillRect(10, 0, 11, 64);
  ctx.fillRect(43, 0, 11, 64);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

interface SkidSlot {
  active: boolean;
  age: number;
  maxAge: number;
  baseMatrix: THREE.Matrix4;
}

export interface ParticleSystemHandle {
  spawn: (
    x: number,
    y: number,
    z: number,
    vxBase: number,
    vyBase: number,
    vzBase: number,
    count: number,
    kind: number | 'confetti' | 'splash' | 'bubble',
  ) => void;
  spawnBoostTrail: (pos: Vec3, fwd: Vec3) => void;
  spawnWallSparks: (pos: Vec3, right: Vec3, sideSign: number) => void;
  spawnLandingDust: (pos: Vec3, normal: Vec3, right: Vec3, intensity: number) => void;
  spawnTireSmoke: (pos: Vec3, normal: Vec3, right: Vec3, intensity: number) => void;
  spawnSkidMark: (pos: Vec3, forward: Vec3, normal: Vec3, right: Vec3, intensity?: number) => void;
  spawnOceanSpray: (pos: Vec3, speed?: number) => void;
  setPrewarmState: (active: boolean) => void;
  update: (dt: number) => void;
  dispose: () => void;
}

export function createParticleSystem(scene: THREE.Scene): ParticleSystemHandle {
  const particleGeo = new THREE.SphereGeometry(0.16, 8, 8);
  const particleMaterial = new THREE.MeshBasicMaterial({ color: 0xffffff });
  const particleMesh = new THREE.InstancedMesh(particleGeo, particleMaterial, PARTICLE_COUNT);
  particleMesh.frustumCulled = false;

  const particles: ParticleSlot[] = Array.from({ length: PARTICLE_COUNT }, () => ({
    active: false,
    life: 0,
    maxLife: 0.4,
    x: 0,
    y: -99,
    z: 0,
    vx: 0,
    vy: 0,
    vz: 0,
    gravity: 12,
    size: 0,
    stretch: 1,
    hex: 0xffaa00,
  }));

  _particleColor.setHex(0xffffff);
  for (let i = 0; i < PARTICLE_COUNT; i++) {
    _particleMat.makeScale(0, 0, 0);
    particleMesh.setMatrixAt(i, _particleMat);
    particleMesh.setColorAt(i, _particleColor);
  }
  particleMesh.instanceMatrix.needsUpdate = true;
  if (particleMesh.instanceColor) particleMesh.instanceColor.needsUpdate = true;
  scene.add(particleMesh);

  // Pooled instanced track skid marks (1 draw call for up to 96 active rubber marks)
  const skidTex = createSkidMarkTexture();
  const skidGeo = new THREE.PlaneGeometry(0.76, 1.35);
  skidGeo.rotateX(-Math.PI / 2);
  const skidMat = new THREE.MeshBasicMaterial({
    map: skidTex,
    transparent: true,
    opacity: 0.62,
    depthWrite: false,
    polygonOffset: true,
    polygonOffsetFactor: -3,
    polygonOffsetUnits: -3,
  });
  const skidMesh = new THREE.InstancedMesh(skidGeo, skidMat, SKID_POOL_COUNT);
  skidMesh.frustumCulled = false;
  skidMesh.renderOrder = 3;

  const skids: SkidSlot[] = Array.from({ length: SKID_POOL_COUNT }, () => ({
    active: false,
    age: 0,
    maxAge: 5.5,
    baseMatrix: new THREE.Matrix4(),
  }));
  for (let i = 0; i < SKID_POOL_COUNT; i++) {
    _particleMat.makeScale(0, 0, 0);
    skidMesh.setMatrixAt(i, _particleMat);
  }
  skidMesh.instanceMatrix.needsUpdate = true;
  scene.add(skidMesh);

  let skidCursor = 0;

  const setPrewarmState = (active: boolean) => {
    if (active) {
      _particleMat.makeTranslation(0, -50, 0);
      particleMesh.setMatrixAt(0, _particleMat);
      skidMesh.setMatrixAt(0, _particleMat);
    } else {
      if (!particles[0].active) {
        _particleMat.makeScale(0, 0, 0);
        particleMesh.setMatrixAt(0, _particleMat);
      }
      if (!skids[0].active) {
        _particleMat.makeScale(0, 0, 0);
        skidMesh.setMatrixAt(0, _particleMat);
      }
    }
    particleMesh.instanceMatrix.needsUpdate = true;
    skidMesh.instanceMatrix.needsUpdate = true;
  };

  let cursor = 0;

  const spawn: ParticleSystemHandle['spawn'] = (
    x,
    y,
    z,
    vxBase,
    vyBase,
    vzBase,
    count,
    kind,
  ) => {
    for (let i = 0; i < count; i++) {
      const slot = particles[cursor];
      cursor = (cursor + 1) % PARTICLE_COUNT;
      slot.active = true;
      slot.life = 0;

      if (kind === 'splash') {
        slot.stretch = 1;
        const ang = Math.random() * Math.PI * 2;
        const spd = 2.2 + Math.random() * 5.2;
        slot.maxLife = 0.75 + Math.random() * 0.55;
        slot.x = x + (Math.random() - 0.5) * 1.1;
        slot.y = y + 0.15;
        slot.z = z + (Math.random() - 0.5) * 1.1;
        slot.vx = vxBase + Math.cos(ang) * spd;
        slot.vy = vyBase + 5.0 + Math.random() * 6.5;
        slot.vz = vzBase + Math.sin(ang) * spd;
        slot.gravity = 14.5;
        slot.size = 1.2 + Math.random() * 1.1;
        slot.hex = SPLASH_COLORS[Math.floor(Math.random() * SPLASH_COLORS.length)];
      } else if (kind === 'bubble') {
        slot.stretch = 1;
        slot.maxLife = 1.1 + Math.random() * 0.9;
        slot.x = x + (Math.random() - 0.5) * 0.7;
        slot.y = y + 0.15;
        slot.z = z + (Math.random() - 0.5) * 0.7;
        slot.vx = (Math.random() - 0.5) * 0.6;
        slot.vy = 1.8 + Math.random() * 1.6;
        slot.vz = (Math.random() - 0.5) * 0.6;
        slot.gravity = -0.6;
        slot.size = 0.65 + Math.random() * 0.55;
        slot.hex = 0xe0f2fe;
      } else if (kind === 'confetti') {
        slot.stretch = 1;
        slot.maxLife = 1.0 + Math.random() * 0.8;
        slot.x = x + (Math.random() - 0.5) * 2.8;
        slot.y = y + (Math.random() - 0.5) * 0.4;
        slot.z = z + (Math.random() - 0.5) * 2.8;
        slot.vx = vxBase + (Math.random() - 0.5) * 10;
        slot.vy = vyBase + Math.random() * 10;
        slot.vz = vzBase + (Math.random() - 0.5) * 10;
        slot.gravity = 10.5;
        slot.size = 1.1 + Math.random() * 0.9;
        slot.hex = CONFETTI_COLORS[Math.floor(Math.random() * CONFETTI_COLORS.length)];
      } else {
        slot.stretch = 1;
        slot.maxLife = 0.28 + Math.random() * 0.25;
        slot.x = x + (Math.random() - 0.5) * 0.3;
        slot.y = y + (Math.random() - 0.5) * 0.3;
        slot.z = z + (Math.random() - 0.5) * 0.3;
        slot.vx = vxBase + (Math.random() - 0.5) * 5;
        slot.vy = vyBase + Math.random() * 3.5;
        slot.vz = vzBase + (Math.random() - 0.5) * 5;
        slot.gravity = 12;
        slot.size = 0.7 + Math.random() * 0.7;
        slot.hex = kind;
      }
    }
  };

  const spawnOceanSpray = (pos: Vec3, speed = 18) => {
    const power = Math.max(0.75, Math.min(1.65, speed / 18));
    // Core high vertical whitewater plume
    const plumeCount = Math.round(22 * power);
    for (let i = 0; i < plumeCount; i++) {
      const slot = particles[cursor];
      cursor = (cursor + 1) % PARTICLE_COUNT;
      slot.active = true;
      slot.life = 0;
      const ang = Math.random() * Math.PI * 2;
      const spd = (1.6 + Math.random() * 4.8) * power;
      slot.maxLife = 0.85 + Math.random() * 0.65;
      slot.x = pos.x + (Math.random() - 0.5) * 1.25;
      slot.y = 0.14;
      slot.z = pos.z + (Math.random() - 0.5) * 1.25;
      slot.vx = Math.cos(ang) * spd;
      slot.vy = (6.2 + Math.random() * 7.8) * power;
      slot.vz = Math.sin(ang) * spd;
      slot.gravity = 15.2;
      slot.size = 1.15 + Math.random() * 1.25;
      slot.stretch = 1.65;
      slot.hex = SPLASH_COLORS[Math.floor(Math.random() * SPLASH_COLORS.length)];
    }
    // Wide low foam crown mist burst
    for (let i = 0; i < 12; i++) {
      const slot = particles[cursor];
      cursor = (cursor + 1) % PARTICLE_COUNT;
      slot.active = true;
      slot.life = 0;
      const ang = (i / 12) * Math.PI * 2 + Math.random() * 0.3;
      const spd = (4.8 + Math.random() * 3.5) * power;
      slot.maxLife = 0.55 + Math.random() * 0.45;
      slot.x = pos.x + Math.cos(ang) * 0.65;
      slot.y = 0.22;
      slot.z = pos.z + Math.sin(ang) * 0.65;
      slot.vx = Math.cos(ang) * spd;
      slot.vy = 2.4 + Math.random() * 2.8;
      slot.vz = Math.sin(ang) * spd;
      slot.gravity = 7.5;
      slot.size = 1.65 + Math.random() * 1.05;
      slot.stretch = 1;
      slot.hex = i % 2 === 0 ? 0xffffff : 0xe0f2fe;
    }
  };

  const spawnBoostTrail = (pos: Vec3, fwd: Vec3) => {
    for (let i = 0; i < 3; i++) {
      const slot = particles[cursor];
      cursor = (cursor + 1) % PARTICLE_COUNT;
      slot.active = true;
      slot.life = 0;
      slot.maxLife = 0.22 + Math.random() * 0.14;
      slot.x = pos.x - fwd.x * 1.15 + (Math.random() - 0.5) * 0.45;
      slot.y = pos.y + 0.28 + Math.random() * 0.2;
      slot.z = pos.z - fwd.z * 1.15 + (Math.random() - 0.5) * 0.45;
      slot.vx = -fwd.x * (6 + Math.random() * 5) + (Math.random() - 0.5) * 1.8;
      slot.vy = -fwd.y * 4 + 0.6 + Math.random() * 1.2;
      slot.vz = -fwd.z * (6 + Math.random() * 5) + (Math.random() - 0.5) * 1.8;
      slot.gravity = -1.2;
      slot.size = 0.85 + Math.random() * 0.6;
      slot.stretch = 3.2;
      slot.hex = BOOST_COLORS[Math.floor(Math.random() * BOOST_COLORS.length)];
    }
  };

  const spawnWallSparks = (pos: Vec3, right: Vec3, sideSign: number) => {
    for (let i = 0; i < 4; i++) {
      const slot = particles[cursor];
      cursor = (cursor + 1) % PARTICLE_COUNT;
      slot.active = true;
      slot.life = 0;
      slot.maxLife = 0.2 + Math.random() * 0.18;
      slot.x = pos.x + right.x * sideSign * 0.72;
      slot.y = pos.y + 0.25 + Math.random() * 0.22;
      slot.z = pos.z + right.z * sideSign * 0.72;
      slot.vx = -right.x * sideSign * (2.5 + Math.random() * 4.0) + (Math.random() - 0.5) * 3.0;
      slot.vy = 2.4 + Math.random() * 3.5;
      slot.vz = -right.z * sideSign * (2.5 + Math.random() * 4.0) + (Math.random() - 0.5) * 3.0;
      slot.gravity = 13.5;
      slot.size = 0.55 + Math.random() * 0.45;
      slot.stretch = 2.6;
      slot.hex = SPARK_COLORS[Math.floor(Math.random() * SPARK_COLORS.length)];
    }
  };

  const spawnLandingDust = (pos: Vec3, normal: Vec3, right: Vec3, intensity: number) => {
    const count = Math.min(8, Math.max(3, Math.round(intensity * 7)));
    for (let i = 0; i < count; i++) {
      const slot = particles[cursor];
      cursor = (cursor + 1) % PARTICLE_COUNT;
      slot.active = true;
      slot.life = 0;
      slot.maxLife = 0.32 + Math.random() * 0.24;
      const sideSign = i % 2 === 0 ? 1 : -1;
      const spread = 1.6 + Math.random() * 2.4;
      slot.x = pos.x + right.x * sideSign * 0.34 + (Math.random() - 0.5) * 0.35;
      slot.y = pos.y + 0.08 + normal.y * 0.06;
      slot.z = pos.z + right.z * sideSign * 0.34 + (Math.random() - 0.5) * 0.35;
      slot.vx = right.x * sideSign * spread + (Math.random() - 0.5) * 1.2;
      slot.vy = 0.9 + Math.random() * 1.5;
      slot.vz = right.z * sideSign * spread + (Math.random() - 0.5) * 1.2;
      slot.gravity = 2.8;
      slot.size = 0.75 + Math.random() * 0.65;
      slot.stretch = 1;
      slot.hex = DUST_COLORS[Math.floor(Math.random() * DUST_COLORS.length)];
    }
  };

  const spawnTireSmoke = (pos: Vec3, normal: Vec3, right: Vec3, intensity: number) => {
    const count = Math.min(6, Math.max(2, Math.round(intensity * 5)));
    for (let i = 0; i < count; i++) {
      const slot = particles[cursor];
      cursor = (cursor + 1) % PARTICLE_COUNT;
      slot.active = true;
      slot.life = 0;
      slot.maxLife = 0.48 + Math.random() * 0.34;
      const sideSign = i % 2 === 0 ? 1 : -1;
      slot.x = pos.x + right.x * sideSign * 0.32 + (Math.random() - 0.5) * 0.24;
      slot.y = pos.y + normal.y * 0.14;
      slot.z = pos.z + right.z * sideSign * 0.32 + (Math.random() - 0.5) * 0.24;
      slot.vx = right.x * sideSign * (0.9 + Math.random() * 1.6) + (Math.random() - 0.5) * 0.9;
      slot.vy = 0.7 + Math.random() * 1.3;
      slot.vz = right.z * sideSign * (0.9 + Math.random() * 1.6) + (Math.random() - 0.5) * 0.9;
      slot.gravity = -0.8; // Soft rising smoke plume
      slot.size = 1.05 + Math.random() * 0.95;
      slot.stretch = 1;
      slot.hex = SMOKE_COLORS[Math.floor(Math.random() * SMOKE_COLORS.length)];
    }
  };

  const spawnSkidMark = (
    pos: Vec3,
    forward: Vec3,
    normal: Vec3,
    right: Vec3,
    intensity = 1,
  ) => {
    const slot = skids[skidCursor];
    skidCursor = (skidCursor + 1) % SKID_POOL_COUNT;
    slot.active = true;
    slot.age = 0;
    slot.maxAge = 4.2 + Math.min(2.5, intensity * 1.6);

    _skidRight.set(-right.x, -right.y, -right.z).normalize();
    _skidUp.set(normal.x, normal.y, normal.z).normalize();
    _skidFwd.set(forward.x, forward.y, forward.z).normalize();
    _skidBasis.makeBasis(_skidRight, _skidUp, _skidFwd);
    _particleQuat.setFromRotationMatrix(_skidBasis);
    _particlePos.set(
      pos.x + normal.x * 0.025,
      pos.y + normal.y * 0.025,
      pos.z + normal.z * 0.025,
    );
    const lenScale = 0.85 + Math.min(0.95, intensity * 0.65);
    _particleScale.set(1, 1, lenScale);
    slot.baseMatrix.compose(_particlePos, _particleQuat, _particleScale);
    skidMesh.setMatrixAt((skidCursor - 1 + SKID_POOL_COUNT) % SKID_POOL_COUNT, slot.baseMatrix);
    skidMesh.instanceMatrix.needsUpdate = true;
  };

  const update = (dt: number) => {
    let anyChanged = false;
    for (let i = 0; i < PARTICLE_COUNT; i++) {
      const pt = particles[i];
      if (!pt.active) continue;
      anyChanged = true;
      pt.life += dt;
      if (pt.life >= pt.maxLife) {
        pt.active = false;
        _particleMat.makeScale(0, 0, 0);
        particleMesh.setMatrixAt(i, _particleMat);
        continue;
      }
      pt.vy -= pt.gravity * dt;
      pt.x += pt.vx * dt;
      pt.y += pt.vy * dt;
      pt.z += pt.vz * dt;
      const fade = 1 - pt.life / pt.maxLife;
      _particlePos.set(pt.x, pt.y, pt.z);
      if (pt.stretch > 1) {
        _velDir.set(pt.vx, pt.vy, pt.vz);
        if (_velDir.lengthSq() > 1e-4) {
          _velDir.normalize();
          _particleQuat.setFromUnitVectors(_upAxis, _velDir);
        } else {
          _particleQuat.identity();
        }
        _particleScale.set(
          pt.size * 0.55 * fade,
          pt.size * pt.stretch * fade,
          pt.size * 0.55 * fade,
        );
      } else {
        _particleQuat.identity();
        _particleScale.setScalar(pt.size * fade);
      }
      _particleMat.compose(_particlePos, _particleQuat, _particleScale);
      particleMesh.setMatrixAt(i, _particleMat);
      _particleColor.setHex(pt.hex);
      particleMesh.setColorAt(i, _particleColor);
    }
    if (anyChanged) {
      particleMesh.instanceMatrix.needsUpdate = true;
      if (particleMesh.instanceColor) particleMesh.instanceColor.needsUpdate = true;
    }

    let skidsChanged = false;
    for (let i = 0; i < SKID_POOL_COUNT; i++) {
      const sk = skids[i];
      if (!sk.active) continue;
      sk.age += dt;
      if (sk.age >= sk.maxAge) {
        sk.active = false;
        _particleMat.makeScale(0, 0, 0);
        skidMesh.setMatrixAt(i, _particleMat);
        skidsChanged = true;
      }
    }
    if (skidsChanged) {
      skidMesh.instanceMatrix.needsUpdate = true;
    }
  };

  const dispose = () => {
    scene.remove(particleMesh);
    scene.remove(skidMesh);
    particleGeo.dispose();
    particleMaterial.dispose();
    skidGeo.dispose();
    skidMat.dispose();
    skidTex.dispose();
  };

  return {
    spawn,
    spawnBoostTrail,
    spawnWallSparks,
    spawnLandingDust,
    spawnTireSmoke,
    spawnSkidMark,
    spawnOceanSpray,
    setPrewarmState,
    update,
    dispose,
  };
}
