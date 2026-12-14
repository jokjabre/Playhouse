import * as THREE from 'three';
import type { LightingMode } from '../types';
import type { GraphicsProfile } from './graphicsProfile';

export interface LightingVisualParams {
  sunIntensity: number;
  ambientIntensity: number;
  reflectionStrength: number;
  skyColorHex: string;
  lightingMode?: LightingMode;
}

export interface CoastalLightingRig {
  setShadowsEnabled: (enabled: boolean) => void;
  updateSunTarget: (x: number, y: number, z: number) => void;
  applyVisuals: (params: LightingVisualParams) => void;
  dispose: () => void;
}

interface LightingModePreset {
  sunHex: number;
  sunOffset: readonly [number, number, number];
  hemiSkyHex: number;
  hemiGroundHex: number;
  rimHex: number;
  minHemiIntensity: number;
}

const LIGHTING_MODE_PRESETS: Record<LightingMode, LightingModePreset> = {
  day: {
    sunHex: 0xfff7e6,
    sunOffset: [68, 105, 54],
    hemiSkyHex: 0xbce3ff,
    hemiGroundHex: 0x5fb8d9,
    rimHex: 0xb5e6ff,
    minHemiIntensity: 0.4,
  },
  sunset: {
    sunHex: 0xffb36b,
    sunOffset: [95, 34, 62],
    hemiSkyHex: 0xf6a982,
    hemiGroundHex: 0x3a5a8c,
    rimHex: 0xffc694,
    minHemiIntensity: 0.5,
  },
  night: {
    sunHex: 0xa9c8ff,
    sunOffset: [-45, 78, 52],
    hemiSkyHex: 0x334e88,
    hemiGroundHex: 0x163052,
    rimHex: 0x6ea8ff,
    minHemiIntensity: 0.72,
  },
};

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
        // Bright airy coastal sky zenith -> luminous azure -> warm sunlit cream horizon
        const elev = Math.pow(dirY, 0.55);
        const horizGlow = Math.pow(1 - dirY, 3.6);
        r = 0.28 + (0.64 - 0.28) * (1 - elev) + horizGlow * 0.34;
        g = 0.64 + (0.86 - 0.64) * (1 - elev) + horizGlow * 0.22;
        b = 0.96 + (1.0 - 0.96) * (1 - elev) + horizGlow * 0.06;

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
          const cloudLit = 1.18;
          r = r * (1 - puff * 0.65) + cloudLit * 1.01 * puff * 0.65;
          g = g * (1 - puff * 0.65) + cloudLit * 0.99 * puff * 0.65;
          b = b * (1 - puff * 0.65) + cloudLit * 0.96 * puff * 0.65;
        }
      } else {
        // Bright luminous coastal ocean bounce below equator (no dark nadir shadows on car flanks)
        const depth = Math.min(1, -dirY * 2.2);
        const shimmer = 0.94 + 0.06 * Math.sin(phi * 18.0 + dirY * 24.0);
        r = (0.92 * (1 - depth) + 0.28 * depth) * shimmer;
        g = (0.9 * (1 - depth) + 0.68 * depth) * shimmer;
        b = (0.84 * (1 - depth) + 0.88 * depth) * shimmer;
      }

      // Soft warm solar aureole without a blinding HDR mirror disc bouncing into the camera
      const sunDot = Math.max(0, dirX * sunDir.x + dirY * sunDir.y + dirZ * sunDir.z);
      const mieHalo = Math.pow(sunDot, 10.0) * 0.42;
      r += mieHalo * 1.05;
      g += mieHalo * 0.94;
      b += mieHalo * 0.74;

      // Subtle cool coastal fill lobe opposite the sun for 3D bevel definition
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
  scene.environmentIntensity = 0.45;

  const hemiLight = new THREE.HemisphereLight(0xeef7ff, 0xd8eef7, 2.1);
  scene.add(hemiLight);

  const sunLight = new THREE.DirectionalLight(0xfffaf0, 2.35);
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

  const rimLight = new THREE.DirectionalLight(0xb5e6ff, 0.75);
  rimLight.position.set(-55, 42, -70);
  scene.add(rimLight);

  const _skyTmp = new THREE.Color();
  const _presetSky = new THREE.Color();
  const _white = new THREE.Color(0xffffff);

  // Precompute light-space ortho basis for exact texel-grid snapping (eliminates shadow edge swimming!)
  let activeSunOffsetX = SUN_OFFSET_X;
  let activeSunOffsetY = SUN_OFFSET_Y;
  let activeSunOffsetZ = SUN_OFFSET_Z;
  const sunDirVec = new THREE.Vector3(SUN_OFFSET_X, SUN_OFFSET_Y, SUN_OFFSET_Z).normalize();
  const worldUp = new THREE.Vector3(0, 1, 0);
  const lightRight = new THREE.Vector3().crossVectors(worldUp, sunDirVec).normalize();
  const lightUp = new THREE.Vector3().crossVectors(sunDirVec, lightRight).normalize();
  const frustumWidth = 96; // right (48) - left (-48)
  const texelWorldSize = frustumWidth / Math.max(256, profile.shadowMapSize);

  let lastU = Number.NaN;
  let lastV = Number.NaN;
  let lastW = Number.NaN;

  const updateSunOffsetBasis = (ox: number, oy: number, oz: number) => {
    if (ox === activeSunOffsetX && oy === activeSunOffsetY && oz === activeSunOffsetZ) return;
    activeSunOffsetX = ox;
    activeSunOffsetY = oy;
    activeSunOffsetZ = oz;
    sunDirVec.set(ox, oy, oz).normalize();
    lightRight.crossVectors(worldUp, sunDirVec).normalize();
    lightUp.crossVectors(sunDirVec, lightRight).normalize();
    lastU = Number.NaN;
    lastV = Number.NaN;
    lastW = Number.NaN;
    sunLight.position.set(
      sunLight.target.position.x + ox,
      sunLight.target.position.y + oy,
      sunLight.target.position.z + oz,
    );
  };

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
      // Project desired target into light-space and snap (u, v) to exact integer shadow texels!
      const rawU = x * lightRight.x + y * lightRight.y + z * lightRight.z;
      const rawV = x * lightUp.x + y * lightUp.y + z * lightUp.z;
      const rawW = x * sunDirVec.x + y * sunDirVec.y + z * sunDirVec.z;

      const snapU = Math.round(rawU / texelWorldSize) * texelWorldSize;
      const snapV = Math.round(rawV / texelWorldSize) * texelWorldSize;
      // Quantize depth axis gently (every 1m) so shadow near/far depth stays stable without texel crawl
      const snapW = Math.round(rawW);

      if (snapU === lastU && snapV === lastV && snapW === lastW) return;
      lastU = snapU;
      lastV = snapV;
      lastW = snapW;

      const tx = lightRight.x * snapU + lightUp.x * snapV + sunDirVec.x * snapW;
      const ty = lightRight.y * snapU + lightUp.y * snapV + sunDirVec.y * snapW;
      const tz = lightRight.z * snapU + lightUp.z * snapV + sunDirVec.z * snapW;

      sunLight.position.set(tx + activeSunOffsetX, ty + activeSunOffsetY, tz + activeSunOffsetZ);
      sunLight.target.position.set(tx, ty, tz);
      sunLight.target.updateMatrixWorld();
    },
    applyVisuals: (params: LightingVisualParams) => {
      const mode: LightingMode = params.lightingMode ?? 'day';
      const preset = LIGHTING_MODE_PRESETS[mode];
      updateSunOffsetBasis(preset.sunOffset[0], preset.sunOffset[1], preset.sunOffset[2]);

      sunLight.color.setHex(preset.sunHex);
      sunLight.intensity = params.sunIntensity * 1.5;

      const rawHemi = params.ambientIntensity * (mode === 'night' ? 0.95 : 1.4);
      hemiLight.intensity = Math.max(preset.minHemiIntensity, rawHemi);
      rimLight.intensity = params.ambientIntensity * (mode === 'night' ? 0.85 : 0.72);
      scene.environmentIntensity = params.reflectionStrength * (mode === 'night' ? 0.52 : 1.0);

      _presetSky.setHex(preset.hemiSkyHex);
      if (mode === 'day') {
        _skyTmp.set(params.skyColorHex).lerp(_white, 0.55);
      } else if (mode === 'sunset') {
        _skyTmp.set(params.skyColorHex).lerp(_presetSky, 0.55);
      } else {
        _skyTmp.copy(_presetSky);
      }
      hemiLight.color.copy(_skyTmp);
      hemiLight.groundColor.setHex(preset.hemiGroundHex);
      rimLight.color.setHex(preset.rimHex);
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
