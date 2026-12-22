import { resolveScene } from '../../storage';
import type { Scene } from '../../types';
import { FinalePicker } from '../controls/FinalePicker';
import { RaceTypePicker } from '../controls/RaceTypePicker';
import {
  applyEventSelection,
  applyEventTunableChange,
  applyFinaleSelection,
} from '../controls/scenePickerHelpers';

interface EventFinaleSectionProps {
  activeScene: Scene;
  onChangeScene: (updater: (prev: Scene) => Scene) => void;
}

export function EventFinaleSection({ activeScene, onChangeScene }: EventFinaleSectionProps) {
  const resolved = resolveScene(activeScene);

  return (
    <div className="space-y-4">
      <section className="space-y-2">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Event Mode
        </div>
        <RaceTypePicker
          selectedEventId={resolved.event.id}
          ruleConfig={resolved.event.ruleConfig}
          onSelectEvent={(eventId) => onChangeScene((prev) => applyEventSelection(prev, eventId))}
          onChangeTunable={(key, value) =>
            onChangeScene((prev) => applyEventTunableChange(prev, key, value))
          }
        />
      </section>

      <section className="space-y-2 pt-3 border-t border-white/10">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Finale Ending
        </div>
        <FinalePicker
          selectedStageId={resolved.stage.id}
          selectedEventId={resolved.event.id}
          selectedFinaleId={resolved.finale.id}
          onSelectFinale={(finaleId) =>
            onChangeScene((prev) => applyFinaleSelection(prev, finaleId))
          }
        />
      </section>
    </div>
  );
}
