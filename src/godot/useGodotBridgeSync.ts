import { useEffect, useMemo, useRef, type RefObject } from 'react';
import { resolveScene, updateSceneToyBox } from '../storage';
import type {
  CameraMode,
  CustomCameraRig,
  DriveMode,
  FpsCapSetting,
  GraphicsQuality,
  LightingMode,
  PhysicsConfig,
  QualityMode,
  ResolvedScene,
  Scene,
  SceneComboPatch,
  SirenMode,
  SoundPackId,
  UiTier,
} from '../types';
import type { GodotBridgeClient } from './godotBridge';

export const SLIDER_STRUCTURAL_DEBOUNCE_MS = 160;

export function extractSceneComboPatch(resolved: ResolvedScene): SceneComboPatch {
  return {
    stageId: resolved.stage.id,
    lighting: resolved.lightingMode,
    eventId: resolved.event.id,
    finaleId: resolved.finale.id,
    ruleConfig: resolved.event.ruleConfig,
    finaleConfig: resolved.finale.finaleConfig,
  };
}

export function buildSceneComboKey(resolved: ResolvedScene): string {
  return JSON.stringify(extractSceneComboPatch(resolved));
}

export function buildImmediateStructuralKey(
  resolved: ResolvedScene,
  proceduralSeed: number,
  raceRunId: number,
): string {
  return JSON.stringify({
    id: resolved.id,
    name: resolved.name,
    trackStyleId: resolved.trackStyleId,
    carCount: resolved.carCount,
    fleetId: resolved.fleetId,
    customFleetSlots: resolved.fleetId === 'custom' ? resolved.customFleetSlots : [],
    seed: proceduralSeed,
    runId: raceRunId,
  });
}

export function buildSliderStructuralKey(resolved: ResolvedScene): string {
  return JSON.stringify({
    railHeight: resolved.physics.railHeight,
    trackLanes: resolved.physics.trackLanes,
    customTrack: resolved.customTrack,
  });
}

export function buildPhysicsKey(physics: PhysicsConfig): string {
  const { simSpeed: _s, lightingMode: _l, ...restPhysics } = physics;
  return JSON.stringify(restPhysics);
}

interface PendingSliderReload {
  bridge: GodotBridgeClient;
  scene: Scene;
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
  scene: Scene;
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
  graphicsQuality?: GraphicsQuality | null;
  qualityMode?: QualityMode;
  fpsCap?: FpsCapSetting;
  diagnosticScale?: number;
  shuffleTrackSignal?: number;
  sirenPulseSignal?: number;
  nextSceneSignal?: number;
}

interface SyncedBridgeSnapshot {
  bridge: GodotBridgeClient;
  immediateStructuralKey: string;
  sceneComboKey: string;
  sliderStructuralKey: string;
  physicsKey: string;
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
  fpsCap: FpsCapSetting;
  diagnosticScale: number;
  muted: boolean;
  driveMode: DriveMode;
}

/**
 * Synchronizes React Studio state into `GodotBridgeClient` without causing a
 * startup command storm: on boot/retry, sends a single consolidated `loadScene`
 * payload plus only non-default runtime overrides, then streams granular deltas
 * only when individual props change.
 */
export function useGodotBridgeSync(params: GodotBridgeSyncParams): void {
  const {
    bridgeRef,
    bootKey,
    scene,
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
    graphicsQuality,
    qualityMode,
    fpsCap = 60,
    diagnosticScale = 0,
    shuffleTrackSignal,
    sirenPulseSignal,
    nextSceneSignal,
  } = params;

  const resolvedQuality: QualityMode = qualityMode ?? graphicsQuality ?? 'auto';
  const resolved = useMemo(() => resolveScene(scene), [scene]);

  const immediateStructuralKey = useMemo(
    () => buildImmediateStructuralKey(resolved, proceduralSeed, raceRunId),
    [resolved, proceduralSeed, raceRunId],
  );
  const sceneComboKey = useMemo(() => buildSceneComboKey(resolved), [resolved]);
  const sliderStructuralKey = useMemo(() => buildSliderStructuralKey(resolved), [resolved]);
  const physicsKey = useMemo(() => buildPhysicsKey(resolved.physics), [resolved.physics]);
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

    const withToyBox = updateSceneToyBox(scene, {
      cameraMode,
      sirenMode,
      emergencyLightsEnabled,
      simSpeed,
      soundPackId: soundPack,
    });
    const consolidatedScene: Scene = {
      ...withToyBox,
      schemaVersion: 5,
      stage: {
        ...withToyBox.stage,
        lighting: lightingMode,
      },
      overrides: {
        ...(withToyBox.overrides ?? {}),
        customCamera,
        lockedSeed: proceduralSeed,
        autoVariety,
        physics: {
          ...(withToyBox.overrides?.physics ?? {}),
          simSpeed,
          lightingMode,
        },
      },
    };

    if (isFreshBridge || prev.immediateStructuralKey !== immediateStructuralKey) {
      clearPendingSliderReload();
      bridge.loadScene(consolidatedScene);

      if (isFreshBridge) {
        if (paused) bridge.setPaused(true);
        if (muted) bridge.setMuted(true);
        if (resolvedQuality !== 'auto') bridge.setQualityMode(resolvedQuality);
        if (fpsCap !== 60) bridge.setFpsCap(fpsCap);
        if (diagnosticScale > 0) bridge.setDiagnosticScale(diagnosticScale);
        bridge.setDriveMode(driveMode);
        if (driveMode !== 'auto') {
          bridge.setDriveInput(0, 0, false, 0);
        }
      } else if (prev.paused !== paused) {
        bridge.setPaused(paused);
      }

      syncedRef.current = {
        bridge,
        immediateStructuralKey,
        sceneComboKey,
        sliderStructuralKey,
        physicsKey,
        autoVariety,
        paused,
        cameraMode,
        customCameraKey,
        lightingMode,
        sirenMode,
        emergencyLightsEnabled,
        simSpeed,
        soundPack,
        qualityMode: isFreshBridge ? resolvedQuality : prev.qualityMode,
        fpsCap: isFreshBridge ? fpsCap : prev.fpsCap,
        diagnosticScale: isFreshBridge ? diagnosticScale : prev.diagnosticScale,
        muted: isFreshBridge ? muted : prev.muted,
        driveMode: isFreshBridge ? driveMode : prev.driveMode,
      };
      return;
    }

    const sliderDirty = prev.sliderStructuralKey !== sliderStructuralKey;
    if (sliderDirty) {
      pendingSliderPayloadRef.current = {
        bridge,
        scene: consolidatedScene,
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
        pending.bridge.loadScene(pending.scene);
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
      bridge.setSceneCombo(extractSceneComboPatch(resolved));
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
    if (!sliderDirty && prev.physicsKey !== physicsKey) {
      prev.physicsKey = physicsKey;
      bridge.setPhysicsConfig(resolved.physics);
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
    if (prev.fpsCap !== fpsCap) {
      prev.fpsCap = fpsCap;
      bridge.setFpsCap(fpsCap);
    }
    if (prev.diagnosticScale !== diagnosticScale) {
      prev.diagnosticScale = diagnosticScale;
      bridge.setDiagnosticScale(diagnosticScale);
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
    fpsCap,
    diagnosticScale,
    muted,
    driveMode,
    scene,
    resolved,
    proceduralSeed,
    customCamera,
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
    if (nextSceneSignal && nextSceneSignal > 0) {
      bridgeRef.current?.nextScene();
    }
  }, [bridgeRef, nextSceneSignal]);
}
