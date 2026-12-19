import { RotateCcw } from 'lucide-react';
import type { RecorderStatus } from '../../rendering/recorder/types';
import type {
  CameraAnchor,
  CameraMode,
  CameraMotion,
  CustomCameraRig,
  ViewportFraming,
} from '../../types';
import { CameraAxesControl } from '../controls/CameraAxesControl';
import { RecorderBar } from './RecorderBar';

interface CameraDirectorTabProps {
  cameraMode: CameraMode;
  customCamera: CustomCameraRig;
  viewportFraming?: ViewportFraming;
  cleanRecordingMode?: boolean;
  recorderSupported?: boolean;
  recorderStatus?: RecorderStatus;
  recordedSeconds?: number;
  onSelectCameraMode: (mode: CameraMode) => void;
  onChangeCustomCamera: (next: CustomCameraRig) => void;
  onResetCustomCamera: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
}

const CAMERA_MODE_BUTTONS: Array<{ id: CameraMode; label: string; keyHint: string }> = [
  { id: 'auto', label: 'Auto', keyHint: '1' },
  { id: 'tv', label: 'TV 3/4', keyHint: '2' },
  { id: 'chase', label: 'Chase', keyHint: '3' },
  { id: 'front', label: 'Front', keyHint: '4' },
  { id: 'flyby', label: 'Flyby', keyHint: '5' },
  { id: 'hood', label: 'Hood', keyHint: '6' },
  { id: 'custom', label: 'Custom', keyHint: '7' },
];

const ANCHOR_OPTIONS: Array<{ id: CameraAnchor; label: string }> = [
  { id: 'pack', label: 'Pack' },
  { id: 'lead-car', label: 'Lead Car' },
  { id: 'player-car', label: 'Player' },
  { id: 'track-side', label: 'Track-Side' },
];

const MOTION_OPTIONS: Array<{ id: CameraMotion; label: string }> = [
  { id: 'follow', label: 'Follow' },
  { id: 'orbit', label: 'Orbit' },
  { id: 'pass-by', label: 'Pass-By' },
];

