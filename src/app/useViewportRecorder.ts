import { useCallback, useMemo, useRef, useState } from 'react';
import type { ViewportRecorderHandle } from '../godot/GodotViewport';
import type { RecorderStatus } from '../rendering/recorder';

interface UseViewportRecorderOptions {
  activeShowName: string;
  onNotifyError: (message: string) => void;
}

export function useViewportRecorder({
  activeShowName,
  onNotifyError,
}: UseViewportRecorderOptions) {
  const recorderRef = useRef<ViewportRecorderHandle | null>(null);
  const [recorderStatus, setRecorderStatus] = useState<RecorderStatus>('idle');
  const [recordedSeconds, setRecordedSeconds] = useState<number>(0);

  const recorderSupported = useMemo(
    () =>
      typeof MediaRecorder !== 'undefined' &&
      typeof HTMLCanvasElement !== 'undefined' &&
      typeof HTMLCanvasElement.prototype.captureStream === 'function',
    [],
  );

  const handleRecorderStateChange = useCallback((status: RecorderStatus, elapsedSec: number) => {
    setRecorderStatus(status);
    setRecordedSeconds(elapsedSec);
  }, []);

  const handleRecorderError = useCallback(
    (message: string) => {
      setRecorderStatus('idle');
      setRecordedSeconds(0);
      onNotifyError(message);
    },
    [onNotifyError],
  );

  const handleStartRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle || !handle.isSupported()) return;
    void handle.startRecording(activeShowName).catch((err) => {
      handleRecorderError(err instanceof Error ? err.message : 'Could not start recording');
    });
  }, [activeShowName, handleRecorderError]);

  const handleStopRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle) {
      setRecorderStatus('idle');
      setRecordedSeconds(0);
      return;
    }
    void handle.stopRecording().catch((err) => {
      handleRecorderError(err instanceof Error ? err.message : 'Could not save recording');
    });
  }, [handleRecorderError]);

  const handleToggleRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle || !handle.isSupported()) return;
    const status = handle.getStatus();
    if (status === 'idle') {
      handleStartRecord();
    } else if (status === 'recording') {
      handleStopRecord();
    }
  }, [handleStartRecord, handleStopRecord]);

  return {
    recorderRef,
    recorderStatus,
    recordedSeconds,
    recorderSupported,
    handleRecorderStateChange,
    handleRecorderError,
    handleStartRecord,
    handleStopRecord,
    handleToggleRecord,
  };
}
