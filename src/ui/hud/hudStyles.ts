import { Car, Gauge, Moon, Sun, Sunset, Tv } from 'lucide-react';
import type { CameraMode, DriveMode, LightingMode, SirenMode, ViewportFraming } from '../../types';

export const CAMERA_MODES: Array<{ id: CameraMode; shortLabel: string }> = [
  { id: 'auto', shortLabel: 'Auto' },
  { id: 'tv', shortLabel: 'TV 3/4' },
  { id: 'chase', shortLabel: 'Chase' },
  { id: 'front', shortLabel: 'Front' },
  { id: 'flyby', shortLabel: 'Flyby' },
  { id: 'hood', shortLabel: 'Hood' },
  { id: 'custom', shortLabel: 'Custom' },
];

export const SIREN_LABELS: Record<SirenMode, string> = {
  off: 'Off',
  smart: 'Smart',
  continuous: 'On',
};

export const LIGHTING_META: Record<LightingMode, { label: string; icon: typeof Sun; toneClass: string }> = {
  day: { label: 'Day', icon: Sun, toneClass: 'text-amber-300' },
  sunset: { label: 'Sunset', icon: Sunset, toneClass: 'text-orange-300' },
  night: { label: 'Night', icon: Moon, toneClass: 'text-sky-300' },
};

export const DRIVE_META: Record<DriveMode, { label: string; icon: typeof Tv; toneClass: string }> = {
  auto: { label: 'Auto', icon: Tv, toneClass: 'text-emerald-300' },
  simple: { label: 'Simple', icon: Car, toneClass: 'text-[#FF8547]' },
  expert: { label: 'Expert', icon: Gauge, toneClass: 'text-amber-300' },
};

export const FRAMING_OPTIONS: Array<{ id: ViewportFraming; label: string }> = [
  { id: 'fill', label: 'Fill' },
  { id: '16:9', label: '16:9' },
  { id: '9:16', label: '9:16' },
];

export const toolBtnBase =
  'min-w-[34px] min-h-[34px] sm:min-w-[38px] sm:min-h-[38px] md:min-w-[40px] md:min-h-[40px] rounded-xl border border-white/15 text-white bg-slate-900/85 backdrop-blur-md hover:bg-slate-800/95 active:scale-95 flex items-center justify-center cursor-pointer shadow-xl transition-all';

export const pillBtnBase =
  'h-9 px-2.5 rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-all active:scale-95';

export function formatDuration(totalSec: number): string {
  const clamped = Math.max(0, Math.floor(totalSec));
  const mins = Math.floor(clamped / 60);
  const secs = clamped % 60;
  return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}
