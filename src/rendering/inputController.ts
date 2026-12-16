import type { CameraMode, GamePhase, UiTier } from '../types';
import { isBackKey, isTextInputElement } from '../ui/navigation/tvNavigation';

export interface TouchDriveInput {
  steer: number;
  tuck: boolean;
  brake: boolean;
}

export interface ViewportInputState {
  phase: GamePhase;
  uiTier: UiTier;
  autoPilot: boolean;
  touchInput?: TouchDriveInput;
  onToggleDrawer: () => void;
  onCloseOverlay: () => void;
  onCameraCycle: () => void;
  onSelectCamera?: (mode: CameraMode) => void;
  onToggleCleanTv: () => void;
  onToggleCleanMode?: () => void;
  onToggleRecord?: () => void;
  onTogglePause?: () => void;
  onShuffleTrack: () => void;
  onToggleMute: () => void;
  onRestartRequest: () => void;
  onPulseSiren?: () => void;
  onCanvasTap?: () => void;
  onUnlockAudio: () => void;
}

export interface ViewportInputController {
  getPointerOrbitAngle: () => number;
  getPointerZoomOffset: () => number;
  getManualDriveInput: () => { steer: number; tuck: boolean; brake: boolean };
  clearKeys: () => void;
  dispose: () => void;
}

const DIGIT_CAMERA_MAP: Record<string, CameraMode> = {
  Digit1: 'auto',
  Digit2: 'tv',
  Digit3: 'chase',
  Digit4: 'front',
  Digit5: 'flyby',
  Digit6: 'hood',
  Digit7: 'custom',
};

