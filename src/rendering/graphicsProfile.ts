import type { GraphicsProfileSource, GraphicsQuality, GraphicsTier } from '../types';

export type { GraphicsProfileSource, GraphicsQuality, GraphicsTier } from '../types';

export interface GraphicsProfile {
  tier: GraphicsTier;
  source: GraphicsProfileSource;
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
  /** 0 = uncapped; otherwise paces requestAnimationFrame rendering to this target FPS. */
  maxFps: number;
  /** True on tv-low/software to use reduced-segment track props and simplified car castings. */
  lowDetailGeometry: boolean;
  /** Distance (meters) beyond which micro-details (door seams, mirrors, wheel spokes) hide; 0 = always hide. */
  lodDistance: number;
  /** Desktop-only subtle selective bloom + output pass (bypassed completely on medium/tv-low/software). */
  postProcessingEnabled: boolean;
}

export interface AdaptiveQualityCallbacks {
  setShadowsEnabled: (enabled: boolean) => void;
  setPostProcessingEnabled?: (enabled: boolean) => void;
  setOceanLowPower: (lowPower: boolean) => void;
  setDynamicScale: (scale: number) => void;
}

export interface AdaptiveQualityController {
  recordFrameWindow: (fps: number) => void;
}

const SOFTWARE_GL_RE = /SwiftShader|llvmpipe|softpipe|Software|Basic Render/i;
const LEGACY_TV_WEBVIEW_UA_RE = /PlayhouseAndroidTV/i;
const SMART_TV_UA_RE =
  /Tizen|Web0S|webOS|SMART-TV|SmartTV|NetCast|BRAVIA|Android TV|AFT[A-Z0-9]|CrKey|Viera|HbbTV|Opera TV|Hisense|VIDAA|MIBOX/i;
const LOW_POWER_GPU_RE =
  /Mali-(400|450|T\d|G3\d|G5\d|G6\d|G7\d)|PowerVR|Adreno \(TM\) [3456]\d\d|Vivante|VideoCore|IMG |GC\d{4}/i;
const HIGH_END_GPU_RE =
  /NVIDIA|GeForce|RTX|GTX|Radeon RX|Radeon Pro|Apple M[1-4]|Intel Arc|Adreno \(TM\) [78]\d\d/i;

/**
 * Legacy detection for the retired Android TV WebView wrapper (`PlayhouseAndroidTV` UA).
 * Native Android TV now runs on `tv-godot/`; desktop and mobile PWA users always return false.
 */
export function isRunningInTvApp(userAgent?: string): boolean {
  const ua =
    typeof userAgent === 'string'
      ? userAgent
      : typeof navigator !== 'undefined'
        ? navigator.userAgent || ''
        : '';
  return LEGACY_TV_WEBVIEW_UA_RE.test(ua);
}

export function parseMaxFpsOverride(params: URLSearchParams): number | null {
  const raw = params.get('maxfps');
  if (raw === null || raw.trim() === '') return null;
  const parsed = Number(raw);
  if (!Number.isFinite(parsed) || parsed < 0) return null;
  if (parsed === 0) return 0;
  return Math.max(15, Math.min(240, Math.round(parsed)));
}

export interface GraphicsProbeOverride {
  hasContext: boolean;
  isWebGl2: boolean;
  gpuRenderer: string;
  userAgent?: string;
  isCoarsePointer?: boolean;
}

export interface DetectGraphicsProfileOptions {
  savedQuality?: GraphicsQuality | null;
  ignoreUrlOverride?: boolean;
  probe?: GraphicsProbeOverride;
}

function parseQualityOverride(params: URLSearchParams): GraphicsQuality | 'auto' | null {
  const raw = params.get('quality');
  if (raw === 'ultra' || raw === 'ultra-gpu') return 'ultra';
  if (raw === 'high') return 'high';
  if (raw === 'medium') return 'medium';
  if (raw === 'tv' || raw === 'tv-low' || raw === 'low') return 'tv-low';
  if (raw === 'auto') return 'auto';
  return null;
}

function detectAutoGraphicsTier(
  isWebGl2: boolean,
  gpuRenderer: string,
  userAgent: string,
  isCoarsePointer: boolean,
): GraphicsQuality {
  if (SMART_TV_UA_RE.test(userAgent) || LOW_POWER_GPU_RE.test(gpuRenderer) || !isWebGl2) {
    return 'tv-low';
  }
  if (HIGH_END_GPU_RE.test(gpuRenderer)) {
    return 'ultra';
  }
  // CPU core count says nothing about GPU strength (a 4-thread desktop can have a fast GPU),
  // so only touch-first devices drop to the medium tier.
  if (isCoarsePointer) {
    return 'medium';
  }
  return 'high';
}

function probeWebGlCapabilities(): {
  hasContext: boolean;
  isWebGl2: boolean;
  gpuRenderer: string;
} {
  let isWebGl2 = false;
  let gpuRenderer = 'unknown';
  let hasContext = false;

  if (typeof document === 'undefined') {
    return { hasContext, isWebGl2, gpuRenderer };
  }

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

  return { hasContext, isWebGl2, gpuRenderer };
}

