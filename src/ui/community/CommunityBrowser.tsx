import {
  Check,
  CloudOff,
  Copy,
  Globe,
  Heart,
  Play,
  RefreshCw,
  Search,
  Sparkles,
  Star,
  ThumbsUp,
  Tv,
} from 'lucide-react';
import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  getCloudAvailability,
  getLikedSceneIds,
  likeCommunityScene,
  listCommunityScenes,
} from '../../cloud';
import { resolveScene } from '../../storage';
import type { CommunitySceneRecord, Scene } from '../../types';
import { SceneVisualCard } from '../scenes/SceneVisualCard';

export interface CommunityBrowserProps {
  favoriteIds: string[];
  onPlayScene: (scene: Scene, label?: string) => void;
  onToggleFavorite: (id: string) => void;
  onSendToTv?: (scene: Scene, label?: string) => void;
  compact?: boolean;
}

type FilterChipId = 'all' | 'featured' | 'police' | 'sunset-night' | 'spotlight' | 'favorites';

const FILTER_CHIPS: Array<{ id: FilterChipId; label: string }> = [
  { id: 'all', label: 'All' },
  { id: 'featured', label: 'Featured' },
  { id: 'police', label: 'Police' },
  { id: 'sunset-night', label: 'Sunset / Night' },
  { id: 'spotlight', label: 'Spotlight' },
  { id: 'favorites', label: 'Favorites' },
];

function copyToClipboard(text: string): Promise<boolean> {
  if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
    return navigator.clipboard
      .writeText(text)
      .then(() => true)
      .catch(() => false);
  }
  return Promise.resolve(false);
}

