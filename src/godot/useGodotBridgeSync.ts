import { useEffect, useMemo, useRef, type RefObject } from 'react';
import type {
  CameraMode,
  CarCustomization,
  CustomCameraRig,
  DriveMode,
  GraphicsQuality,
  LightingMode,
  PhysicsConfig,
  QualityMode,
  SceneComboPatch,
  ShowPreset,
  SirenMode,
  SoundPackId,
  UiTier,
} from '../types';
import type { GodotBridgeClient } from './godotBridge';

export const SLIDER_STRUCTURAL_DEBOUNCE_MS = 160;

export function extractSceneComboPatch(showPreset: ShowPreset): SceneComboPatch {
  const raceTypeId = showPreset.raceTypeId ?? showPreset.runMode ?? showPreset.startMode ?? 'race';
  const finishTypeId =
    showPreset.finishTypeId ??
    showPreset.finishMode ??
    (showPreset.trackStyleId === 'endless-no-finish' ? 'endless' : 'ocean-splash');
  return {
    locationId: showPreset.locationId ?? 'over-sea',
    raceTypeId,
    finishTypeId,
    ruleConfig: showPreset.ruleConfig ?? {},
    finishConfig: showPreset.finishConfig ?? {},
  };
}

export function buildSceneComboKey(showPreset: ShowPreset): string {
  return JSON.stringify(extractSceneComboPatch(showPreset));
}

export function buildImmediateStructuralKey(
  showPreset: ShowPreset,
  proceduralSeed: number,
  raceRunId: number,
): string {
  return JSON.stringify({
    id: showPreset.id,
    name: showPreset.name,
    trackStyleId: showPreset.trackStyleId,
    carCount: showPreset.carCount,
    fleetId: showPreset.fleetId,
    customFleetSlots: showPreset.fleetId === 'custom' ? showPreset.customFleetSlots : [],
    seed: proceduralSeed,
    runId: raceRunId,
  });
}

export function buildSliderStructuralKey(showPreset: ShowPreset): string {
  return JSON.stringify({
    railHeight: showPreset.physics.railHeight,
    trackLanes: showPreset.physics.trackLanes,
    customTrack: showPreset.customTrack,
  });
}

export function buildPhysicsKey(physics: PhysicsConfig): string {
  const { simSpeed: _s, lightingMode: _l, ...restPhysics } = physics;
  return JSON.stringify(restPhysics);
}

interface PendingSliderReload {
  bridge: GodotBridgeClient;
  preset: ShowPreset;
  sceneComboKey: string;
  sliderStructuralKey: string;
  physicsKey: string;
  autoVariety: boolean;
  cameraMode: CameraMode;
  customCameraKey: string;
  lightingMode: LightingMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  soundPack: SoundPackId;
}

export interface GodotBridgeSyncParams {
  bridgeRef: RefObject<GodotBridgeClient | null>;
  bootKey: string;
  showPreset: ShowPreset;
  proceduralSeed: number;
  raceRunId: number;
  uiTier: UiTier;
  driveMode: DriveMode;
  paused: boolean;
  cameraMode: CameraMode;
  customCamera: CustomCameraRig;
  lightingMode: LightingMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  soundPack: SoundPackId;
  muted: boolean;
  autoVariety?: boolean;
  playerCar?: CarCustomization | null;
  graphicsQuality?: GraphicsQuality | null;
  qualityMode?: QualityMode;
  shuffleTrackSignal?: number;
  sirenPulseSignal?: number;
  nextShowSignal?: number;
}

interface SyncedBridgeSnapshot {
  bridge: GodotBridgeClient;
  immediateStructuralKey: string;
  sceneComboKey: string;
  sliderStructuralKey: string;
  physicsKey: string;
  playerCarKey: string;
  autoVariety: boolean;
  paused: boolean;
  cameraMode: CameraMode;
  customCameraKey: string;
  lightingMode: LightingMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  soundPack: SoundPackId;
  qualityMode: QualityMode;
  muted: boolean;
  driveMode: DriveMode;
}

/**
 * Synchronizes React Studio state into `GodotBridgeClient` without causing a
 * startup command storm: on boot/retry, sends a single consolidated `loadPreset`
 * payload plus only non-default runtime overrides, then streams granular deltas
 * only when individual props change.
 */
