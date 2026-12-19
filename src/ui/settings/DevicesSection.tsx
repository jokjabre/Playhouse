import { Radio, Send, Smartphone, Tv } from 'lucide-react';

export interface DevicesSectionProps {
  activeShowName?: string;
  savedTvRoomCode?: string | null;
  remoteRoomCode?: string | null;
  autoVariety: boolean;
  onSendToTv: () => void;
  onOpenPairModal: () => void;
  onToggleAutoVariety: (value: boolean) => void;
}

export function DevicesSection({
  activeShowName = 'Active Show',
  savedTvRoomCode,
  remoteRoomCode,
  autoVariety,
  onSendToTv,
  onOpenPairModal,
  onToggleAutoVariety,
}: DevicesSectionProps) {
  return (
    <div className="space-y-4">
      <div className="space-y-0.5">
        <h3 className="text-sm font-display font-bold text-white">Devices</h3>
        <p className="text-[11px] text-slate-400">
          Cast shows to Android TV or pair a wireless phone/PC remote.
        </p>
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
        {/* Send Active Show to TV */}
        <div className="rounded-xl border border-slate-700/80 bg-slate-800/60 p-3 space-y-2 flex flex-col justify-between">
          <div className="space-y-1">
            <div className="flex items-center justify-between gap-2">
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
              Cast <strong className="text-white">&quot;{activeShowName}&quot;</strong> directly to your Android TV room.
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
            <div className="flex items-center justify-between gap-2">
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

      {/* TODO(W3): move to Lineup Library */}
      <div className="flex items-center justify-between rounded-xl border border-slate-700/80 bg-slate-800/60 p-3">
        <div className="space-y-0.5 pr-3">
          <div className="text-xs font-semibold text-white flex items-center gap-1.5">
            <Tv className="w-3.5 h-3.5 text-amber-400 shrink-0" />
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
    </div>
  );
}
