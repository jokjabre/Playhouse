import {
  Check,
  CloudOff,
  Copy,
  Download,
  Globe,
  Siren,
  UploadCloud,
  X,
} from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { getCloudAvailability, publishCommunityPack } from '../../cloud';
import { getChassisMeta, serializeCarPackJson } from '../../storage';
import type { CommunityCarPackRecord, CustomFleetSlot, SavedCarPack } from '../../types';

export interface PublishPackModalProps {
  packName: string;
  slots: CustomFleetSlot[];
  onClose: () => void;
  onPublished?: (record: CommunityCarPackRecord) => void;
}

const AUTHOR_STORAGE_KEY = 'playhouse-author-name-v1';
const SELECTABLE_TAGS = ['police', 'racers', 'camper', 'themed', 'night', 'fun'] as const;

function readSavedAuthorName(): string {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      return window.localStorage.getItem(AUTHOR_STORAGE_KEY) ?? '';
    }
  } catch {
    // Ignore storage read errors.
  }
  return '';
}

function saveAuthorName(name: string): void {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem(AUTHOR_STORAGE_KEY, name);
    }
  } catch {
    // Ignore storage write errors.
  }
}

interface PackExportBuildInput {
  id?: string;
  title: string;
  authorName: string;
  description: string;
  tags: string[];
  slots: CustomFleetSlot[];
  sourceCommunityId?: string;
}

function buildPackForExport(input: PackExportBuildInput): SavedCarPack {
  const now = Date.now();
  const trimmedName = input.title.trim() || 'Custom Pack';
  const trimmedAuthor = input.authorName.trim();
  const trimmedDescription = input.description.trim();

  return {
    id: input.id ?? 'pack-export',
    name: trimmedName,
    ...(trimmedDescription ? { description: trimmedDescription } : {}),
    ...(input.tags.length > 0 ? { tags: input.tags } : {}),
    slots: input.slots,
    createdAt: now,
    updatedAt: now,
    ...(trimmedAuthor ? { authorName: trimmedAuthor } : {}),
    ...(input.sourceCommunityId ? { sourceCommunityId: input.sourceCommunityId } : {}),
  };
}

