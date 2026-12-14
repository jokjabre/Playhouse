import type { ViewportFraming } from '../types';

export interface FramedRect {
  width: number;
  height: number;
  offsetX: number;
  offsetY: number;
  aspect: number;
  isCropped: boolean;
}

const MAX_TRACK_SEED = 2147483647;

export function computeFramedViewport(
  containerWidth: number,
  containerHeight: number,
  framing: ViewportFraming,
): FramedRect {
  const safeW = Math.max(1, Math.floor(Number.isFinite(containerWidth) ? containerWidth : 1));
  const safeH = Math.max(1, Math.floor(Number.isFinite(containerHeight) ? containerHeight : 1));

  if (framing === 'fill') {
    return {
      width: safeW,
      height: safeH,
      offsetX: 0,
      offsetY: 0,
      aspect: safeW / safeH,
      isCropped: false,
    };
  }

  const targetAspect = framing === '16:9' ? 16 / 9 : 9 / 16;
  const containerAspect = safeW / safeH;

  let width: number;
  let height: number;
  if (containerAspect > targetAspect) {
    height = safeH;
    width = Math.max(1, Math.min(safeW, Math.round(safeH * targetAspect)));
  } else {
    width = safeW;
    height = Math.max(1, Math.min(safeH, Math.round(safeW / targetAspect)));
  }

  return {
    width,
    height,
    offsetX: Math.floor((safeW - width) / 2),
    offsetY: Math.floor((safeH - height) / 2),
    aspect: width / height,
    isCropped: true,
  };
}

export function parseTrackSeed(raw: string): number | null {
  const trimmed = raw.trim().replace(/^#/, '');
  if (!trimmed || !/^\d+(?:\.\d+)?$/.test(trimmed)) return null;
  const n = Number(trimmed);
  if (!Number.isFinite(n) || n < 0) return null;
  const normalized = Math.abs(Math.floor(n)) % MAX_TRACK_SEED;
  return normalized === 0 ? 1 : normalized;
}
