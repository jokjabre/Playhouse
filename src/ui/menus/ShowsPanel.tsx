import {
  BookmarkPlus,
  Download,
  Globe,
  Layers,
  RotateCcw,
  Save,
  Upload,
  X,
} from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { parseShowPresetJson, serializeShowPreset } from '../../storage';
import type { ShowPreset } from '../../types';
import { CommunityBrowser } from '../community/CommunityBrowser';
import { ShowPresetList } from '../controls/ShowPresetList';

export type ShowsPanelTabId = 'my-shows' | 'community';

export interface ShowsPanelProps {
  activeShow: ShowPreset;
  allPresets: ShowPreset[];
  favoriteIds: string[];
  initialTab?: ShowsPanelTabId;
  onSelectPreset: (preset: ShowPreset) => void;
  onSaveShowAs: (name: string) => void;
  onDeletePreset: (id: string) => void;
  onToggleFavorite: (id: string) => void;
  onResetFactory: () => void;
  onOpenPublishModal?: () => void;
  onClose: () => void;
}

function downloadShowPresetJson(preset: ShowPreset): void {
  const json = serializeShowPreset(preset);
  const blob = new Blob([json], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  const safeName = preset.name.toLowerCase().replace(/[^a-z0-9]+/g, '-') || 'show-preset';
  link.href = url;
  link.download = `${safeName}.playhouse.json`;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
}

export function ShowsPanel({
  activeShow,
  allPresets,
  favoriteIds,
  initialTab = 'my-shows',
  onSelectPreset,
  onSaveShowAs,
  onDeletePreset,
  onToggleFavorite,
  onResetFactory,
  onOpenPublishModal,
  onClose,
}: ShowsPanelProps) {
  const [activeTab, setActiveTab] = useState<ShowsPanelTabId>(initialTab);
  const [nameInput, setNameInput] = useState(activeShow.builtIn ? '' : activeShow.name);
  const [confirmFactory, setConfirmFactory] = useState(false);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [onClose]);

  const handleSaveAs = () => {
    const trimmed = nameInput.trim();
    if (!trimmed) return;
    onSaveShowAs(trimmed);
    setStatusMessage(`Saved "${trimmed}"`);
  };

  const handleUpdateActive = () => {
    if (activeShow.builtIn) return;
    onSaveShowAs(activeShow.name);
    setStatusMessage(`Updated "${activeShow.name}"`);
  };

  const handleExport = () => {
    downloadShowPresetJson(activeShow);
    setStatusMessage(`Exported "${activeShow.name}" as JSON`);
  };

  const handleImportFile = (file: File) => {
    const reader = new FileReader();
    reader.onload = () => {
      const text = typeof reader.result === 'string' ? reader.result : '';
      const parsed = parseShowPresetJson(text);
      if (!parsed) {
        setStatusMessage('Import failed: invalid Show Preset JSON');
        return;
      }
      onSelectPreset(parsed);
      setStatusMessage(`Loaded "${parsed.name}"`);
    };
    reader.readAsText(file);
  };

  const handleConfirmReset = () => {
    onResetFactory();
    setConfirmFactory(false);
    setStatusMessage('Restored Factory Defaults');
  };

  return (
    <>
      {/* Backdrop */}
      <div
        className="fixed inset-0 z-20 bg-slate-950/45 backdrop-blur-[2px]"
        aria-hidden="true"
        onClick={onClose}
      />

      {/* Wide Left Slide-Over */}
      <aside
        role="dialog"
        aria-modal="true"
        aria-label="Shows and Community"
        data-testid="shows-panel"
        className="fixed inset-y-0 left-0 z-30 w-full md:w-[560px] lg:w-[640px] border-r border-white/15 text-slate-100 shadow-2xl flex flex-col safe-area-inset"
        style={{ backgroundColor: 'rgba(15, 23, 42, 0.94)' }}
      >
        {/* Header */}
        <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-3 shrink-0">
          <div className="flex items-center gap-2.5 min-w-0">
            <div className="w-8 h-8 rounded-xl bg-[#FF5A0A]/15 border border-[#FF5A0A]/35 flex items-center justify-center text-[#FF5A0A] shrink-0">
              <Layers className="w-4 h-4" />
            </div>
            <div className="min-w-0">
              <h2 className="font-display font-bold text-base tracking-wide text-white truncate">
                Shows &amp; Community
              </h2>
              <p className="text-[11px] text-slate-400 truncate">
                Active: <span className="text-slate-200 font-medium">{activeShow.name}</span>
              </p>
            </div>
          </div>

          <button
            type="button"
            data-testid="shows-panel-close"
            data-tv-autofocus="true"
            aria-label="Close Shows and Community"
            title="Close"
            onClick={onClose}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Top Tab Bar */}
        <div
          role="tablist"
          aria-label="Shows and Community Sections"
          className="px-4 py-2 border-b border-white/10 grid grid-cols-2 gap-2 shrink-0"
        >
          <button
            type="button"
            role="tab"
            data-testid="shows-tab-my-shows"
            aria-selected={activeTab === 'my-shows'}
            onClick={() => setActiveTab('my-shows')}
            className={`min-h-[40px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              activeTab === 'my-shows'
                ? 'bg-[#FF5A0A] text-white shadow-sm'
                : 'bg-slate-800/80 text-slate-300 hover:bg-slate-700 hover:text-white'
            }`}
          >
            <BookmarkPlus className="w-3.5 h-3.5" />
            <span>My Shows</span>
          </button>

          <button
            type="button"
            role="tab"
            data-testid="shows-tab-community"
            aria-selected={activeTab === 'community'}
            onClick={() => setActiveTab('community')}
            className={`min-h-[40px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              activeTab === 'community'
                ? 'bg-[#FF5A0A] text-white shadow-sm'
                : 'bg-slate-800/80 text-slate-300 hover:bg-slate-700 hover:text-white'
            }`}
          >
            <Globe className="w-3.5 h-3.5" />
            <span>Community</span>
          </button>
        </div>

        {/* Scrollable Body */}
        <div className="flex-1 overflow-y-auto px-4 py-4">
          {activeTab === 'community' ? (
            <CommunityBrowser
              compact={false}
              favoriteIds={favoriteIds}
              onToggleFavorite={onToggleFavorite}
              onPlayPreset={(preset) => onSelectPreset(preset)}
            />
          ) : (
            <div className="space-y-4">
              {/* Inline Status / Toast Banner */}
              {statusMessage && (
                <div
                  role="status"
                  data-testid="shows-panel-status"
                  className="rounded-xl bg-sky-950/60 border border-sky-400/40 px-3 py-2 flex items-center justify-between gap-2 text-xs text-sky-100"
                >
                  <span>{statusMessage}</span>
                  <button
                    type="button"
                    aria-label="Dismiss status message"
                    onClick={() => setStatusMessage(null)}
                    className="text-sky-300 hover:text-white p-0.5 cursor-pointer"
                  >
                    <X className="w-3.5 h-3.5" />
                  </button>
                </div>
              )}

              {/* Save / Update Bar */}
              <section className="rounded-xl bg-slate-900/80 border border-slate-700/80 p-3 space-y-2.5">
                <div className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-300">
                  Save Show Preset
                </div>
                <div className="flex flex-wrap sm:flex-nowrap items-center gap-2">
                  <input
                    type="text"
                    aria-label="Show Preset Name"
                    placeholder="Name this show..."
                    value={nameInput}
                    onChange={(e) => setNameInput(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter') handleSaveAs();
                    }}
                    className="flex-1 min-w-[160px] min-h-[40px] rounded-lg bg-slate-950 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
                  />
                  <button
                    type="button"
                    data-testid="shows-save-as-button"
                    onClick={handleSaveAs}
                    disabled={!nameInput.trim()}
                    className="min-h-[40px] px-3.5 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-40 text-xs font-display font-bold text-white flex items-center gap-1.5 shrink-0 cursor-pointer"
                  >
                    <Save className="w-3.5 h-3.5" />
                    <span>Save As</span>
                  </button>
                </div>

                {!activeShow.builtIn && (
                  <button
                    type="button"
                    data-testid="shows-update-active-button"
                    onClick={handleUpdateActive}
                    className="w-full min-h-[38px] rounded-lg bg-sky-600/25 hover:bg-sky-600/35 border border-sky-400/40 text-xs font-semibold text-sky-200 cursor-pointer truncate px-3"
                  >
                    Update &ldquo;{activeShow.name}&rdquo;
                  </button>
                )}
              </section>

              {/* Preset Library */}
              <section className="space-y-2">
                <div className="flex items-center justify-between">
                  <h3 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
                    Preset Library ({allPresets.length})
                  </h3>
                  <span className="text-[10px] text-slate-500">Star favorites to pin on top</span>
                </div>

                <ShowPresetList
                  presets={allPresets}
                  activePresetId={activeShow.id}
                  favoriteIds={favoriteIds}
                  onSelectPreset={(preset) => {
                    onSelectPreset(preset);
                    setStatusMessage(`Loaded "${preset.name}"`);
                  }}
                  onToggleFavorite={onToggleFavorite}
                  onDeletePreset={onDeletePreset}
                />
              </section>

              {/* Share & Portability Footer */}
              <section className="pt-3 border-t border-slate-700/80 space-y-2.5">
                <h3 className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-400">
                  Share &amp; Portability
                </h3>

                <div className="grid grid-cols-2 gap-2">
                  <button
                    type="button"
                    data-testid="shows-export-json-button"
                    onClick={handleExport}
                    className="min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    <Download className="w-4 h-4 text-sky-300" />
                    <span>Export JSON</span>
                  </button>

                  <button
                    type="button"
                    data-testid="shows-import-json-button"
                    onClick={() => fileInputRef.current?.click()}
                    className="min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    <Upload className="w-4 h-4 text-amber-300" />
                    <span>Import JSON</span>
                  </button>
                  <input
                    ref={fileInputRef}
                    type="file"
                    accept="application/json,.json"
                    className="hidden"
                    onChange={(e) => {
                      const file = e.target.files?.[0];
                      if (file) handleImportFile(file);
                      e.target.value = '';
                    }}
                  />
                </div>

                {onOpenPublishModal && (
                  <button
                    type="button"
                    data-testid="publish-to-community-button"
                    onClick={onOpenPublishModal}
                    className="w-full min-h-[44px] rounded-xl bg-sky-600/25 hover:bg-sky-600/35 border border-sky-400/50 text-xs font-display font-bold text-sky-100 flex items-center justify-center gap-2 cursor-pointer transition-colors"
                  >
                    <Globe className="w-4 h-4 text-sky-300" />
                    <span>Publish to Community</span>
                  </button>
                )}

                {/* Immutable Factory Reset */}
                <div className="pt-2 border-t border-slate-800">
                  {!confirmFactory ? (
                    <button
                      type="button"
                      data-testid="factory-reset-button"
                      onClick={() => setConfirmFactory(true)}
                      className="w-full min-h-[44px] rounded-xl bg-slate-800 hover:bg-red-950/60 border border-red-500/40 text-xs font-display font-bold text-red-200 flex items-center justify-center gap-2 cursor-pointer transition-colors"
                    >
                      <RotateCcw className="w-4 h-4" />
                      <span>Reset All to Factory</span>
                    </button>
                  ) : (
                    <div className="rounded-xl bg-red-950/60 border border-red-500/60 p-3 space-y-2">
                      <div className="text-xs font-semibold text-red-100">
                        Restore the default Factory Show Preset?
                      </div>
                      <div className="grid grid-cols-2 gap-2">
                        <button
                          type="button"
                          onClick={() => setConfirmFactory(false)}
                          className="min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-slate-200 cursor-pointer"
                        >
                          Cancel
                        </button>
                        <button
                          type="button"
                          data-testid="factory-reset-confirm"
                          onClick={handleConfirmReset}
                          className="min-h-[38px] rounded-lg bg-red-600 hover:bg-red-500 text-xs font-display font-bold text-white cursor-pointer"
                        >
                          Confirm Reset
                        </button>
                      </div>
                    </div>
                  )}
                </div>
              </section>
            </div>
          )}
        </div>
      </aside>
    </>
  );
}
