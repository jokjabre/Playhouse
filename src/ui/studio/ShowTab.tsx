import { Download, Globe, RotateCcw, Save, Trash2, Tv, Upload } from 'lucide-react';
import { useRef, useState } from 'react';
import { parseShowPresetJson, serializeShowPreset } from '../../storage';
import type { ShowPreset } from '../../types';
import { SeedLockControl } from './SeedLockControl';

interface ShowTabProps {
  activeShow: ShowPreset;
  savedShows: ShowPreset[];
  currentSeed: number;
  onToggleSeedLock: () => void;
  onApplySeed: (seed: number) => void;
  onReplaySeed: () => void;
  onLoadShow: (preset: ShowPreset) => void;
  onSaveShowAs: (name: string) => void;
  onDeleteShow: (id: string) => void;
  onResetFactory: () => void;
  onOpenPublishModal?: () => void;
  onSendToTv?: (preset: ShowPreset) => void;
  savedTvRoomCode?: string | null;
}

export function ShowTab({
  activeShow,
  savedShows,
  currentSeed,
  onToggleSeedLock,
  onApplySeed,
  onReplaySeed,
  onLoadShow,
  onSaveShowAs,
  onDeleteShow,
  onResetFactory,
  onOpenPublishModal,
  onSendToTv,
  savedTvRoomCode,
}: ShowTabProps) {
  const [nameInput, setNameInput] = useState(activeShow.builtIn ? '' : activeShow.name);
  const [confirmFactory, setConfirmFactory] = useState(false);
  const [importMessage, setImportMessage] = useState<string | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const handleSave = () => {
    const trimmed = nameInput.trim();
    if (!trimmed) return;
    onSaveShowAs(trimmed);
    setImportMessage(`Saved "${trimmed}"`);
  };

  const handleExport = () => {
    const json = serializeShowPreset(activeShow);
    const blob = new Blob([json], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    const safeName = activeShow.name.toLowerCase().replace(/[^a-z0-9]+/g, '-') || 'show-preset';
    link.href = url;
    link.download = `${safeName}.playhouse.json`;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
    setImportMessage('Exported JSON preset');
  };

  const handleImportFile = (file: File) => {
    const reader = new FileReader();
    reader.onload = () => {
      const text = typeof reader.result === 'string' ? reader.result : '';
      const parsed = parseShowPresetJson(text);
      if (!parsed) {
        setImportMessage('Import failed: invalid Show Preset JSON');
        return;
      }
      onLoadShow(parsed);
      setImportMessage(`Loaded "${parsed.name}"`);
    };
    reader.readAsText(file);
  };

  return (
    <div className="space-y-4">
      <SeedLockControl
        currentSeed={currentSeed}
        lockedSeed={activeShow.lockedSeed}
        onToggleLock={onToggleSeedLock}
        onApplySeed={onApplySeed}
        onReplaySeed={onReplaySeed}
      />

      {/* Save Preset */}
      <div className="rounded-xl bg-slate-900/80 border border-slate-700/80 p-3 space-y-2.5">
        <div className="text-[11px] font-display font-bold uppercase tracking-wider text-slate-300">
          Save Show Preset
        </div>
        <div className="flex items-center gap-2">
          <input
            type="text"
            aria-label="Show Preset Name"
            placeholder="Name this show..."
            value={nameInput}
            onChange={(e) => setNameInput(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') handleSave();
            }}
            className="flex-1 min-h-[40px] rounded-lg bg-slate-950 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-400"
          />
          <button
            type="button"
            onClick={handleSave}
            disabled={!nameInput.trim()}
            className="min-h-[40px] px-3 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-40 text-xs font-display font-bold text-white flex items-center gap-1.5 cursor-pointer"
          >
            <Save className="w-3.5 h-3.5" />
            <span>Save</span>
          </button>
        </div>

        {!activeShow.builtIn && (
          <button
            type="button"
            onClick={() => {
              onSaveShowAs(activeShow.name);
              setImportMessage(`Updated "${activeShow.name}"`);
            }}
            className="w-full min-h-[38px] rounded-lg bg-sky-600/25 hover:bg-sky-600/35 border border-sky-400/40 text-xs font-semibold text-sky-200 cursor-pointer"
          >
            Update &ldquo;{activeShow.name}&rdquo;
          </button>
        )}
      </div>

      {/* JSON Export / Import */}
      <div className="grid grid-cols-2 gap-2">
        <button
          type="button"
          onClick={handleExport}
          className="min-h-[42px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 cursor-pointer"
        >
          <Download className="w-4 h-4 text-sky-300" />
          <span>Export JSON</span>
        </button>

        <button
          type="button"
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

      {onSendToTv && (
        <button
          type="button"
          data-testid="studio-send-to-tv-button"
          onClick={() => onSendToTv(activeShow)}
          className="w-full min-h-[44px] rounded-xl bg-emerald-600/25 hover:bg-emerald-600/35 border border-emerald-400/50 text-xs font-display font-bold text-emerald-100 flex items-center justify-center gap-2 whitespace-nowrap cursor-pointer transition-colors"
        >
          <Tv className="w-4 h-4 text-emerald-300 shrink-0" />
          <span>{savedTvRoomCode ? `Send to TV (${savedTvRoomCode})` : 'Send to TV'}</span>
        </button>
      )}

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

      {importMessage && (
        <div className="rounded-lg bg-slate-800/90 border border-slate-600 px-3 py-2 text-[11px] text-sky-200">
          {importMessage}
        </div>
      )}

      {/* User Saved Shows List */}
      {savedShows.length > 0 && (
        <div className="space-y-1.5 pt-2 border-t border-slate-700/80">
          <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            My Saved Shows ({savedShows.length})
          </div>
          {savedShows.map((preset) => (
            <div
              key={preset.id}
              className="flex items-center justify-between gap-2 rounded-xl bg-slate-800/75 border border-slate-700 px-3 py-2"
            >
              <button
                type="button"
                onClick={() => onLoadShow(preset)}
                className="flex-1 min-w-0 text-left cursor-pointer"
              >
                <div className="text-xs font-display font-bold text-white truncate">
                  {preset.name}
                </div>
                <div className="text-[10px] text-slate-400">
                  {preset.carCount} cars · {preset.lightingMode} · {preset.fleetId}
                </div>
              </button>
              <button
                type="button"
                aria-label={`Delete saved show ${preset.name}`}
                onClick={() => onDeleteShow(preset.id)}
                className="min-w-[36px] min-h-[36px] rounded-lg bg-slate-900 hover:bg-red-950/70 flex items-center justify-center text-slate-400 hover:text-red-300 cursor-pointer"
              >
                <Trash2 className="w-3.5 h-3.5" />
              </button>
            </div>
          ))}
        </div>
      )}

      {/* Immutable Factory Reset */}
      <div className="pt-3 border-t border-slate-700/80">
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
                onClick={() => {
                  onResetFactory();
                  setConfirmFactory(false);
                  setImportMessage('Restored Factory Defaults');
                }}
                className="min-h-[38px] rounded-lg bg-red-600 hover:bg-red-500 text-xs font-display font-bold text-white cursor-pointer"
              >
                Confirm Reset
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
