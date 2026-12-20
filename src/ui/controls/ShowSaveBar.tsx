import { Save, X } from 'lucide-react';
import { type FormEvent, useEffect, useState } from 'react';

export interface ShowSaveBarProps {
  showId: string;
  showName: string;
  builtIn: boolean;
  isModified: boolean;
  onSaveShow: (name: string) => void;
  variant?: 'footer' | 'inline';
}

export function ShowSaveBar({
  showId,
  showName,
  builtIn,
  isModified,
  onSaveShow,
  variant = 'footer',
}: ShowSaveBarProps) {
  const [isNaming, setIsNaming] = useState(false);
  const [nameDraft, setNameDraft] = useState('');

  useEffect(() => {
    setIsNaming(false);
    setNameDraft('');
  }, [isModified, showId]);

  if (!isModified) return null;

  const handleSubmit = (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const trimmed = nameDraft.trim();
    if (!trimmed) return;
    onSaveShow(trimmed);
    setIsNaming(false);
    setNameDraft('');
  };

  const modifiedIndicator = (
    <span
      data-testid="show-modified-indicator"
      className="inline-flex items-center gap-1.5 text-xs font-medium text-amber-300 shrink-0"
    >
      <span className="text-amber-400" aria-hidden="true">
        ●
      </span>
      <span>Modified</span>
    </span>
  );

  const containerClass =
    variant === 'footer'
      ? 'px-4 py-3 border-t border-white/10 bg-slate-950/70 shrink-0'
      : 'px-4 py-2 border-b border-white/10 bg-slate-950/55 shrink-0';

  return (
    <div data-testid="show-save-bar" className={containerClass}>
      {builtIn && isNaming ? (
        <form onSubmit={handleSubmit} className="space-y-2">
          <div className="flex items-center justify-between gap-2">
            {modifiedIndicator}
            <span className="text-[11px] text-slate-400 truncate">
              Save copy of &ldquo;{showName}&rdquo;
            </span>
          </div>
          <div className="flex items-center gap-2">
            <input
              type="text"
              data-testid="show-save-as-input"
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
              className="flex-1 min-w-0 min-h-[38px] rounded-lg bg-slate-900 border border-slate-700 px-3 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-[#FF5A0A]"
            />
            <button
              type="submit"
              data-testid="show-save-as-confirm"
              disabled={!nameDraft.trim()}
              className="min-h-[38px] px-3 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] disabled:opacity-40 text-xs font-display font-bold text-white flex items-center gap-1.5 shrink-0 cursor-pointer"
            >
              <Save className="w-3.5 h-3.5" />
              <span>Save</span>
            </button>
            <button
              type="button"
              data-testid="show-save-as-cancel"
              aria-label="Cancel Save as"
              onClick={() => {
                setIsNaming(false);
                setNameDraft('');
              }}
              className="min-w-[38px] min-h-[38px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600/80 text-slate-300 hover:text-white flex items-center justify-center shrink-0 cursor-pointer"
            >
              <X className="w-4 h-4" />
            </button>
          </div>
        </form>
      ) : (
        <div className="flex items-center justify-between gap-3">
          {modifiedIndicator}
          {builtIn ? (
            <button
              type="button"
              data-testid="show-save-as-button"
              onClick={() => {
                setNameDraft('');
                setIsNaming(true);
              }}
              className="min-h-[36px] px-3.5 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white flex items-center gap-1.5 shrink-0 cursor-pointer"
            >
              <Save className="w-3.5 h-3.5" />
              <span>Save as…</span>
            </button>
          ) : (
            <button
              type="button"
              data-testid="show-save-button"
              onClick={() => onSaveShow(showName)}
              className="min-h-[36px] px-3.5 rounded-lg bg-[#FF5A0A] hover:bg-[#FF7029] text-xs font-display font-bold text-white flex items-center gap-1.5 shrink-0 cursor-pointer"
            >
              <Save className="w-3.5 h-3.5" />
              <span>Save</span>
            </button>
          )}
        </div>
      )}
    </div>
  );
}
