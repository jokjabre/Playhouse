export type GraphicsTier = 'high' | 'medium' | 'tv-low' | 'software';

export interface GraphicsProfile {
  tier: GraphicsTier;
  isSoftwareGl: boolean;
  isWebGl2: boolean;
  gpuRenderer: string;
  antialias: boolean;
  precision: 'highp' | 'mediump';
  maxPixelRatio: number;
  minPixelRatio: number;
  /** 0 = uncapped; otherwise caps backing buffer width so 4K/1080p Smart TVs render at crisp 720p. */
  maxRenderWidth: number;
  shadowsEnabled: boolean;
  shadowMapSize: number;
  usePhysicalCarPaint: boolean;
  oceanLowPower: boolean;
  carLiverySize: number;
  maxAnisotropy: number;
}

export interface AdaptiveQualityCallbacks {
  setShadowsEnabled: (enabled: boolean) => void;
  setOceanLowPower: (lowPower: boolean) => void;
  setDynamicScale: (scale: number) => void;
}

export interface AdaptiveQualityController {
  recordFrameWindow: (fps: number) => void;
}

const SOFTWARE_GL_RE = /SwiftShader|llvmpipe|softpipe|Software|Basic Render/i;
const SMART_TV_UA_RE =
  /Tizen|Web0S|webOS|SMART-TV|SmartTV|NetCast|BRAVIA|Android TV|AFT[A-Z0-9]|CrKey|Viera|HbbTV|Opera TV|Hisense|VIDAA|MIBOX/i;
const LOW_POWER_GPU_RE =
  /Mali-(400|450|T\d|G3\d|G5\d|G6\d|G7\d)|PowerVR|Adreno \(TM\) [3456]\d\d|Vivante|VideoCore|IMG |GC\d{4}/i;

function buildProfileForTier(
  tier: GraphicsTier,
  isSoftwareGl: boolean,
  isWebGl2: boolean,
  gpuRenderer: string,
): GraphicsProfile {
  if (tier === 'high') {
    return {
      tier,
      isSoftwareGl,
      isWebGl2,
      gpuRenderer,
      antialias: true,
      precision: 'highp',
      maxPixelRatio: 1.75,
      minPixelRatio: 1,
      maxRenderWidth: 0,
      shadowsEnabled: true,
      shadowMapSize: 2048,
      usePhysicalCarPaint: true,
      oceanLowPower: false,
      carLiverySize: 512,
      maxAnisotropy: 16,
    };
  }

  if (tier === 'medium') {
    return {
      tier,
      isSoftwareGl,
      isWebGl2,
      gpuRenderer,
      antialias: true,
      precision: 'highp',
      maxPixelRatio: 1.5,
      minPixelRatio: 1,
      maxRenderWidth: 0,
      shadowsEnabled: false,
      shadowMapSize: 512,
      usePhysicalCarPaint: true,
      oceanLowPower: true,
      carLiverySize: 256,
      maxAnisotropy: 4,
    };
  }

  return {
    tier,
    isSoftwareGl,
    isWebGl2,
    gpuRenderer,
    antialias: false,
    precision: 'mediump',
    maxPixelRatio: 1.0,
    minPixelRatio: 0.6,
    maxRenderWidth: 1280,
    shadowsEnabled: false,
    shadowMapSize: 512,
    usePhysicalCarPaint: false,
    oceanLowPower: true,
    carLiverySize: 256,
    maxAnisotropy: 2,
  };
}

/**
 * Probes WebGL2 (falling back to WebGL1 so hardware-accelerated Smart TVs are never
 * misclassified as software renderers) and selects an appropriate GPU tier.
 */
