import { resolveScene, updateSceneToyBox } from '../../storage';
import type { CameraMode, DriveMode, Scene } from '../../types';
import { DriveModePicker } from '../controls/DriveModePicker';

const CAMERA_MODE_OPTIONS: ReadonlyArray<{
  id: CameraMode;
  label: string;
  keyHint: string;
  hint: string;
}> = [
  { id: 'auto', label: 'Auto', keyHint: '1', hint: 'Cycles dramatic angles automatically' },
  { id: 'tv', label: 'TV 3/4', keyHint: '2', hint: 'Classic broadcast framing' },
  { id: 'chase', label: 'Chase', keyHint: '3', hint: 'Right behind the lead pack' },
  { id: 'front', label: 'Front', keyHint: '4', hint: 'Looking back at oncoming cars' },
  { id: 'flyby', label: 'Flyby', keyHint: '5', hint: 'Trackside speed pass' },
  { id: 'hood', label: 'Hood', keyHint: '6', hint: 'First-person bumper ride' },
  { id: 'custom', label: 'Custom', keyHint: '7', hint: 'Drag canvas to orbit & scroll to zoom' },
];

interface CameraDriveSectionProps {
  activeScene: Scene;
  driveMode: DriveMode;
  onChangeScene: (updater: (prev: Scene) => Scene) => void;
  onSelectDriveMode: (mode: DriveMode) => void;
}

export function CameraDriveSection({
  activeScene,
  driveMode,
  onChangeScene,
  onSelectDriveMode,
}: CameraDriveSectionProps) {
  const resolved = resolveScene(activeScene);
  const activeCamInfo =
    CAMERA_MODE_OPTIONS.find((item) => item.id === resolved.cameraMode) ?? CAMERA_MODE_OPTIONS[0];

  return (
    <div className="space-y-4">
      <section className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Drive Mode
        </div>
        <DriveModePicker driveMode={driveMode} onSelectDriveMode={onSelectDriveMode} />
      </section>

      <section className="space-y-2 pt-3 border-t border-white/10">
        <div className="flex items-center justify-between gap-2">
          <span className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Camera Angle
          </span>
          <span className="text-[10px] text-slate-400">Keys 1–7</span>
        </div>

        <div className="grid grid-cols-2 gap-1.5" role="group" aria-label="Camera Angle">
          {CAMERA_MODE_OPTIONS.map((cam) => {
            const active = resolved.cameraMode === cam.id;
            return (
              <button
                key={cam.id}
                type="button"
                data-testid={`studio-cam-${cam.id}`}
                aria-pressed={active}
                onClick={() =>
                  onChangeScene((prev) => updateSceneToyBox(prev, { cameraMode: cam.id }))
                }
                className={`min-h-[42px] px-3 rounded-xl border text-xs font-display font-bold cursor-pointer flex items-center justify-between gap-1.5 transition-colors ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white shadow'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                <span>{cam.label}</span>
                <span
                  aria-hidden="true"
                  className={`text-[10px] font-telemetry ${
                    active ? 'text-white/80' : 'text-slate-400'
                  }`}
                >
                  {cam.keyHint}
                </span>
              </button>
            );
          })}
        </div>

        <p className="text-[11px] text-slate-400 leading-snug">{activeCamInfo.hint}</p>
      </section>
    </div>
  );
}
