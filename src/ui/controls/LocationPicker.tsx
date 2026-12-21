import { getLocationMeta, SCENE_CATALOG } from '../../storage';
import type { ShowPreset } from '../../types';
import { applyLocationSelection, resolveCurrentLocationId } from './scenePickerHelpers';

interface LocationPickerProps {
  activeShow: ShowPreset;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  showHeader?: boolean;
}

export function LocationPicker({
  activeShow,
  onChangeShow,
  showHeader = true,
}: LocationPickerProps) {
  const currentLocationId = resolveCurrentLocationId(activeShow);
  const locationMeta = getLocationMeta(currentLocationId);

  const selectLocation = (locationId: string) => {
    onChangeShow((prev) => applyLocationSelection(prev, locationId));
  };

  return (
    <div className="space-y-1.5">
      {showHeader ? (
        <div className="flex items-baseline justify-between gap-2 text-[11px]">
          <span className="font-semibold text-slate-300">Location</span>
          {locationMeta && (
            <span className="text-[10px] text-slate-400 capitalize">
              {locationMeta.category} world
            </span>
          )}
        </div>
      ) : (
        locationMeta && (
          <div className="text-[10px] text-slate-400 capitalize">
            {locationMeta.category} world
          </div>
        )
      )}

      <div className="grid grid-cols-2 gap-1.5">
        {SCENE_CATALOG.stages.map((loc) => {
          const active = currentLocationId === loc.id;
          return (
            <button
              key={loc.id}
              type="button"
              data-testid={`studio-location-${loc.id}`}
              aria-pressed={active}
              onClick={() => selectLocation(loc.id)}
              className={`min-h-[40px] rounded-lg border px-2.5 py-1.5 text-left text-xs font-display font-bold cursor-pointer truncate transition-colors ${
                active
                  ? 'bg-sky-600/30 border-sky-400 text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
              }`}
            >
              {loc.name}
            </button>
          );
        })}
      </div>
    </div>
  );
}
