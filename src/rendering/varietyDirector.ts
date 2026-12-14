import { cloneShowPreset } from '../storage';
import type { FleetPresetId, LightingMode, ShowPreset } from '../types';

const FALLBACK_TRACK_STYLES: readonly string[] = [
  'anything',
  'show-jumping',
  'jumps-slopes',
  'stunt-park',
  'base-jump',
];

const FALLBACK_FLEETS: readonly FleetPresetId[] = [
  'rainbow',
  'police-chase',
  'fire-rescue',
  'emergency-mix',
  'muscle-monster',
];

export function pickNextVarietyShow(
  current: ShowPreset,
  pool: readonly ShowPreset[],
  roundIndex: number,
  rng: () => number = Math.random,
): ShowPreset {
  const candidates = pool.filter((p) => p.id !== current.id);

  if (candidates.length >= 1) {
    const clampedRoll = Math.max(0, Math.min(0.999999, rng()));
    const chosen = candidates[Math.floor(clampedRoll * candidates.length)];
    const cloned = cloneShowPreset(chosen);
    return {
      ...cloned,
      autoVariety: true,
      sirenMode: current.sirenMode === 'off' ? 'off' : cloned.sirenMode,
      emergencyLightsEnabled: current.emergencyLightsEnabled,
    };
  }

  const base = cloneShowPreset(current);
  const styleIdx = Math.abs(Math.floor(roundIndex)) % FALLBACK_TRACK_STYLES.length;
  const fleetIdx = Math.abs(Math.floor(roundIndex)) % FALLBACK_FLEETS.length;
  const lightingMode: LightingMode = roundIndex % 3 === 0 ? 'sunset' : 'day';

  return {
    ...base,
    trackStyleId: FALLBACK_TRACK_STYLES[styleIdx],
    fleetId: FALLBACK_FLEETS[fleetIdx],
    lightingMode,
    autoVariety: true,
    physics: {
      ...base.physics,
      lightingMode,
    },
  };
}