export function useGodotBridgeSync(params: GodotBridgeSyncParams): void {
  const {
    bridgeRef,
    bootKey,
    showPreset,
    proceduralSeed,
    raceRunId,
    uiTier,
    driveMode,
    paused,
    cameraMode,
    customCamera,
    lightingMode,
    sirenMode,
    emergencyLightsEnabled,
    simSpeed,
    soundPack,
    muted,
    autoVariety = false,
    playerCar = null,
    graphicsQuality,
    qualityMode,
    shuffleTrackSignal,
    sirenPulseSignal,
    nextShowSignal,
  } = params;

  const resolvedQuality: QualityMode = qualityMode ?? graphicsQuality ?? 'auto';

  const immediateStructuralKey = useMemo(
    () => buildImmediateStructuralKey(showPreset, proceduralSeed, raceRunId),
    [showPreset, proceduralSeed, raceRunId],
  );
  const sceneComboKey = useMemo(() => buildSceneComboKey(showPreset), [showPreset]);
  const sliderStructuralKey = useMemo(() => buildSliderStructuralKey(showPreset), [showPreset]);
  const physicsKey = useMemo(() => buildPhysicsKey(showPreset.physics), [showPreset.physics]);
  const playerCarKey = useMemo(() => (playerCar ? JSON.stringify(playerCar) : 'null'), [playerCar]);
  const customCameraKey = useMemo(() => JSON.stringify(customCamera), [customCamera]);

  const syncedRef = useRef<SyncedBridgeSnapshot | null>(null);
  const pendingSliderTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const pendingSliderPayloadRef = useRef<PendingSliderReload | null>(null);

  useEffect(() => {
    return () => {
      if (pendingSliderTimerRef.current !== null) {
        clearTimeout(pendingSliderTimerRef.current);
        pendingSliderTimerRef.current = null;
      }
      pendingSliderPayloadRef.current = null;
    };
  }, []);

  useEffect(() => {
    const bridge = bridgeRef.current;
    if (!bridge) return;

    const clearPendingSliderReload = () => {
      if (pendingSliderTimerRef.current !== null) {
        clearTimeout(pendingSliderTimerRef.current);
        pendingSliderTimerRef.current = null;
      }
      pendingSliderPayloadRef.current = null;
    };

    const prev = syncedRef.current;
    const isFreshBridge = !prev || prev.bridge !== bridge;
    const consolidatedPreset: ShowPreset = {
      ...showPreset,
      cameraMode,
      customCamera,
      lightingMode,
      sirenMode,
      emergencyLightsEnabled,
      simSpeed,
      soundPack,
      autoVariety,
      lockedSeed: proceduralSeed,
      physics: {
        ...showPreset.physics,
        simSpeed,
        lightingMode,
      },
    };

    if (isFreshBridge || prev.immediateStructuralKey !== immediateStructuralKey) {
      clearPendingSliderReload();
      bridge.loadPreset(consolidatedPreset);

      if (isFreshBridge) {
        // Send only non-preset overrides that differ from Godot's initial boot defaults.
        if (playerCar !== null) bridge.setPlayerCar(playerCar);
        if (paused) bridge.setPaused(true);
        if (muted) bridge.setMuted(true);
        if (resolvedQuality !== 'auto') bridge.setQualityMode(resolvedQuality);
        if (driveMode !== 'auto') {
          bridge.setDriveMode(driveMode);
          bridge.setDriveInput(0, 0, false, 0);
        }
      }

      syncedRef.current = {
        bridge,
        immediateStructuralKey,
        sceneComboKey,
        sliderStructuralKey,
        physicsKey,
        playerCarKey: isFreshBridge ? playerCarKey : prev.playerCarKey,
        autoVariety,
        paused: isFreshBridge ? paused : prev.paused,
        cameraMode,
        customCameraKey,
        lightingMode,
        sirenMode,
        emergencyLightsEnabled,
        simSpeed,
        soundPack,
        qualityMode: isFreshBridge ? resolvedQuality : prev.qualityMode,
        muted: isFreshBridge ? muted : prev.muted,
        driveMode: isFreshBridge ? driveMode : prev.driveMode,
      };
      return;
    }

    const sliderDirty = prev.sliderStructuralKey !== sliderStructuralKey;
    if (sliderDirty) {
      pendingSliderPayloadRef.current = {
        bridge,
        preset: consolidatedPreset,
        sceneComboKey,
        sliderStructuralKey,
        physicsKey,
        autoVariety,
        cameraMode,
        customCameraKey,
        lightingMode,
        sirenMode,
        emergencyLightsEnabled,
        simSpeed,
        soundPack,
      };
      if (pendingSliderTimerRef.current !== null) {
        clearTimeout(pendingSliderTimerRef.current);
      }
      pendingSliderTimerRef.current = setTimeout(() => {
        pendingSliderTimerRef.current = null;
        const pending = pendingSliderPayloadRef.current;
        pendingSliderPayloadRef.current = null;
        if (!pending || bridgeRef.current !== pending.bridge) return;
        pending.bridge.loadPreset(pending.preset);
        const current = syncedRef.current;
        if (current && current.bridge === pending.bridge) {
          current.sceneComboKey = pending.sceneComboKey;
          current.sliderStructuralKey = pending.sliderStructuralKey;
          current.physicsKey = pending.physicsKey;
          current.autoVariety = pending.autoVariety;
          current.cameraMode = pending.cameraMode;
          current.customCameraKey = pending.customCameraKey;
          current.lightingMode = pending.lightingMode;
          current.sirenMode = pending.sirenMode;
          current.emergencyLightsEnabled = pending.emergencyLightsEnabled;
          current.simSpeed = pending.simSpeed;
          current.soundPack = pending.soundPack;
        }
      }, SLIDER_STRUCTURAL_DEBOUNCE_MS);
    } else {
      clearPendingSliderReload();
    }

    if (!sliderDirty && prev.sceneComboKey !== sceneComboKey) {
      prev.sceneComboKey = sceneComboKey;
      bridge.setSceneCombo(extractSceneComboPatch(showPreset));
    }

    if (prev.playerCarKey !== playerCarKey) {
      prev.playerCarKey = playerCarKey;
      bridge.setPlayerCar(playerCar);
    }
    if (prev.autoVariety !== autoVariety) {
      prev.autoVariety = autoVariety;
      bridge.setAutoVariety(autoVariety);
    }
    if (prev.paused !== paused) {
      prev.paused = paused;
      bridge.setPaused(paused);
    }
    if (prev.cameraMode !== cameraMode) {
      prev.cameraMode = cameraMode;
      bridge.setCameraMode(cameraMode);
    }
    if (prev.customCameraKey !== customCameraKey) {
      prev.customCameraKey = customCameraKey;
      bridge.setCustomCamera(customCamera);
    }
    // Dispatch setLightingMode before setPhysicsConfig so Godot's visuals_changed
    // signal receives the updated lighting_mode when a theme changes both.
    if (prev.lightingMode !== lightingMode) {
      prev.lightingMode = lightingMode;
      bridge.setLightingMode(lightingMode);
    }
    if (!sliderDirty && prev.physicsKey !== physicsKey) {
      prev.physicsKey = physicsKey;
      bridge.setPhysicsConfig(showPreset.physics);
    }
    if (
      prev.sirenMode !== sirenMode ||
      prev.emergencyLightsEnabled !== emergencyLightsEnabled
    ) {
      prev.sirenMode = sirenMode;
      prev.emergencyLightsEnabled = emergencyLightsEnabled;
      bridge.setSirenMode(sirenMode, emergencyLightsEnabled);
    }
    if (prev.simSpeed !== simSpeed) {
      prev.simSpeed = simSpeed;
      bridge.setSimSpeed(simSpeed);
    }
    if (prev.soundPack !== soundPack) {
      prev.soundPack = soundPack;
      bridge.setSoundPack(soundPack);
    }
    if (prev.qualityMode !== resolvedQuality) {
      prev.qualityMode = resolvedQuality;
      bridge.setQualityMode(resolvedQuality);
    }
    if (prev.muted !== muted) {
      prev.muted = muted;
      bridge.setMuted(muted);
    }
    if (prev.driveMode !== driveMode) {
      prev.driveMode = driveMode;
      bridge.setDriveMode(driveMode);
      bridge.setDriveInput(0, 0, false, 0);
    }
  }, [
    bridgeRef,
    bootKey,
    immediateStructuralKey,
    sceneComboKey,
    sliderStructuralKey,
    physicsKey,
    playerCarKey,
    autoVariety,
    paused,
    cameraMode,
    customCameraKey,
    lightingMode,
    sirenMode,
    emergencyLightsEnabled,
    simSpeed,
    soundPack,
    resolvedQuality,
    muted,
    driveMode,
    showPreset,
    proceduralSeed,
    customCamera,
    playerCar,
  ]);

  useEffect(() => {
    if (paused || uiTier !== 'live' || driveMode === 'auto') {
      bridgeRef.current?.setDriveInput(0, 0, false, 0);
    }
  }, [bridgeRef, paused, uiTier, driveMode]);

  useEffect(() => {
    if (shuffleTrackSignal && shuffleTrackSignal > 0) {
      bridgeRef.current?.shuffleTrack();
    }
  }, [bridgeRef, shuffleTrackSignal]);

  useEffect(() => {
    if (sirenPulseSignal && sirenPulseSignal > 0) {
      bridgeRef.current?.pulseSiren();
    }
  }, [bridgeRef, sirenPulseSignal]);

  useEffect(() => {
    if (nextShowSignal && nextShowSignal > 0) {
      bridgeRef.current?.nextShow();
    }
  }, [bridgeRef, nextShowSignal]);
}
