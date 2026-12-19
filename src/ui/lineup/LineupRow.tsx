import { ChevronDown, ChevronUp, Pencil } from 'lucide-react';
import type { ReactNode } from 'react';

export interface LineupRowProps {
  id: string;
  label: string;
  summary: string;
  open: boolean;
  onToggle: () => void;
  onEdit?: () => void;
  editLabel?: string;
  children: ReactNode;
}

export function LineupRow({
  id,
  label,
  summary,
  open,
  onToggle,
  onEdit,
  editLabel,
  children,
}: LineupRowProps) {
  const panelId = `lineup-row-panel-${id}`;
  const resolvedEditLabel = editLabel ?? `Edit ${label} in Workshop`;

  return (
    <div
      className={`rounded-xl border transition-colors ${
        open
          ? 'bg-slate-900/90 border-[#FF5A0A]/45'
          : 'bg-slate-900/75 border-white/10 hover:border-white/20'
      }`}
    >
      <div className="flex items-center gap-1 pr-1.5">
        <button
          type="button"
          data-testid={`lineup-row-${id}`}
          aria-expanded={open}
          aria-controls={panelId}
          onClick={onToggle}
          className="flex-1 min-w-0 min-h-[46px] px-3 py-2 flex items-center justify-between gap-2 text-left cursor-pointer"
        >
          <div className="min-w-0">
            <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400 leading-tight">
              {label}
            </div>
            <div className="text-xs font-semibold text-slate-100 truncate leading-snug mt-0.5">
              {summary}
            </div>
          </div>

          {open ? (
            <ChevronUp className="w-4 h-4 text-[#FF9B6A] shrink-0" />
          ) : (
            <ChevronDown className="w-4 h-4 text-slate-400 shrink-0" />
          )}
        </button>

        {onEdit && (
          <button
            type="button"
            data-testid={`lineup-row-${id}-edit`}
            aria-label={resolvedEditLabel}
            title={resolvedEditLabel}
            onClick={onEdit}
            className="min-w-[36px] min-h-[36px] rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-white/10 text-slate-300 hover:text-white flex items-center justify-center shrink-0 cursor-pointer transition-colors"
          >
            <Pencil className="w-3.5 h-3.5" />
          </button>
        )}
      </div>

      {open && (
        <div id={panelId} className="px-3 pb-3 pt-2.5 border-t border-white/10">
          {children}
        </div>
      )}
    </div>
  );
}
