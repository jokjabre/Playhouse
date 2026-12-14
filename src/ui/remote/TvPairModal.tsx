import { Check, CloudOff, Copy, Radio, Smartphone, Unplug, X } from 'lucide-react';
import { useMemo, useState } from 'react';
import { buildQrSvgDataUrl } from './qrSvg';

export interface TvPairModalProps {
  roomCode: string | null;
  isConnecting: boolean;
  cloudReady: boolean;
  onStartPairing: () => void;
  onDisconnect: () => void;
  onClose: () => void;
}

export function TvPairModal({
  roomCode,
  isConnecting,
  cloudReady,
  onStartPairing,
  onDisconnect,
  onClose,
}: TvPairModalProps) {
  const [copied, setCopied] = useState(false);

  const pairUrl = useMemo(() => {
    if (!roomCode) return '';
    const base =
      typeof window !== 'undefined'
        ? `${window.location.origin}${window.location.pathname}`
        : '/';
    return `${base}?remote=${encodeURIComponent(roomCode)}`;
  }, [roomCode]);

  const qrDataUrl = useMemo(() => (pairUrl ? buildQrSvgDataUrl(pairUrl) : ''), [pairUrl]);

  const handleCopyUrl = async () => {
    if (!pairUrl) return;
    try {
      await navigator.clipboard?.writeText(pairUrl);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      setCopied(false);
    }
  };

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Pair Phone or PC Remote"
      data-testid="tv-pair-modal"
      className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-950/80 backdrop-blur-sm"
    >
      <div className="w-full max-w-md rounded-2xl bg-slate-900 border border-white/15 text-slate-100 shadow-2xl overflow-hidden">
        {/* Header */}
        <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <Smartphone className="w-4 h-4 text-emerald-400" />
            <h2 className="font-display font-bold text-sm tracking-wide text-white">
              Phone / PC Live Remote
            </h2>
          </div>
          <button
            type="button"
            aria-label="Close remote pairing dialog"
            onClick={onClose}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 flex items-center justify-center text-slate-200 cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        <div className="p-5 space-y-4 text-center">
          <p className="text-xs text-slate-300">
            TV stays clean — control from your phone without opening menus over the show.
          </p>

          {!cloudReady ? (
            <div
              data-testid="tv-pair-unconfigured"
              className="rounded-xl bg-slate-950/90 border border-slate-700 p-4 space-y-2 text-left"
            >
              <div className="flex items-center gap-2 text-xs font-display font-bold text-amber-300">
                <CloudOff className="w-4 h-4 shrink-0" />
                <span>Firebase Cloud Not Configured</span>
              </div>
              <p className="text-xs text-slate-400 leading-relaxed">
                Live phone-to-TV pairing uses free serverless Firebase Firestore. Add your 4{' '}
                <code className="text-sky-300">VITE_FIREBASE_*</code> keys in{' '}
                <code className="text-sky-300">.env</code> (see{' '}
                <code className="text-slate-200">docs/firebase-setup.md</code>) and reload.
              </p>
            </div>
          ) : !roomCode ? (
            <div className="space-y-3 py-2">
              <div className="w-14 h-14 rounded-2xl bg-emerald-500/15 border border-emerald-400/40 flex items-center justify-center mx-auto text-emerald-300">
                <Radio className="w-7 h-7" />
              </div>
              <p className="text-xs text-slate-400">
                Generate a 6-character pairing code and scannable QR link for this TV screen.
              </p>
              <button
                type="button"
                disabled={isConnecting}
                onClick={onStartPairing}
                className="w-full min-h-[48px] rounded-xl bg-emerald-600 hover:bg-emerald-500 disabled:opacity-50 text-sm font-display font-bold text-white shadow-lg cursor-pointer"
              >
                {isConnecting ? 'Creating Room...' : 'Start Live Remote Room'}
              </button>
            </div>
          ) : (
            <div className="space-y-4">
              {/* High-contrast 6-char room code */}
              <div className="rounded-2xl bg-slate-950 border border-emerald-500/40 py-3 px-4">
                <div className="text-[10px] font-display font-bold uppercase tracking-widest text-emerald-400">
                  Room Code
                </div>
                <div
                  data-testid="tv-pair-room-code"
                  className="font-telemetry font-bold text-4xl tracking-[0.22em] text-white mt-1 select-all"
                >
                  {roomCode}
                </div>
              </div>

              {/* Scannable QR Code */}
              <div className="inline-block rounded-2xl bg-white p-3 shadow-lg">
                <img
                  src={qrDataUrl}
                  alt={`QR code to control TV room ${roomCode}`}
                  className="w-44 h-44 block"
                />
              </div>

              {/* Copyable Pairing URL */}
              <div className="flex items-center gap-2 text-left">
                <input
                  type="text"
                  readOnly
                  aria-label="Remote Controller URL"
                  value={pairUrl}
                  className="flex-1 min-h-[42px] rounded-xl bg-slate-950 border border-slate-700 px-3 text-xs font-mono text-sky-200 focus:outline-none"
                />
                <button
                  type="button"
                  onClick={() => void handleCopyUrl()}
                  className="min-h-[42px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-display font-bold text-white flex items-center gap-1.5 shrink-0 cursor-pointer"
                >
                  {copied ? <Check className="w-4 h-4 text-emerald-400" /> : <Copy className="w-4 h-4" />}
                  <span>{copied ? 'Copied' : 'Copy'}</span>
                </button>
              </div>
            </div>
          )}

          {/* Footer Buttons */}
          <div className={`grid gap-2 pt-1 ${roomCode ? 'grid-cols-2' : 'grid-cols-1'}`}>
            {roomCode && (
              <button
                type="button"
                onClick={onDisconnect}
                className="min-h-[44px] rounded-xl bg-red-950/70 hover:bg-red-900/70 border border-red-500/50 text-xs font-display font-bold text-red-200 flex items-center justify-center gap-1.5 cursor-pointer"
              >
                <Unplug className="w-4 h-4" />
                <span>Disconnect</span>
              </button>
            )}
            <button
              type="button"
              onClick={onClose}
              className="min-h-[44px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-display font-bold text-white cursor-pointer"
            >
              Close
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
