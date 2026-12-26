import {
  Check,
  Copy,
  Cpu,
  Download,
  ExternalLink,
  Globe,
  Monitor,
  Smartphone,
  Tv,
} from 'lucide-react';
import { useState } from 'react';
import { PWAInstallButton } from '../controls/PWAInstallButton';
import {
  getAndroidHostApkDownload,
  getAndroidReceiverApkDownload,
  getLinuxHostDownload,
  isRunningInTvApp,
  LINUX_HOST_RUN_COMMAND,
} from './softwareDownloads';

export function CompactApkInstallCard() {
  if (isRunningInTvApp()) return null;

  const receiver = getAndroidReceiverApkDownload();
  const host = getAndroidHostApkDownload();

  return (
    <div
      data-testid="install-software-compact-card"
      className="rounded-xl border border-slate-700/80 bg-slate-800/70 p-3 space-y-2.5"
    >
      <div className="space-y-0.5">
        <div className="text-xs font-display font-bold text-white flex items-center gap-1.5">
          <Tv className="w-4 h-4 text-[#FF5A0A] shrink-0" />
          <span>Install Playhouse Apps</span>
        </div>
        <p className="text-[11px] leading-snug text-slate-300">
          Thin 32/64-bit Receiver APK for watching streams on any TV/tablet, or the standalone
          Android Host APK.
        </p>
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
        <a
          href={receiver.url}
          download={receiver.isDirectFile ? receiver.fileName : undefined}
          target="_blank"
          rel="noopener noreferrer"
          data-testid="receiver-apk-download-link"
          className="min-h-[40px] rounded-lg bg-sky-600/90 hover:bg-sky-500 border border-sky-400/50 px-3 py-2 text-xs font-display font-bold text-white flex items-center justify-center gap-1.5 whitespace-nowrap transition-colors"
        >
          <Download className="w-3.5 h-3.5 shrink-0" />
          <span>Receiver APK (~5–10 MB)</span>
        </a>
        <a
          href={host.url}
          download={host.isDirectFile ? host.fileName : undefined}
          target="_blank"
          rel="noopener noreferrer"
          data-testid="tv-apk-download-link"
          className="min-h-[40px] rounded-lg bg-slate-900/90 hover:bg-slate-700 border border-slate-600/80 px-3 py-2 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-1.5 whitespace-nowrap transition-colors"
        >
          <Download className="w-3.5 h-3.5 text-[#FF5A0A] shrink-0" />
          <span>{host.isDevChannel ? 'Android Host (Dev)' : 'Android Host APK'}</span>
        </a>
      </div>
    </div>
  );
}

