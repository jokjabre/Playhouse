import { Save, X } from 'lucide-react';
import { type FormEvent, useEffect, useState } from 'react';
import type { Scene } from '../../types';
import { SceneVisualCard } from '../scenes/SceneVisualCard';

export interface SceneSaveBarProps {
  activeScene: Scene;
  isModified: boolean;
  onSaveScene: (name: string) => void;
}

export function SceneSaveBar({ activeScene, isModified, onSaveScene }: SceneSaveBarProps) {
  const [isNaming, setIsNaming] = useState(false);
  const [nameDraft, setNameDraft] = useState('');

  useEffect(() => {
    setIsNaming(false);
    setNameDraft('');
  }, [isModified, activeScene.id]);

  const handleSubmit = (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const trimmed = nameDraft.trim();
    if (!trimmed) return;
    onSaveScene(trimmed);
    setIsNaming(false);
    setNameDraft('');
  };

  return (
    <div
      data-testid="scene-save-bar"
      className="px-4 py-3 border-t border-white/10 bg-slate-950/85 space-y-2.5 shrink-0"
    >
      {/* Live Mini Scene Card Preview */}
      <SceneVisualCard scene={activeScene} size="mini" />

      {isNaming ? (
        <form onSubmit={handleSubmit} className="flex items-center gap-1.5">
          <input
            type="text"
            data-testid="scene-save-as-input"
            aria-label="Scene name"
            placeholder="Name this scene..."
            autoFocus
            value={nameDraft}
            onChange={(e) => setNameDraft(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Escape') {
                e.stopPropagation();
                setIsNaming(false);
                setNameDraft('');
              }
            }}
            className="flex-1 min-w-0 min-h-[38px] rounded-xl bg-slate-900 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-[#FF5A0A]"
          />
          <button
            type="submit"
            data-testid="scene-save-as-confirm"
            disabled={!nameDraft.trim()}
            className="min-h-[38px] px-3 rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-40 text-xs font-display font-bold text-white inline-flex items-center gap-1.5 shrink-0 cursor-pointer"
          >
            <Save className="w-3.5 h-3.5" />
            <span>Save</span>
          </button>
          <button
            type="button"
            data-testid="scene-save-as-cancel"
            aria-label="Cancel Save As"
            onClick={() => {
              setIsNaming(false);
              setNameDraft('');
            }}
            className="min-w-[38px] min-h-[38px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 text-slate-300 hover:text-white flex items-center justify-center shrink-0 cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </form>
      ) : (
        <div className="flex items-center justify-between gap-2">
          <div className="min-w-0">
            {isModified ? (
              <span
                data-testid="scene-modified-indicator"
                className="inline-flex items-center gap-1.5 text-xs font-semibold text-amber-300"
              >
                <span className="w-2 h-2 rounded-full bg-amber-400" aria-hidden="true" />
                <span>Unsaved changes</span>
              </span>
            ) : (
              <span className="text-[11px] text-slate-400 truncate block">
                {activeScene.builtIn ? 'Built-in scene' : 'Saved to My Scenes'}
              </span>
            )}
          </div>

          <div className="flex items-center gap-1.5 shrink-0">
            {!activeScene.builtIn && isModified && (
              <button
                type="button"
                data-testid="scene-save-button"
                onClick={() => onSaveScene(activeScene.name)}
                className="min-h-[36px] px-3 rounded-xl bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white inline-flex items-center gap-1.5 cursor-pointer transition-colors"
              >
                <Save className="w-3.5 h-3.5" />
                <span>Save</span>
              </button>
            )}
            <button
              type="button"
              data-testid="scene-save-as-button"
              onClick={() => {
                setNameDraft(activeScene.builtIn ? '' : `${activeScene.name} Copy`);
                setIsNaming(true);
              }}
              className={`min-h-[36px] px-3 rounded-xl text-xs font-display font-bold inline-flex items-center gap-1.5 cursor-pointer transition-colors ${
                activeScene.builtIn && isModified
                  ? 'bg-[#FF5A0A] hover:bg-[#FF7029] text-white'
                  : 'bg-slate-800 hover:bg-slate-700 border border-slate-600/80 text-slate-100'
              }`}
            >
              <Save className="w-3.5 h-3.5" />
              <span>Save As…</span>
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
