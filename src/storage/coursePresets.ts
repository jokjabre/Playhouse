export type TrackStyle =
  | 'anything'
  | 'show-jumping'
  | 'jumps-slopes'
  | 'grand-flow'
  | 'stunt-park'
  | 'base-jump'
  | 'custom'
  | 'endless-no-finish';

export interface CoursePresetMeta {
  id: TrackStyle;
  name: string;
  subtitle: string;
  badge: string;
}

export const COURSE_PRESETS: CoursePresetMeta[] = [
  {
    id: 'anything',
    name: 'Anything Goes',
    subtitle: 'Pure unscripted seed — loops, jumps, slopes, straights & helixes in any order',
    badge: 'Pure Seed',
  },
  {
    id: 'show-jumping',
    name: 'Show-Jumping',
    subtitle: 'Engineered ski-jump downslopes & flowing hills for silky wheel-first landings',
    badge: 'Slope Jumps',
  },
  {
    id: 'jumps-slopes',
    name: 'Jumps & Hills',
    subtitle: 'Big sky jumps, rolling camelback slopes, long chutes & surprise combos',
    badge: 'Air & Flow',
  },
  {
    id: 'grand-flow',
    name: 'Alpine Flow',
    subtitle: 'Long sweeping downhill straights, banked S-curves & grand spirals',
    badge: 'Scenic',
  },
  {
    id: 'stunt-park',
    name: 'Stunt & Loops',
    subtitle: 'Higher chance of multi-loop streaks, boosters & dramatic sky jumps',
    badge: 'Stunts',
  },
  {
    id: 'base-jump',
    name: 'Base Jump',
    subtitle: 'Fast straight downhill plunge with occasional loop & soaring ocean splash',
    badge: 'Ocean Plunge',
  },
  {
    id: 'custom',
    name: 'Custom Mix',
    subtitle: 'Dial sliders for slopes, straights, hills, jumps, loops, curves & launch ramp',
    badge: 'Sliders',
  },
  {
    id: 'endless-no-finish',
    name: 'Endless Track',
    subtitle: 'Infinite sky coaster generated on the fly with no water and no finish line',
    badge: 'No Finish',
  },
];

export function clampTrackLanes(lanes?: number): number {
  const n = typeof lanes === 'number' && Number.isFinite(lanes) ? Math.round(lanes) : 7;
  return Math.max(1, Math.min(10, n));
}

export function createFreshSeed(): number {
  return Math.floor(100000 + Math.random() * 899999);
}
