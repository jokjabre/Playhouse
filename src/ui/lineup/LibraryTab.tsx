import {
  BookmarkPlus,
  Download,
  Globe,
  Save,
  Tv,
  Upload,
  X,
} from 'lucide-react';
import { useRef, useState } from 'react';
import { parseShowPresetJson, serializeShowPreset } from '../../storage';
import type { ShowPreset } from '../../types';
import { CommunityBrowser } from '../community/CommunityBrowser';
import { ShowPresetList } from '../controls/ShowPresetList';

export type LibrarySubTabId = 'my-shows' | 'community';

export interface LibraryTabProps {
  activeShow: ShowPreset;
  allPresets: ShowPreset[];
  favoriteIds: string[];
  autoVariety: boolean;
  initialSubTab?: LibrarySubTabId;
  onSelectPreset: (preset: ShowPreset) => void;
  onSaveShowAs: (name: string) => void;
  onDeletePreset: (id: string) => void;
  onToggleFavorite: (id: string) => void;
  onToggleAutoVariety: (value: boolean) => void;
  onOpenPublishModal?: () => void;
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

export function LibraryTab({
  activeShow,
  allPresets,
  favoriteIds,
  autoVariety,
  initialSubTab = 'my-shows',
  onSelectPreset,
  onSaveShowAs,
  onDeletePreset,
  onToggleFavorite,
  onToggleAutoVariety,
  onOpenPublishModal,
}: LibraryTabProps) {
  const [subTab, setSubTab] = useState<LibrarySubTabId>(initialSubTab);
  const [nameInput, setNameInput] = useState(activeShow.builtIn ? '' : activeShow.name);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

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

  return (
    <div className="space-y-4">
      {/* Sub-toggle: My Shows | Community */}
      <div
        role="tablist"
        aria-label="Library Sources"
        className="p-1 rounded-xl bg-slate-950/60 border border-white/10 grid grid-cols-2 gap-1"
      >
        <button
          type="button"
          role="tab"
          data-testid="shows-tab-my-shows"
          aria-selected={subTab === 'my-shows'}
          onClick={() => setSubTab('my-shows')}
          className={`min-h-[38px] rounded-lg text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
            subTab === 'my-shows'
              ? 'bg-[#FF5A0A] text-white shadow-sm'
              : 'text-slate-300 hover:bg-slate-800/80 hover:text-white'
          }`}
        >
          <BookmarkPlus className="w-3.5 h-3.5" />
          <span>My Shows</span>
        </button>

        <button
          type="button"
          role="tab"
          data-testid="shows-tab-community"
          aria-selected={subTab === 'community'}
          onClick={() => setSubTab('community')}
          className={`min-h-[38px] rounded-lg text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
            subTab === 'community'
              ? 'bg-[#FF5A0A] text-white shadow-sm'
              : 'text-slate-300 hover:bg-slate-800/80 hover:text-white'
          }`}
        >
          <Globe className="w-3.5 h-3.5" />
          <span>Community</span>
        </button>
      </div>

      {subTab === 'community' ? (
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

          {/* Auto-Variety Toggle */}
          <section className="flex items-center justify-between rounded-xl border border-slate-700/80 bg-slate-800/60 p-3">
            <div className="space-y-0.5 pr-3">
              <div className="text-xs font-semibold text-white flex items-center gap-1.5">
                <Tv className="w-3.5 h-3.5 text-amber-400 shrink-0" />
                <span>Auto-Variety</span>
              </div>
              <p className="text-[11px] text-slate-300 leading-snug">
                Rotates shows automatically between rounds.
              </p>
            </div>
            <button
              type="button"
              role="switch"
              data-testid="lineup-auto-variety-toggle"
              aria-label="Auto-Variety"
              aria-checked={autoVariety}
              onClick={() => onToggleAutoVariety(!autoVariety)}
              className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors focus:outline-none focus:ring-2 focus:ring-[#FF5A0A] cursor-pointer ${
                autoVariety ? 'bg-[#FF5A0A]' : 'bg-slate-700'
              }`}
            >
              <span
                className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${
                  autoVariety ? 'translate-x-6' : 'translate-x-1'
                }`}
              />
            </button>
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
          </section>
        </div>
      )}
    </div>
  );
}
