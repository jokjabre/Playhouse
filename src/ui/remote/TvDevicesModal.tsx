import { useEffect } from 'react';
import { X, Tv, Smartphone, Send, Radio, Eye } from 'lucide-react';
import { TvAppDownloadCard } from '../controls/TvAppDownloadCard';
import { PWAInstallButton } from '../controls/PWAInstallButton';

export interface TvDevicesModalProps {
  isOpen: boolean;
  onClose: () => void;
  activeShowName?: string;
  savedTvRoomCode?: string | null;
  remoteRoomCode?: string | null;
  autoVariety: boolean;
  cleanTvView: boolean;
  onSendToTv: () => void;
  onOpenPairModal: () => void;
  onToggleAutoVariety: (value: boolean) => void;
  onToggleCleanTvView: (value: boolean) => void;
}

export function TvDevicesModal({
  isOpen,
  onClose,
  activeShowName = 'Active Show',
  savedTvRoomCode,
  remoteRoomCode,
  autoVariety,
  cleanTvView,
  onSendToTv,
  onOpenPairModal,
  onToggleAutoVariety,
  onToggleCleanTvView,
}: TvDevicesModalProps) {
  useEffect(() => {
    if (!isOpen) return;
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  return (
    <div
      role="dialog"
      aria-label="TV and Devices"
      aria-modal="true"
      className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-950/80 backdrop-blur-sm animate-fade-in"
      onClick={onClose}
    >
      <div
        className="w-full max-w-[520px] max-h-[90vh] overflow-y-auto rounded-2xl border border-slate-700/80 bg-slate-900/95 p-5 shadow-2xl text-slate-100 space-y-5"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="flex items-center justify-between pb-3 border-b border-slate-800">
          <div className="flex items-center gap-2.5">
            <div className="w-8 h-8 rounded-xl bg-[#FF5A0A]/15 border border-[#FF5A0A]/30 flex items-center justify-center text-[#FF5A0A]">
              <Tv className="w-4 h-4" />
            </div>
            <div>
              <h2 className="text-base font-display font-bold text-white tracking-wide">
                TV &amp; Devices
              </h2>
              <p className="text-[11px] text-slate-400">
                Manage living room casting, remotes, and kiosk display settings
              </p>
            </div>
          </div>
          <button
            type="button"
            data-tv-autofocus="true"
            onClick={onClose}
            className="w-8 h-8 rounded-lg bg-slate-800/80 hover:bg-slate-700 border border-slate-700 flex items-center justify-center text-slate-400 hover:text-white transition-colors cursor-pointer"
            aria-label="Close dialog"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Section 1 — Living Room & Remote */}
        <div className="space-y-3">
          <h3 className="text-xs font-display font-bold uppercase tracking-wider text-slate-400">
            1. Living Room &amp; Remote
          </h3>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
            {/* Send Active Show to TV */}
            <div className="rounded-xl border border-slate-700/80 bg-slate-800/60 p-3 space-y-2 flex flex-col justify-between">
              <div className="space-y-1">
                <div className="flex items-center justify-between">
                  <span className="text-xs font-semibold text-white flex items-center gap-1.5">
                    <Send className="w-3.5 h-3.5 text-[#FF5A0A]" />
                    <span>Send to TV</span>
                  </span>
                  {savedTvRoomCode ? (
                    <span className="inline-flex items-center px-1.5 py-0.5 rounded text-[10px] font-mono font-bold bg-emerald-500/20 text-emerald-300 border border-emerald-500/30">
                      {savedTvRoomCode}
                    </span>
                  ) : (
                    <span className="text-[10px] text-slate-400">Not Paired</span>
                  )}
                </div>
                <p className="text-[11px] text-slate-300 leading-snug">
                  Cast <strong className="text-white">"{activeShowName}"</strong> directly to your Android TV room.
                </p>
              </div>
              <button
                type="button"
                onClick={onSendToTv}
                className="w-full min-h-[36px] rounded-lg bg-[#FF5A0A] hover:bg-[#ff6e24] text-white text-xs font-display font-bold flex items-center justify-center gap-1.5 transition-colors cursor-pointer shadow-md shadow-[#FF5A0A]/20"
              >
                <Send className="w-3.5 h-3.5" />
                <span>Send Active Show</span>
              </button>
            </div>

            {/* Pair Phone / PC Remote */}
            <div className="rounded-xl border border-slate-700/80 bg-slate-800/60 p-3 space-y-2 flex flex-col justify-between">
              <div className="space-y-1">
                <div className="flex items-center justify-between">
                  <span className="text-xs font-semibold text-white flex items-center gap-1.5">
                    <Smartphone className="w-3.5 h-3.5 text-sky-400" />
                    <span>Phone Remote</span>
                  </span>
                  {remoteRoomCode ? (
                    <span className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded text-[10px] font-mono font-bold bg-sky-500/20 text-sky-300 border border-sky-500/30">
                      <Radio className="w-2.5 h-2.5 animate-pulse" />
                      {remoteRoomCode}
                    </span>
                  ) : (
                    <span className="text-[10px] text-slate-400">Not Connected</span>
                  )}
                </div>
                <p className="text-[11px] text-slate-300 leading-snug">
                  Use your mobile phone as a wireless game controller and track remote.
                </p>
              </div>
              <button
                type="button"
                onClick={onOpenPairModal}
                className="w-full min-h-[36px] rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-slate-100 text-xs font-display font-bold flex items-center justify-center gap-1.5 transition-colors cursor-pointer"
              >
                <Smartphone className="w-3.5 h-3.5 text-sky-400" />
                <span>Pair Phone / PC Remote</span>
              </button>
            </div>
          </div>
        </div>

        {/* Section 2 — TV Display & Kiosk Behavior */}
        <div className="space-y-3">
          <h3 className="text-xs font-display font-bold uppercase tracking-wider text-slate-400">
            2. TV Display &amp; Kiosk Behavior
          </h3>
          <div className="space-y-2.5">
            {/* TV Auto-Variety Toggle */}
            <div className="flex items-center justify-between rounded-xl border border-slate-700/80 bg-slate-800/60 p-3">
              <div className="space-y-0.5 pr-3">
                <div className="text-xs font-semibold text-white flex items-center gap-1.5">
                  <Tv className="w-3.5 h-3.5 text-amber-400" />
                  <span>TV Auto-Variety</span>
                </div>
                <p className="text-[11px] text-slate-300 leading-snug">
                  Rotates shows automatically between rounds.
                </p>
              </div>
              <button
                type="button"
                role="switch"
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
            </div>

            {/* Auto-Hide HUD Toggle */}
            <div className="flex items-center justify-between rounded-xl border border-slate-700/80 bg-slate-800/60 p-3">
              <div className="space-y-0.5 pr-3">
                <div className="text-xs font-semibold text-white flex items-center gap-1.5">
                  <Eye className="w-3.5 h-3.5 text-sky-400" />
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
          </div>
        </div>

        {/* Section 3 — Native Android TV App & PWA Install */}
        <div className="space-y-3">
          <h3 className="text-xs font-display font-bold uppercase tracking-wider text-slate-400">
            3. Native Android TV App &amp; Web Install
          </h3>
          <div className="space-y-2.5">
            <TvAppDownloadCard />
            <PWAInstallButton />
          </div>
        </div>
      </div>
    </div>
  );
}
