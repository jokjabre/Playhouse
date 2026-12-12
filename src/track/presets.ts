import type { CustomTrackConfig } from "../types";

export const NAME_ADJECTIVES = [
  'Skyline',
  'Sunbeam',
  'Cloudburst',
  'Horizon',
  'Zephyr',
  'Golden',
  'Bluebird',
  'Cascade',
  'Alpine',
  'Breezy',
  'Starlight',
  'Canyon',
];

export const NAME_NOUNS = [
  'Coaster',
  'Gravity Run',
  'Downhill',
  'Sky Chute',
  'Express',
  'Ridge Dive',
  'Plunge',
  'Speedway',
  'Flow Park',
  'Splashway',
];

export type TrackStyle =
  | 'anything'
  | 'show-jumping'
  | 'jumps-slopes'
  | 'grand-flow'
  | 'stunt-park'
  | 'base-jump'
  | 'custom'
  | 'endless-no-finish';

export const BASE_JUMP_ADJECTIVES = [
  'Splash Cliff',
  'Turbo Wave',
  'Sky Dive',
  'Big Plunge',
  'Ocean Rocket',
  'Sunburst',
  'Mega Chute',
  'Cannonball',
];

export const FALLBACK_CUSTOM_TRACK: CustomTrackConfig = {
  slopes: 6,
  straights: 5,
  hills: 4,
  jumps: 6,
  loops: 3,
  turns: 5,
  helixes: 2,
  boosters: 4,
  lengthMeters: 340,
  oceanJump: 4,
};

export type FeatureKind =
  | 'steep-plunge'
  | 'long-straight'
  | 'camelback-hills'
  | 'show-jump-series'
  | 'jump-combo'
  | 'sweeping-turn'
  | 's-chicane'
  | 'descending-helix'
  | 'loop-combo'
  | 'booster-straight';


export interface CoursePresetMeta {
  id: TrackStyle;
  name: string;
  subtitle: string;
  badge: string;
}

export function pickWeighted<T>(items: Array<{ item: T; weight: number }>, rng: () => number): T {
  const total = items.reduce((sum, x) => sum + Math.max(0, x.weight), 0);
  if (total <= 0) return items[0].item;
  let roll = rng() * total;
  for (const entry of items) {
    roll -= Math.max(0, entry.weight);
    if (roll <= 0) return entry.item;
  }
  return items[items.length - 1].item;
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
