import rawMetadata from '../metadata.json' with { type: 'json' };

export interface AppMetadata {
  readonly name: string;
  readonly shortName: string;
  readonly description: string;
}

const resolvedName =
  typeof rawMetadata.name === 'string' && rawMetadata.name.trim().length > 0
    ? rawMetadata.name.trim()
    : 'Playhouse';

const resolvedDescription =
  typeof rawMetadata.description === 'string' ? rawMetadata.description.trim() : '';

export const APP_NAME: string = resolvedName;
export const APP_SHORT_NAME: string = resolvedName.replace(/\s+/g, '');
export const APP_DESCRIPTION: string = resolvedDescription;

export const APP_META: Readonly<AppMetadata> = Object.freeze({
  name: APP_NAME,
  shortName: APP_SHORT_NAME,
  description: APP_DESCRIPTION,
});

const DEV_CHANNEL_RE = /dev-latest|playhouse-tv-dev\.apk/i;

/**
 * True for local Vite dev (`npm run dev`) and the deployed `/dev/` web channel
 * (built with `VITE_TV_APK_URL` targeting `dev-latest` / `playhouse-tv-dev.apk`).
 */
export function isDevWebBuild(): boolean {
  try {
    if (import.meta.env.DEV) return true;
    const rawApkUrl = import.meta.env.VITE_TV_APK_URL;
    return typeof rawApkUrl === 'string' && DEV_CHANNEL_RE.test(rawApkUrl);
  } catch {
    return false;
  }
}
