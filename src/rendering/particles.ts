import * as THREE from 'three';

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
  hex: number;
}

const PARTICLE_COUNT = 160;
const CONFETTI_COLORS = [0xff5a0a, 0xfacc15, 0x0ea5e9, 0x22c55e, 0xf43f5e, 0xa855f7];
const SPLASH_COLORS = [0xffffff, 0xe0f2fe, 0x7dd3fc, 0x38bdf8];

const _particleMat = new THREE.Matrix4();
const _particleScale = new THREE.Vector3();
const _particleQuat = new THREE.Quaternion();
const _particlePos = new THREE.Vector3();
const _particleColor = new THREE.Color();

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
    hex: 0xffaa00,
  }));

  for (let i = 0; i < PARTICLE_COUNT; i++) {
    _particleMat.makeScale(0, 0, 0);
    particleMesh.setMatrixAt(i, _particleMat);
  }
  particleMesh.instanceMatrix.needsUpdate = true;
  scene.add(particleMesh);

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
      _particleScale.setScalar(pt.size * fade);
      _particleQuat.identity();
      _particleMat.compose(_particlePos, _particleQuat, _particleScale);
      particleMesh.setMatrixAt(i, _particleMat);
      _particleColor.setHex(pt.hex);
      particleMesh.setColorAt(i, _particleColor);
    }
    if (anyChanged) {
      particleMesh.instanceMatrix.needsUpdate = true;
      if (particleMesh.instanceColor) particleMesh.instanceColor.needsUpdate = true;
    }
  };

  const dispose = () => {
    scene.remove(particleMesh);
    particleGeo.dispose();
    particleMaterial.dispose();
  };

  return { spawn, update, dispose };
}
