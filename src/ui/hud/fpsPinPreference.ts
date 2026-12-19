const PIN_FPS_STORAGE_KEY = 'playhouse.ui.pinFps';

export function loadPinFpsPreference(): boolean {
  try {
    return window.localStorage.getItem(PIN_FPS_STORAGE_KEY) === 'true';
  } catch {
    return false;
  }
}

export function savePinFpsPreference(pinned: boolean): void {
  try {
    window.localStorage.setItem(PIN_FPS_STORAGE_KEY, pinned ? 'true' : 'false');
  } catch {
    // Ignore storage quota or privacy-mode errors.
  }
}
