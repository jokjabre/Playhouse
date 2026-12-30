import type { Scene } from '../../types';

const SAFE_DATA_URI_PATTERN = /^data:image\/(?:jpeg|webp|png);base64,[A-Za-z0-9+/=]+$/;

const BUILTIN_THUMBNAIL_MODULES = import.meta.glob<string>(
  '../../../tv-godot/assets/thumbnails/*.jpg',
  { eager: true, import: 'default' },
);

const BUILTIN_THUMBNAIL_MAP: Record<string, string> = {};
for (const [assetPath, resolvedUrl] of Object.entries(BUILTIN_THUMBNAIL_MODULES)) {
  const fileName = assetPath.split('/').pop() ?? '';
  const sceneId = fileName.replace(/\.jpg$/i, '');
  if (sceneId && typeof resolvedUrl === 'string') {
    BUILTIN_THUMBNAIL_MAP[sceneId] = resolvedUrl;
  }
}

export function resolveSceneThumbnailUrl(
  scene: Pick<Scene, 'id' | 'thumbnailHint'> | null | undefined,
): string | null {
  if (!scene) return null;
  const embedded = scene.thumbnailHint?.imageData?.trim();
  if (embedded && embedded.length <= 120000 && SAFE_DATA_URI_PATTERN.test(embedded)) {
    return embedded;
  }
  return BUILTIN_THUMBNAIL_MAP[scene.id] ?? null;
}
