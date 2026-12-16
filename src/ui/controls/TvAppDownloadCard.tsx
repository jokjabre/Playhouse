import { Download, Tv } from 'lucide-react';

const TV_APP_UA_RE = /PlayhouseAndroidTV/i;
const DEFAULT_TV_APK_URL =
  'https://github.com/JokJaBre/Playhouse/releases/latest/download/playhouse-tv.apk';
const LEGACY_TV_LATEST_RE = /\/releases\/download\/tv-latest\//i;

function isRunningInTvApp(): boolean {
  if (typeof navigator === 'undefined') return false;
  return TV_APP_UA_RE.test(navigator.userAgent || '');
}

function normalizeTvApkUrl(rawUrl: string): string {
  return rawUrl.trim().replace(LEGACY_TV_LATEST_RE, '/releases/latest/download/');
}

function readTvApkUrl(): { url: string; isDirectApk: boolean } {
  try {
    const raw = import.meta.env.VITE_TV_APK_URL;
    if (typeof raw === 'string' && raw.trim().length > 0) {
      const normalized = normalizeTvApkUrl(raw);
      return { url: normalized, isDirectApk: /\.apk(?:$|[?#])/i.test(normalized) };
    }
  } catch {
    // Fall back to GitHub latest direct APK when env var is unavailable
  }
  return { url: DEFAULT_TV_APK_URL, isDirectApk: true };
}

export function TvAppDownloadCard() {
  if (isRunningInTvApp()) {
    return null;
  }

  const { url, isDirectApk } = readTvApkUrl();

  return (
    <div
      data-testid="tv-app-download-card"
      className="rounded-xl border border-slate-700/80 bg-slate-800/70 p-3 space-y-2"
    >
      <div className="space-y-0.5">
        <div className="text-xs font-display font-bold text-white flex items-center gap-1.5">
          <Tv className="w-4 h-4 text-[#FF5A0A] shrink-0" />
          <span>Native Vulkan Android TV App</span>
        </div>
        <p className="text-[11px] leading-snug text-slate-300">
          Locked 60 FPS Vulkan rendering, 10-foot preset cards, and instant QR phone pairing.
        </p>
      </div>

      <a
        href={url}
        download={isDirectApk ? 'playhouse-tv.apk' : undefined}
        target="_blank"
        rel="noopener noreferrer"
        data-testid="tv-apk-download-link"
        className="w-full min-h-[44px] rounded-lg bg-slate-900/90 hover:bg-slate-700 border border-slate-600/80 px-3 py-2 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-2 whitespace-nowrap transition-colors"
      >
        <Download className="w-3.5 h-3.5 text-[#FF5A0A] shrink-0" />
        <span>{isDirectApk ? 'Download Android TV APK' : 'Get Android TV Release'}</span>
      </a>
    </div>
  );
}
