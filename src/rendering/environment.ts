import * as THREE from 'three';

function createOceanSurfaceTexture(maxAniso: number): THREE.CanvasTexture {
  const size = 512;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;

  // Uniform sunlit Trackmania Lagoon turquoise-cerulean ocean base (100% seamless tiling!)
  ctx.fillStyle = '#1daee3';
  ctx.fillRect(0, 0, size, size);

  // Soft sunlit wave caustic bands (wrapped across all 9 tile neighbors for zero seam lines!)
  for (let i = 0; i < 48; i++) {
    const cx = (i * 137 + 23) % size;
    const cy = (i * 97 + 41) % size;
    const rx = 26 + (i % 5) * 16;
    const ry = 10 + (i % 4) * 6;
    const isLight = i % 3 !== 0;
    const alpha = isLight ? 0.07 + (i % 3) * 0.035 : 0.07;
    ctx.fillStyle = isLight ? `rgba(224, 248, 255, ${alpha})` : `rgba(12, 126, 186, ${alpha})`;
    for (const ox of [-size, 0, size]) {
      for (const oy of [-size, 0, size]) {
        ctx.beginPath();
        ctx.ellipse(cx + ox, cy + oy, rx, ry, 0.22, 0, Math.PI * 2);
        ctx.fill();
      }
    }
  }

  // Crisp subtle white sunlit wave crests (exact integer harmonics over 0..size so left/right match seamlessly!)
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.22)';
  ctx.lineWidth = 2.2;
  for (let row = 0; row < 10; row++) {
    const yBase = ((row + 0.5) / 10) * size;
    ctx.beginPath();
    for (let x = 0; x <= size; x += 16) {
      const y = yBase + Math.sin((x / size) * Math.PI * 4 + row * 1.4) * 5.2;
      if (x === 0) ctx.moveTo(x, y);
      else ctx.lineTo(x, y);
    }
    ctx.stroke();
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(95, 95);
  tex.anisotropy = Math.min(8, maxAniso);
  return tex;
}

export interface SkyOceanEnvironmentHandle {
  group: THREE.Group;
  setOceanVisible: (visible: boolean) => void;
  triggerOceanRipple: (worldX: number, worldZ: number) => void;
  update: (dt: number, elapsed: number, focusX?: number, focusZ?: number) => void;
  dispose: () => void;
}

/**
 * Constructs a bright, open-sky sunlit Trackmania-inspired coastal ocean environment.
 * - In normal Race / TV Mode: sparkling turquoise ocean sits at Y = 0 just below the lowest track point!
 * - In Endless Demo Track Mode: ocean is hidden for a clean, infinite sky-studio sandbox that follows the cars forever!
 */
