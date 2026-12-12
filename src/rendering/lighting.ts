import * as THREE from 'three';
import type { GraphicsProfile } from './graphicsProfile';

export interface CoastalLightingRig {
  setShadowsEnabled: (enabled: boolean) => void;
  updateSunTarget: (x: number, y: number, z: number) => void;
  dispose: () => void;
}

const SUN_OFFSET_X = 68;
const SUN_OFFSET_Y = 105;
const SUN_OFFSET_Z = 54;

/**
 * Bakes a lightweight coastal sky-studio scene into an environment cubemap once
 * via PMREMGenerator so clearcoat paint, chrome, and ocean reflections pop
 * without per-frame shader or post-processing overhead.
 */
function bakeCoastalEnvironment(renderer: THREE.WebGLRenderer): THREE.Texture {
  const pmrem = new THREE.PMREMGenerator(renderer);
  pmrem.compileEquirectangularShader();

  const envScene = new THREE.Scene();

  const skyGeo = new THREE.SphereGeometry(50, 24, 16);
  const posAttr = skyGeo.attributes.position;
  const colors = new Float32Array(posAttr.count * 3);
  const topColor = new THREE.Color(0x1678df);
  const midColor = new THREE.Color(0x69c6ff);
  const horizonColor = new THREE.Color(0xfff1d6);
  const seaBounceColor = new THREE.Color(0x127a96);
  const tmpColor = new THREE.Color();

  for (let i = 0; i < posAttr.count; i++) {
    const ny = posAttr.getY(i) / 50;
    if (ny >= 0) {
      const t = Math.pow(ny, 0.65);
      tmpColor
        .copy(horizonColor)
        .lerp(midColor, Math.min(1, t * 1.4))
        .lerp(topColor, Math.max(0, t * 1.25 - 0.25));
    } else {
      const b = Math.min(1, -ny * 2.2);
      tmpColor.copy(horizonColor).lerp(seaBounceColor, b);
    }
    colors[i * 3] = tmpColor.r;
    colors[i * 3 + 1] = tmpColor.g;
    colors[i * 3 + 2] = tmpColor.b;
  }
  skyGeo.setAttribute('color', new THREE.BufferAttribute(colors, 3));

  const skyMat = new THREE.MeshBasicMaterial({
    vertexColors: true,
    side: THREE.BackSide,
    depthWrite: false,
  });
  envScene.add(new THREE.Mesh(skyGeo, skyMat));

  const sunLobeGeo = new THREE.SphereGeometry(4.2, 16, 12);
  const sunLobeMat = new THREE.MeshBasicMaterial({ color: new THREE.Color(6.0, 5.4, 4.2) });
  const sunLobe = new THREE.Mesh(sunLobeGeo, sunLobeMat);
  sunLobe.position.set(28, 30, 18);
  envScene.add(sunLobe);

  const bounceGeo = new THREE.PlaneGeometry(36, 14);
  const bounceMat = new THREE.MeshBasicMaterial({
    color: new THREE.Color(1.4, 1.25, 1.05),
    side: THREE.DoubleSide,
  });
  const bounceCard = new THREE.Mesh(bounceGeo, bounceMat);
  bounceCard.position.set(-24, 6, -24);
  bounceCard.lookAt(0, 0, 0);
  envScene.add(bounceCard);

  const renderTarget = pmrem.fromScene(envScene, 0.035);

  skyGeo.dispose();
  skyMat.dispose();
  sunLobeGeo.dispose();
  sunLobeMat.dispose();
  bounceGeo.dispose();
  bounceMat.dispose();
  pmrem.dispose();

  return renderTarget.texture;
}

/**
 * Sets up the sunlit coastal lighting rig: baked PMREM sky environment,
 * warm key sun with adaptive shadow resolution, sky/ocean hemisphere fill,
 * and a cool rim light for die-cast silhouette separation.
 */
export function createCoastalLightingRig(
  renderer: THREE.WebGLRenderer,
  scene: THREE.Scene,
  profile: GraphicsProfile,
): CoastalLightingRig {
  const envTex = bakeCoastalEnvironment(renderer);
  scene.environment = envTex;

  const hemiLight = new THREE.HemisphereLight(0xbbe6ff, 0x26768c, 0.95);
  scene.add(hemiLight);

  const sunLight = new THREE.DirectionalLight(0xfff4de, 2.25);
  sunLight.position.set(SUN_OFFSET_X, SUN_OFFSET_Y, SUN_OFFSET_Z);

  if (profile.shadowsEnabled) {
    sunLight.castShadow = true;
    sunLight.shadow.mapSize.set(profile.shadowMapSize, profile.shadowMapSize);
    sunLight.shadow.camera.near = 8;
    sunLight.shadow.camera.far = 220;
    sunLight.shadow.camera.left = -48;
    sunLight.shadow.camera.right = 48;
    sunLight.shadow.camera.top = 48;
    sunLight.shadow.camera.bottom = -48;
    sunLight.shadow.bias = -0.0004;
    sunLight.shadow.normalBias = 0.018;
  }

  scene.add(sunLight);
  scene.add(sunLight.target);

  const rimLight = new THREE.DirectionalLight(0x7fd4ff, 0.65);
  rimLight.position.set(-55, 42, -70);
  scene.add(rimLight);

  let lastX = 0;
  let lastY = 0;
  let lastZ = 0;
  let hasTarget = false;

  return {
    setShadowsEnabled: (enabled: boolean) => {
      sunLight.castShadow = enabled;
      renderer.shadowMap.enabled = enabled;
      if (!enabled) {
        sunLight.shadow.map?.dispose();
        sunLight.shadow.map = null;
      }
    },
    updateSunTarget: (x: number, y: number, z: number) => {
      if (!sunLight.castShadow) return;
      if (hasTarget) {
        const dx = x - lastX;
        const dy = y - lastY;
        const dz = z - lastZ;
        if (dx * dx + dy * dy + dz * dz < 0.0625) return;
      }
      lastX = x;
      lastY = y;
      lastZ = z;
      hasTarget = true;
      sunLight.position.set(x + SUN_OFFSET_X, y + SUN_OFFSET_Y, z + SUN_OFFSET_Z);
      sunLight.target.position.set(x, y, z);
      sunLight.target.updateMatrixWorld();
    },
    dispose: () => {
      scene.environment = null;
      envTex.dispose();
      scene.remove(hemiLight);
      scene.remove(sunLight);
      scene.remove(sunLight.target);
      scene.remove(rimLight);
      sunLight.shadow.map?.dispose();
    },
  };
}
