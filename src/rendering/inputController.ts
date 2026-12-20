import type { CameraMode, DriveMode, GamePhase, UiTier } from '../types';
import { isBackKey, isTextInputElement } from '../ui/navigation/tvNavigation';

export interface TouchDriveInput {
  steer: number;
  throttle: number;
  brake: boolean;
  airPitch: number;
}

export interface ViewportInputState {
  phase: GamePhase;
  uiTier: UiTier;
  driveMode: DriveMode;
  autoPilot: boolean;
  touchInput?: TouchDriveInput;
  onDriveInputChange?: (input: TouchDriveInput) => void;
  onCameraPointerChange?: (orbitAngle: number, zoomOffset: number) => void;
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
  getManualDriveInput: () => TouchDriveInput;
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

const STEER_KEYS = new Set(['ArrowLeft', 'ArrowRight', 'KeyA', 'KeyD']);
const EXPERT_VERTICAL_KEYS = new Set(['ArrowUp', 'ArrowDown', 'KeyW', 'KeyS']);
const EXPERT_SPEED_KEYS = new Set(['ShiftLeft', 'ShiftRight', 'Space']);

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

  const computeManualDriveInput = (): TouchDriveInput => {
    const state = getState();
    const driveMode = state.driveMode;
    if (driveMode === 'auto' || state.phase !== 'playing' || state.uiTier !== 'live') {
      return { steer: 0, throttle: 0, brake: false, airPitch: 0 };
    }

    const touchInput = state.touchInput;
    let steer = touchInput?.steer ?? 0;
    if (keysPressed.has('KeyA') || keysPressed.has('ArrowLeft')) steer -= 1;
    if (keysPressed.has('KeyD') || keysPressed.has('ArrowRight')) steer += 1;
    steer = Math.max(-1, Math.min(1, steer));

    if (driveMode !== 'expert') {
      return { steer, throttle: 0, brake: false, airPitch: 0 };
    }

    const upHeld = keysPressed.has('KeyW') || keysPressed.has('ArrowUp');
    const downHeld = keysPressed.has('KeyS') || keysPressed.has('ArrowDown');
    const shiftHeld = keysPressed.has('ShiftLeft') || keysPressed.has('ShiftRight');
    const spaceHeld = keysPressed.has('Space');
    const brake = Boolean(touchInput?.brake) || spaceHeld;
    const throttle = brake ? 0 : Math.max(touchInput?.throttle ?? 0, shiftHeld ? 1 : 0);
    let airPitch = touchInput?.airPitch ?? 0;
    if (upHeld) airPitch += 1;
    if (downHeld) airPitch -= 1;
    airPitch = Math.max(-1, Math.min(1, airPitch));

    return { steer, throttle, brake, airPitch };
  };

  const emitDriveInput = () => {
    getState().onDriveInputChange?.(computeManualDriveInput());
  };

