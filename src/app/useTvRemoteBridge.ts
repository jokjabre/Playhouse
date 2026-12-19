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
import type { GraphicsQuality, QualityMode, RemoteCommand, ShowPreset } from '../types';
import { applyLightingModeTheme, buildRemoteRoomState } from './showHelpers';

interface UseTvRemoteBridgeOptions {
  activeShow: ShowPreset;
  isPaused: boolean;
  remoteQualityMode: QualityMode;
  allPresets: ShowPreset[];
  setActiveShow: React.Dispatch<React.SetStateAction<ShowPreset>>;
  setIsPaused: React.Dispatch<React.SetStateAction<boolean>>;
  onSelectPreset: (preset: ShowPreset) => void;
  onShuffleTrack: () => void;
  onPulseSiren: () => void;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}

export function useTvRemoteBridge({
  activeShow,
  isPaused,
  remoteQualityMode,
  allPresets,
  setActiveShow,
  setIsPaused,
  onSelectPreset,
  onShuffleTrack,
  onPulseSiren,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: UseTvRemoteBridgeOptions) {
  const [remoteRoomCode, setRemoteRoomCode] = useState<string | null>(null);
  const [remoteConnecting, setRemoteConnecting] = useState<boolean>(false);
  const [savedTvRoomCode, setSavedTvRoomCode] = useState<string | null>(() => getSavedTvRoomCode());
  const [pendingTvBeam, setPendingTvBeam] = useState<{ preset: ShowPreset; label: string } | null>(
    null,
  );
  const [tvCodeDraft, setTvCodeDraft] = useState<string>(() => getSavedTvRoomCode() ?? '');
  const [tvBeamToast, setTvBeamToast] = useState<string | null>(null);

  const remoteRoomRef = useRef<TvRemoteRoomHandle | null>(null);
  const activeShowRef = useRef<ShowPreset>(activeShow);
  const isPausedRef = useRef<boolean>(isPaused);
  const remoteQualityModeRef = useRef<QualityMode>(remoteQualityMode);
  const allPresetsRef = useRef<ShowPreset[]>(allPresets);
  const tvToastTimerRef = useRef<number | null>(null);

  useEffect(() => {
    activeShowRef.current = activeShow;
  }, [activeShow]);

  useEffect(() => {
    isPausedRef.current = isPaused;
  }, [isPaused]);

  useEffect(() => {
    remoteQualityModeRef.current = remoteQualityMode;
  }, [remoteQualityMode]);

  useEffect(() => {
    allPresetsRef.current = allPresets;
  }, [allPresets]);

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
        case 'load-preset':
          onSelectPreset(cmd.preset);
          return;
        case 'set-siren':
          setActiveShow((prev) => ({
            ...prev,
            sirenMode: cmd.sirenMode,
            emergencyLightsEnabled:
              typeof cmd.emergencyLightsEnabled === 'boolean'
                ? cmd.emergencyLightsEnabled
                : prev.emergencyLightsEnabled,
          }));
          return;
        case 'set-camera':
          setActiveShow((prev) => ({ ...prev, cameraMode: cmd.cameraMode }));
          return;
        case 'set-speed': {
          const clamped = Math.max(0.35, Math.min(1.4, cmd.simSpeed));
          setActiveShow((prev) => ({
            ...prev,
            simSpeed: clamped,
            physics: { ...prev.physics, simSpeed: clamped },
          }));
          return;
        }
        case 'set-lighting':
          setActiveShow((prev) => applyLightingModeTheme(prev, cmd.lightingMode));
          return;
        case 'set-sound-pack':
          setActiveShow((prev) => ({ ...prev, soundPack: cmd.soundPack }));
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
          setActiveShow((prev) => ({ ...prev, autoVariety: cmd.enabled }));
          return;
        case 'pulse-siren':
          onPulseSiren();
          return;
        case 'next-show': {
          const catalog = allPresetsRef.current;
          if (catalog.length === 0) return;
          const idx = catalog.findIndex((p) => p.id === activeShowRef.current.id);
          const next = catalog[(idx + 1) % catalog.length];
          onSelectPreset(next);
          return;
        }
        case 'set-scene-combo':
          setActiveShow((prev) => {
            const nextLocationId =
              typeof cmd.locationId === 'string' && cmd.locationId.trim().length > 0
                ? cmd.locationId.trim().slice(0, 32)
                : prev.locationId;
            const nextRaceTypeId =
              typeof cmd.raceTypeId === 'string' && cmd.raceTypeId.trim().length > 0
                ? cmd.raceTypeId.trim().slice(0, 32)
                : (prev.raceTypeId ?? prev.runMode ?? prev.startMode);
            const nextFinishTypeId =
              typeof cmd.finishTypeId === 'string' && cmd.finishTypeId.trim().length > 0
                ? cmd.finishTypeId.trim().slice(0, 32)
                : (prev.finishTypeId ?? prev.finishMode);
            return {
              ...prev,
              ...(nextLocationId ? { locationId: nextLocationId } : {}),
              ...(nextRaceTypeId
                ? {
                    raceTypeId: nextRaceTypeId,
                    runMode: nextRaceTypeId,
                    startMode: nextRaceTypeId === 'show' ? 'show' : 'race',
                  }
                : {}),
              ...(nextFinishTypeId
                ? {
                    finishTypeId: nextFinishTypeId,
                    finishMode: nextFinishTypeId,
                  }
                : {}),
              ...(cmd.ruleConfig && typeof cmd.ruleConfig === 'object' && !Array.isArray(cmd.ruleConfig)
                ? { ruleConfig: { ...cmd.ruleConfig } }
                : {}),
              ...(cmd.finishConfig &&
              typeof cmd.finishConfig === 'object' &&
              !Array.isArray(cmd.finishConfig)
                ? { finishConfig: { ...cmd.finishConfig } }
                : {}),
            };
          });
          return;
      }
    },
    [
      setActiveShow,
      setIsPaused,
      onSelectPreset,
      onShuffleTrack,
      onPulseSiren,
      onAutoDetectGraphicsQuality,
      onSelectGraphicsQuality,
    ],
  );

  const dispatchPresetToTvCode = useCallback(
    async (roomCode: string, preset: ShowPreset, label?: string) => {
      const displayName = label ?? preset.name;
      if (!isFirebaseConfigured()) {
        showToast(`Saved TV ${roomCode} (configure Firebase to beam live)`);
        return;
      }
      try {
        await sendRemoteCommand(roomCode, { type: 'load-preset', preset });
        showToast(`Sent "${displayName}" to TV (${roomCode})`);
      } catch {
        showToast('Could not reach TV — check connection');
      }
    },
    [showToast],
  );

  const sendPresetToTv = useCallback(
    (preset: ShowPreset, label?: string) => {
      const savedCode = getSavedTvRoomCode();
      if (savedCode) {
        setSavedTvRoomCode(savedCode);
        void dispatchPresetToTvCode(savedCode, preset, label);
        return;
      }
      setTvCodeDraft('');
      setPendingTvBeam({ preset, label: label ?? preset.name });
    },
    [dispatchPresetToTvCode],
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
      void dispatchPresetToTvCode(saved, target.preset, target.label);
    },
    [pendingTvBeam, tvCodeDraft, dispatchPresetToTvCode, showToast],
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
        activeShowRef.current,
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

  // Sync live TV state to Firestore room whenever activeShow, isPaused, or quality changes
  useEffect(() => {
    const room = remoteRoomRef.current;
    if (!room || !remoteRoomCode) return;
    void room
      .updateState(buildRemoteRoomState(remoteRoomCode, activeShow, isPaused, remoteQualityMode))
      .catch(() => {});
  }, [remoteRoomCode, activeShow, isPaused, remoteQualityMode]);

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
    sendPresetToTv,
    handleConfirmTvCode,
    handleClearSavedTvCode,
    handleStartRemotePairing,
    handleDisconnectRemote,
  };
}
