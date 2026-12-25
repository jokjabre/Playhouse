import {
  Car,
  Check,
  CloudOff,
  Copy,
  Globe,
  Heart,
  Play,
  RefreshCw,
  Search,
  Siren,
  Sparkles,
  Star,
  ThumbsUp,
  Tv,
  Upload,
  Wrench,
  X,
} from 'lucide-react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  getCloudAvailability,
  getLikedPackIds,
  getLikedSceneIds,
  likeCommunityPack,
  likeCommunityScene,
  listCommunityPacks,
  listCommunityScenes,
} from '../../cloud';
import { AI_ROLE_OPTIONS } from '../../entities';
import {
  getChassisMeta,
  parseAndSanitizeCarPackJson,
  resolveScene,
  saveCarPack,
} from '../../storage';
import type {
  AiRoleId,
  CloudAvailabilityState,
  CommunityCarPackRecord,
  CommunitySceneRecord,
  CustomFleetSlot,
  SavedCarPack,
  Scene,
} from '../../types';
import { SceneVisualCard } from '../scenes/SceneVisualCard';

export interface CommunityBrowserProps {
  favoriteIds: string[];
  onPlayScene: (scene: Scene, label?: string) => void;
  onToggleFavorite: (id: string) => void;
  onSendToTv?: (scene: Scene, label?: string) => void;
  onImportPack?: (saved: SavedCarPack, openInGarage: boolean) => void;
  compact?: boolean;
}

type CommunityTab = 'shows' | 'packs';
type FilterChipId = 'all' | 'featured' | 'police' | 'sunset-night' | 'spotlight' | 'favorites';

const FILTER_CHIPS: Array<{ id: FilterChipId; label: string }> = [
  { id: 'all', label: 'All' },
  { id: 'featured', label: 'Featured' },
  { id: 'police', label: 'Police' },
  { id: 'sunset-night', label: 'Sunset / Night' },
  { id: 'spotlight', label: 'Spotlight' },
  { id: 'favorites', label: 'Favorites' },
];

const PACK_TAG_CHIPS = ['all', 'police', 'racers', 'camper', 'themed', 'night', 'fun'] as const;

interface RoleSummaryEntry {
  id: AiRoleId;
  label: string;
  count: number;
}

const ROLE_LABEL_BY_ID = new Map<string, string>(
  AI_ROLE_OPTIONS.map((role) => [role.id, role.label]),
);

function summarizePackRoles(slots: CustomFleetSlot[]): RoleSummaryEntry[] {
  const counts = new Map<AiRoleId, number>();
  for (const slot of slots) {
    const roleId = slot.preferredRole;
    if (!roleId || roleId === 'auto') continue;
    counts.set(roleId, (counts.get(roleId) ?? 0) + 1);
  }
  return Array.from(counts.entries()).map(([id, count]) => ({
    id,
    label: ROLE_LABEL_BY_ID.get(id) ?? id,
    count,
  }));
}

function copyToClipboard(text: string): Promise<boolean> {
  if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
    return navigator.clipboard
      .writeText(text)
      .then(() => true)
      .catch(() => false);
  }
  return Promise.resolve(false);
}

interface CommunityCarPackCardProps {
  pack: CommunityCarPackRecord;
  availability: CloudAvailabilityState;
  isLiked: boolean;
  recentlyImported: boolean;
  onImport: (pack: CommunityCarPackRecord, openInGarage: boolean) => void;
  onLike: (id: string) => void;
  onSelectTag: (tag: string) => void;
}

