import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';

export interface PostProcessingHandle {
  render: () => void;
  setSize: (width: number, height: number, pixelRatio: number) => void;
  setEnabled: (enabled: boolean) => void;
  setBloomStrength: (strength: number) => void;
  dispose: () => void;
}

/**
 * Desktop-only (`high` tier) selective bloom post-processing pipeline:
 * - Uses multisampled HalfFloat render target so edges remain crisp without extra FXAA softness.
 * - Half-res UnrealBloomPass with high luminance threshold (0.98) so only emissive highlights
 *   (exhaust flames, headlights, braking taillights, booster strips, speed rings, jump beacons) glow.
 * - Completely bypassed (never even instantiated) on `medium`, `tv-low`, and `software` tiers.
 */
export function createDesktopPostProcessing(
  renderer: THREE.WebGLRenderer,
  scene: THREE.Scene,
  camera: THREE.PerspectiveCamera,
  width: number,
  height: number,
  pixelRatio: number,
): PostProcessingHandle {
  const safeW = Math.max(1, width);
  const safeH = Math.max(1, height);

  const renderTarget = new THREE.WebGLRenderTarget(
    Math.max(1, Math.round(safeW * pixelRatio)),
    Math.max(1, Math.round(safeH * pixelRatio)),
    {
      type: THREE.HalfFloatType,
      samples: 4,
    },
  );

  const composer = new EffectComposer(renderer, renderTarget);
  composer.setPixelRatio(pixelRatio);
  composer.setSize(safeW, safeH);

  const renderPass = new RenderPass(scene, camera);
  composer.addPass(renderPass);

  const bloomPass = new UnrealBloomPass(
    new THREE.Vector2(Math.max(1, Math.round(safeW * 0.5)), Math.max(1, Math.round(safeH * 0.5))),
    0.12, // subtle glow for flames/taillights/boosters
    0.28, // tight radius
    1.35, // high threshold so bright daylight sky, ocean, and track never wash out
  );
  composer.addPass(bloomPass);

  const outputPass = new OutputPass();
  composer.addPass(outputPass);

  let enabled = true;
  let bloomStrength = 0.12;

  return {
    render: () => {
      if (enabled && bloomStrength > 0.005) {
        composer.render();
      } else {
        renderer.render(scene, camera);
      }
    },
    setSize: (w: number, h: number, pr: number) => {
      const cw = Math.max(1, w);
      const ch = Math.max(1, h);
      composer.setPixelRatio(pr);
      composer.setSize(cw, ch);
      bloomPass.resolution.set(Math.max(1, Math.round(cw * 0.5)), Math.max(1, Math.round(ch * 0.5)));
    },
    setEnabled: (next: boolean) => {
      enabled = next;
    },
    setBloomStrength: (strength: number) => {
      bloomStrength = Math.max(0, strength);
      bloomPass.strength = bloomStrength;
    },
    dispose: () => {
      bloomPass.dispose();
      outputPass.dispose();
      composer.dispose();
      renderTarget.dispose();
    },
  };
}
