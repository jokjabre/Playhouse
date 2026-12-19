import builtinPresetsContract from '../../contracts/builtin-presets.json';
import type { CustomCameraRig, LightingMode, ShowPreset } from '../types';
import { BUILTIN_SECTION_PRESETS } from './physicsPresets';

export const DEFAULT_CUSTOM_CAMERA_RIG: CustomCameraRig = {
  anchor: 'pack',
  motion: 'follow',
  side: 8.5,
  height: 7.5,
  back: 6.5,
  fov: 46,
  orbitSpeed: 0.45,
  lookAhead: 3.0,
};

function freezePreset(preset: ShowPreset): Readonly<ShowPreset> {
  Object.freeze(preset.customTrack);
  Object.freeze(preset.customCamera);
  Object.freeze(preset.physics);
  Object.freeze(preset.customFleetSlots);
  if (preset.tags) Object.freeze(preset.tags);
  if (preset.thumbnailHint) Object.freeze(preset.thumbnailHint);
  return Object.freeze(preset);
}

export function cloneShowPreset(preset: ShowPreset): ShowPreset {
  return {
    ...preset,
    customTrack: { ...preset.customTrack },
    customCamera: { ...preset.customCamera },
    customFleetSlots: preset.customFleetSlots.map((slot) => ({ ...slot })),
    physics: { ...preset.physics },
    ...(preset.tags ? { tags: [...preset.tags] } : {}),
    ...(preset.thumbnailHint ? { thumbnailHint: { ...preset.thumbnailHint } } : {}),
  };
}

interface BuiltinPresetsContractFile {
  schemaVersion: number;
  factoryPreset: ShowPreset;
  builtinPresets: ShowPreset[];
}

const contractData = builtinPresetsContract as unknown as BuiltinPresetsContractFile;

export const FACTORY_SHOW_PRESET: Readonly<ShowPreset> = freezePreset(
  cloneShowPreset(contractData.factoryPreset),
);

export const BUILTIN_SHOW_PRESETS: readonly ShowPreset[] = Object.freeze(
  contractData.builtinPresets.map((preset) => freezePreset(cloneShowPreset(preset))),
);

export function getFactoryShowPreset(): ShowPreset {
  return cloneShowPreset(FACTORY_SHOW_PRESET);
}

export function applyLightingModeTheme(prev: ShowPreset, mode: LightingMode): ShowPreset {
  const presetId =
    mode === 'sunset'
      ? 'sec-visuals-sunset-glow'
      : mode === 'night'
        ? 'sec-visuals-night-lights'
        : 'sec-visuals-reference';
  const themeValues = BUILTIN_SECTION_PRESETS.visuals.find((p) => p.id === presetId)?.values;
  return {
    ...prev,
    lightingMode: mode,
    physics: {
      ...prev.physics,
      ...(themeValues ?? {}),
      lightingMode: mode,
    },
  };
}

export const applyLightingTheme = applyLightingModeTheme;