export function buildSkyOceanEnvironment(maxAniso: number): SkyOceanEnvironmentHandle {
  const group = new THREE.Group();
  const disposables: Array<{ dispose: () => void }> = [];
  const track = <T extends { dispose: () => void }>(item: T): T => {
    disposables.push(item);
    return item;
  };

  const oceanGroup = new THREE.Group();
  group.add(oceanGroup);

  // === 1. DEEP TURQUOISE SEABED PLANE (Y = -5.5) SO SPLASHING CARS VISIBLY SINK BELOW THE WAVES! ===
  const seabedGeo = track(new THREE.PlaneGeometry(2400, 2400));
  seabedGeo.rotateX(-Math.PI / 2);
  const seabedMat = track(
    new THREE.MeshStandardMaterial({
      color: 0x0b6fa4,
      roughness: 0.92,
      metalness: 0.02,
    }),
  );
  const seabedMesh = new THREE.Mesh(seabedGeo, seabedMat);
  seabedMesh.position.set(160, -5.5, 0);
  seabedMesh.receiveShadow = true;
  oceanGroup.add(seabedMesh);

  // === 2. SUNLIT TRANSLUCENT TURQUOISE OCEAN SURFACE (Y = 0) ===
  const oceanTex = track(createOceanSurfaceTexture(maxAniso));
  const oceanGeo = track(new THREE.PlaneGeometry(2400, 2400));
  oceanGeo.rotateX(-Math.PI / 2);
  const oceanMat = track(
    new THREE.MeshPhysicalMaterial({
      color: 0xffffff,
      map: oceanTex,
      roughness: 0.14,
      metalness: 0.06,
      clearcoat: 0.85,
      clearcoatRoughness: 0.12,
      transparent: true,
      opacity: 0.78,
      depthWrite: false,
    }),
  );
  const oceanMesh = new THREE.Mesh(oceanGeo, oceanMat);
  oceanMesh.position.set(160, 0, 0);
  oceanMesh.receiveShadow = true;
  oceanMesh.renderOrder = 1;
  oceanGroup.add(oceanMesh);

  // === 3. POOLED EXPANDING WHITE OCEAN SPLASH RIPPLE RINGS (Y = 0.06) ===
  const rippleGeo = track(new THREE.RingGeometry(0.55, 1.05, 32));
  rippleGeo.rotateX(-Math.PI / 2);
  const oceanRipples: Array<{ mesh: THREE.Mesh; mat: THREE.MeshBasicMaterial; age: number; active: boolean }> = [];
  for (let i = 0; i < 10; i++) {
    const rMat = track(
      new THREE.MeshBasicMaterial({
        color: 0xffffff,
        transparent: true,
        opacity: 0,
        depthWrite: false,
        side: THREE.DoubleSide,
      }),
    );
    const rMesh = new THREE.Mesh(rippleGeo, rMat);
    rMesh.position.set(0, 0.06 + i * 0.004, 0);
    rMesh.visible = false;
    rMesh.renderOrder = 2;
    oceanGroup.add(rMesh);
    oceanRipples.push({ mesh: rMesh, mat: rMat, age: 0, active: false });
  }
  let rippleCursor = 0;

  // === 4. GRADIENT SUNNY SKY DOME & CLOUDS (follows focus XZ so Endless Demo Mode never leaves the sky!) ===
  const skyGroup = new THREE.Group();
  group.add(skyGroup);

  const skyGeo = track(new THREE.SphereGeometry(1150, 32, 20));
  const posAttr = skyGeo.attributes.position;
  const colors = new Float32Array(posAttr.count * 3);
  const lowerSkyColor = new THREE.Color(0xdcf1ff);
  const horizonColor = new THREE.Color(0xcceeff);
  const midSkyColor = new THREE.Color(0x5eb8f7);
  const zenithColor = new THREE.Color(0x1e74dd);
  const tmpColor = new THREE.Color();

  for (let i = 0; i < posAttr.count; i++) {
    const y = posAttr.getY(i);
    if (y < 0) {
      const belowT = Math.min(1, -y / 450);
      tmpColor.lerpColors(horizonColor, lowerSkyColor, belowT);
    } else {
      const t = Math.max(0, Math.min(1, y / 1150));
      if (t < 0.22) {
        tmpColor.lerpColors(horizonColor, midSkyColor, t / 0.22);
      } else {
        tmpColor.lerpColors(midSkyColor, zenithColor, (t - 0.22) / 0.78);
      }
    }
    colors[i * 3] = tmpColor.r;
    colors[i * 3 + 1] = tmpColor.g;
    colors[i * 3 + 2] = tmpColor.b;
  }
  skyGeo.setAttribute('color', new THREE.BufferAttribute(colors, 3));

  const skyMat = track(
    new THREE.MeshBasicMaterial({
      vertexColors: true,
      side: THREE.BackSide,
      fog: false,
    }),
  );
  const skyDome = new THREE.Mesh(skyGeo, skyMat);
  skyGroup.add(skyDome);

  // === 5. BRIGHT SUNLIGHT DISC IN UPPER SKY ===
  const sunDisc = new THREE.Mesh(
    track(new THREE.SphereGeometry(28, 18, 14)),
    track(new THREE.MeshBasicMaterial({ color: 0xfffbe6, fog: false })),
  );
  sunDisc.position.set(260, 440, -460);
  skyGroup.add(sunDisc);

  // === 6. FLUFFY CARTOON DAYLIGHT CLOUDS FLOATING IN THE OPEN SKY ===
  const cloudMat = track(
    new THREE.MeshStandardMaterial({
      color: 0xffffff,
      emissive: 0xf0f9ff,
      emissiveIntensity: 0.35,
      roughness: 0.9,
      metalness: 0.0,
      fog: true,
    }),
  );
  const puffGeo = track(new THREE.SphereGeometry(1, 14, 12));

  const cloudPositions: Array<[number, number, number, number]> = [
    [-230, 92, -170, 14],
    [-95, 108, -195, 17],
    [50, 88, -210, 16],
    [210, 102, -185, 19],
    [350, 96, -110, 17],
    [375, 105, 55, 18],
    [260, 90, 185, 16],
    [100, 110, 215, 18],
    [-60, 95, 195, 15],
    [-215, 98, 170, 16],
    [-320, 94, 70, 15],
    [-335, 105, -75, 15],
    [-10, 142, -110, 14],
    [160, 136, 95, 15],
  ];

  cloudPositions.forEach(([cx, cy, cz, scale], idx) => {
    const cloud = new THREE.Group();
    cloud.position.set(cx, cy, cz);
    const puffs: Array<[number, number, number, number]> = [
      [0, 0, 0, 1.0],
      [-0.95, -0.18, 0.15, 0.72],
      [0.95, -0.15, -0.1, 0.78],
      [0.35, 0.35, 0.1, 0.68],
      [-0.4, 0.28, -0.15, 0.62],
    ];
    for (const [px, py, pz, pr] of puffs) {
      const puff = new THREE.Mesh(puffGeo, cloudMat);
      puff.position.set(px * scale, py * scale * 0.65, pz * scale);
      puff.scale.set(pr * scale, pr * scale * 0.62, pr * scale * 0.78);
      cloud.add(puff);
    }
    cloud.rotation.y = idx * 0.75;
    skyGroup.add(cloud);
  });

  skyGroup.position.set(160, 0, 0);

  return {
    group,
    setOceanVisible: (visible: boolean) => {
      oceanGroup.visible = visible;
    },
    triggerOceanRipple: (worldX: number, worldZ: number) => {
      if (!oceanGroup.visible) return;
      const slot = oceanRipples[rippleCursor];
      rippleCursor = (rippleCursor + 1) % oceanRipples.length;
      slot.active = true;
      slot.age = 0;
      slot.mesh.position.set(worldX, 0.07, worldZ);
      slot.mesh.scale.setScalar(0.6);
      slot.mat.opacity = 0.9;
      slot.mesh.visible = true;
    },
    update: (dt: number, elapsed: number, focusX?: number, focusZ?: number) => {
      if (focusX !== undefined && focusZ !== undefined) {
        skyGroup.position.set(focusX, 0, focusZ);
        if (oceanGroup.visible) {
          seabedMesh.position.set(focusX, -5.5, focusZ);
          oceanMesh.position.set(focusX, 0, focusZ);
          // Offset ocean UVs inversely with world center so water waves never "slide" with the camera!
          const tileWorldSize = 2400 / 95;
          oceanTex.offset.x = (focusX / tileWorldSize + elapsed * 0.025) % 1;
          oceanTex.offset.y = (-focusZ / tileWorldSize + elapsed * 0.014) % 1;
        }
      } else if (oceanGroup.visible) {
        oceanTex.offset.x = (elapsed * 0.025) % 1;
        oceanTex.offset.y = (elapsed * 0.014) % 1;
      }

      if (oceanGroup.visible) {
        oceanMesh.position.y = Math.sin(elapsed * 1.1) * 0.04;
      }

      for (const ring of oceanRipples) {
        if (!ring.active) continue;
        ring.age += dt;
        const t = ring.age / 1.45;
        if (t >= 1) {
          ring.active = false;
          ring.mesh.visible = false;
        } else {
          ring.mesh.scale.setScalar(0.6 + t * 5.8);
          ring.mat.opacity = (1 - t) * 0.85;
        }
      }
    },
    dispose: () => {
      for (const d of disposables) d.dispose();
    },
  };
}