function CommunityCarPackCard({
  pack,
  availability,
  isLiked,
  recentlyImported,
  onImport,
  onLike,
  onSelectTag,
}: CommunityCarPackCardProps) {
  const hasSirens = useMemo(
    () => pack.slots.some((slot) => slot.emergencyGear !== 'none'),
    [pack.slots],
  );
  const roleSummary = useMemo(() => summarizePackRoles(pack.slots), [pack.slots]);
  const carCountLabel = `${pack.slots.length} ${pack.slots.length === 1 ? 'car' : 'cars'}`;

  return (
    <article
      data-testid={`community-pack-card-${pack.id}`}
      className="rounded-2xl bg-slate-900/85 border border-slate-700/80 hover:border-slate-500/80 transition-colors p-3.5 flex flex-col justify-between gap-3 shadow-lg"
    >
      <div className="space-y-2.5">
        {/* Header */}
        <div className="flex items-start justify-between gap-2">
          <div className="min-w-0">
            <h3 className="font-display font-bold text-sm text-white leading-snug truncate">
              {pack.title}
            </h3>
            <p className="text-[11px] text-slate-400 truncate">by {pack.authorName}</p>
          </div>

          <div className="flex items-center gap-1.5 shrink-0">
            <span className="inline-flex items-center gap-1 rounded-lg bg-slate-800 border border-slate-700 px-2 py-0.5 text-[11px] font-display font-bold text-slate-200">
              <Car className="w-3 h-3 text-sky-300" aria-hidden="true" />
              <span>{carCountLabel}</span>
            </span>
            {hasSirens && (
              <span
                data-testid={`community-pack-siren-${pack.id}`}
                title="Includes flashing lightbars & sirens"
                aria-label="Includes flashing lightbars and sirens"
                className="inline-flex items-center justify-center w-6 h-6 rounded-lg bg-red-500/20 border border-red-400/40 text-red-200"
              >
                <Siren className="w-3.5 h-3.5" aria-hidden="true" />
              </span>
            )}
          </div>
        </div>

        {/* Description */}
        {pack.description && (
          <p className="text-xs text-slate-300 leading-relaxed line-clamp-2">{pack.description}</p>
        )}

        {/* Paint Swatch Row */}
        <div className="flex flex-wrap items-center gap-1.5" aria-label="Car paint swatches">
          {pack.slots.map((slot, idx) => {
            const chassisLabel = getChassisMeta(slot.chassis)?.shortLabel ?? slot.chassis;
            const carLabel = slot.name ? `${slot.name} (${chassisLabel})` : chassisLabel;
            return (
              <span
                key={`${pack.id}-swatch-${idx}`}
                title={carLabel}
                aria-label={carLabel}
                className="w-5 h-5 rounded-full border-2 shadow-sm shrink-0"
                style={{
                  backgroundColor: slot.paintHex,
                  borderColor: slot.accentHex,
                }}
              />
            );
          })}
        </div>

        {/* Role Badges & Tags */}
        {(roleSummary.length > 0 || pack.tags.length > 0) && (
          <div className="flex flex-wrap items-center gap-1.5">
            {roleSummary.map((entry) => (
              <span
                key={`${pack.id}-role-${entry.id}`}
                data-testid={`community-pack-role-${pack.id}-${entry.id}`}
                className="inline-flex items-center gap-1 rounded-md bg-sky-500/15 border border-sky-400/35 px-1.5 py-0.5 text-[10px] font-display font-bold text-sky-200"
              >
                {entry.count > 1 ? `${entry.count}× ${entry.label}` : entry.label}
              </span>
            ))}
            {pack.tags.map((tag) => (
              <button
                key={`${pack.id}-tag-${tag}`}
                type="button"
                onClick={() => onSelectTag(tag)}
                className="inline-flex items-center rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 px-1.5 py-0.5 text-[10px] font-semibold text-slate-300 cursor-pointer"
              >
                #{tag}
              </button>
            ))}
          </div>
        )}
      </div>

      {/* Footer Actions */}
      <div className="pt-2 border-t border-white/10 flex flex-wrap items-center justify-between gap-1.5">
        <div className="flex flex-wrap items-center gap-1.5">
          <button
            type="button"
            data-testid={`community-pack-import-${pack.id}`}
            aria-label={`Import and use ${pack.title}`}
            onClick={() => onImport(pack, false)}
            className="min-h-[34px] px-2.5 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] text-[11px] font-display font-bold text-white flex items-center gap-1 cursor-pointer"
          >
            {recentlyImported ? (
              <Check className="w-3.5 h-3.5" />
            ) : (
              <Play className="w-3 h-3 fill-current" />
            )}
            <span>{recentlyImported ? 'Saved' : 'Import & Use'}</span>
          </button>

          <button
            type="button"
            data-testid={`community-pack-garage-${pack.id}`}
            aria-label={`Open ${pack.title} in Garage`}
            onClick={() => onImport(pack, true)}
            className="min-h-[34px] px-2.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-[11px] font-display font-bold text-slate-100 flex items-center gap-1 cursor-pointer"
          >
            <Wrench className="w-3 h-3 text-sky-300" />
            <span>Open in Garage</span>
          </button>
        </div>

        <button
          type="button"
          aria-label={`Like ${pack.title}`}
          aria-pressed={isLiked}
          disabled={isLiked || availability === 'unconfigured'}
          onClick={() => onLike(pack.id)}
          className={`min-h-[34px] px-2 rounded-lg border text-[11px] font-semibold flex items-center gap-1 cursor-pointer disabled:cursor-default ${
            isLiked
              ? 'bg-sky-600/25 border-sky-400/50 text-sky-200'
              : 'bg-slate-900/80 border-slate-700 text-slate-300 hover:bg-slate-700 disabled:opacity-50'
          }`}
        >
          <ThumbsUp className="w-3.5 h-3.5" />
          <span className="font-telemetry">{pack.likes}</span>
        </button>
      </div>
    </article>
  );
}

