const DEFAULT_LINUX_HOST_URL =
  'https://github.com/JokJaBre/Playhouse/releases/download/host-latest/playhouse-host-linux-x86_64.tar.gz';
const DEFAULT_TV_APK_URL =
  'https://github.com/JokJaBre/Playhouse/releases/latest/download/playhouse-tv.apk';
const DEFAULT_RECEIVER_APK_URL =
  'https://github.com/JokJaBre/Playhouse/releases/download/receiver-latest/playhouse-receiver.apk';

const TV_APP_UA_RE = /PlayhouseAndroidTV/i;
const LEGACY_TV_LATEST_RE = /\/releases\/download\/tv-latest\//i;
const LEGACY_LATEST_DOWNLOAD_RE = /\/releases\/latest\/download\//i;

export const LINUX_HOST_RUN_COMMAND =
  'tar -xzf playhouse-host-linux-x86_64.tar.gz && ./linux-host/run-playhouse-host.sh';

export interface SoftwareDownloadInfo {
  url: string;
  fileName: string;
  isDirectFile: boolean;
  isDevChannel: boolean;
}

export function isRunningInTvApp(): boolean {
  if (typeof navigator === 'undefined') return false;
  return TV_APP_UA_RE.test(navigator.userAgent || '');
}

function readEnvUrl(raw: unknown): string {
  if (typeof raw !== 'string') return '';
  return raw.trim();
}

export function getLinuxHostDownload(): SoftwareDownloadInfo {
  let raw = '';
  try {
    raw = readEnvUrl(import.meta.env.VITE_LINUX_HOST_URL);
  } catch {
    raw = '';
  }
  const url = (raw || DEFAULT_LINUX_HOST_URL).replace(
    LEGACY_LATEST_DOWNLOAD_RE,
    '/releases/download/host-latest/',
  );
  return {
    url,
    fileName: 'playhouse-host-linux-x86_64.tar.gz',
    isDirectFile: /\.(?:tar\.gz|tgz|appimage)(?:$|[?#])/i.test(url),
    isDevChannel: /dev-latest|host-dev/i.test(url),
  };
}

export function getAndroidHostApkDownload(): SoftwareDownloadInfo {
  let raw = '';
  try {
    raw = readEnvUrl(import.meta.env.VITE_TV_APK_URL);
  } catch {
    raw = '';
  }
  const normalized = (raw || DEFAULT_TV_APK_URL).replace(
    LEGACY_TV_LATEST_RE,
    '/releases/latest/download/',
  );
  const isDevChannel = /dev-latest|playhouse-tv-dev\.apk/i.test(normalized);
  return {
    url: normalized,
    fileName: isDevChannel ? 'playhouse-tv-dev.apk' : 'playhouse-tv.apk',
    isDirectFile: /\.apk(?:$|[?#])/i.test(normalized),
    isDevChannel,
  };
}

export function getAndroidReceiverApkDownload(): SoftwareDownloadInfo {
  let raw = '';
  try {
    raw = readEnvUrl(import.meta.env.VITE_RECEIVER_APK_URL);
  } catch {
    raw = '';
  }
  const url = (raw || DEFAULT_RECEIVER_APK_URL).replace(
    LEGACY_LATEST_DOWNLOAD_RE,
    '/releases/download/receiver-latest/',
  );
  return {
    url,
    fileName: 'playhouse-receiver.apk',
    isDirectFile: /\.apk(?:$|[?#])/i.test(url),
    isDevChannel: /dev-latest|receiver-dev/i.test(url),
  };
}
