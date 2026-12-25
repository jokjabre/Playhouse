import {
  Dices,
  Download,
  Globe,
  Plus,
  Sparkles,
  Star,
  Trash2,
  Upload,
  UploadCloud,
  X,
} from 'lucide-react';
import { useMemo, useRef, useState } from 'react';
import { fleetHasEmergencyVehicles } from '../../entities/fleetPresets';
import {
  parseSceneJson,
  resolveScene,
  serializeScene,
} from '../../storage';
import type { SavedCarPack, Scene } from '../../types';
import { CommunityBrowser } from '../community/CommunityBrowser';
import { SceneVisualCard } from './SceneVisualCard';
import { applySurpriseMix } from './surpriseMix';

export interface ScenesOverlayProps {
  activeScene: Scene;
  allScenes: Scene[];
  favoriteIds: string[];
  autoVariety: boolean;
  onSelectScene: (scene: Scene) => void;
  onSaveImportedScene: (scene: Scene) => void;
  onDeleteScene: (id: string) => void;
  onToggleFavorite: (id: string) => void;
  onToggleAutoVariety: (enabled: boolean) => void;
  onOpenWorkshop: () => void;
  onOpenPublishModal: (scene: Scene) => void;
  onSendToTv?: (scene: Scene, label?: string) => void;
  onImportPack?: (saved: SavedCarPack, openInGarage: boolean) => void;
  onClose: () => void;
}

type VibeFilterId =
  | 'all'
  | 'my-scenes'
  | 'favorites'
  | 'police'
  | 'stunts'
  | 'water'
  | 'night'
  | 'chill'
  | 'community';

const VIBE_FILTERS: ReadonlyArray<{ id: VibeFilterId; label: string }> = [
  { id: 'all', label: 'All' },
  { id: 'my-scenes', label: 'My Scenes' },
  { id: 'favorites', label: 'Favorites' },
  { id: 'police', label: 'Police' },
  { id: 'stunts', label: 'Stunts' },
  { id: 'water', label: 'Water' },
  { id: 'night', label: 'Night' },
  { id: 'chill', label: 'Chill' },
  { id: 'community', label: 'Community' },
];

function matchesVibeFilter(
  scene: Scene,
  filter: VibeFilterId,
  favoriteIds: readonly string[],
): boolean {
  if (filter === 'all') return true;
  if (filter === 'my-scenes') return !scene.builtIn;
  if (filter === 'favorites') return favoriteIds.includes(scene.id);

  const resolved = resolveScene(scene);
  const tags = new Set((resolved.tags ?? []).map((t) => t.toLowerCase()));

  if (filter === 'police') {
    return (
      tags.has('police') ||
      tags.has('emergency') ||
      tags.has('rescue') ||
      fleetHasEmergencyVehicles(resolved.fleetId, resolved.customFleetSlots)
    );
  }
  if (filter === 'stunts') {
    return (
      tags.has('stunts') ||
      tags.has('loops') ||
      resolved.trackStyleId === 'stunts' ||
      resolved.trackStyleId === 'hill-jumps'
    );
  }
  if (filter === 'water') {
    return tags.has('water') || tags.has('splash') || resolved.finale.id === 'water-splash';
  }
  if (filter === 'night') {
    return (
      resolved.lightingMode === 'night' ||
      resolved.lightingMode === 'sunset' ||
      tags.has('night') ||
      tags.has('sunset')
    );
  }
  if (filter === 'chill') {
    return (
      tags.has('chill') ||
      tags.has('toddler') ||
      tags.has('calm') ||
      resolved.simSpeed <= 0.8 ||
      resolved.event.id === 'show' ||
      resolved.event.id === 'endless'
    );
  }
  return true;
}