interface ImportPackJsonPanelProps {
  jsonText: string;
  errorMsg: string | null;
  onChangeText: (value: string) => void;
  onSubmit: (openInGarage: boolean) => void;
  onClose: () => void;
}

function ImportPackJsonPanel({
  jsonText,
  errorMsg,
  onChangeText,
  onSubmit,
  onClose,
}: ImportPackJsonPanelProps) {
  const handleFileChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const content = await file.text();
      onChangeText(content);
    } catch {
      // Ignore unreadable file selections.
    }
    e.target.value = '';
  };

  return (
    <div
      data-testid="community-import-json-panel"
      className="rounded-2xl bg-slate-900/95 border border-sky-500/40 p-3.5 space-y-2.5 shadow-xl"
    >
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-1.5">
          <Upload className="w-4 h-4 text-sky-300" />
          <span className="font-display font-bold text-xs text-white">Import Car Pack JSON</span>
        </div>
        <div className="flex items-center gap-1.5">
          <label className="min-h-[30px] px-2.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-bold text-slate-200 flex items-center cursor-pointer">
            <span>Load .json</span>
            <input
              type="file"
              accept=".json,application/json"
              onChange={(e) => void handleFileChange(e)}
              className="sr-only"
            />
          </label>
          <button
            type="button"
            aria-label="Close Import JSON"
            onClick={onClose}
            className="min-w-[30px] min-h-[30px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 flex items-center justify-center text-slate-300 cursor-pointer"
          >
            <X className="w-3.5 h-3.5" />
          </button>
        </div>
      </div>

      <textarea
        data-testid="community-import-json-input"
        rows={4}
        value={jsonText}
        onChange={(e) => onChangeText(e.target.value)}
        placeholder='Paste exported Playhouse car pack JSON here (e.g. {"kind":"playhouse-car-pack","slots":[...]})'
        className="w-full rounded-xl bg-slate-950 border border-slate-700 px-3 py-2 text-[11px] font-mono text-slate-100 placeholder:text-slate-500 focus:outline-none focus:border-sky-400 resize-y"
      />

      {errorMsg && (
        <div
          role="alert"
          data-testid="community-import-json-error"
          className="rounded-lg bg-red-950/60 border border-red-500/50 px-2.5 py-1.5 text-[11px] text-red-200"
        >
          {errorMsg}
        </div>
      )}

      <div className="flex flex-wrap items-center justify-end gap-1.5">
        <button
          type="button"
          onClick={onClose}
          className="min-h-[34px] px-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-bold text-slate-300 cursor-pointer"
        >
          Cancel
        </button>
        <button
          type="button"
          data-testid="community-import-json-garage"
          disabled={!jsonText.trim()}
          onClick={() => onSubmit(true)}
          className="min-h-[34px] px-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 disabled:opacity-50 text-[11px] font-display font-bold text-slate-100 flex items-center gap-1 cursor-pointer"
        >
          <Wrench className="w-3.5 h-3.5 text-sky-300" />
          <span>Open in Garage</span>
        </button>
        <button
          type="button"
          data-testid="community-import-json-submit"
          disabled={!jsonText.trim()}
          onClick={() => onSubmit(false)}
          className="min-h-[34px] px-3 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-50 text-[11px] font-display font-bold text-white flex items-center gap-1 cursor-pointer"
        >
          <Check className="w-3.5 h-3.5" />
          <span>Import & Use</span>
        </button>
      </div>
    </div>
  );
}

