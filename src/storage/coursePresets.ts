import type { TrackStyleId } from '../types';
import { SCENE_CATALOG } from './sceneCatalog';

export type TrackStyle = TrackStyleId;

export interface CoursePresetMeta {
  id: TrackStyle;
  name: string;
  subtitle: string;
  badge: string;
  traits: string[];
}

export const COURSE_PRESETS: CoursePresetMeta[] = [
  ...SCENE_CATALOG.trackStyles.map((s) => ({
    id: s.id as TrackStyle,
    name: s.name,
    subtitle: s.subtitle,
    badge: s.badge,
    traits: [...s.traits],
  })),
  {
    id: 'custom',
    name: 'Custom Mix',
    subtitle: 'Dial sliders for slopes, straights, hills, jumps, loops, curves & launch ramp',
    badge: 'Sliders',
    traits: [],
  },
];

export function clampTrackLanes(lanes?: number): number {
  const n = typeof lanes === 'number' && Number.isFinite(lanes) ? Math.round(lanes) : 7;
  return Math.max(1, Math.min(10, n));
}

export function createFreshSeed(): number {
  return Math.floor(100000 + Math.random() * 899999);
}