function downloadSceneJson(scene: Scene): void {
  const json = serializeScene(scene);
  const blob = new Blob([json], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  const slug = scene.name
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');
  a.href = url;
  a.download = `${slug || 'playhouse-scene'}.json`;
  a.click();
  URL.revokeObjectURL(url);
}

export function ScenesOverlay({
  activeScene,
  allScenes,
  favoriteIds,
  autoVariety,
  onSelectScene,
  onSaveImportedScene,
  onDeleteScene,
  onToggleFavorite,
  onToggleAutoVariety,
  onOpenWorkshop,
  onOpenPublishModal,
  onSendToTv,
  onImportPack,
  onClose,
}: ScenesOverlayProps) {
  const [activeFilter, setActiveFilter] = useState<VibeFilterId>('all');
  const [importError, setImportError] = useState<string | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const filteredScenes = useMemo(() => {
    if (activeFilter === 'community') return [];
    const list = allScenes.filter((scene) => matchesVibeFilter(scene, activeFilter, favoriteIds));
    // Surface favorites first in "All" while preserving built-in/user order within each group
    if (activeFilter === 'all') {
      return [...list].sort((a, b) => {
        const aFav = favoriteIds.includes(a.id) ? 1 : 0;
        const bFav = favoriteIds.includes(b.id) ? 1 : 0;
        return bFav - aFav;
      });
    }
    return list;
  }, [allScenes, activeFilter, favoriteIds]);

  const handleSurpriseMix = () => {
    const mixed = applySurpriseMix(activeScene);
    onSelectScene({
      ...mixed,
      id: `surprise-${Date.now().toString(36)}`,
      name: 'Surprise Mix',
      builtIn: false,
    });
    onClose();
  };

  const handleImportFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    try {
      const text = await file.text();
      const parsed = parseSceneJson(text);
      if ('error' in parsed) {
        setImportError(parsed.error);
        return;
      }
      setImportError(null);
      const imported: Scene = {
        ...parsed.scene,
        id: `user-scene-${Date.now().toString(36)}`,
        builtIn: false,
        createdAt: Date.now(),
      };
      onSaveImportedScene(imported);
      onSelectScene(imported);
      onClose();
    } catch {
      setImportError('Could not read that scene file.');
    }
  };

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Scenes"
      data-testid="scenes-overlay"
      className="fixed inset-0 z-30 bg-slate-950/92 backdrop-blur-md text-slate-100 flex flex-col safe-area-inset"
    >
      {/* Top Bar */}
      <header className="shrink-0 px-4 sm:px-6 py-3.5 border-b border-white/10 bg-slate-900/80">
        <div className="max-w-7xl mx-auto flex flex-wrap items-center justify-between gap-3">
          <div className="min-w-0">
            <h1 className="font-display font-bold text-lg sm:text-xl tracking-wide text-white">
              Scenes
            </h1>
            <p className="text-xs text-slate-400 truncate">
              Pick a world to play · Simulation paused while browsing
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              data-testid="scenes-surprise-mix"
              onClick={handleSurpriseMix}
              className="min-h-[40px] px-3.5 rounded-xl bg-slate-800 hover:bg-slate-700 border border-white/15 text-xs font-display font-bold text-amber-200 inline-flex items-center gap-1.5 whitespace-nowrap cursor-pointer transition-colors"
            >
              <Dices className="w-4 h-4 shrink-0" />
              <span>Surprise Mix</span>
            </button>

            <button
              type="button"
              data-testid="scenes-auto-variety"
              aria-pressed={autoVariety}
              onClick={() => onToggleAutoVariety(!autoVariety)}
              className={`min-h-[40px] px-3 rounded-xl border text-xs font-display font-bold inline-flex items-center gap-1.5 whitespace-nowrap cursor-pointer transition-colors ${
                autoVariety
                  ? 'bg-sky-600/30 border-sky-400 text-sky-100'
                  : 'bg-slate-800 hover:bg-slate-700 border-white/15 text-slate-300'
              }`}
            >
              <Sparkles className="w-3.5 h-3.5 shrink-0" />
              <span>Auto-Variety: {autoVariety ? 'On' : 'Off'}</span>
            </button>

            <button
              type="button"
              data-testid="scenes-import-json"
              onClick={() => fileInputRef.current?.click()}
              className="min-h-[40px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 border border-white/15 text-xs font-display font-bold text-slate-200 inline-flex items-center gap-1.5 whitespace-nowrap cursor-pointer transition-colors"
            >
              <Upload className="w-3.5 h-3.5 shrink-0" />
              <span className="hidden sm:inline">Import</span>
            </button>
            <input
              ref={fileInputRef}
              type="file"
              accept="application/json,.json"
              aria-label="Import scene JSON"
              onChange={(e) => void handleImportFile(e)}
              className="hidden"
            />

            <button
              type="button"
              data-testid="scenes-create-workshop"
              onClick={onOpenWorkshop}
              className="min-h-[40px] px-3.5 rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white inline-flex items-center gap-1.5 whitespace-nowrap cursor-pointer shadow-lg shadow-[#FF5A0A]/25 transition-colors"
            >
              <Plus className="w-4 h-4 shrink-0" />
              <span>Create in Workshop</span>
            </button>

            <button
              type="button"
              data-testid="scenes-close"
              data-tv-autofocus="true"
              aria-label="Close Scenes"
              onClick={onClose}
              className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center text-slate-200 cursor-pointer shrink-0"
            >
              <X className="w-5 h-5" />
            </button>
          </div>
        </div>

        {/* Vibe / Tag Filter Row */}
        <div className="max-w-7xl mx-auto mt-3 flex items-center gap-1.5 overflow-x-auto pb-0.5" role="group" aria-label="Filter scenes by vibe">
          {VIBE_FILTERS.map((chip) => {
            const active = activeFilter === chip.id;
            return (
              <button
                key={chip.id}
                type="button"
                data-testid={`scenes-filter-${chip.id}`}
                aria-pressed={active}
                onClick={() => setActiveFilter(chip.id)}
                className={`min-h-[36px] px-3 rounded-xl border text-xs font-display font-bold whitespace-nowrap shrink-0 inline-flex items-center gap-1.5 cursor-pointer transition-colors ${
                  active
                    ? 'bg-white text-slate-950 border-white shadow-sm'
                    : 'bg-slate-800/80 border-white/10 text-slate-300 hover:bg-slate-700 hover:text-white'
                }`}
              >
                {chip.id === 'community' && <Globe className="w-3.5 h-3.5 shrink-0" />}
                {chip.id === 'favorites' && <Star className="w-3.5 h-3.5 shrink-0" />}
                <span>{chip.label}</span>
              </button>
            );
          })}
        </div>
      </header>

      {/* Main Scrollable Content */}
      <div className="flex-1 min-h-0 overflow-y-auto px-4 sm:px-6 py-5">
        <div className="max-w-7xl mx-auto space-y-4">
          {importError && (
            <div
              role="alert"
              className="rounded-xl bg-red-950/70 border border-red-500/50 px-3.5 py-2.5 text-xs text-red-200 flex items-center justify-between gap-2"
            >
              <span>{importError}</span>
              <button
                type="button"
                onClick={() => setImportError(null)}
                className="text-red-300 hover:text-white cursor-pointer"
                aria-label="Dismiss import error"
              >
                <X className="w-4 h-4" />
              </button>
            </div>
          )}

          {activeFilter === 'community' ? (
            <CommunityBrowser
              favoriteIds={favoriteIds}
              onToggleFavorite={onToggleFavorite}
              onPlayScene={(scene) => {
                onSelectScene(scene);
                onClose();
              }}
              onSendToTv={onSendToTv}
              onImportPack={onImportPack}
            />
          ) : filteredScenes.length === 0 ? (
            <div className="rounded-2xl border border-white/10 bg-slate-900/70 p-10 text-center space-y-3">
              <div className="font-display font-bold text-base text-white">
                {activeFilter === 'my-scenes'
                  ? 'No saved scenes yet'
                  : activeFilter === 'favorites'
                    ? 'No favorite scenes yet'
                    : 'No scenes match this filter'}
              </div>
              <p className="text-xs text-slate-400 max-w-md mx-auto">
                {activeFilter === 'my-scenes'
                  ? 'Customize a Stage, Event, Finale, and Toy Box in Workshop and save it here for one-tap launch.'
                  : 'Star any scene card to pin it to Favorites, or switch back to All scenes.'}
              </p>
              <div className="flex items-center justify-center gap-2 pt-1">
                <button
                  type="button"
                  onClick={() => setActiveFilter('all')}
                  className="min-h-[40px] px-4 rounded-xl bg-slate-800 hover:bg-slate-700 border border-white/15 text-xs font-display font-bold text-white cursor-pointer"
                >
                  Show All Scenes
                </button>
                <button
                  type="button"
                  onClick={onOpenWorkshop}
                  className="min-h-[40px] px-4 rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white cursor-pointer"
                >
                  Open Workshop
                </button>
              </div>
            </div>
          ) : (
            <div
              data-testid="scenes-grid"
              className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4"
            >
              {filteredScenes.map((scene) => {
                const isActive = activeScene.id === scene.id;
                const isFav = favoriteIds.includes(scene.id);
                return (
                  <SceneVisualCard
                    key={scene.id}
                    scene={scene}
                    active={isActive}
                    size="card"
                    onSelect={(chosen) => {
                      onSelectScene(chosen);
                      onClose();
                    }}
                    footerActions={
                      <>
                        <div className="flex items-center gap-1">
                          <button
                            type="button"
                            aria-label={isFav ? `Remove ${scene.name} from favorites` : `Favorite ${scene.name}`}
                            aria-pressed={isFav}
                            onClick={() => onToggleFavorite(scene.id)}
                            className={`min-w-[34px] min-h-[34px] rounded-lg border flex items-center justify-center cursor-pointer transition-colors ${
                              isFav
                                ? 'bg-amber-500/20 border-amber-400/50 text-amber-300'
                                : 'bg-slate-800/80 border-white/10 text-slate-400 hover:text-white hover:bg-slate-700'
                            }`}
                          >
                            <Star className={`w-3.5 h-3.5 ${isFav ? 'fill-current' : ''}`} />
                          </button>

                          <button
                            type="button"
                            aria-label={`Export ${scene.name} JSON`}
                            title="Export JSON"
                            onClick={() => downloadSceneJson(scene)}
                            className="min-w-[34px] min-h-[34px] rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-white/10 text-slate-300 hover:text-white flex items-center justify-center cursor-pointer transition-colors"
                          >
                            <Download className="w-3.5 h-3.5" />
                          </button>

                          <button
                            type="button"
                            aria-label={`Publish ${scene.name} to Community`}
                            title="Publish to Community"
                            onClick={() => onOpenPublishModal(scene)}
                            className="min-w-[34px] min-h-[34px] rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-white/10 text-slate-300 hover:text-white flex items-center justify-center cursor-pointer transition-colors"
                          >
                            <UploadCloud className="w-3.5 h-3.5" />
                          </button>
                        </div>

                        {!scene.builtIn && (
                          <button
                            type="button"
                            aria-label={`Delete ${scene.name}`}
                            title="Delete saved scene"
                            onClick={() => onDeleteScene(scene.id)}
                            className="min-w-[34px] min-h-[34px] rounded-lg bg-slate-800/80 hover:bg-rose-950/80 border border-white/10 hover:border-rose-400/50 text-rose-300 flex items-center justify-center cursor-pointer transition-colors"
                          >
                            <Trash2 className="w-3.5 h-3.5" />
                          </button>
                        )}
                      </>
                    }
                  />
                );
              })}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
