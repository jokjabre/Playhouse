export interface DevStartGateProps {
  onStart: () => void;
}

export function DevStartGate({ onStart }: DevStartGateProps) {
  return (
    <div
      data-testid="dev-start-gate"
      className="fixed inset-0 z-30 flex items-center justify-center bg-slate-950/20 pointer-events-auto"
    >
      <button
        type="button"
        data-testid="dev-start-button"
        autoFocus
        onClick={onStart}
        className="rounded-full bg-[#FF5A0A] px-10 py-4 font-display text-xl font-bold uppercase tracking-wider text-white shadow-2xl shadow-black/50 ring-2 ring-white/25 transition hover:bg-[#ff6d24] focus:outline-none focus:ring-4 focus:ring-white/70 active:scale-95 cursor-pointer"
      >
        Start
      </button>
    </div>
  );
}
