import { APP_NAME } from '../../appMeta';
import { normalizeRoomCode } from '../../cloud';

interface SendToTvModalProps {
  pendingLabel: string | null;
  tvCodeDraft: string;
  savedTvRoomCode: string | null;
  toastMessage: string | null;
  onChangeCode: (nextCode: string) => void;
  onConfirm: (e: React.FormEvent) => void;
  onClearSavedCode: () => void;
  onCancel: () => void;
}

export function SendToTvModal({
  pendingLabel,
  tvCodeDraft,
  savedTvRoomCode,
  toastMessage,
  onChangeCode,
  onConfirm,
  onClearSavedCode,
  onCancel,
}: SendToTvModalProps) {
  return (
    <>
      {pendingLabel && (
        <div
          role="dialog"
          aria-modal="true"
          aria-labelledby="send-to-tv-modal-title"
          data-testid="send-to-tv-modal"
          className="fixed inset-0 z-50 bg-slate-950/75 backdrop-blur-sm flex items-center justify-center p-4"
        >
          <form
            onSubmit={onConfirm}
            className="w-full max-w-sm rounded-2xl bg-slate-900 border border-slate-700 p-5 space-y-4 shadow-2xl text-slate-100"
          >
            <div className="space-y-1">
              <h2
                id="send-to-tv-modal-title"
                className="font-display font-bold text-base text-white"
              >
                Send to TV
              </h2>
              <p className="text-xs text-slate-300 leading-relaxed">
                Enter the 6-character code shown on your {APP_NAME} TV screen to send{' '}
                <span className="font-semibold text-white">&ldquo;{pendingLabel}&rdquo;</span>.
              </p>
            </div>

            <input
              type="text"
              autoFocus
              aria-label="TV Room Code"
              maxLength={8}
              value={tvCodeDraft}
              onChange={(e) => onChangeCode(normalizeRoomCode(e.target.value))}
              placeholder="e.g. K7M9P2"
              className="w-full min-h-[46px] rounded-xl bg-slate-950 border border-slate-700 px-3.5 font-telemetry text-base tracking-widest text-white uppercase placeholder:text-slate-500 focus:outline-none focus:border-emerald-400"
            />

            <div className="flex items-center justify-between gap-2 pt-1">
              {savedTvRoomCode ? (
                <button
                  type="button"
                  onClick={onClearSavedCode}
                  className="min-h-[42px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-slate-300 cursor-pointer"
                >
                  Unpair
                </button>
              ) : (
                <span />
              )}

              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={onCancel}
                  className="min-h-[42px] px-4 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-display font-bold text-slate-200 cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  data-testid="send-to-tv-confirm"
                  disabled={normalizeRoomCode(tvCodeDraft).length !== 6}
                  className="min-h-[42px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 disabled:opacity-40 text-xs font-display font-bold text-white cursor-pointer"
                >
                  Pair &amp; Send
                </button>
              </div>
            </div>
          </form>
        </div>
      )}

      {toastMessage && (
        <div
          role="status"
          data-testid="tv-beam-toast"
          className="fixed bottom-5 left-1/2 -translate-x-1/2 z-50 rounded-xl bg-slate-900/95 border border-emerald-400/50 px-4 py-2.5 text-xs font-display font-bold text-emerald-200 shadow-2xl whitespace-nowrap"
        >
          {toastMessage}
        </div>
      )}
    </>
  );
}
