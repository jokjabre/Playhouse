import { Moon, Star, Sun, Sunset, Trash2 } from 'lucide-react';
import { FLEET_PRESETS } from '../../entities';
import type { LightingMode, ShowPreset } from '../../types';

interface ShowPresetListProps {
  presets: ShowPreset[];
  activePresetId: string;
  favoriteIds: string[];
  onSelectPreset: (preset: ShowPreset) => void;
  onToggleFavorite: (id: string) => void;
  onDeletePreset?: (id: string) => void;
}

const LIGHTING_LABEL: Record<LightingMode, string> = {
  day: 'Day',
  sunset: 'Sunset',
  night: 'Night',
};

function LightingIcon({ mode }: { mode: LightingMode }) {
  if (mode === 'sunset') return <Sunset className="w-3 h-3 text-amber-300" />;
  if (mode === 'night') return <Moon className="w-3 h-3 text-indigo-300" />;
  return <Sun className="w-3 h-3 text-yellow-300" />;
}

function getFleetShortName(fleetId: ShowPreset['fleetId']): string {
  if (fleetId === 'custom') return 'Custom Pack';
  return FLEET_PRESETS.find((f) => f.id === fleetId)?.name ?? 'Rainbow';
}

export function ShowPresetList({
  presets,
  activePresetId,
  favoriteIds,
  onSelectPreset,
  onToggleFavorite,
  onDeletePreset,
}: ShowPresetListProps) {
  const favoriteSet = new Set(favoriteIds);
  const ordered = [...presets].sort((a, b) => {
    const aFav = favoriteSet.has(a.id) ? 1 : 0;
    const bFav = favoriteSet.has(b.id) ? 1 : 0;
    return bFav - aFav;
  });

  return (
    <div className="space-y-1.5" data-show-preset-list="true">
      {ordered.map((preset) => {
        const isActive = preset.id === activePresetId;
        const isFavorite = favoriteSet.has(preset.id);
        const fleetName = getFleetShortName(preset.fleetId);
        const startLabel = preset.startMode === 'show' ? 'One-by-One' : 'Pack Race';

        return (
          <div
            key={preset.id}
            className={`min-h-[48px] rounded-xl border transition-all flex items-center gap-1.5 px-2.5 py-1.5 ${
              isActive
                ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white shadow-md'
                : 'bg-slate-800/75 border-slate-700/90 text-slate-200 hover:bg-slate-800 hover:border-slate-500'
            }`}
          >
            <button
              type="button"
              onClick={() => onSelectPreset(preset)}
              aria-pressed={isActive}
              className="flex-1 min-w-0 min-h-[40px] text-left cursor-pointer flex flex-col justify-center gap-0.5 py-0.5"
            >
              <div className="flex items-center gap-1.5 min-w-0">
                <span className="font-display font-bold text-xs sm:text-sm truncate">
                  {preset.name}
                </span>
                {!preset.builtIn && (
                  <span className="px-1.5 py-0.5 rounded bg-sky-500/20 border border-sky-400/35 text-[9px] font-bold uppercase tracking-wider text-sky-200 shrink-0">
                    Saved
                  </span>
                )}
              </div>
              <div className="flex items-center flex-wrap gap-x-2 gap-y-0.5 text-[10px] text-slate-400">
                <span className="truncate">{fleetName}</span>
                <span>·</span>
                <span className="inline-flex items-center gap-1">
                  <LightingIcon mode={preset.lightingMode} />
                  <span>{LIGHTING_LABEL[preset.lightingMode]}</span>
                </span>
                <span>·</span>
                <span>{startLabel}</span>
              </div>
            </button>

            <button
              type="button"
              aria-label={isFavorite ? `Remove ${preset.name} from favorites` : `Favorite ${preset.name}`}
              title={isFavorite ? 'Remove favorite' : 'Favorite'}
              onClick={() => onToggleFavorite(preset.id)}
              className={`min-w-[40px] min-h-[40px] rounded-lg flex items-center justify-center cursor-pointer transition-colors shrink-0 ${
                isFavorite
                  ? 'text-[#FACC15] hover:bg-slate-700/80'
                  : 'text-slate-500 hover:text-slate-200 hover:bg-slate-700/80'
              }`}
            >
              <Star className={`w-4 h-4 ${isFavorite ? 'fill-current' : ''}`} />
            </button>

            {!preset.builtIn && onDeletePreset && (
              <button
                type="button"
                aria-label={`Delete preset ${preset.name}`}
                title="Delete preset"
                onClick={() => onDeletePreset(preset.id)}
                className="min-w-[40px] min-h-[40px] rounded-lg flex items-center justify-center text-slate-400 hover:text-red-300 hover:bg-red-950/50 cursor-pointer transition-colors shrink-0"
              >
                <Trash2 className="w-4 h-4" />
              </button>
            )}
          </div>
        );
      })}
    </div>
  );
}