function buildProfileForTier(
  tier: GraphicsTier,
  source: GraphicsProfileSource,
  isSoftwareGl: boolean,
  isWebGl2: boolean,
  gpuRenderer: string,
  maxFpsOverride: number | null = null,
  bloomDisabled = false,
): GraphicsProfile {
  if (tier === 'ultra') {
    return {
      tier,
      source,
      isSoftwareGl,
      isWebGl2,
      gpuRenderer,
      antialias: true,
      precision: 'highp',
      maxPixelRatio: 2.0,
      minPixelRatio: 1,
      maxRenderWidth: 0,
      shadowsEnabled: true,
      shadowMapSize: 2048,
      usePhysicalCarPaint: true,
      oceanLowPower: false,
      carLiverySize: 512,
      maxAnisotropy: 16,
      maxFps: maxFpsOverride ?? 60,
      lowDetailGeometry: false,
      lodDistance: 50,
      postProcessingEnabled: !bloomDisabled && isWebGl2 && !isSoftwareGl,
    };
  }

  if (tier === 'high') {
    return {
      tier,
      source,
      isSoftwareGl,
      isWebGl2,
      gpuRenderer,
      antialias: true,
      precision: 'highp',
      maxPixelRatio: 1.5,
      minPixelRatio: 1,
      maxRenderWidth: 0,
      shadowsEnabled: true,
      shadowMapSize: 2048,
      usePhysicalCarPaint: true,
      oceanLowPower: false,
      carLiverySize: 512,
      maxAnisotropy: 16,
      maxFps: maxFpsOverride ?? 60,
      lowDetailGeometry: false,
      lodDistance: 35,
      postProcessingEnabled: !bloomDisabled && isWebGl2 && !isSoftwareGl,
    };
  }

  if (tier === 'medium') {
    return {
      tier,
      source,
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
      maxFps: maxFpsOverride ?? 60,
      lowDetailGeometry: false,
      lodDistance: 35,
      postProcessingEnabled: false,
    };
  }

  return {
    tier,
    source,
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
    maxFps: isSoftwareGl ? 0 : (maxFpsOverride ?? 60),
    lowDetailGeometry: true,
    lodDistance: 0,
    postProcessingEnabled: false,
  };
}

/**
 * Probes WebGL2 (falling back to WebGL1 so hardware-accelerated Smart TVs are never
 * misclassified as software renderers) and selects an appropriate GPU tier.
 */
export function detectGraphicsProfile(
  search = '',
  options: DetectGraphicsProfileOptions = {},
): GraphicsProfile {
  const { hasContext, isWebGl2, gpuRenderer } = options.probe ?? probeWebGlCapabilities();

  const params = new URLSearchParams(search);
  const maxFpsOverride = parseMaxFpsOverride(params);
  const bloomDisabled = params.get('bloom') === '0';

  const isSoftwareGl = !hasContext || SOFTWARE_GL_RE.test(gpuRenderer);
  if (isSoftwareGl) {
    return buildProfileForTier(
      'software',
      'software',
      true,
      isWebGl2,
      gpuRenderer,
      maxFpsOverride,
      bloomDisabled,
    );
  }

  const getAutoTier = (): GraphicsQuality => {
    const ua =
      options.probe?.userAgent ??
      (typeof navigator !== 'undefined' ? navigator.userAgent || '' : '');
    const isCoarsePointer =
      options.probe?.isCoarsePointer ??
      (typeof window !== 'undefined' &&
        window.matchMedia?.('(pointer: coarse)').matches === true);
    return detectAutoGraphicsTier(isWebGl2, gpuRenderer, ua, isCoarsePointer);
  };

  if (!options.ignoreUrlOverride) {
    const urlOverride = parseQualityOverride(params);
    if (urlOverride === 'auto') {
      return buildProfileForTier(
        getAutoTier(),
        'url',
        false,
        isWebGl2,
        gpuRenderer,
        maxFpsOverride,
        bloomDisabled,
      );
    }
    if (urlOverride) {
      return buildProfileForTier(
        urlOverride,
        'url',
        false,
        isWebGl2,
        gpuRenderer,
        maxFpsOverride,
        bloomDisabled,
      );
    }
  }

  if (options.savedQuality) {
    return buildProfileForTier(
      options.savedQuality,
      'saved',
      false,
      isWebGl2,
      gpuRenderer,
      maxFpsOverride,
      bloomDisabled,
    );
  }

  return buildProfileForTier(
    getAutoTier(),
    'auto',
    false,
    isWebGl2,
    gpuRenderer,
    maxFpsOverride,
    bloomDisabled,
  );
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
  let postProcOn = profile.postProcessingEnabled;
  let shadowsOn = profile.shadowsEnabled;
  let oceanLowPower = profile.oceanLowPower;
  let scaleIndex = 0;
  let lowWindows = 0;
  let highWindows = 0;
  let sampleCount = 0;
  let fpsAccum = 0;

  return {
    recordFrameWindow: (fps: number) => {
      if (
        profile.isSoftwareGl ||
        profile.tier === 'high' ||
        profile.tier === 'ultra' ||
        !Number.isFinite(fps) ||
        fps <= 0
      ) {
        return;
      }
      sampleCount += 1;
      fpsAccum += fps;
      if (sampleCount < 3) return;

      const avgFps = fpsAccum / sampleCount;
      sampleCount = 0;
      fpsAccum = 0;

      if (avgFps < 48) {
        lowWindows += 1;
        highWindows = 0;
        if (lowWindows < 2) return;
        lowWindows = 0;

        if (postProcOn) {
          postProcOn = false;
          callbacks.setPostProcessingEnabled?.(false);
          return;
        }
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