function downloadPackJson(pack: SavedCarPack): void {
  const json = serializeCarPackJson(pack);
  const blob = new Blob([json], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  const slug = pack.name
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');
  a.href = url;
  a.download = `${slug || 'playhouse-car-pack'}.json`;
  a.click();
  URL.revokeObjectURL(url);
}

interface PackPreviewStripProps {
  slots: CustomFleetSlot[];
}

function PackPreviewStrip({ slots }: PackPreviewStripProps) {
  const uniqueChassisCount = useMemo(
    () => new Set(slots.map((slot) => slot.chassis)).size,
    [slots],
  );
  const hasSirens = useMemo(
    () => slots.some((slot) => slot.emergencyGear !== 'none'),
    [slots],
  );

  return (
    <div
      data-testid="publish-pack-preview-strip"
      className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-slate-950/80 border border-slate-800 px-3 py-2 text-[11px] font-semibold"
    >
      <div className="flex flex-wrap items-center gap-1.5 min-w-0">
        <div className="flex flex-wrap items-center gap-1" aria-label="Car paint swatches">
          {slots.map((slot, idx) => {
            const chassisLabel = getChassisMeta(slot.chassis)?.shortLabel ?? slot.chassis;
            const label = slot.name ? `${slot.name} (${chassisLabel})` : chassisLabel;
            return (
              <span
                key={`${slot.chassis}-${idx}`}
                title={label}
                aria-label={label}
                className="relative inline-flex items-center justify-center w-5 h-5 rounded-full border border-white/25 shadow-sm overflow-hidden"
                style={{ backgroundColor: slot.paintHex }}
              >
                <span
                  aria-hidden="true"
                  className="w-2 h-2 rounded-full border border-black/25"
                  style={{ backgroundColor: slot.accentHex }}
                />
              </span>
            );
          })}
        </div>
        {slots.length === 0 && <span className="text-slate-500">No cars in pack</span>}
      </div>

      <div className="flex items-center gap-1.5 shrink-0">
        <span className="text-slate-200">
          {slots.length} {slots.length === 1 ? 'car' : 'cars'}
        </span>
        <span className="text-slate-600">·</span>
        <span className="text-sky-300">{uniqueChassisCount} chassis</span>
        {hasSirens && (
          <span
            data-testid="publish-pack-siren-badge"
            title="Includes flashing lightbars & sirens"
            aria-label="Includes flashing lightbars and sirens"
            className="inline-flex items-center justify-center w-5 h-5 rounded-md bg-red-500/20 border border-red-400/40 text-red-200"
          >
            <Siren className="w-3 h-3" />
          </span>
        )}
      </div>
    </div>
  );
}

export function PublishPackModal({
  packName,
  slots,
  onClose,
  onPublished,
}: PublishPackModalProps) {
  const [title, setTitle] = useState(packName);
  const [authorName, setAuthorName] = useState(() => readSavedAuthorName());
  const [description, setDescription] = useState('');
  const [selectedTags, setSelectedTags] = useState<string[]>([]);
  const [submitting, setSubmitting] = useState(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [publishedRecord, setPublishedRecord] = useState<CommunityCarPackRecord | null>(null);
  const [copiedJson, setCopiedJson] = useState(false);

  const titleInputRef = useRef<HTMLInputElement | null>(null);
  const copyTimerRef = useRef<number | null>(null);

  const availability = getCloudAvailability();
  const cloudAvailable = availability !== 'unconfigured';

  useEffect(() => {
    titleInputRef.current?.focus();
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !submitting) {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      window.removeEventListener('keydown', handleKeyDown);
      if (copyTimerRef.current !== null) {
        window.clearTimeout(copyTimerRef.current);
      }
    };
  }, [onClose, submitting]);

  const toggleTag = (tag: string) => {
    setSelectedTags((prev) => {
      if (prev.includes(tag)) {
        return prev.filter((t) => t !== tag);
      }
      if (prev.length >= 4) {
        return [...prev.slice(1), tag];
      }
      return [...prev, tag];
    });
  };

  const buildCurrentPack = (): SavedCarPack =>
    buildPackForExport({
      id: publishedRecord?.id,
      title: publishedRecord?.title ?? title,
      authorName: publishedRecord?.authorName ?? authorName,
      description: publishedRecord?.description ?? description,
      tags: publishedRecord?.tags ?? selectedTags,
      slots: publishedRecord?.slots ?? slots,
      sourceCommunityId: publishedRecord?.id,
    });

  const handleCopyJson = async () => {
    if (slots.length === 0) return;
    const json = serializeCarPackJson(buildCurrentPack());
    try {
      await navigator.clipboard?.writeText(json);
      setCopiedJson(true);
      if (copyTimerRef.current !== null) {
        window.clearTimeout(copyTimerRef.current);
      }
      copyTimerRef.current = window.setTimeout(() => setCopiedJson(false), 1800);
    } catch {
      setCopiedJson(false);
    }
  };

  const handleDownloadJson = () => {
    if (slots.length === 0) return;
    downloadPackJson(buildCurrentPack());
  };

  const handlePublish = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!cloudAvailable || slots.length === 0) return;

    setErrorMsg(null);
    const trimmedAuthor = authorName.trim();
    if (trimmedAuthor) {
      saveAuthorName(trimmedAuthor);
    }

    setSubmitting(true);
    const result = await publishCommunityPack({
      title,
      authorName: trimmedAuthor,
      description,
      tags: selectedTags,
      slots,
    });
    setSubmitting(false);

    if (!result.ok) {
      setErrorMsg(result.error);
      return;
    }

    setPublishedRecord(result.record);
    onPublished?.(result.record);
  };

  const jsonSectionClasses = cloudAvailable
    ? 'rounded-xl bg-slate-950/60 border border-slate-800 p-2.5 space-y-2'
    : 'rounded-xl bg-amber-950/30 border border-amber-500/45 p-3 space-y-2';

  const jsonButtonClasses = cloudAvailable
    ? 'min-h-[38px] px-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 disabled:opacity-50 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer'
    : 'min-h-[42px] px-3 rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-50 text-xs font-display font-bold text-white flex items-center justify-center gap-1.5 cursor-pointer';

  const secondaryJsonButtonClasses = cloudAvailable
    ? jsonButtonClasses
    : 'min-h-[42px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 border border-amber-400/40 disabled:opacity-50 text-xs font-display font-bold text-amber-100 flex items-center justify-center gap-1.5 cursor-pointer';

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Publish Car Pack to Community"
      data-testid="publish-pack-modal"
      className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-950/75 backdrop-blur-sm"
    >
      <div className="w-full max-w-md rounded-2xl bg-slate-900 border border-white/15 text-slate-100 shadow-2xl overflow-hidden">
        <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <Globe className="w-4 h-4 text-[#FF5A0A]" />
            <h2 className="font-display font-bold text-sm tracking-wide text-white">
              Publish Car Pack
            </h2>
          </div>
          <button
            type="button"
            aria-label="Close publish dialog"
            onClick={onClose}
            className="min-w-[38px] min-h-[38px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 flex items-center justify-center text-slate-200 cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        <div className="p-4 space-y-4">
          <PackPreviewStrip slots={publishedRecord?.slots ?? slots} />

          {publishedRecord ? (
            <div className="space-y-3" data-testid="publish-pack-success">
              <div className="rounded-xl bg-emerald-950/60 border border-emerald-500/50 p-3 space-y-1">
                <div className="font-display font-bold text-sm text-emerald-200 flex items-center gap-1.5">
                  <Check className="w-4 h-4" />
                  <span>Published to Community!</span>
                </div>
                <p className="text-xs text-emerald-100/80">
                  &ldquo;{publishedRecord.title}&rdquo; by {publishedRecord.authorName} is now live
                  in Community Car Packs.
                </p>
              </div>

              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  data-testid="copy-pack-json-btn"
                  onClick={() => void handleCopyJson()}
                  className="min-h-[42px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
                >
                  {copiedJson ? <Check className="w-4 h-4 text-emerald-400" /> : <Copy className="w-4 h-4" />}
                  <span>{copiedJson ? 'Copied JSON' : 'Copy Pack JSON'}</span>
                </button>
                <button
                  type="button"
                  data-testid="download-pack-json-btn"
                  onClick={handleDownloadJson}
                  className="min-h-[42px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
                >
                  <Download className="w-4 h-4" />
                  <span>Download JSON</span>
                </button>
              </div>

              <button
                type="button"
                onClick={onClose}
                className="w-full min-h-[44px] rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white cursor-pointer"
              >
                Done
              </button>
            </div>
          ) : (
            <form onSubmit={(e) => void handlePublish(e)} className="space-y-3.5">
              {!cloudAvailable && (
                <div className="rounded-xl bg-amber-950/40 border border-amber-500/40 px-3 py-2 text-[11px] text-amber-200 flex items-start gap-2">
                  <CloudOff className="w-4 h-4 shrink-0 mt-0.5" />
                  <span>
                    Firebase keys are not configured yet. Configure{' '}
                    <code className="text-amber-100">VITE_FIREBASE_*</code> in{' '}
                    <code className="text-amber-100">.env</code> to publish online, or export your
                    pack as JSON below.
                  </span>
                </div>
              )}

              <div className="space-y-1">
                <label
                  htmlFor="publish-pack-title"
                  className="block text-[11px] font-display font-bold uppercase tracking-wider text-slate-300"
                >
                  Pack Title
                </label>
                <input
                  ref={titleInputRef}
                  id="publish-pack-title"
                  type="text"
                  maxLength={48}
                  required
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  placeholder="e.g. Midnight Police Squadron"
                  className="w-full min-h-[42px] rounded-xl bg-slate-950 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
                />
              </div>

              <div className="space-y-1">
                <label
                  htmlFor="publish-pack-author"
                  className="block text-[11px] font-display font-bold uppercase tracking-wider text-slate-300"
                >
                  Your Name / Nickname
                </label>
                <input
                  id="publish-pack-author"
                  type="text"
                  maxLength={24}
                  required
                  value={authorName}
                  onChange={(e) => setAuthorName(e.target.value)}
                  placeholder="e.g. Dad, Maya, CaptainSam"
                  className="w-full min-h-[42px] rounded-xl bg-slate-950 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
                />
              </div>

              <div className="space-y-1">
                <label
                  htmlFor="publish-pack-description"
                  className="block text-[11px] font-display font-bold uppercase tracking-wider text-slate-300"
                >
                  Short Description
                </label>
                <textarea
                  id="publish-pack-description"
                  rows={2}
                  maxLength={140}
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  placeholder="What makes this car pack fun to race?"
                  className="w-full rounded-xl bg-slate-950 border border-slate-700 px-3 py-2 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400 resize-none"
                />
              </div>

              <div className="space-y-1.5">
                <div className="flex items-center justify-between text-[11px]">
                  <span className="font-display font-bold uppercase tracking-wider text-slate-300">
                    Tags (up to 4)
                  </span>
                  <span className="text-slate-400">{selectedTags.length}/4</span>
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {SELECTABLE_TAGS.map((tag) => {
                    const active = selectedTags.includes(tag);
                    return (
                      <button
                        key={tag}
                        type="button"
                        aria-pressed={active}
                        onClick={() => toggleTag(tag)}
                        className={`min-h-[34px] px-2.5 rounded-lg border text-[11px] font-display font-bold cursor-pointer transition-colors ${
                          active
                            ? 'bg-sky-600 border-sky-400 text-white'
                            : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                        }`}
                      >
                        #{tag}
                      </button>
                    );
                  })}
                </div>
              </div>

              {errorMsg && (
                <div
                  role="alert"
                  className="rounded-xl bg-red-950/60 border border-red-500/50 px-3 py-2 text-xs text-red-200"
                >
                  {errorMsg}
                </div>
              )}

              <div className={jsonSectionClasses}>
                <div className="flex items-center justify-between text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
                  <span>{cloudAvailable ? 'Share Offline (JSON)' : 'Export & Share Offline'}</span>
                  {!cloudAvailable && <span className="text-amber-300">Recommended</span>}
                </div>
                <div className="grid grid-cols-2 gap-2">
                  <button
                    type="button"
                    data-testid="copy-pack-json-btn"
                    disabled={slots.length === 0}
                    onClick={() => void handleCopyJson()}
                    className={jsonButtonClasses}
                  >
                    {copiedJson ? (
                      <Check className="w-4 h-4 text-emerald-300" />
                    ) : (
                      <Copy className="w-4 h-4" />
                    )}
                    <span>{copiedJson ? 'Copied JSON' : 'Copy Pack JSON'}</span>
                  </button>
                  <button
                    type="button"
                    data-testid="download-pack-json-btn"
                    disabled={slots.length === 0}
                    onClick={handleDownloadJson}
                    className={secondaryJsonButtonClasses}
                  >
                    <Download className="w-4 h-4" />
                    <span>Download JSON</span>
                  </button>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-2 pt-1">
                <button
                  type="button"
                  onClick={onClose}
                  className="min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-slate-200 cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={submitting || !cloudAvailable || slots.length === 0}
                  className="min-h-[44px] rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-50 text-xs font-display font-bold text-white flex items-center justify-center gap-1.5 cursor-pointer"
                >
                  <UploadCloud className="w-4 h-4" />
                  <span>{submitting ? 'Publishing...' : 'Publish'}</span>
                </button>
              </div>
            </form>
          )}
        </div>
      </div>
    </div>
  );
}
