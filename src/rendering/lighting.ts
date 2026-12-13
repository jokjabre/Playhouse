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
 * Synthesizes a high-dynamic-range equirectangular coastal sky, sunlit cloud band,
 * warm solar disc, and turquoise ocean bounce map, baked once into a PMREM cubemap
 * at startup so clearcoat die-cast paint and chrome reflections look crisp with zero per-frame cost.
 */
function bakeCoastalEnvironment(
  renderer: THREE.WebGLRenderer,
  isWebGl2: boolean,
): THREE.Texture {
  const pmrem = new THREE.PMREMGenerator(renderer);
  pmrem.compileEquirectangularShader();

  const width = 256;
  const height = 128;
  const useFloat =
    isWebGl2 &&
    (renderer.capabilities.isWebGL2 || Boolean(renderer.extensions.get('OES_texture_float')));
  const data = useFloat ? new Float32Array(width * height * 4) : new Uint8Array(width * height * 4);

  const sunDir = new THREE.Vector3(SUN_OFFSET_X, SUN_OFFSET_Y, SUN_OFFSET_Z).normalize();

  for (let y = 0; y < height; y++) {
    // v = 0 at top (+Y zenith), v = 1 at bottom (-Y nadir)
    const v = (y + 0.5) / height;
    const theta = v * Math.PI;
    const sinTheta = Math.sin(theta);
    const dirY = Math.cos(theta);

    for (let x = 0; x < width; x++) {
      const u = (x + 0.5) / width;
      const phi = u * Math.PI * 2;
      const dirX = -Math.sin(phi) * sinTheta;
      const dirZ = Math.cos(phi) * sinTheta;

      let r = 0;
      let g = 0;
      let b = 0;

      if (dirY >= 0) {
        // Rayleigh coastal sky zenith -> azure -> sunlit warm horizon
        const elev = Math.pow(dirY, 0.58);
        const horizGlow = Math.pow(1 - dirY, 4.0);
        r = 0.09 + (0.45 - 0.09) * (1 - elev) + horizGlow * 0.65;
        g = 0.42 + (0.78 - 0.42) * (1 - elev) + horizGlow * 0.42;
        b = 0.92 + (1.0 - 0.92) * (1 - elev) + horizGlow * 0.14;

        // Multi-harmonic sunlit cumulus cloud band in mid-sky (dirY in 0.08..0.52)
        const cloudBand =
          Math.max(0, 1 - Math.abs(dirY - 0.24) / 0.22) *
          Math.max(0, Math.min(1, (dirY - 0.04) * 5.0));
        if (cloudBand > 0.01) {
          const wave =
            Math.sin(phi * 5.0 + dirY * 6.0) * 0.45 +
            Math.cos(phi * 9.0 - dirY * 11.0) * 0.35 +
            Math.sin(phi * 15.0 + dirY * 4.0) * 0.2;
          const puff = Math.max(0, (wave - 0.12) / 0.88) * cloudBand;
          const cloudLit = 1.35;
          r = r * (1 - puff * 0.72) + cloudLit * 1.02 * puff * 0.72;
          g = g * (1 - puff * 0.72) + cloudLit * 0.99 * puff * 0.72;
          b = b * (1 - puff * 0.72) + cloudLit * 0.95 * puff * 0.72;
        }
      } else {
        // Horizon haze transitioning into bright turquoise ocean bounce below equator
        const depth = Math.min(1, -dirY * 2.4);
        const shimmer = 0.92 + 0.08 * Math.sin(phi * 18.0 + dirY * 24.0);
        r = (0.92 * (1 - depth) + 0.07 * depth) * shimmer;
        g = (0.88 * (1 - depth) + 0.44 * depth) * shimmer;
        b = (0.78 * (1 - depth) + 0.56 * depth) * shimmer;
      }

      // Crisp HDR solar disc + warm Mie aureole for clearcoat & chrome specular pop
      const sunDot = Math.max(0, dirX * sunDir.x + dirY * sunDir.y + dirZ * sunDir.z);
      const mieHalo = Math.pow(sunDot, 12.0) * 1.15;
      const sunCorona = Math.pow(sunDot, 96.0) * 4.5;
      const sunDisc = sunDot > 0.994 ? 11.0 : 0.0;
      const sunBoost = mieHalo + sunCorona + sunDisc;
      r += sunBoost * 1.05;
      g += sunBoost * 0.94;
      b += sunBoost * 0.74;

      // Subtle cool coastal fill lobe opposite the sun for 3D chrome bevel definition
      const oppDot = Math.max(0, -(dirX * sunDir.x + dirZ * sunDir.z) * 0.8 + dirY * 0.35);
      const fillBoost = Math.pow(oppDot, 4.0) * 0.35;
      r += fillBoost * 0.65;
      g += fillBoost * 0.88;
      b += fillBoost * 1.1;

      const idx = (y * width + x) * 4;
      if (useFloat) {
        data[idx] = r;
        data[idx + 1] = g;
        data[idx + 2] = b;
        data[idx + 3] = 1.0;
      } else {
        // Tone-compress gently for WebGL1 8-bit fallback
        data[idx] = Math.min(255, Math.round((r / (1 + r * 0.25)) * 255));
        data[idx + 1] = Math.min(255, Math.round((g / (1 + g * 0.25)) * 255));
        data[idx + 2] = Math.min(255, Math.round((b / (1 + b * 0.25)) * 255));
        data[idx + 3] = 255;
      }
    }
  }

  const equirectTex = new THREE.DataTexture(
    data,
    width,
    height,
    THREE.RGBAFormat,
    useFloat ? THREE.FloatType : THREE.UnsignedByteType,
  );
  equirectTex.mapping = THREE.EquirectangularReflectionMapping;
  equirectTex.colorSpace = THREE.LinearSRGBColorSpace;
  equirectTex.magFilter = THREE.LinearFilter;
  equirectTex.minFilter = THREE.LinearFilter;
  equirectTex.needsUpdate = true;

  const renderTarget = pmrem.fromEquirectangular(equirectTex);
  equirectTex.dispose();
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
  const envTex = bakeCoastalEnvironment(renderer, profile.isWebGl2);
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
