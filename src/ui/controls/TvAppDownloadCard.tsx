import { Download, Tv } from 'lucide-react';

const TV_APP_UA_RE = /PlayhouseAndroidTV/i;

function isRunningInTvApp(): boolean {
  if (typeof navigator === 'undefined') return false;
  return TV_APP_UA_RE.test(navigator.userAgent || '');
}

function readTvApkUrl(): string {
  try {
    const raw = import.meta.env?.VITE_TV_APK_URL;
    return typeof raw === 'string' ? raw.trim() : '';
  } catch {
    return '';
  }
}

export function TvAppDownloadCard() {
  const apkUrl = readTvApkUrl();
  if (isRunningInTvApp() || !apkUrl) {
    return null;
  }

  return (
    <div
      data-testid="tv-app-download-card"
      className="rounded-xl border border-slate-700/80 bg-slate-800/70 p-3 space-y-2"
    >
      <a
        href={apkUrl}
        download="playhouse-tv.apk"
        target="_blank"
        rel="noopener noreferrer"
        data-testid="tv-apk-download-link"
        className="w-full min-h-[44px] rounded-lg bg-slate-900/90 hover:bg-slate-700 border border-slate-600/80 px-3 py-2 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-2 transition-colors"
      >
        <Tv className="w-4 h-4 text-[#FF5A0A] shrink-0" />
        <span>Download Android TV App (.apk)</span>
        <Download className="w-3.5 h-3.5 text-slate-300 shrink-0" />
      </a>
      <p className="text-[11px] leading-snug text-slate-400">
        Install directly via Downloader / TV Bro on Sony Bravia, or send from your phone.
      </p>
    </div>
  );
}
