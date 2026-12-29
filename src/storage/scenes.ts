import builtinScenesContract from '@contracts/builtin-scenes.json';
import type { CustomCameraRig, Scene, ToyBoxSpec } from '../types';
import { SCENE_CATALOG } from './sceneCatalog';

export const DEFAULT_CUSTOM_CAMERA_RIG: Readonly<CustomCameraRig> =
  SCENE_CATALOG.defaults.customCamera;

function cloneRecord(record?: Record<string, unknown>): Record<string, unknown> {
  if (!record || typeof record !== 'object' || Array.isArray(record)) return {};
  return JSON.parse(JSON.stringify(record)) as Record<string, unknown>;
}

function cloneFleetSlot(slot: NonNullable<ToyBoxSpec['customFleetSlots']>[number]) {
  return {
    ...slot,
    ...(Array.isArray(slot.randomFields) ? { randomFields: [...slot.randomFields] } : {}),
  };
}

function cloneToyBoxRef(toyBox: Scene['toyBox']): Scene['toyBox'] {
  if (typeof toyBox === 'string') return toyBox;
  const copy: ToyBoxSpec = { ...toyBox };
  if (Array.isArray(toyBox.customFleetSlots)) {
    copy.customFleetSlots = toyBox.customFleetSlots.map(cloneFleetSlot);
  }
  return copy;
}

export function cloneScene(scene: Scene): Scene {
  return {
    ...(scene.schemaVersion !== undefined ? { schemaVersion: scene.schemaVersion } : {}),
    id: scene.id,
    name: scene.name,
    ...(scene.description !== undefined ? { description: scene.description } : {}),
    ...(scene.builtIn !== undefined ? { builtIn: scene.builtIn } : {}),
    ...(scene.createdAt !== undefined ? { createdAt: scene.createdAt } : {}),
    stage: { ...scene.stage },
    track: {
      ...scene.track,
      ...(scene.track?.trackConfig ? { trackConfig: cloneRecord(scene.track.trackConfig) } : {}),
    },
    event: {
      id: scene.event.id,
      ...(scene.event.ruleConfig ? { ruleConfig: cloneRecord(scene.event.ruleConfig) } : {}),
    },
    finale: {
      id: scene.finale.id,
      ...(scene.finale.finaleConfig
        ? { finaleConfig: cloneRecord(scene.finale.finaleConfig) }
        : {}),
    },
    toyBox: cloneToyBoxRef(scene.toyBox),
    ...(scene.overrides
      ? {
          overrides: {
            ...(scene.overrides.physics ? { physics: { ...scene.overrides.physics } } : {}),
            ...(scene.overrides.visuals ? { visuals: { ...scene.overrides.visuals } } : {}),
            ...(scene.overrides.track ? { track: { ...scene.overrides.track } } : {}),
            ...(scene.overrides.carWidthMeters !== undefined
              ? { carWidthMeters: scene.overrides.carWidthMeters }
              : {}),
            ...(scene.overrides.customCamera
              ? { customCamera: { ...scene.overrides.customCamera } }
              : {}),
            ...(Array.isArray(scene.overrides.customFleetSlots)
              ? {
                  customFleetSlots: scene.overrides.customFleetSlots.map(cloneFleetSlot),
                }
              : {}),
            ...(scene.overrides.lockedSeed !== undefined
              ? { lockedSeed: scene.overrides.lockedSeed }
              : {}),
            ...(scene.overrides.autoVariety !== undefined
              ? { autoVariety: scene.overrides.autoVariety }
              : {}),
          },
        }
      : {}),
    ...(scene.lockedSeed !== undefined ? { lockedSeed: scene.lockedSeed } : {}),
    ...(scene.autoVariety !== undefined ? { autoVariety: scene.autoVariety } : {}),
    ...(Array.isArray(scene.tags) ? { tags: [...scene.tags] } : {}),
    ...(scene.thumbnailHint ? { thumbnailHint: { ...scene.thumbnailHint } } : {}),
    ...(scene.locks && typeof scene.locks === 'object' ? { locks: { ...scene.locks } } : {}),
  };
}

interface BuiltinScenesContract {
  schemaVersion: number;
  factoryScene: Scene;
  builtinScenes: Scene[];
}

const contract = builtinScenesContract as unknown as BuiltinScenesContract;

export const FACTORY_SCENE: Readonly<Scene> = Object.freeze(cloneScene(contract.factoryScene));

export const BUILTIN_SCENES: readonly Scene[] = Object.freeze(
  contract.builtinScenes.map((scene) => Object.freeze(cloneScene(scene))),
);

export function getFactoryScene(): Scene {
  return cloneScene(FACTORY_SCENE);
}
