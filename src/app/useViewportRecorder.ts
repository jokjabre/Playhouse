// Phase 2+ removal candidate: Web-only canvas recording may be retired alongside React Studio.
import { useCallback, useMemo, useRef, useState } from 'react';
import type { ViewportRecorderHandle } from '../godot/GodotViewport';
import {
  isRecordingFormatSupported,
  type RecorderStatus,
  type RecordingFormat,
} from '../rendering/recorder';

export type RecordedSecondsListener = (seconds: number) => void;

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
  const [recordingFormat, setRecordingFormat] = useState<RecordingFormat>(() => {
    if (isRecordingFormatSupported('mp4')) return 'mp4';
    return 'webm';
  });
  const recordedSecondsRef = useRef<number>(0);
  const secondsListenersRef = useRef<Set<RecordedSecondsListener>>(new Set());

  const recorderSupported = useMemo(
    () =>
      typeof MediaRecorder !== 'undefined' &&
      typeof HTMLCanvasElement !== 'undefined' &&
      typeof HTMLCanvasElement.prototype.captureStream === 'function',
    [],
  );

  const registerRecordedSecondsListener = useCallback((listener: RecordedSecondsListener) => {
    secondsListenersRef.current.add(listener);
    listener(recordedSecondsRef.current);
    return () => {
      secondsListenersRef.current.delete(listener);
    };
  }, []);

  const updateRecordedSeconds = useCallback((seconds: number) => {
    if (recordedSecondsRef.current === seconds) return;
    recordedSecondsRef.current = seconds;
    secondsListenersRef.current.forEach((listener) => {
      listener(seconds);
    });
  }, []);

  const handleRecorderStateChange = useCallback(
    (status: RecorderStatus, elapsedSec: number) => {
      setRecorderStatus((prev) => (prev === status ? prev : status));
      updateRecordedSeconds(elapsedSec);
    },
    [updateRecordedSeconds],
  );

  const handleRecorderError = useCallback(
    (message: string) => {
      setRecorderStatus((prev) => (prev === 'idle' ? prev : 'idle'));
      updateRecordedSeconds(0);
      onNotifyError(message);
    },
    [onNotifyError, updateRecordedSeconds],
  );

  const handleStartRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle || !handle.isSupported()) return;
    void handle.startRecording(activeShowName, recordingFormat).catch((err) => {
      handleRecorderError(err instanceof Error ? err.message : 'Could not start recording');
    });
  }, [activeShowName, handleRecorderError, recordingFormat]);

  const handleStopRecord = useCallback(() => {
    const handle = recorderRef.current;
    if (!handle) {
      setRecorderStatus((prev) => (prev === 'idle' ? prev : 'idle'));
      updateRecordedSeconds(0);
      return;
    }
    void handle.stopRecording().catch((err) => {
      handleRecorderError(err instanceof Error ? err.message : 'Could not save recording');
    });
  }, [handleRecorderError, updateRecordedSeconds]);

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
    recordingFormat,
    setRecordingFormat,
    registerRecordedSecondsListener,
    recorderSupported,
    handleRecorderStateChange,
    handleRecorderError,
    handleStartRecord,
    handleStopRecord,
    handleToggleRecord,
  };
}
