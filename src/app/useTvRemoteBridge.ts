import { useCallback, useEffect, useRef, useState } from 'react';
import {
  clearSavedTvRoomCode,
  createTvRemoteRoom,
  getSavedTvRoomCode,
  isFirebaseConfigured,
  saveTvRoomCode,
  sendRemoteCommand,
  type TvRemoteRoomHandle,
} from '../cloud';
import { clampSimSpeed, resolveScene, updateSceneToyBox } from '../storage';
import type { GraphicsQuality, QualityMode, RemoteCommand, Scene } from '../types';
import { applyLightingModeTheme, buildRemoteRoomState } from './showHelpers';

interface UseTvRemoteBridgeOptions {
  activeScene: Scene;
  isPaused: boolean;
  remoteQualityMode: QualityMode;
  allScenes: Scene[];
  setActiveScene: React.Dispatch<React.SetStateAction<Scene>>;
  setIsPaused: React.Dispatch<React.SetStateAction<boolean>>;
  onSelectScene: (scene: Scene) => void;
  onShuffleTrack: () => void;
  onPulseSiren: () => void;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}

export function useTvRemoteBridge({
  activeScene,
  isPaused,
  remoteQualityMode,
  allScenes,
  setActiveScene,
  setIsPaused,
  onSelectScene,
  onShuffleTrack,
  onPulseSiren,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: UseTvRemoteBridgeOptions) {
  const [remoteRoomCode, setRemoteRoomCode] = useState<string | null>(null);
  const [remoteConnecting, setRemoteConnecting] = useState<boolean>(false);
  const [savedTvRoomCode, setSavedTvRoomCode] = useState<string | null>(() => getSavedTvRoomCode());
  const [pendingTvBeam, setPendingTvBeam] = useState<{ scene: Scene; label: string } | null>(null);
  const [tvCodeDraft, setTvCodeDraft] = useState<string>(() => getSavedTvRoomCode() ?? '');
  const [tvBeamToast, setTvBeamToast] = useState<string | null>(null);

  const remoteRoomRef = useRef<TvRemoteRoomHandle | null>(null);
  const activeSceneRef = useRef<Scene>(activeScene);
  const isPausedRef = useRef<boolean>(isPaused);
  const remoteQualityModeRef = useRef<QualityMode>(remoteQualityMode);
  const allScenesRef = useRef<Scene[]>(allScenes);
  const tvToastTimerRef = useRef<number | null>(null);

  useEffect(() => {
    activeSceneRef.current = activeScene;
  }, [activeScene]);

  useEffect(() => {
    isPausedRef.current = isPaused;
  }, [isPaused]);

  useEffect(() => {
    remoteQualityModeRef.current = remoteQualityMode;
  }, [remoteQualityMode]);

  useEffect(() => {
    allScenesRef.current = allScenes;
  }, [allScenes]);

  const showToast = useCallback((message: string, durationMs = 2600) => {
    setTvBeamToast(message);
    if (tvToastTimerRef.current !== null) {
      window.clearTimeout(tvToastTimerRef.current);
    }
    tvToastTimerRef.current = window.setTimeout(() => {
      setTvBeamToast(null);
      tvToastTimerRef.current = null;
    }, durationMs);
  }, []);

  const handleRemoteCommand = useCallback(
    (cmd: RemoteCommand) => {
      switch (cmd.type) {
        case 'load-scene':
          onSelectScene(cmd.scene);
          return;
        case 'set-siren':
          setActiveScene((prev) => {
            const resolved = resolveScene(prev);
            return updateSceneToyBox(prev, {
              sirenMode: cmd.sirenMode,
              emergencyLightsEnabled:
                typeof cmd.emergencyLightsEnabled === 'boolean'
                  ? cmd.emergencyLightsEnabled
                  : resolved.emergencyLightsEnabled,
            });
          });
          return;
        case 'set-camera':
          setActiveScene((prev) => updateSceneToyBox(prev, { cameraMode: cmd.cameraMode }));
          return;
        case 'set-speed': {
          const clamped = clampSimSpeed(cmd.simSpeed);
          setActiveScene((prev) => {
            const next = updateSceneToyBox(prev, { simSpeed: clamped });
            if (!next.overrides?.physics?.simSpeed) return next;
            return {
              ...next,
              overrides: {
                ...next.overrides,
                physics: {
                  ...next.overrides.physics,
                  simSpeed: clamped,
                },
              },
            };
          });
          return;
        }
        case 'set-lighting':
          setActiveScene((prev) => applyLightingModeTheme(prev, cmd.lightingMode));
          return;
        case 'set-sound-pack':
          setActiveScene((prev) => updateSceneToyBox(prev, { soundPackId: cmd.soundPack }));
          return;
        case 'set-quality':
          if (cmd.quality === 'auto') {
            onAutoDetectGraphicsQuality();
          } else {
            onSelectGraphicsQuality(cmd.quality);
          }
          return;
        case 'shuffle-track':
          onShuffleTrack();
          return;
        case 'toggle-play':
          setIsPaused((p) => !p);
          return;
        case 'toggle-variety':
          setActiveScene((prev) => ({
            ...prev,
            overrides: {
              ...(prev.overrides ?? {}),
              autoVariety: cmd.enabled,
            },
          }));
          return;
        case 'pulse-siren':
          onPulseSiren();
          return;
        case 'next-scene': {
          const catalog = allScenesRef.current;
          if (catalog.length === 0) return;
          const idx = catalog.findIndex((s) => s.id === activeSceneRef.current.id);
          const next = catalog[(idx + 1) % catalog.length];
          onSelectScene(next);
          return;
        }
        case 'set-scene-combo':
          setActiveScene((prev) => {
            const nextStageId =
              typeof cmd.stageId === 'string' && cmd.stageId.trim().length > 0
                ? cmd.stageId.trim().slice(0, 32)
                : prev.stage.id;
            const nextEventId =
              typeof cmd.eventId === 'string' && cmd.eventId.trim().length > 0
                ? cmd.eventId.trim().slice(0, 32)
                : prev.event.id;
            const nextFinaleId =
              typeof cmd.finaleId === 'string' && cmd.finaleId.trim().length > 0
                ? cmd.finaleId.trim().slice(0, 32)
                : prev.finale.id;

            let updated: Scene = {
              ...prev,
              stage: {
                ...prev.stage,
                id: nextStageId,
              },
              event: {
                id: nextEventId,
                ruleConfig:
                  cmd.ruleConfig && typeof cmd.ruleConfig === 'object' && !Array.isArray(cmd.ruleConfig)
                    ? { ...cmd.ruleConfig }
                    : prev.event.ruleConfig,
              },
              finale: {
                id: nextFinaleId,
                finaleConfig:
                  cmd.finaleConfig &&
                  typeof cmd.finaleConfig === 'object' &&
                  !Array.isArray(cmd.finaleConfig)
                    ? { ...cmd.finaleConfig }
                    : prev.finale.finaleConfig,
              },
            };

            if (cmd.lighting === 'day' || cmd.lighting === 'sunset' || cmd.lighting === 'night') {
              updated = applyLightingModeTheme(updated, cmd.lighting);
            }
            return updated;
          });
          return;
      }
    },
    [
      setActiveScene,
      setIsPaused,
      onSelectScene,
      onShuffleTrack,
      onPulseSiren,
      onAutoDetectGraphicsQuality,
      onSelectGraphicsQuality,
    ],
  );

  const dispatchSceneToTvCode = useCallback(
    async (roomCode: string, scene: Scene, label?: string) => {
      const displayName = label ?? scene.name;
      if (!isFirebaseConfigured()) {
        showToast(`Saved TV ${roomCode} (configure Firebase to beam live)`);
        return;
      }
      try {
        await sendRemoteCommand(roomCode, { type: 'load-scene', scene });
        showToast(`Sent "${displayName}" to TV (${roomCode})`);
      } catch {
        showToast('Could not reach TV — check connection');
      }
    },
    [showToast],
  );

  const sendSceneToTv = useCallback(
    (scene: Scene, label?: string) => {
      const savedCode = getSavedTvRoomCode();
      if (savedCode) {
        setSavedTvRoomCode(savedCode);
        void dispatchSceneToTvCode(savedCode, scene, label);
        return;
      }
      setTvCodeDraft('');
      setPendingTvBeam({ scene, label: label ?? scene.name });
    },
    [dispatchSceneToTvCode],
  );

  const handleConfirmTvCode = useCallback(
    (e: React.FormEvent) => {
      e.preventDefault();
      if (!pendingTvBeam) return;
      const saved = saveTvRoomCode(tvCodeDraft);
      if (!saved) {
        showToast('Enter a valid 6-character TV room code');
        return;
      }
      const target = pendingTvBeam;
      setSavedTvRoomCode(saved);
      setPendingTvBeam(null);
      void dispatchSceneToTvCode(saved, target.scene, target.label);
    },
    [pendingTvBeam, tvCodeDraft, dispatchSceneToTvCode, showToast],
  );

  const handleClearSavedTvCode = useCallback(() => {
    clearSavedTvRoomCode();
    setSavedTvRoomCode(null);
    setTvCodeDraft('');
    showToast('Cleared saved TV code');
  }, [showToast]);

  const handleStartRemotePairing = useCallback(async () => {
    if (remoteRoomRef.current || remoteConnecting) return;
    setRemoteConnecting(true);
    try {
      const initialState = buildRemoteRoomState(
        '',
        activeSceneRef.current,
        isPausedRef.current,
        remoteQualityModeRef.current,
      );
      const handle = await createTvRemoteRoom(initialState, handleRemoteCommand);
      if (handle) {
        remoteRoomRef.current = handle;
        setRemoteRoomCode(handle.roomCode);
      }
    } finally {
      setRemoteConnecting(false);
    }
  }, [remoteConnecting, handleRemoteCommand]);

  const handleDisconnectRemote = useCallback(() => {
    remoteRoomRef.current?.disconnect();
    remoteRoomRef.current = null;
    setRemoteRoomCode(null);
  }, []);

  useEffect(() => {
    const room = remoteRoomRef.current;
    if (!room || !remoteRoomCode) return;
    void room
      .updateState(buildRemoteRoomState(remoteRoomCode, activeScene, isPaused, remoteQualityMode))
      .catch(() => {});
  }, [remoteRoomCode, activeScene, isPaused, remoteQualityMode]);

  useEffect(() => {
    return () => {
      remoteRoomRef.current?.disconnect();
      remoteRoomRef.current = null;
      if (tvToastTimerRef.current !== null) {
        window.clearTimeout(tvToastTimerRef.current);
      }
    };
  }, []);

  return {
    remoteRoomCode,
    remoteConnecting,
    savedTvRoomCode,
    pendingTvBeam,
    setPendingTvBeam,
    tvCodeDraft,
    setTvCodeDraft,
    tvBeamToast,
    showToast,
    sendSceneToTv,
    handleConfirmTvCode,
    handleClearSavedTvCode,
    handleStartRemotePairing,
    handleDisconnectRemote,
  };
}
