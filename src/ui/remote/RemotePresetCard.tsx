import { Moon, Radio, Sun, Sunset } from 'lucide-react';
import { FLEET_PRESETS } from '../../entities/fleetPresets';
import { COURSE_PRESETS } from '../../storage/coursePresets';
import type { LightingMode, ShowPreset } from '../../types';

export interface RemotePresetCardProps {
  preset: ShowPreset;
  active: boolean;
  onSelect: (preset: ShowPreset) => void;
}

const LIGHTING_THEMES: Record<
  LightingMode,
  {
    gradient: string;
    accent: string;
    label: string;
  }
> = {
  day: {
    gradient: 'from-sky-500/25 via-cyan-500/10 to-slate-900/95',
    accent: '#38BDF8',
    label: 'Day',
  },
  sunset: {
    gradient: 'from-orange-500/30 via-amber-500/15 to-slate-900/95',
    accent: '#FB923C',
    label: 'Sunset',
  },
  night: {
    gradient: 'from-indigo-500/30 via-blue-950/40 to-slate-950/95',
    accent: '#818CF8',
    label: 'Night',
  },
};

function getTrackStyleLabel(trackStyleId: string): string {
  const match = COURSE_PRESETS.find((course) => course.id === trackStyleId);
  if (match) return match.name;
  return trackStyleId
    .split('-')
    .map((part) => (part ? part[0].toUpperCase() + part.slice(1) : ''))
    .join(' ');
}

function getFleetSwatches(preset: ShowPreset): string[] {
  if (preset.fleetId === 'custom' && preset.customFleetSlots.length > 0) {
    return preset.customFleetSlots.slice(0, 5).map((slot) => slot.paintHex);
  }
  const fleet = FLEET_PRESETS.find((item) => item.id === preset.fleetId);
  if (!fleet) return ['#EF4444', '#FACC15', '#3B82F6', '#22C55E'];
  const uniqueColors: string[] = [];
  for (const car of fleet.cars) {
    if (!uniqueColors.includes(car.paintHex)) {
      uniqueColors.push(car.paintHex);
    }
    if (uniqueColors.length >= 5) break;
  }
  return uniqueColors;
}

export function RemotePresetCard({ preset, active, onSelect }: RemotePresetCardProps) {
  const theme = LIGHTING_THEMES[preset.lightingMode] ?? LIGHTING_THEMES.day;
  const accentColor = preset.thumbnailHint?.accentHex ?? theme.accent;
  const trackLabel = getTrackStyleLabel(preset.trackStyleId);
  const swatches = getFleetSwatches(preset);

  return (
    <button
      type="button"
      data-testid={`remote-preset-card-${preset.id}`}
      aria-pressed={active}
      onClick={() => onSelect(preset)}
      className={`group relative w-full min-h-[118px] rounded-2xl border p-3.5 text-left flex flex-col justify-between gap-3 bg-gradient-to-br transition-all active:scale-[0.98] cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-sky-400 ${
        theme.gradient
      } ${
        active
          ? 'border-[#FF5A0A] ring-2 ring-[#FF5A0A]/80 shadow-lg shadow-[#FF5A0A]/20'
          : 'border-slate-700/90 hover:border-slate-500'
      }`}
    >
      {/* Top accent strip */}
      <div className="flex items-start justify-between gap-2 w-full">
        <div className="min-w-0 flex-1 space-y-1">
          <div className="flex items-center gap-1.5 text-[11px] font-medium text-slate-300">
            {preset.lightingMode === 'day' && (
              <Sun className="w-3.5 h-3.5 shrink-0" style={{ color: accentColor }} aria-hidden="true" />
            )}
            {preset.lightingMode === 'sunset' && (
              <Sunset className="w-3.5 h-3.5 shrink-0" style={{ color: accentColor }} aria-hidden="true" />
            )}
            {preset.lightingMode === 'night' && (
              <Moon className="w-3.5 h-3.5 shrink-0" style={{ color: accentColor }} aria-hidden="true" />
            )}
            <span>{theme.label}</span>
            <span aria-hidden="true">·</span>
            <span className="truncate">{trackLabel}</span>
          </div>

          <h3 className="font-display font-bold text-sm leading-snug text-white line-clamp-2">
            {preset.name}
          </h3>
        </div>

        {active && (
          <span className="inline-flex items-center gap-1 text-[11px] font-display font-bold text-[#FF8547] shrink-0">
            <Radio className="w-3.5 h-3.5" aria-hidden="true" />
            <span>On TV</span>
          </span>
        )}
      </div>

      {/* Bottom row: fleet color swatches + car count / mode */}
      <div className="flex items-center justify-between gap-2 pt-2 border-t border-white/10 w-full">
        <div className="flex items-center -space-x-1" aria-hidden="true">
          {swatches.map((hex, index) => (
            <span
              key={`${preset.id}-swatch-${index}`}
              className="w-4 h-4 rounded-full border border-white/40 shadow-sm"
              style={{ backgroundColor: hex }}
            />
          ))}
        </div>

        <div className="flex items-center gap-1.5 text-[11px] font-telemetry tabular-nums text-slate-300 shrink-0">
          <span>{preset.carCount} cars</span>
          {preset.startMode === 'show' && (
            <>
              <span aria-hidden="true">·</span>
              <span className="font-sans text-slate-200">Solo</span>
            </>
          )}
        </div>
      </div>
    </button>
  );
}