export function InstallSoftwareSection() {
  const [copiedCmd, setCopiedCmd] = useState(false);

  const linuxHost = getLinuxHostDownload();
  const androidHost = getAndroidHostApkDownload();
  const androidReceiver = getAndroidReceiverApkDownload();
  const inTvApp = isRunningInTvApp();

  const handleCopyCommand = () => {
    void navigator.clipboard?.writeText(LINUX_HOST_RUN_COMMAND).then(() => {
      setCopiedCmd(true);
      window.setTimeout(() => setCopiedCmd(false), 1800);
    });
  };

  return (
    <div className="space-y-5" data-testid="install-software-section">
      <div className="space-y-0.5">
        <h3 className="text-sm font-display font-bold text-white">Install Software</h3>
        <p className="text-[11px] text-slate-400">
          Pick a Host to render Playhouse in full quality, and lightweight Receivers to watch on
          older TVs, tablets, or browsers.
        </p>
      </div>

      {/* Hosts */}
      <section className="space-y-2.5">
        <div className="flex items-center gap-1.5 text-[11px] font-display font-bold uppercase tracking-wider text-slate-300">
          <Cpu className="w-3.5 h-3.5 text-[#FF5A0A]" />
          <span>Hosts — Render in Ultra GPU &amp; Stream</span>
        </div>

        {/* Linux PC Host */}
        <div className="rounded-xl border border-emerald-500/35 bg-slate-800/70 p-3 space-y-2.5">
          <div className="flex items-start justify-between gap-2">
            <div className="space-y-0.5">
              <div className="text-xs font-display font-bold text-white flex items-center gap-1.5">
                <Monitor className="w-4 h-4 text-emerald-400 shrink-0" />
                <span>Linux PC Host (x86_64)</span>
              </div>
              <p className="text-[11px] leading-snug text-slate-300">
                Native Godot 4.4 GPU engine with hardware H.264 streaming (NVENC / VA-API / QSV),
                48 kHz Opus audio, automatic LAN discovery, and Studio WebSocket bridge.
              </p>
            </div>
            <span className="shrink-0 px-1.5 py-0.5 rounded text-[10px] font-mono font-bold bg-emerald-500/20 text-emerald-300 border border-emerald-500/30">
              1080p60
            </span>
          </div>

          <a
            href={linuxHost.url}
            download={linuxHost.isDirectFile ? linuxHost.fileName : undefined}
            target="_blank"
            rel="noopener noreferrer"
            data-testid="linux-host-download-link"
            className="w-full min-h-[40px] rounded-lg bg-emerald-600 hover:bg-emerald-500 px-3 py-2 text-xs font-display font-bold text-white flex items-center justify-center gap-2 transition-colors"
          >
            <Download className="w-3.5 h-3.5 shrink-0" />
            <span>Download Linux PC Host (.tar.gz)</span>
          </a>

          <div className="rounded-lg bg-slate-950/80 border border-slate-700/80 px-2.5 py-2 flex items-center justify-between gap-2">
            <code className="text-[10px] font-mono text-slate-200 truncate select-all">
              {LINUX_HOST_RUN_COMMAND}
            </code>
            <button
              type="button"
              onClick={handleCopyCommand}
              aria-label="Copy Linux Host launch command"
              className="shrink-0 px-2 py-1 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-600 text-[10px] font-semibold text-slate-200 flex items-center gap-1 cursor-pointer"
            >
              {copiedCmd ? (
                <>
                  <Check className="w-3 h-3 text-emerald-400" />
                  <span>Copied</span>
                </>
              ) : (
                <>
                  <Copy className="w-3 h-3" />
                  <span>Copy</span>
                </>
              )}
            </button>
          </div>
        </div>

        {/* Android Standalone Host */}
        {!inTvApp && (
          <div className="rounded-xl border border-slate-700/80 bg-slate-800/70 p-3 space-y-2">
            <div className="space-y-0.5">
              <div className="text-xs font-display font-bold text-white flex items-center gap-1.5">
                <Tv className="w-4 h-4 text-[#FF5A0A] shrink-0" />
                <span>
                  {androidHost.isDevChannel
                    ? 'Android Standalone Host (Dev APK)'
                    : 'Android Standalone Host (playhouse-tv.apk)'}
                </span>
              </div>
              <p className="text-[11px] leading-snug text-slate-300">
                Runs Godot Vulkan directly on capable Android TVs with QR phone pairing.
                LAN streaming output arrives in Phase 3.
              </p>
            </div>
            <a
              href={androidHost.url}
              download={androidHost.isDirectFile ? androidHost.fileName : undefined}
              target="_blank"
              rel="noopener noreferrer"
              data-testid="tv-apk-download-link"
              className="w-full min-h-[40px] rounded-lg bg-slate-900/90 hover:bg-slate-700 border border-slate-600/80 px-3 py-2 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-2 transition-colors"
            >
              <Download className="w-3.5 h-3.5 text-[#FF5A0A] shrink-0" />
              <span>
                {androidHost.isDirectFile
                  ? androidHost.isDevChannel
                    ? 'Download Dev Android Host APK'
                    : 'Download Android Host APK'
                  : 'Get Android Host Release'}
              </span>
            </a>
          </div>
        )}

        {/* Planned Hosts */}
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
          <div className="rounded-xl border border-slate-700/60 bg-slate-900/50 p-3 space-y-1 opacity-80">
            <div className="flex items-center justify-between gap-2">
              <span className="text-xs font-semibold text-slate-200 flex items-center gap-1.5">
                <Monitor className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                <span>Windows PC Host</span>
              </span>
              <span className="text-[10px] font-mono text-amber-300">Planned</span>
            </div>
            <p className="text-[11px] text-slate-400 leading-snug">
              Portable MSVC build with NVENC / AMF / QSV streaming (Phase 4).
            </p>
          </div>
          <div className="rounded-xl border border-slate-700/60 bg-slate-900/50 p-3 space-y-1 opacity-80">
            <div className="flex items-center justify-between gap-2">
              <span className="text-xs font-semibold text-slate-200 flex items-center gap-1.5">
                <Smartphone className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                <span>Android Streaming Host</span>
              </span>
              <span className="text-[10px] font-mono text-amber-300">Planned</span>
            </div>
            <p className="text-[11px] text-slate-400 leading-snug">
              MediaCodec H.264 encode so strong Android devices can stream LAN (Phase 3).
            </p>
          </div>
        </div>
      </section>

      {/* Guests / Receivers */}
      <section className="space-y-2.5">
        <div className="flex items-center gap-1.5 text-[11px] font-display font-bold uppercase tracking-wider text-slate-300">
          <Tv className="w-3.5 h-3.5 text-sky-400" />
          <span>Guests / Receivers — Watch on Older TVs &amp; Tablets</span>
        </div>

        <div className="rounded-xl border border-sky-500/35 bg-slate-800/70 p-3 space-y-2">
          <div className="flex items-start justify-between gap-2">
            <div className="space-y-0.5">
              <div className="text-xs font-display font-bold text-white flex items-center gap-1.5">
                <Tv className="w-4 h-4 text-sky-400 shrink-0" />
                <span>Android TV / Tablet Receiver APK</span>
              </div>
              <p className="text-[11px] leading-snug text-slate-300">
                Tiny ~5–10 MB universal 32 &amp; 64-bit app (<span className="font-mono text-slate-200">armeabi-v7a</span> + <span className="font-mono text-slate-200">arm64-v8a</span>). Zero Godot engine inside — pure hardware H.264 decode, Opus audio, LAN auto-discovery &amp; couch OSD.
              </p>
            </div>
            <span className="shrink-0 px-1.5 py-0.5 rounded text-[10px] font-mono font-bold bg-sky-500/20 text-sky-300 border border-sky-500/30">
              ~5–10 MB
            </span>
          </div>
          <a
            href={androidReceiver.url}
            download={androidReceiver.isDirectFile ? androidReceiver.fileName : undefined}
            target="_blank"
            rel="noopener noreferrer"
            data-testid="receiver-apk-download-link"
            className="w-full min-h-[40px] rounded-lg bg-sky-600 hover:bg-sky-500 px-3 py-2 text-xs font-display font-bold text-white flex items-center justify-center gap-2 transition-colors"
          >
            <Download className="w-3.5 h-3.5 shrink-0" />
            <span>Download Receiver APK (32/64-bit)</span>
          </a>
        </div>

        <div className="rounded-xl border border-slate-700/80 bg-slate-800/70 p-3 space-y-2">
          <div className="space-y-0.5">
            <div className="text-xs font-display font-bold text-white flex items-center gap-1.5">
              <Globe className="w-4 h-4 text-indigo-400 shrink-0" />
              <span>Web Receiver (Built-in)</span>
            </div>
            <p className="text-[11px] leading-snug text-slate-300">
              Zero install — watch any Linux PC Host IP or Web Host stream code right in the browser with optional drive controls.
            </p>
          </div>
          <a
            href="./?watch"
            data-testid="open-web-receiver-link"
            className="w-full min-h-[40px] rounded-lg bg-slate-900/90 hover:bg-slate-700 border border-slate-600/80 px-3 py-2 text-xs font-display font-bold text-slate-100 flex items-center justify-center gap-2 transition-colors"
          >
            <ExternalLink className="w-3.5 h-3.5 text-indigo-400 shrink-0" />
            <span>Open Web Receiver (/?watch)</span>
          </a>
        </div>
      </section>

      <PWAInstallButton />
    </div>
  );
}