export function CommunityBrowser({
  favoriteIds,
  onPlayScene,
  onToggleFavorite,
  onSendToTv,
  onImportPack,
  compact = false,
}: CommunityBrowserProps) {
  const [activeTab, setActiveTab] = useState<CommunityTab>('shows');

  // Shows state
  const [items, setItems] = useState<CommunitySceneRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [fromCache, setFromCache] = useState(false);
  const [search, setSearch] = useState('');
  const [activeFilter, setActiveFilter] = useState<FilterChipId>('all');
  const [sortBy, setSortBy] = useState<'newest' | 'likes'>('newest');
  const [likedIds, setLikedIds] = useState<string[]>(() => getLikedSceneIds());
  const [copiedId, setCopiedId] = useState<string | null>(null);

  // Car Packs state
  const [packItems, setPackItems] = useState<CommunityCarPackRecord[]>([]);
  const [packsLoading, setPacksLoading] = useState(false);
  const [packSearch, setPackSearch] = useState('');
  const [activePackTag, setActivePackTag] = useState<string>('all');
  const [packSortBy, setPackSortBy] = useState<'newest' | 'likes'>('newest');
  const [likedPackIds, setLikedPackIds] = useState<string[]>(() => getLikedPackIds());
  const [showImportJson, setShowImportJson] = useState(false);
  const [importJsonText, setImportJsonText] = useState('');
  const [importJsonError, setImportJsonError] = useState<string | null>(null);
  const [recentImportedPackId, setRecentImportedPackId] = useState<string | null>(null);
  const [packFeedback, setPackFeedback] = useState<string | null>(null);

  const feedbackTimerRef = useRef<number | null>(null);

  const availability = getCloudAvailability();

  useEffect(() => {
    return () => {
      if (feedbackTimerRef.current !== null) {
        window.clearTimeout(feedbackTimerRef.current);
      }
    };
  }, []);

  const showTemporaryPackFeedback = useCallback((message: string, importedId?: string) => {
    setPackFeedback(message);
    setRecentImportedPackId(importedId ?? null);
    if (feedbackTimerRef.current !== null) {
      window.clearTimeout(feedbackTimerRef.current);
    }
    feedbackTimerRef.current = window.setTimeout(() => {
      setPackFeedback(null);
      setRecentImportedPackId(null);
    }, 2400);
  }, []);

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

  const loadPacks = useCallback(async () => {
    setPacksLoading(true);
    const records = await listCommunityPacks({
      search: packSearch.trim() || undefined,
      tag: activePackTag === 'all' ? null : activePackTag,
      sortBy: packSortBy,
      limit: 60,
    });
    setPackItems(records);
    setPacksLoading(false);
  }, [packSearch, activePackTag, packSortBy]);

  useEffect(() => {
    if (activeTab !== 'packs') return;
    let cancelled = false;
    setPacksLoading(true);
    void listCommunityPacks({
      search: packSearch.trim() || undefined,
      tag: activePackTag === 'all' ? null : activePackTag,
      sortBy: packSortBy,
      limit: 60,
    }).then((records) => {
      if (cancelled) return;
      setPackItems(records);
      setPacksLoading(false);
    });
    return () => {
      cancelled = true;
    };
  }, [activeTab, packSearch, activePackTag, packSortBy]);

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

  const packTagChoices = useMemo(() => {
    const list: string[] = [...PACK_TAG_CHIPS];
    if (activePackTag !== 'all' && !list.includes(activePackTag)) {
      list.push(activePackTag);
    }
    return list;
  }, [activePackTag]);

  const handleLike = async (id: string) => {
    if (likedIds.includes(id)) return;
    const ok = await likeCommunityScene(id);
    if (!ok) return;
    setLikedIds((prev) => (prev.includes(id) ? prev : [...prev, id]));
    setItems((prev) =>
      prev.map((entry) => (entry.id === id ? { ...entry, likes: entry.likes + 1 } : entry)),
    );
  };

  const handleLikePack = async (id: string) => {
    if (likedPackIds.includes(id)) return;
    const ok = await likeCommunityPack(id);
    if (!ok) return;
    setLikedPackIds((prev) => (prev.includes(id) ? prev : [...prev, id]));
    setPackItems((prev) =>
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

  const handleImportCommunityPack = (pack: CommunityCarPackRecord, openInGarage: boolean) => {
    const saved = saveCarPack({
      name: pack.title,
      description: pack.description,
      tags: pack.tags,
      slots: pack.slots,
      authorName: pack.authorName,
      sourceCommunityId: pack.id,
    });
    if (!saved) {
      showTemporaryPackFeedback('Could not save this car pack.');
      return;
    }
    showTemporaryPackFeedback(`Saved "${saved.name}" to My Car Packs.`, pack.id);
    onImportPack?.(saved, openInGarage);
  };

  const handleImportJsonSubmit = (openInGarage: boolean) => {
    const parsed = parseAndSanitizeCarPackJson(importJsonText);
    if (!parsed) {
      setImportJsonError(
        'Invalid car pack JSON. Paste JSON exported from Playhouse Garage or Publish Pack.',
      );
      return;
    }
    const saved = saveCarPack({
      ...(parsed.id && parsed.id !== 'pack-export' ? { id: parsed.id } : {}),
      name: parsed.name,
      description: parsed.description,
      tags: parsed.tags,
      slots: parsed.slots,
      authorName: parsed.authorName,
      sourceCommunityId: parsed.sourceCommunityId,
    });
    if (!saved) {
      setImportJsonError('Could not save car pack from JSON.');
      return;
    }
    setImportJsonError(null);
    setImportJsonText('');
    setShowImportJson(false);
    showTemporaryPackFeedback(`Saved "${saved.name}" to My Car Packs.`, saved.id);
    onImportPack?.(saved, openInGarage);
  };

  return (
    <div data-testid="community-browser" className={compact ? 'space-y-2.5' : 'space-y-3'}>
      {/* Top Segmented Switch */}
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div
          role="tablist"
          aria-label="Community sections"
          className="inline-flex items-center rounded-xl bg-slate-900/90 border border-slate-700/80 p-1 gap-1"
        >
          <button
            type="button"
            role="tab"
            data-testid="community-tab-shows"
            aria-selected={activeTab === 'shows'}
            onClick={() => setActiveTab('shows')}
            className={`min-h-[34px] px-3 rounded-lg text-xs font-display font-bold flex items-center gap-1.5 transition-colors cursor-pointer ${
              activeTab === 'shows'
                ? 'bg-[#FF5A0A] text-white shadow'
                : 'text-slate-300 hover:text-white hover:bg-slate-800/80'
            }`}
          >
            <Globe className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Shows</span>
          </button>

          <button
            type="button"
            role="tab"
            data-testid="community-tab-packs"
            aria-selected={activeTab === 'packs'}
            onClick={() => setActiveTab('packs')}
            className={`min-h-[34px] px-3 rounded-lg text-xs font-display font-bold flex items-center gap-1.5 transition-colors cursor-pointer ${
              activeTab === 'packs'
                ? 'bg-[#FF5A0A] text-white shadow'
                : 'text-slate-300 hover:text-white hover:bg-slate-800/80'
            }`}
          >
            <Car className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Car Packs</span>
          </button>
        </div>

        {activeTab === 'packs' && (
          <button
            type="button"
            data-testid="community-import-json-btn"
            aria-expanded={showImportJson}
            onClick={() => {
              setImportJsonError(null);
              setShowImportJson((prev) => !prev);
            }}
            className={`min-h-[36px] px-3 rounded-xl border text-xs font-display font-bold flex items-center gap-1.5 cursor-pointer transition-colors ${
              showImportJson
                ? 'bg-sky-600/25 border-sky-400 text-sky-100'
                : 'bg-slate-800 hover:bg-slate-700 border-slate-700 text-slate-200'
            }`}
          >
            <Upload className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Import JSON</span>
          </button>
        )}
      </div>

      {activeTab === 'shows' ? (
        <>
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
        </>
      ) : (
        <>
          {availability === 'unconfigured' && (
            <div
              data-testid="community-packs-unconfigured-notice"
              className="rounded-xl bg-slate-900/90 border border-slate-700 px-3 py-2.5 text-xs text-slate-300 flex items-start gap-2"
            >
              <CloudOff className="w-4 h-4 text-slate-400 shrink-0 mt-0.5" />
              <div>
                <div className="font-display font-bold text-slate-200">Cloud not configured</div>
                <p className="text-[11px] text-slate-400 mt-0.5">
                  Add optional Firebase keys in <code className="text-sky-300">.env</code> to
                  browse Community Car Packs, or use <strong>Import JSON</strong> for offline
                  sharing.
                </p>
              </div>
            </div>
          )}

          {showImportJson && (
            <ImportPackJsonPanel
              jsonText={importJsonText}
              errorMsg={importJsonError}
              onChangeText={(value) => {
                setImportJsonText(value);
                if (importJsonError) setImportJsonError(null);
              }}
              onSubmit={handleImportJsonSubmit}
              onClose={() => {
                setShowImportJson(false);
                setImportJsonError(null);
              }}
            />
          )}

          {packFeedback && (
            <div
              role="status"
              data-testid="community-pack-feedback"
              className="rounded-xl bg-emerald-950/70 border border-emerald-500/50 px-3 py-2 text-xs font-display font-bold text-emerald-200 flex items-center gap-1.5"
            >
              <Check className="w-4 h-4 text-emerald-400 shrink-0" />
              <span>{packFeedback}</span>
            </div>
          )}

          {/* Pack Search & Sort Row */}
          <div className="flex items-center gap-1.5">
            <div className="relative flex-1 min-w-0">
              <Search
                className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none"
                aria-hidden="true"
              />
              <input
                type="search"
                aria-label="Search community car packs"
                placeholder="Search packs, authors, cars, roles..."
                value={packSearch}
                onChange={(e) => setPackSearch(e.target.value)}
                className="w-full min-h-[40px] rounded-xl bg-slate-950/90 border border-slate-700 pl-8 pr-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
              />
            </div>

            <button
              type="button"
              aria-label={packSortBy === 'newest' ? 'Sort packs by most liked' : 'Sort packs by newest'}
              onClick={() => setPackSortBy((prev) => (prev === 'newest' ? 'likes' : 'newest'))}
              className="min-h-[40px] px-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[11px] font-display font-bold text-slate-200 shrink-0 cursor-pointer"
            >
              {packSortBy === 'newest' ? 'Newest' : 'Top Liked'}
            </button>

            <button
              type="button"
              aria-label="Refresh community car packs"
              title="Refresh"
              onClick={() => void loadPacks()}
              className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 flex items-center justify-center text-slate-200 shrink-0 cursor-pointer"
            >
              <RefreshCw className={`w-4 h-4 ${packsLoading ? 'animate-spin' : ''}`} />
            </button>
          </div>

          {/* Tag Filter Chips */}
          <div className="flex flex-wrap gap-1.5" role="group" aria-label="Filter community car packs by tag">
            {packTagChoices.map((tag) => {
              const active = activePackTag === tag;
              return (
                <button
                  key={tag}
                  type="button"
                  aria-pressed={active}
                  onClick={() => setActivePackTag(tag)}
                  className={`min-h-[34px] px-2.5 rounded-lg border text-[11px] font-display font-bold transition-colors cursor-pointer ${
                    active
                      ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                      : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700 hover:text-white'
                  }`}
                >
                  {tag === 'all' ? 'All' : `#${tag}`}
                </button>
              );
            })}
          </div>

          {/* Car Pack Cards */}
          {packsLoading ? (
            <div className="rounded-xl bg-slate-900/70 border border-slate-800 px-4 py-6 text-center text-xs text-slate-400">
              Loading community car packs...
            </div>
          ) : packItems.length === 0 ? (
            <div className="rounded-xl bg-slate-900/70 border border-slate-800 px-4 py-6 text-center space-y-1.5">
              <Car className="w-5 h-5 text-slate-500 mx-auto" />
              <div className="text-xs font-display font-bold text-slate-200">
                No community car packs found
              </div>
              <p className="text-[11px] text-slate-400">
                {packSearch || activePackTag !== 'all'
                  ? 'Try clearing your search or choosing another tag.'
                  : 'Publish a pack from 3D Garage or import a shared pack JSON.'}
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
              {packItems.map((pack) => (
                <CommunityCarPackCard
                  key={pack.id}
                  pack={pack}
                  availability={availability}
                  isLiked={likedPackIds.includes(pack.id)}
                  recentlyImported={recentImportedPackId === pack.id}
                  onImport={handleImportCommunityPack}
                  onLike={(id) => void handleLikePack(id)}
                  onSelectTag={(tag) => setActivePackTag(tag)}
                />
              ))}
            </div>
          )}
        </>
      )}
    </div>
  );
}