export function createViewportInputController(
  domElement: HTMLElement,
  getState: () => ViewportInputState,
): ViewportInputController {
  const keysPressed = new Set<string>();
  let pointerOrbitAngle = 0;
  let pointerZoomOffset = 0;
  let isDraggingOrbit = false;
  let lastPointerX = 0;
  let pointerDownX = 0;
  let pointerDownY = 0;
  let pointerDownTime = 0;
  let pointerTravel = 0;

  const handleKeyDown = (e: KeyboardEvent) => {
    const target = e.target as HTMLElement | null;
    if (isTextInputElement(target) || target?.tagName === 'SELECT') {
      return;
    }
    const state = getState();
    state.onUnlockAudio();
    const code = e.code;
    const curPhase = state.phase;

    if (code === 'KeyP' || code === 'MediaPlayPause' || isBackKey(e)) {
      e.preventDefault();
      if (state.uiTier === 'live' && curPhase !== 'gameover') {
        state.onToggleDrawer();
      } else {
        state.onCloseOverlay();
      }
      return;
    }

    const mappedCam = DIGIT_CAMERA_MAP[code];
    if (mappedCam && (curPhase === 'playing' || curPhase === 'paused')) {
      state.onSelectCamera?.(mappedCam);
      return;
    }

    if (code === 'KeyC' && curPhase === 'playing') {
      state.onCameraCycle();
      return;
    }
    if (code === 'KeyH' && (curPhase === 'playing' || curPhase === 'paused')) {
      if (state.onToggleCleanMode) {
        state.onToggleCleanMode();
      } else {
        state.onToggleCleanTv();
      }
      return;
    }
    if (
      code === 'KeyJ' &&
      !e.ctrlKey &&
      !e.metaKey &&
      !e.altKey &&
      !e.repeat &&
      (curPhase === 'playing' || curPhase === 'paused')
    ) {
      e.preventDefault();
      state.onToggleRecord?.();
      return;
    }
    if (code === 'KeyN' && (curPhase === 'playing' || curPhase === 'paused')) {
      state.onShuffleTrack();
      return;
    }
    if (code === 'KeyM') {
      state.onToggleMute();
      return;
    }
    if (
      code === 'KeyR' &&
      (curPhase === 'playing' || curPhase === 'paused' || curPhase === 'gameover')
    ) {
      state.onRestartRequest();
      return;
    }

    const isManualDriveActive = curPhase === 'playing' && !state.autoPilot && state.uiTier === 'live';
    const insideUiControl = Boolean(
      target?.closest('[role="dialog"], [data-hud-controls="true"], button, input, select'),
    );

    if (code === 'Space' && state.autoPilot && (curPhase === 'playing' || curPhase === 'paused') && !insideUiControl) {
      e.preventDefault();
      state.onTogglePause?.();
      return;
    }

    if (code === 'KeyS' && !isManualDriveActive && !insideUiControl) {
      state.onPulseSiren?.();
      return;
    }

    if (
      isManualDriveActive &&
      !insideUiControl &&
      ['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Space'].includes(code)
    ) {
      e.preventDefault();
      keysPressed.add(code);
      return;
    }

    if (isManualDriveActive && !insideUiControl && ['KeyA', 'KeyD', 'KeyW', 'KeyS'].includes(code)) {
      keysPressed.add(code);
    }
  };

  const handleKeyUp = (e: KeyboardEvent) => {
    keysPressed.delete(e.code);
  };

  const handleWindowBlur = () => {
    keysPressed.clear();
    isDraggingOrbit = false;
  };

  const handlePointerDown = (e: PointerEvent) => {
    getState().onUnlockAudio();
    isDraggingOrbit = true;
    lastPointerX = e.clientX;
    pointerDownX = e.clientX;
    pointerDownY = e.clientY;
    pointerDownTime = performance.now();
    pointerTravel = 0;
  };

  const handlePointerMove = (e: PointerEvent) => {
    if (!isDraggingOrbit) return;
    const dx = e.clientX - lastPointerX;
    lastPointerX = e.clientX;
    pointerOrbitAngle -= dx * 0.0065;
    pointerTravel = Math.max(
      pointerTravel,
      Math.hypot(e.clientX - pointerDownX, e.clientY - pointerDownY),
    );
  };

  const handlePointerUp = () => {
    if (isDraggingOrbit && pointerTravel < 10 && performance.now() - pointerDownTime < 350) {
      getState().onCanvasTap?.();
    }
    isDraggingOrbit = false;
  };

  const handleWheel = (e: WheelEvent) => {
    e.preventDefault();
    const step = Math.sign(e.deltaY) * 0.85;
    pointerZoomOffset = Math.max(-10, Math.min(16, pointerZoomOffset + step));
  };

  window.addEventListener('keydown', handleKeyDown);
  window.addEventListener('keyup', handleKeyUp);
  window.addEventListener('blur', handleWindowBlur);
  document.addEventListener('visibilitychange', handleWindowBlur);
  domElement.addEventListener('pointerdown', handlePointerDown);
  domElement.addEventListener('wheel', handleWheel, { passive: false });
  window.addEventListener('pointermove', handlePointerMove);
  window.addEventListener('pointerup', handlePointerUp);

  return {
    getPointerOrbitAngle: () => pointerOrbitAngle,
    getPointerZoomOffset: () => pointerZoomOffset,
    getManualDriveInput: () => {
      const touchInput = getState().touchInput;
      let steer = touchInput?.steer ?? 0;
      if (keysPressed.has('KeyA') || keysPressed.has('ArrowLeft')) steer -= 1;
      if (keysPressed.has('KeyD') || keysPressed.has('ArrowRight')) steer += 1;
      steer = Math.max(-1, Math.min(1, steer));
      const tuck = Boolean(touchInput?.tuck) || keysPressed.has('KeyW') || keysPressed.has('ArrowUp');
      const brake = Boolean(touchInput?.brake) || keysPressed.has('KeyS') || keysPressed.has('ArrowDown');
      return { steer, tuck, brake };
    },
    clearKeys: () => keysPressed.clear(),
    dispose: () => {
      window.removeEventListener('keydown', handleKeyDown);
      window.removeEventListener('keyup', handleKeyUp);
      window.removeEventListener('blur', handleWindowBlur);
      document.removeEventListener('visibilitychange', handleWindowBlur);
      domElement.removeEventListener('pointerdown', handlePointerDown);
      domElement.removeEventListener('wheel', handleWheel);
      window.removeEventListener('pointermove', handlePointerMove);
      window.removeEventListener('pointerup', handlePointerUp);
    },
  };
}
