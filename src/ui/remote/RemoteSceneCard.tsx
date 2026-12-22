import type { Scene } from '../../types';
import { SceneVisualCard } from '../scenes/SceneVisualCard';

export interface RemoteSceneCardProps {
  scene: Scene;
  active: boolean;
  onSelect: (scene: Scene) => void;
}

export function RemoteSceneCard({ scene, active, onSelect }: RemoteSceneCardProps) {
  return (
    <SceneVisualCard
      scene={scene}
      active={active}
      activeLabel="On TV"
      size="compact"
      testId={`remote-scene-card-${scene.id}`}
      onSelect={onSelect}
    />
  );
}