export function CameraDirectorTab({
  cameraMode,
  customCamera,
  viewportFraming = 'fill',
  cleanRecordingMode = false,
  recorderSupported = false,
  recorderStatus = 'idle',
  recordedSeconds = 0,
  onSelectCameraMode,
  onChangeCustomCamera,
  onResetCustomCamera,
  onChangeFraming,
  onToggleCleanMode,
  onStartRecord,
  onStopRecord,
}: CameraDirectorTabProps) {
  const hasCaptureControls = Boolean(
    onChangeFraming || onToggleCleanMode || onStartRecord || onStopRecord,
  );
  const patchRig = (patch: Partial<CustomCameraRig>) => {
    const next: CustomCameraRig = { ...customCamera, ...patch };
    onChangeCustomCamera(next);
    if (cameraMode !== 'custom') {
      onSelectCameraMode('custom');
    }
  };

  return (
    <div className="space-y-4">
      {/* 7 Camera Modes */}
      <div className="space-y-2">
        <div className="flex items-center justify-between">
          <span className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Camera Mode
          </span>
          <span className="text-[10px] text-slate-400">Keys 1–7</span>
        </div>
        <div className="grid grid-cols-4 gap-1.5">
          {CAMERA_MODE_BUTTONS.map((m) => {
            const active = cameraMode === m.id;
            return (
              <button
                key={m.id}
                type="button"
                aria-pressed={active}
                data-testid={`studio-cam-${m.id}`}
                onClick={() => onSelectCameraMode(m.id)}
                className={`min-h-[40px] px-2 rounded-lg border text-xs font-display font-bold cursor-pointer flex items-center justify-center gap-1 transition-colors ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white shadow'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                <span>{m.label}</span>
                <span
                  aria-hidden="true"
                  className={`text-[9px] font-telemetry ${
                    active ? 'text-white/80' : 'text-slate-400'
                  }`}
                >
                  {m.keyHint}
                </span>
              </button>
            );
          })}
        </div>
      </div>

      {/* Composable Custom Rig */}
      <div className="rounded-xl bg-slate-900/75 border border-slate-700/80 p-3 space-y-3.5">
        <div className="flex items-center justify-between gap-2">
          <div>
            <div className="text-[11px] font-display font-bold uppercase tracking-wider text-white">
              Custom Camera Rig
            </div>
            <div className="text-[10px] text-slate-400">
              {cameraMode === 'custom'
                ? 'Active — drag canvas to orbit, scroll wheel to zoom'
                : 'Adjusting any slider switches to Custom mode'}
            </div>
          </div>
          <button
            type="button"
            data-testid="reset-custom-rig"
            onClick={onResetCustomCamera}
            className="min-h-[34px] px-2.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-[11px] font-display font-bold text-slate-200 flex items-center gap-1 cursor-pointer shrink-0"
          >
            <RotateCcw className="w-3 h-3" />
            <span>Reset Rig</span>
          </button>
        </div>

        {/* Anchor Selector */}
        <div className="space-y-1.5">
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Anchor
          </div>
          <div className="grid grid-cols-2 gap-1.5">
            {ANCHOR_OPTIONS.map((opt) => {
              const active = customCamera.anchor === opt.id;
              return (
                <button
                  key={opt.id}
                  type="button"
                  aria-pressed={active}
                  onClick={() => patchRig({ anchor: opt.id })}
                  className={`min-h-[36px] px-2 rounded-lg border text-[11px] font-display font-bold whitespace-nowrap cursor-pointer transition-colors ${
                    active
                      ? 'bg-sky-600 border-sky-400 text-white'
                      : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                  }`}
                >
                  {opt.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Motion Selector */}
        <div className="space-y-1.5">
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Motion
          </div>
          <div className="grid grid-cols-3 gap-1.5">
            {MOTION_OPTIONS.map((opt) => {
              const active = customCamera.motion === opt.id;
              return (
                <button
                  key={opt.id}
                  type="button"
                  aria-pressed={active}
                  onClick={() => patchRig({ motion: opt.id })}
                  className={`min-h-[36px] px-2 rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                    active
                      ? 'bg-sky-600 border-sky-400 text-white'
                      : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700'
                  }`}
                >
                  {opt.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Side / Height / Back Axes */}
        <div className="pt-2 border-t border-slate-700/80">
          <CameraAxesControl
            compact
            showQuickAngles
            values={{
              side: customCamera.side,
              height: customCamera.height,
              back: customCamera.back,
            }}
            onChange={(axesPatch) => patchRig(axesPatch)}
          />
        </div>

        {/* FOV, Look-Ahead & Orbit Speed */}
        <div className="space-y-3 pt-2.5 border-t border-slate-700/80">
          <div className="space-y-1">
            <div className="flex items-center justify-between gap-2">
              <label htmlFor="custom-cam-fov" className="text-xs font-semibold text-slate-100">
                Field of View (FOV)
              </label>
              <span className="text-xs font-telemetry font-bold text-[#FACC15]">
                {Math.round(customCamera.fov)}°
              </span>
            </div>
            <input
              id="custom-cam-fov"
              type="range"
              min={28}
              max={78}
              step={1}
              value={customCamera.fov}
              onChange={(e) => patchRig({ fov: Number(e.target.value) })}
              className="sim-slider w-full cursor-pointer"
            />
          </div>

          <div className="space-y-1">
            <div className="flex items-center justify-between gap-2">
              <label htmlFor="custom-cam-lookahead" className="text-xs font-semibold text-slate-100">
                Look-Ahead
              </label>
              <span className="text-xs font-telemetry font-bold text-[#FACC15]">
                {customCamera.lookAhead.toFixed(1)}m
              </span>
            </div>
            <input
              id="custom-cam-lookahead"
              type="range"
              min={0}
              max={18}
              step={0.5}
              value={customCamera.lookAhead}
              onChange={(e) => patchRig({ lookAhead: Number(e.target.value) })}
              className="sim-slider w-full cursor-pointer"
            />
          </div>

          {customCamera.motion === 'orbit' && (
            <div className="space-y-1">
              <div className="flex items-center justify-between gap-2">
                <label
                  htmlFor="custom-cam-orbit-speed"
                  className="text-xs font-semibold text-slate-100"
                >
                  Orbit Speed
                </label>
                <span className="text-xs font-telemetry font-bold text-[#FACC15]">
                  {customCamera.orbitSpeed.toFixed(2)} rad/s
                </span>
              </div>
              <input
                id="custom-cam-orbit-speed"
                type="range"
                min={-2.0}
                max={2.0}
                step={0.05}
                value={customCamera.orbitSpeed}
                onChange={(e) => patchRig({ orbitSpeed: Number(e.target.value) })}
                className="sim-slider w-full cursor-pointer"
              />
            </div>
          )}
        </div>
      </div>

      {/* Capture & Framing */}
      {hasCaptureControls && (
        <section
          data-testid="capture-and-framing-card"
          className="rounded-xl bg-slate-900/75 border border-slate-700/80 p-3 space-y-2.5"
        >
          <div className="text-[11px] font-display font-bold uppercase tracking-wider text-white">
            Capture &amp; Framing
          </div>
          <RecorderBar
            embedded
            framing={viewportFraming}
            cleanRecordingMode={cleanRecordingMode}
            recorderSupported={recorderSupported}
            recorderStatus={recorderStatus}
            recordedSeconds={recordedSeconds}
            onChangeFraming={onChangeFraming ?? (() => {})}
            onToggleCleanMode={onToggleCleanMode ?? (() => {})}
            onStartRecord={onStartRecord ?? (() => {})}
            onStopRecord={onStopRecord ?? (() => {})}
          />
        </section>
      )}
    </div>
  );
}
