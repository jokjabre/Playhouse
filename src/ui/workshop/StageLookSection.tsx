import { resolveScene } from '../../storage';
import type { Scene } from '../../types';
import { LocationPicker } from '../controls/LocationPicker';
import {
  applyLookThemeSelection,
  applyPhysicsOverride,
  applyStageSelection,
  applyTimeOfDaySelection,
} from '../controls/scenePickerHelpers';
import { TimeOfDayPicker } from '../controls/TimeOfDayPicker';
import { VisualThemePicker } from '../controls/VisualThemePicker';

interface StageLookSectionProps {
  activeScene: Scene;
  onChangeScene: (updater: (prev: Scene) => Scene) => void;
}

export function StageLookSection({ activeScene, onChangeScene }: StageLookSectionProps) {
  const resolved = resolveScene(activeScene);

  return (
    <div className="space-y-4">
      <section className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Stage Backdrop
        </div>
        <LocationPicker
          selectedStageId={resolved.stage.id}
          selectedEventId={resolved.event.id}
          onSelectStage={(stageId) => onChangeScene((prev) => applyStageSelection(prev, stageId))}
        />
      </section>

      <section className="space-y-2 pt-3 border-t border-white/10">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Time of Day
        </div>
        <TimeOfDayPicker
          lightingMode={resolved.lightingMode}
          onSelectLighting={(mode) => onChangeScene((prev) => applyTimeOfDaySelection(prev, mode))}
        />
      </section>

      <section className="pt-3 border-t border-white/10">
        <VisualThemePicker
          selectedLookThemeId={resolved.lookThemeId}
          trackColorHex={resolved.physics.visualTrackColor}
          onSelectLookTheme={(lookThemeId) =>
            onChangeScene((prev) => applyLookThemeSelection(prev, lookThemeId))
          }
          onChangeTrackColor={(hex) =>
            onChangeScene((prev) => applyPhysicsOverride(prev, { visualTrackColor: hex }))
          }
        />
      </section>
    </div>
  );
}
