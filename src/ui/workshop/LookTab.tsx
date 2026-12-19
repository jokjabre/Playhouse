import type { ShowPreset } from '../../types';
import { VisualsControl } from '../controls/VisualsControl';

interface LookTabProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
}

export function LookTab({ activeShow, onChangeShow }: LookTabProps) {
  return (
    <div className="space-y-4">
      <VisualsControl
        values={activeShow.physics}
        onChange={(patch) =>
          onChangeShow((prev) => {
            const nextPhysics = { ...prev.physics, ...patch };
            return {
              ...prev,
              lightingMode: nextPhysics.lightingMode,
              physics: nextPhysics,
            };
          })
        }
      />
    </div>
  );
}
