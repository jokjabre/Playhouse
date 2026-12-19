import { Eye, Keyboard } from 'lucide-react';

export interface InterfaceSectionProps {
  cleanTvView: boolean;
  onToggleCleanTvView: (value: boolean) => void;
}

interface ShortcutRow {
  keys: string;
  action: string;
  note?: string;
}

// Verified against createViewportInputController in src/rendering/inputController.ts (mounted by GodotViewport).
const KEYBOARD_SHORTCUTS: readonly ShortcutRow[] = [
  { keys: 'P', action: 'Pause / Resume' },
  { keys: 'R', action: 'Restart run' },
  { keys: 'N', action: 'New track' },
  { keys: 'M', action: 'Mute / Unmute' },
  { keys: 'S', action: 'Siren pulse', note: 'Outside Expert drive' },
  { keys: 'C', action: 'Cycle camera' },
  { keys: '1–7', action: 'Camera modes', note: 'Auto, TV, Chase, Front, Flyby, Hood, Custom' },
  { keys: 'H', action: 'Toggle clean mode / HUD' },
  { keys: 'J', action: 'Start / Stop recording' },
  { keys: 'Esc', action: 'Close overlay / Pause' },
];

export function InterfaceSection({
  cleanTvView,
  onToggleCleanTvView,
}: InterfaceSectionProps) {
  return (
    <div className="space-y-4">
      <div className="space-y-0.5">
        <h3 className="text-sm font-display font-bold text-white">Interface</h3>
        <p className="text-[11px] text-slate-400">
          Toolbar auto-hide behavior and quick keyboard shortcuts.
        </p>
      </div>

      {/* Auto-Hide HUD Toggle */}
      <div className="flex items-center justify-between rounded-xl border border-slate-700/80 bg-slate-800/60 p-3">
        <div className="space-y-0.5 pr-3">
          <div className="text-xs font-semibold text-white flex items-center gap-1.5">
            <Eye className="w-3.5 h-3.5 text-sky-400 shrink-0" />
            <span>Auto-Hide HUD</span>
          </div>
          <p className="text-[11px] text-slate-300 leading-snug">
            Fades toolbar after 5 seconds of mouse inactivity.
          </p>
        </div>
        <button
          type="button"
          role="switch"
          aria-checked={cleanTvView}
          onClick={() => onToggleCleanTvView(!cleanTvView)}
          className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors focus:outline-none focus:ring-2 focus:ring-[#FF5A0A] cursor-pointer ${
            cleanTvView ? 'bg-[#FF5A0A]' : 'bg-slate-700'
          }`}
        >
          <span
            className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${
              cleanTvView ? 'translate-x-6' : 'translate-x-1'
            }`}
          />
        </button>
      </div>

      {/* Keyboard Shortcut Cheat-Sheet */}
      <div className="rounded-xl border border-slate-700/80 bg-slate-800/60 overflow-hidden">
        <div className="px-3 py-2.5 border-b border-slate-700/70 flex items-center gap-1.5 text-xs font-semibold text-white">
          <Keyboard className="w-3.5 h-3.5 text-[#FF5A0A] shrink-0" />
          <span>Keyboard Shortcuts</span>
        </div>
        <div className="divide-y divide-slate-700/50">
          {KEYBOARD_SHORTCUTS.map((row) => (
            <div
              key={row.keys}
              className="px-3 py-2 flex items-center justify-between gap-3 text-xs"
            >
              <div className="min-w-0">
                <span className="text-slate-100 font-medium">{row.action}</span>
                {row.note && (
                  <span className="ml-1.5 text-[10px] text-slate-400">({row.note})</span>
                )}
              </div>
              <kbd className="shrink-0 inline-flex items-center justify-center min-w-[2.25rem] px-2 py-0.5 rounded-md bg-slate-900 border border-slate-600/80 font-mono text-[11px] font-bold text-slate-200 shadow-inner">
                {row.keys}
              </kbd>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
