import { useEffect, useMemo, useRef, type RefObject } from 'react';
import type {
  CameraMode,
  CarCustomization,
  CustomCameraRig,
  DriveMode,
  GraphicsQuality,
  LightingMode,
  QualityMode,
  ShowPreset,
  SirenMode,
  SoundPackId,
  UiTier,
} from '../types';
import type { GodotBridgeClient } from './godotBridge';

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
  structuralKey: string;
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

  const structuralKey = useMemo(() => {
    const p = showPreset;
    return JSON.stringify({
      id: p.id,
      name: p.name,
      trackStyleId: p.trackStyleId,
      customTrack: p.customTrack,
      carCount: p.carCount,
      startMode: p.startMode,
      fleetId: p.fleetId,
      customFleetSlots: p.fleetId === 'custom' ? p.customFleetSlots : [],
      trackLanes: p.physics.trackLanes,
      railHeight: p.physics.railHeight,
      runMode: p.runMode,
      finishMode: p.finishMode,
      locationId: p.locationId,
      seed: proceduralSeed,
      runId: raceRunId,
    });
  }, [showPreset, proceduralSeed, raceRunId]);

  const physicsKey = useMemo(() => JSON.stringify(showPreset.physics), [showPreset.physics]);
  const playerCarKey = useMemo(() => (playerCar ? JSON.stringify(playerCar) : 'null'), [playerCar]);
  const customCameraKey = useMemo(() => JSON.stringify(customCamera), [customCamera]);

  const syncedRef = useRef<SyncedBridgeSnapshot | null>(null);

  useEffect(() => {
    const bridge = bridgeRef.current;
    if (!bridge) return;

    const prev = syncedRef.current;
    const isFreshBridge = !prev || prev.bridge !== bridge;

    if (isFreshBridge || prev.structuralKey !== structuralKey) {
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
        structuralKey,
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

    if (prev.physicsKey !== physicsKey) {
      prev.physicsKey = physicsKey;
      bridge.setPhysicsConfig(showPreset.physics);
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
    if (prev.lightingMode !== lightingMode) {
      prev.lightingMode = lightingMode;
      bridge.setLightingMode(lightingMode);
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
    structuralKey,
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
