import { Check, CloudOff, Copy, Globe, UploadCloud, X } from 'lucide-react';
import { useMemo, useState } from 'react';
import { getCloudAvailability, publishCommunityScene } from '../../cloud';
import { getEventMeta, getFinaleMeta, getStageMeta, resolveScene } from '../../storage';
import type { Scene } from '../../types';

export interface PublishShowModalProps {
  scene: Scene;
  onClose: () => void;
  onPublished?: (id: string) => void;
}

const AUTHOR_STORAGE_KEY = 'playhouse-author-name-v1';
const SELECTABLE_TAGS = ['police', 'sunset', 'night', 'stunts', 'water', 'chill'] as const;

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

export function PublishShowModal({ scene, onClose, onPublished }: PublishShowModalProps) {
  const resolved = useMemo(() => resolveScene(scene), [scene]);
  const [title, setTitle] = useState(scene.name);
  const [authorName, setAuthorName] = useState(() => readSavedAuthorName());
  const [description, setDescription] = useState(scene.description ?? '');
  const [selectedTags, setSelectedTags] = useState<string[]>(() => {
    const initial = new Set<string>();
    for (const tag of scene.tags ?? []) {
      const lower = tag.toLowerCase();
      if ((SELECTABLE_TAGS as readonly string[]).includes(lower) && initial.size < 4) {
        initial.add(lower);
      }
    }
    return Array.from(initial);
  });
  const [submitting, setSubmitting] = useState(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [publishedId, setPublishedId] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);

  const availability = getCloudAvailability();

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

  const handlePublish = async (e: React.FormEvent) => {
    e.preventDefault();
    setErrorMsg(null);
    const trimmedAuthor = authorName.trim();
    if (trimmedAuthor) {
      saveAuthorName(trimmedAuthor);
    }

    setSubmitting(true);
    const result = await publishCommunityScene({
      scene,
      title,
      authorName: trimmedAuthor,
      description,
      tags: selectedTags,
    });
    setSubmitting(false);

    if ('error' in result) {
      setErrorMsg(result.error);
      return;
    }

    setPublishedId(result.id);
    onPublished?.(result.id);
  };

  const shareUrl = publishedId
    ? `${typeof window !== 'undefined' ? `${window.location.origin}${window.location.pathname}` : '/'}?scene=${encodeURIComponent(publishedId)}`
    : '';

  const handleCopyShareUrl = async () => {
    if (!shareUrl) return;
    try {
      await navigator.clipboard?.writeText(shareUrl);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      setCopied(false);
    }
  };

  const stageLabel = getStageMeta(resolved.stage.id)?.name ?? resolved.stage.id;
  const eventLabel = getEventMeta(resolved.event.id)?.name ?? resolved.event.id;
  const finaleLabel = getFinaleMeta(resolved.finale.id)?.name ?? resolved.finale.id;

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Publish Scene to Community"
      data-testid="publish-show-modal"
      className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-950/75 backdrop-blur-sm"
    >
      <div className="w-full max-w-md rounded-2xl bg-slate-900 border border-white/15 text-slate-100 shadow-2xl overflow-hidden">
        <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <Globe className="w-4 h-4 text-[#FF5A0A]" />
            <h2 className="font-display font-bold text-sm tracking-wide text-white">
              Publish to Community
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
          <div className="flex flex-wrap items-center gap-1.5 rounded-xl bg-slate-950/80 border border-slate-800 px-3 py-2 text-[11px] font-semibold">
            <span className="text-sky-300">{stageLabel}</span>
            <span className="text-slate-600">·</span>
            <span className="text-slate-200">{eventLabel}</span>
            <span className="text-slate-600">·</span>
            <span className="text-amber-300">{finaleLabel}</span>
            <span className="text-slate-600">·</span>
            <span className="text-slate-200">{resolved.carCount} cars</span>
          </div>

          {publishedId ? (
            <div className="space-y-3" data-testid="publish-success">
              <div className="rounded-xl bg-emerald-950/60 border border-emerald-500/50 p-3 space-y-1">
                <div className="font-display font-bold text-sm text-emerald-200 flex items-center gap-1.5">
                  <Check className="w-4 h-4" />
                  <span>Published to Community!</span>
                </div>
                <p className="text-xs text-emerald-100/80">
                  Share this link so anyone can launch your scene in one tap:
                </p>
              </div>

              <div className="flex items-center gap-2">
                <input
                  type="text"
                  readOnly
                  aria-label="Shareable Scene URL"
                  value={shareUrl}
                  className="flex-1 min-h-[42px] rounded-xl bg-slate-950 border border-slate-700 px-3 text-xs font-mono text-sky-200 focus:outline-none"
                />
                <button
                  type="button"
                  onClick={() => void handleCopyShareUrl()}
                  className="min-h-[42px] px-3 rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white flex items-center gap-1.5 shrink-0 cursor-pointer"
                >
                  {copied ? <Check className="w-4 h-4" /> : <Copy className="w-4 h-4" />}
                  <span>{copied ? 'Copied' : 'Copy Link'}</span>
                </button>
              </div>

              <button
                type="button"
                onClick={onClose}
                className="w-full min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-white cursor-pointer"
              >
                Done
              </button>
            </div>
          ) : (
            <form onSubmit={(e) => void handlePublish(e)} className="space-y-3.5">
              {availability === 'unconfigured' && (
                <div className="rounded-xl bg-amber-950/40 border border-amber-500/40 px-3 py-2 text-[11px] text-amber-200 flex items-start gap-2">
                  <CloudOff className="w-4 h-4 shrink-0 mt-0.5" />
                  <span>
                    Firebase keys are not configured yet. Configure{' '}
                    <code className="text-amber-100">VITE_FIREBASE_*</code> in{' '}
                    <code className="text-amber-100">.env</code> to publish online.
                  </span>
                </div>
              )}

              <div className="space-y-1">
                <label
                  htmlFor="publish-show-title"
                  className="block text-[11px] font-display font-bold uppercase tracking-wider text-slate-300"
                >
                  Scene Title
                </label>
                <input
                  id="publish-show-title"
                  type="text"
                  maxLength={48}
                  required
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  placeholder="e.g. Sunset Police Ocean Splash"
                  className="w-full min-h-[42px] rounded-xl bg-slate-950 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
                />
              </div>

              <div className="space-y-1">
                <label
                  htmlFor="publish-author-name"
                  className="block text-[11px] font-display font-bold uppercase tracking-wider text-slate-300"
                >
                  Your Name / Nickname
                </label>
                <input
                  id="publish-author-name"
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
                  htmlFor="publish-description"
                  className="block text-[11px] font-display font-bold uppercase tracking-wider text-slate-300"
                >
                  Short Description
                </label>
                <textarea
                  id="publish-description"
                  rows={2}
                  maxLength={140}
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  placeholder="What makes this scene fun to watch?"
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
                  disabled={submitting}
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