export function CommunityBrowser({
  favoriteIds,
  onPlayScene,
  onToggleFavorite,
  onSendToTv,
  compact = false,
}: CommunityBrowserProps) {
  const [items, setItems] = useState<CommunitySceneRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [fromCache, setFromCache] = useState(false);
  const [search, setSearch] = useState('');
  const [activeFilter, setActiveFilter] = useState<FilterChipId>('all');
  const [sortBy, setSortBy] = useState<'newest' | 'likes'>('newest');
  const [likedIds, setLikedIds] = useState<string[]>(() => getLikedSceneIds());
  const [copiedId, setCopiedId] = useState<string | null>(null);

  const availability = getCloudAvailability();

  const loadScenes = useCallback(async () => {
    setLoading(true);
    const result = await listCommunityScenes({ sortBy, limit: 60 });
    setItems(result.items);
    setFromCache(result.fromCache);
    setLoading(false);
  }, [sortBy]);

  useEffect(() => {
    void loadScenes();
  }, [loadScenes]);

  const visibleItems = useMemo(() => {
    const q = search.trim().toLowerCase();
    return items.filter((item) => {
      const resolved = resolveScene(item.scene);
      if (activeFilter === 'featured' && !item.featured) return false;
      if (activeFilter === 'favorites' && !favoriteIds.includes(item.id)) return false;
      if (
        activeFilter === 'police' &&
        !item.tags.includes('police') &&
        resolved.fleetId !== 'police-chase' &&
        resolved.fleetId !== 'all-police' &&
        resolved.fleetId !== 'emergency-mix'
      ) {
        return false;
      }
      if (
        activeFilter === 'sunset-night' &&
        resolved.lightingMode !== 'sunset' &&
        resolved.lightingMode !== 'night' &&
        !item.tags.includes('sunset') &&
        !item.tags.includes('night')
      ) {
        return false;
      }
      if (
        activeFilter === 'spotlight' &&
        resolved.event.id !== 'show' &&
        !item.tags.includes('spotlight')
      ) {
        return false;
      }
      if (q) {
        const haystack = [
          item.title,
          item.description,
          item.authorName,
          resolved.fleetId,
          resolved.lightingMode,
          resolved.stage.id,
          resolved.event.id,
          resolved.finale.id,
          ...item.tags,
        ]
          .join(' ')
          .toLowerCase();
        if (!haystack.includes(q)) return false;
      }
      return true;
    });
  }, [items, search, activeFilter, favoriteIds]);

  const handleLike = async (id: string) => {
    if (likedIds.includes(id)) return;
    const ok = await likeCommunityScene(id);
    if (!ok) return;
    setLikedIds((prev) => (prev.includes(id) ? prev : [...prev, id]));
    setItems((prev) =>
      prev.map((entry) => (entry.id === id ? { ...entry, likes: entry.likes + 1 } : entry)),
    );
  };

  const handleCopyLink = async (id: string) => {
    const base =
      typeof window !== 'undefined'
        ? `${window.location.origin}${window.location.pathname}`
        : '/';
    const url = `${base}?scene=${encodeURIComponent(id)}`;
    await copyToClipboard(url);
    setCopiedId(id);
    window.setTimeout(() => {
      setCopiedId((current) => (current === id ? null : current));
    }, 1800);
  };

  return (
    <div data-testid="community-browser" className={compact ? 'space-y-2.5' : 'space-y-3'}>
      {availability === 'unconfigured' ? (
        <div
          data-testid="community-unconfigured-notice"
          className="rounded-xl bg-slate-900/90 border border-slate-700 px-3 py-2.5 text-xs text-slate-300 flex items-start gap-2"
        >
          <CloudOff className="w-4 h-4 text-slate-400 shrink-0 mt-0.5" />
          <div>
            <div className="font-display font-bold text-slate-200">Cloud not configured</div>
            <p className="text-[11px] text-slate-400 mt-0.5">
              Add optional Firebase keys in <code className="text-sky-300">.env</code> to browse and
              share Community Scenes. Any cached scenes still appear below.
            </p>
          </div>
        </div>
      ) : (
        fromCache && (
          <div
            data-testid="community-offline-badge"
            className="inline-flex items-center gap-1.5 rounded-lg bg-amber-500/15 border border-amber-400/40 px-2.5 py-1 text-[11px] font-semibold text-amber-200"
          >
            <CloudOff className="w-3.5 h-3.5" />
            <span>Offline Cache</span>
          </div>
        )
      )}

      {/* Search & Sort Row */}
      <div className="flex items-center gap-1.5">
        <div className="relative flex-1 min-w-0">
          <Search
            className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none"
            aria-hidden="true"
          />
          <input
            type="search"
            aria-label="Search community scenes"
            placeholder="Search scenes, authors, fleets..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            className="w-full min-h-[40px] rounded-xl bg-slate-950/90 border border-slate-700 pl-8 pr-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
          />
        </div>

        <button
          type="button"
          aria-label={sortBy === 'newest' ? 'Sort by most liked' : 'Sort by newest'}
          onClick={() => setSortBy((prev) => (prev === 'newest' ? 'likes' : 'newest'))}
          className="min-h-[40px] px-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-bold text-slate-200 shrink-0 cursor-pointer"
        >
          {sortBy === 'newest' ? 'Newest' : 'Top Liked'}
        </button>

        <button
          type="button"
          aria-label="Refresh community scenes"
          title="Refresh"
          onClick={() => void loadScenes()}
          className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 flex items-center justify-center text-slate-200 shrink-0 cursor-pointer"
        >
          <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
        </button>
      </div>

      {/* Filter Chips */}
      <div className="flex flex-wrap gap-1.5" role="group" aria-label="Filter community scenes">
        {FILTER_CHIPS.map((chip) => {
          const active = activeFilter === chip.id;
          return (
            <button
              key={chip.id}
              type="button"
              aria-pressed={active}
              onClick={() => setActiveFilter(chip.id)}
              className={`min-h-[34px] px-2.5 rounded-lg border text-[11px] font-display font-bold transition-colors cursor-pointer ${
                active
                  ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                  : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700 hover:text-white'
              }`}
            >
              {chip.label}
            </button>
          );
        })}
      </div>

      {/* Scene Cards */}
      {loading ? (
        <div className="rounded-xl bg-slate-900/70 border border-slate-800 px-4 py-6 text-center text-xs text-slate-400">
          Loading community scenes...
        </div>
      ) : visibleItems.length === 0 ? (
        <div className="rounded-xl bg-slate-900/70 border border-slate-800 px-4 py-6 text-center space-y-1.5">
          <Globe className="w-5 h-5 text-slate-500 mx-auto" />
          <div className="text-xs font-display font-bold text-slate-200">
            No community scenes found
          </div>
          <p className="text-[11px] text-slate-400">
            {search || activeFilter !== 'all'
              ? 'Try clearing your search or choosing another filter.'
              : 'Be the first to publish a scene from Scenes.'}
          </p>
        </div>
      ) : (
        <div
          className={
            compact
              ? 'grid grid-cols-1 sm:grid-cols-2 gap-3'
              : 'grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4'
          }
        >
          {visibleItems.map((item) => {
            const isFav = favoriteIds.includes(item.id);
            const isLiked = likedIds.includes(item.id);
            const isCopied = copiedId === item.id;
            const displayScene: Scene = {
              ...item.scene,
              name: item.title || item.scene.name,
              description: item.description || `by ${item.authorName}`,
              builtIn: false,
            };

            return (
              <SceneVisualCard
                key={item.id}
                scene={displayScene}
                size={compact ? 'compact' : 'card'}
                testId={`community-scene-card-${item.id}`}
                onSelect={(chosen) => onPlayScene(chosen, item.title)}
                topRightSlot={
                  item.featured ? (
                    <span className="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded bg-amber-500/85 text-[10px] font-display font-bold text-slate-950 shadow">
                      <Sparkles className="w-2.5 h-2.5" />
                      <span>Featured</span>
                    </span>
                  ) : undefined
                }
                footerActions={
                  <>
                    <div className="flex items-center gap-1.5 min-w-0">
                      <button
                        type="button"
                        aria-label={`Play ${item.title}`}
                        onClick={() => onPlayScene(item.scene, item.title)}
                        className="min-h-[34px] px-2.5 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] text-[11px] font-display font-bold text-white flex items-center gap-1 shrink-0 cursor-pointer"
                      >
                        <Play className="w-3 h-3 fill-current" />
                        <span>Play</span>
                      </button>

                      <button
                        type="button"
                        aria-label={`Like ${item.title}`}
                        aria-pressed={isLiked}
                        disabled={isLiked || availability === 'unconfigured'}
                        onClick={() => void handleLike(item.id)}
                        className={`min-h-[34px] px-2 rounded-lg border text-[11px] font-semibold flex items-center gap-1 cursor-pointer disabled:cursor-default ${
                          isLiked
                            ? 'bg-sky-600/25 border-sky-400/50 text-sky-200'
                            : 'bg-slate-900/80 border-slate-700 text-slate-300 hover:bg-slate-700 disabled:opacity-50'
                        }`}
                      >
                        <ThumbsUp className="w-3.5 h-3.5" />
                        <span className="font-telemetry">{item.likes}</span>
                      </button>

                      <button
                        type="button"
                        aria-label={isFav ? `Remove ${item.title} from favorites` : `Favorite ${item.title}`}
                        aria-pressed={isFav}
                        onClick={() => onToggleFavorite(item.id)}
                        className={`min-w-[34px] min-h-[34px] px-2 rounded-lg border flex items-center justify-center cursor-pointer ${
                          isFav
                            ? 'bg-amber-500/20 border-amber-400/50 text-amber-300'
                            : 'bg-slate-900/80 border-slate-700 text-slate-400 hover:text-white hover:bg-slate-700'
                        }`}
                      >
                        {compact ? (
                          <Heart className={`w-3.5 h-3.5 ${isFav ? 'fill-current' : ''}`} />
                        ) : (
                          <Star className={`w-3.5 h-3.5 ${isFav ? 'fill-current' : ''}`} />
                        )}
                      </button>
                    </div>

                    <div className="flex items-center gap-1 shrink-0">
                      {onSendToTv && (
                        <button
                          type="button"
                          data-testid={`community-send-tv-${item.id}`}
                          aria-label={`Send ${item.title} to TV`}
                          onClick={() => onSendToTv(item.scene, item.title)}
                          className="min-h-[34px] px-2 rounded-lg bg-emerald-600/20 hover:bg-emerald-600/35 border border-emerald-400/50 text-[11px] font-display font-bold text-emerald-200 flex items-center gap-1 whitespace-nowrap cursor-pointer transition-colors"
                        >
                          <Tv className="w-3.5 h-3.5 shrink-0" />
                          <span className="hidden sm:inline">TV</span>
                        </button>
                      )}

                      <button
                        type="button"
                        aria-label={`Copy share link for ${item.title}`}
                        onClick={() => void handleCopyLink(item.id)}
                        className="min-w-[34px] min-h-[34px] px-2 rounded-lg bg-slate-900/80 hover:bg-slate-700 border border-slate-700 text-[11px] font-semibold text-slate-200 flex items-center justify-center gap-1 whitespace-nowrap cursor-pointer"
                      >
                        {isCopied ? (
                          <Check className="w-3.5 h-3.5 text-emerald-400" />
                        ) : (
                          <Copy className="w-3.5 h-3.5 text-slate-400" />
                        )}
                      </button>
                    </div>
                  </>
                }
              />
            );
          })}
        </div>
      )}
    </div>
  );
}