export function detectGraphicsProfile(search = ''): GraphicsProfile {
  let isWebGl2 = false;
  let gpuRenderer = 'unknown';
  let hasContext = false;

  try {
    const canvas = document.createElement('canvas');
    const gl2 = canvas.getContext('webgl2');
    const gl = gl2 ?? canvas.getContext('webgl');
    if (gl) {
      hasContext = true;
      isWebGl2 = Boolean(gl2);
      const ext = gl.getExtension('WEBGL_debug_renderer_info');
      const param = ext ? ext.UNMASKED_RENDERER_WEBGL : gl.RENDERER;
      gpuRenderer = String(gl.getParameter(param) || 'unknown');
      gl.getExtension('WEBGL_lose_context')?.loseContext();
    }
  } catch {
    hasContext = false;
  }

  const isSoftwareGl = !hasContext || SOFTWARE_GL_RE.test(gpuRenderer);
  if (isSoftwareGl) {
    return buildProfileForTier('software', true, isWebGl2, gpuRenderer);
  }

  const params = new URLSearchParams(search);
  const override = params.get('quality');
  if (override === 'high') {
    return buildProfileForTier('high', false, isWebGl2, gpuRenderer);
  }
  if (override === 'medium') {
    return buildProfileForTier('medium', false, isWebGl2, gpuRenderer);
  }
  if (override === 'tv') {
    return buildProfileForTier('tv-low', false, isWebGl2, gpuRenderer);
  }

  const ua = typeof navigator !== 'undefined' ? navigator.userAgent || '' : '';
  const isSmartTv = SMART_TV_UA_RE.test(ua);
  const isWeakGpu = LOW_POWER_GPU_RE.test(gpuRenderer);
  if (isSmartTv || isWeakGpu || !isWebGl2) {
    return buildProfileForTier('tv-low', false, isWebGl2, gpuRenderer);
  }

  // CPU core count says nothing about GPU strength (a 4-thread desktop can have a fast GPU),
  // so only touch-first devices drop to the medium tier.
  const isCoarsePointer =
    typeof window !== 'undefined' &&
    window.matchMedia?.('(pointer: coarse)').matches === true;

  if (isCoarsePointer) {
    return buildProfileForTier('medium', false, isWebGl2, gpuRenderer);
  }

  return buildProfileForTier('high', false, isWebGl2, gpuRenderer);
}

/**
 * Computes the effective renderer pixel ratio, capping backing resolution width
 * on TV/medium tiers while allowing dynamic resolution scaling to keep FPS smooth.
 */
export function computeEffectivePixelRatio(
  profile: GraphicsProfile,
  viewportWidth: number,
  dynamicScale: number,
): number {
  const dpr = typeof window !== 'undefined' ? window.devicePixelRatio || 1 : 1;
  const safeW = Math.max(1, viewportWidth);
  const widthCap = profile.maxRenderWidth > 0 ? profile.maxRenderWidth / safeW : profile.maxPixelRatio;
  const baseRatio = Math.min(dpr, profile.maxPixelRatio, widthCap);
  return Math.max(0.5, baseRatio * dynamicScale);
}

const SCALE_STEPS = [1.0, 0.85, 0.72, 0.6];

/**
 * Smoothly steps down shadows, ocean overdraw, and render resolution if sustained FPS
 * drops below 45, and gently recovers resolution when headroom stays >= 57 FPS.
 */
export function createAdaptiveQualityController(
  profile: GraphicsProfile,
  callbacks: AdaptiveQualityCallbacks,
): AdaptiveQualityController {
  const allowResolutionScaling = profile.tier === 'tv-low';
  let shadowsOn = profile.shadowsEnabled;
  let oceanLowPower = profile.oceanLowPower;
  let scaleIndex = 0;
  let lowWindows = 0;
  let highWindows = 0;
  let sampleCount = 0;
  let fpsAccum = 0;

  return {
    recordFrameWindow: (fps: number) => {
      if (profile.isSoftwareGl || !Number.isFinite(fps) || fps <= 0) return;
      sampleCount += 1;
      fpsAccum += fps;
      if (sampleCount < 3) return;

      const avgFps = fpsAccum / sampleCount;
      sampleCount = 0;
      fpsAccum = 0;

      if (avgFps < 45) {
        lowWindows += 1;
        highWindows = 0;
        if (lowWindows < 2) return;
        lowWindows = 0;

        if (shadowsOn) {
          shadowsOn = false;
          callbacks.setShadowsEnabled(false);
          return;
        }
        if (!oceanLowPower) {
          oceanLowPower = true;
          callbacks.setOceanLowPower(true);
        }
        // Resolution is only ever lowered on TV-class tiers so desktop & mobile stay crisp.
        if (!allowResolutionScaling) return;
        if (scaleIndex < SCALE_STEPS.length - 1) {
          scaleIndex += 1;
          callbacks.setDynamicScale(SCALE_STEPS[scaleIndex]);
        }
        return;
      }

      lowWindows = 0;
      if (avgFps >= 57 && scaleIndex > 0) {
        highWindows += 1;
        if (highWindows >= 4) {
          highWindows = 0;
          scaleIndex -= 1;
          callbacks.setDynamicScale(SCALE_STEPS[scaleIndex]);
        }
      } else {
        highWindows = 0;
      }
    },
  };
}