  const handleKeyDown = (e: KeyboardEvent) => {
    const target = e.target as HTMLElement | null;
    if (isTextInputElement(target) || target?.tagName === 'SELECT') {
      return;
    }
    const state = getState();
    state.onUnlockAudio();
    const code = e.code;
    const curPhase = state.phase;

    if (code === 'KeyP' || code === 'MediaPlayPause') {
      e.preventDefault();
      if (curPhase === 'playing' || curPhase === 'paused') {
        state.onTogglePause?.();
      }
      return;
    }

    if (isBackKey(e)) {
      e.preventDefault();
      if (state.uiTier !== 'live') {
        state.onCloseOverlay();
      } else if (curPhase === 'playing' || curPhase === 'paused') {
        state.onTogglePause?.();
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

    const isManualDriveActive =
      curPhase === 'playing' && state.driveMode !== 'auto' && state.uiTier === 'live';
    const isExpertDriveActive = isManualDriveActive && state.driveMode === 'expert';
    const insideDialogOrInput = Boolean(
      target?.closest('[role="dialog"], input, select, textarea'),
    );
    const insideUiControl = Boolean(
      target?.closest('[role="dialog"], [data-hud-controls="true"], button, input, select'),
    );

    if (code === 'KeyS' && !isExpertDriveActive && !insideUiControl && state.uiTier !== 'garage') {
      state.onPulseSiren?.();
      return;
    }

    if (isManualDriveActive && !insideDialogOrInput && STEER_KEYS.has(code)) {
      if (code === 'ArrowLeft' || code === 'ArrowRight') {
        e.preventDefault();
      }
      if (target && target !== document.body && typeof target.blur === 'function') {
        target.blur();
      }
      if (!keysPressed.has(code)) {
        keysPressed.add(code);
        emitDriveInput();
      }
      return;
    }

    if (
      isExpertDriveActive &&
      !insideDialogOrInput &&
      (EXPERT_VERTICAL_KEYS.has(code) || EXPERT_SPEED_KEYS.has(code))
    ) {
      if (code === 'ArrowUp' || code === 'ArrowDown' || code === 'Space') {
        e.preventDefault();
      }
      if (target && target !== document.body && typeof target.blur === 'function') {
        target.blur();
      }
      if (!keysPressed.has(code)) {
        keysPressed.add(code);
        emitDriveInput();
      }
    }
  };

  const handleKeyUp = (e: KeyboardEvent) => {
    if (keysPressed.delete(e.code)) {
      emitDriveInput();
    }
  };

  const handleWindowBlur = () => {
    const hadKeys = keysPressed.size > 0;
    keysPressed.clear();
    isDraggingOrbit = false;
    if (hadKeys) {
      emitDriveInput();
    }
  };

  const handlePointerDown = (e: PointerEvent) => {
    const state = getState();
    state.onUnlockAudio();
    if (state.uiTier === 'garage' || e.pointerType === 'touch') {
      return;
    }
    isDraggingOrbit = true;
    lastPointerX = e.clientX;
    pointerDownX = e.clientX;
    pointerDownY = e.clientY;
    pointerDownTime = performance.now();
    pointerTravel = 0;
  };

  const handlePointerMove = (e: PointerEvent) => {
    if (!isDraggingOrbit) return;
    if (getState().uiTier === 'garage') {
      isDraggingOrbit = false;
      return;
    }
    const dx = e.clientX - lastPointerX;
    lastPointerX = e.clientX;
    pointerOrbitAngle -= dx * 0.0065;
    pointerTravel = Math.max(
      pointerTravel,
      Math.hypot(e.clientX - pointerDownX, e.clientY - pointerDownY),
    );
    getState().onCameraPointerChange?.(pointerOrbitAngle, pointerZoomOffset);
  };

  const handlePointerUp = () => {
    if (
      isDraggingOrbit &&
      getState().uiTier !== 'garage' &&
      pointerTravel < 10 &&
      performance.now() - pointerDownTime < 350
    ) {
      getState().onCanvasTap?.();
    }
    isDraggingOrbit = false;
  };

  const handleWheel = (e: WheelEvent) => {
    if (getState().uiTier === 'garage') return;
    e.preventDefault();
    const step = Math.sign(e.deltaY) * 0.85;
    pointerZoomOffset = Math.max(-10, Math.min(16, pointerZoomOffset + step));
    getState().onCameraPointerChange?.(pointerOrbitAngle, pointerZoomOffset);
  };

  const handleSuppressContextMenu = (e: Event) => {
    e.preventDefault();
  };

  window.addEventListener('keydown', handleKeyDown);
  window.addEventListener('keyup', handleKeyUp);
  window.addEventListener('blur', handleWindowBlur);
  document.addEventListener('visibilitychange', handleWindowBlur);
  domElement.addEventListener('pointerdown', handlePointerDown);
  domElement.addEventListener('wheel', handleWheel, { passive: false });
  domElement.addEventListener('contextmenu', handleSuppressContextMenu);
  domElement.addEventListener('selectstart', handleSuppressContextMenu);
  window.addEventListener('pointermove', handlePointerMove);
  window.addEventListener('pointerup', handlePointerUp);

  return {
    getPointerOrbitAngle: () => pointerOrbitAngle,
    getPointerZoomOffset: () => pointerZoomOffset,
    getManualDriveInput: computeManualDriveInput,
    clearKeys: () => {
      keysPressed.clear();
      emitDriveInput();
    },
    dispose: () => {
      window.removeEventListener('keydown', handleKeyDown);
      window.removeEventListener('keyup', handleKeyUp);
      window.removeEventListener('blur', handleWindowBlur);
      document.removeEventListener('visibilitychange', handleWindowBlur);
      domElement.removeEventListener('pointerdown', handlePointerDown);
      domElement.removeEventListener('wheel', handleWheel);
      domElement.removeEventListener('contextmenu', handleSuppressContextMenu);
      domElement.removeEventListener('selectstart', handleSuppressContextMenu);
      window.removeEventListener('pointermove', handlePointerMove);
      window.removeEventListener('pointerup', handlePointerUp);
    },
  };
}
