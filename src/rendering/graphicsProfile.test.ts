import assert from 'node:assert/strict';
import test from 'node:test';
import {
  clearGraphicsQuality,
  loadGraphicsQuality,
  saveGraphicsQuality,
} from '../storage/localStore';
import {
  detectGraphicsProfile,
  isRunningInTvApp,
  type GraphicsProbeOverride,
} from './graphicsProfile';

const DESKTOP_PROBE: GraphicsProbeOverride = {
  hasContext: true,
  isWebGl2: true,
  gpuRenderer: 'ANGLE (NVIDIA GeForce RTX 4070)',
  userAgent: 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/130.0.0.0 Safari/537.36',
  isCoarsePointer: false,
};

const TOUCH_PROBE: GraphicsProbeOverride = {
  ...DESKTOP_PROBE,
  isCoarsePointer: true,
};

const SMART_TV_PROBE: GraphicsProbeOverride = {
  hasContext: true,
  isWebGl2: true,
  gpuRenderer: 'Mali-G52',
  userAgent: 'Mozilla/5.0 (Linux; Android 11; BRAVIA) AppleWebKit/537.36 Chrome/120.0.0.0 Safari/537.36',
  isCoarsePointer: false,
};

const WEBGL1_PROBE: GraphicsProbeOverride = {
  hasContext: true,
  isWebGl2: false,
  gpuRenderer: 'ANGLE (Intel UHD)',
  userAgent: 'Mozilla/5.0',
  isCoarsePointer: false,
};

const SOFTWARE_PROBE: GraphicsProbeOverride = {
  hasContext: true,
  isWebGl2: true,
  gpuRenderer: 'Google SwiftShader',
  userAgent: 'Mozilla/5.0',
  isCoarsePointer: false,
};

function installMockLocalStorage(): Map<string, string> {
  const store = new Map<string, string>();
  const mockStorage = {
    getItem: (key: string) => store.get(key) ?? null,
    setItem: (key: string, value: string) => {
      store.set(key, String(value));
    },
    removeItem: (key: string) => {
      store.delete(key);
    },
  };
  (globalThis as { window?: unknown }).window = { localStorage: mockStorage };
  return store;
}

test('first launch without savedQuality auto-detects high, medium, and tv-low with source=auto', () => {
  const desktop = detectGraphicsProfile('', { savedQuality: null, probe: DESKTOP_PROBE });
  assert.equal(desktop.tier, 'high');
  assert.equal(desktop.source, 'auto');

  const touch = detectGraphicsProfile('', { savedQuality: null, probe: TOUCH_PROBE });
  assert.equal(touch.tier, 'medium');
  assert.equal(touch.source, 'auto');

  const tv = detectGraphicsProfile('', { savedQuality: null, probe: SMART_TV_PROBE });
  assert.equal(tv.tier, 'tv-low');
  assert.equal(tv.source, 'auto');

  const webgl1 = detectGraphicsProfile('', { savedQuality: null, probe: WEBGL1_PROBE });
  assert.equal(webgl1.tier, 'tv-low');
  assert.equal(webgl1.source, 'auto');
});

test('savedQuality skips auto-detection even on Smart TV / weak GPU probes', () => {
  const tvWithSavedHigh = detectGraphicsProfile('', {
    savedQuality: 'high',
    probe: SMART_TV_PROBE,
  });
  assert.equal(tvWithSavedHigh.tier, 'high');
  assert.equal(tvWithSavedHigh.source, 'saved');

  const desktopWithSavedTv = detectGraphicsProfile('', {
    savedQuality: 'tv-low',
    probe: DESKTOP_PROBE,
  });
  assert.equal(desktopWithSavedTv.tier, 'tv-low');
  assert.equal(desktopWithSavedTv.source, 'saved');
});

test('URL ?quality override takes precedence until ignoreUrlOverride is true', () => {
  const urlTv = detectGraphicsProfile('?quality=tv', {
    savedQuality: 'high',
    probe: DESKTOP_PROBE,
  });
  assert.equal(urlTv.tier, 'tv-low');
  assert.equal(urlTv.source, 'url');

  const urlAuto = detectGraphicsProfile('?quality=auto', {
    savedQuality: 'tv-low',
    probe: DESKTOP_PROBE,
  });
  assert.equal(urlAuto.tier, 'high');
  assert.equal(urlAuto.source, 'url');

  const ignored = detectGraphicsProfile('?quality=tv', {
    savedQuality: 'high',
    ignoreUrlOverride: true,
    probe: DESKTOP_PROBE,
  });
  assert.equal(ignored.tier, 'high');
  assert.equal(ignored.source, 'saved');
});

test('software WebGL probe always resolves to software tier', () => {
  const profile = detectGraphicsProfile('?quality=high', {
    savedQuality: 'high',
    probe: SOFTWARE_PROBE,
  });
  assert.equal(profile.tier, 'software');
  assert.equal(profile.source, 'software');
});

test('loadGraphicsQuality / saveGraphicsQuality / clearGraphicsQuality round-trip and ignore invalid values', () => {
  const prevWindow = (globalThis as { window?: unknown }).window;
  try {
    const store = installMockLocalStorage();
    assert.equal(loadGraphicsQuality(), null);

    saveGraphicsQuality('medium');
    assert.equal(loadGraphicsQuality(), 'medium');

    saveGraphicsQuality('tv-low');
    assert.equal(loadGraphicsQuality(), 'tv-low');

    store.set('playhouse-graphics-quality-v1', 'ultra-bogus');
    assert.equal(loadGraphicsQuality(), null);

    clearGraphicsQuality();
    assert.equal(loadGraphicsQuality(), null);
  } finally {
    if (prevWindow === undefined) {
      delete (globalThis as { window?: unknown }).window;
    } else {
      (globalThis as { window?: unknown }).window = prevWindow;
    }
  }
});

test('isRunningInTvApp only matches legacy WebView wrapper UA and never affects desktop or standard Smart TV browsers', () => {
  assert.equal(isRunningInTvApp(DESKTOP_PROBE.userAgent), false);
  assert.equal(isRunningInTvApp(SMART_TV_PROBE.userAgent), false);
  assert.equal(isRunningInTvApp('Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)'), false);
  assert.equal(isRunningInTvApp('Mozilla/5.0 (Linux; Android 11; BRAVIA) PlayhouseAndroidTV/1.0'), true);
});
