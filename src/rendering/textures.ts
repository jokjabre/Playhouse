import * as THREE from 'three';
import { KTX2Loader } from 'three/addons/loaders/KTX2Loader.js';
import type { LiveryId } from '../types';

export interface AtlasUvRect {
  u0: number;
  v0: number;
  uScale: number;
  vScale: number;
}

export interface CarLiveryAtlasEntry {
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
}

export interface CarLiveryAtlas {
  texture: THREE.CanvasTexture;
  rects: AtlasUvRect[];
}

export interface TrackDecalAtlas {
  texture: THREE.CanvasTexture;
  checkeredRect: AtlasUvRect;
  jumpLipRect: AtlasUvRect;
}

function makeCanvas(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d')!;
  return [canvas, ctx];
}

export function applyAtlasRectToGeometry(geo: THREE.BufferGeometry, rect: AtlasUvRect): void {
  const uv = geo.attributes.uv;
  if (!uv) return;
  for (let i = 0; i < uv.count; i++) {
    const u = uv.getX(i);
    const v = uv.getY(i);
    uv.setXY(i, rect.u0 + u * rect.uScale, rect.v0 + v * rect.vScale);
  }
  uv.needsUpdate = true;
}

export function createKtx2TextureLoader(
  renderer: THREE.WebGLRenderer,
  transcoderPath = './basis/',
): KTX2Loader {
  const loader = new KTX2Loader();
  loader.setTranscoderPath(transcoderPath);
  loader.detectSupport(renderer);
  return loader;
}

export function paintOrangeTrackTexture(
  tex: THREE.CanvasTexture,
  trackColorHex = '#E87A3E',
  lanes = 2,
): void {
  const safeLanes = Math.max(1, Math.min(10, Math.round(lanes)));
  const canvas = tex.image as HTMLCanvasElement;
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;

  // Paint the exact chosen track color directly as the plastic base so pure white lane lines stay luminous
  ctx.fillStyle = trackColorHex;
  ctx.fillRect(0, 0, w, h);

  // Subtle organic worn-plastic scuffs/patches (seamless vertical wrap, no geometric lines)
  for (let i = 0; i < 36; i++) {
    const cx = (i * 149 + 37) % w;
    const cy = (i * 83 + 19) % h;
    const rx = 18 + (i % 5) * 10;
    const ry = 14 + (i % 4) * 8;
    ctx.fillStyle = i % 2 === 0 ? 'rgba(0, 0, 0, 0.04)' : 'rgba(255, 255, 255, 0.07)';
    for (const oy of [-h, 0, h]) {
      ctx.beginPath();
      ctx.ellipse(cx, cy + oy, rx, ry, (i % 7) * 0.3, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  // Soft outer rail margin shading (u = 0..0.2 and 0.8..1.0)
  const railPx = Math.round(w * 0.2);
  const gradL = ctx.createLinearGradient(0, 0, railPx, 0);
  gradL.addColorStop(0, 'rgba(0, 0, 0, 0.09)');
  gradL.addColorStop(0.65, 'rgba(0, 0, 0, 0.03)');
  gradL.addColorStop(1, 'rgba(0, 0, 0, 0)');
  ctx.fillStyle = gradL;
  ctx.fillRect(0, 0, railPx, h);

  const gradR = ctx.createLinearGradient(w, 0, w - railPx, 0);
  gradR.addColorStop(0, 'rgba(0, 0, 0, 0.09)');
  gradR.addColorStop(0.65, 'rgba(0, 0, 0, 0.03)');
  gradR.addColorStop(1, 'rgba(0, 0, 0, 0)');
  ctx.fillStyle = gradR;
  ctx.fillRect(w - railPx, 0, railPx, h);

  // Crisp luminous pure-white lane divider lines (unaffected by track color tint!)
  const floorLeft = w * 0.2;
  const floorWidth = w * 0.6;
  const lanePx = floorWidth / safeLanes;
  const dividerW = Math.max(3.5, Math.min(7.5, lanePx * 0.085));

  ctx.fillStyle = 'rgba(255, 255, 255, 0.96)';
  for (let l = 1; l < safeLanes; l++) {
    const laneX = floorLeft + l * lanePx;
    ctx.fillRect(laneX - dividerW * 0.5, 0, dividerW, h);
  }

  tex.needsUpdate = true;
}

export function createOrangeTrackTexture(
  maxAniso: number,
  lanes = 2,
  trackColorHex = '#E87A3E',
): THREE.CanvasTexture {
  const [canvas] = makeCanvas(512, 256);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.wrapS = THREE.ClampToEdgeWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.minFilter = THREE.LinearMipmapLinearFilter;
  tex.anisotropy = maxAniso;
  paintOrangeTrackTexture(tex, trackColorHex, lanes);
  return tex;
}

export function createTrackBumpTexture(maxAniso: number): THREE.CanvasTexture {
  const w = 256;
  const h = 128;
  const [canvas, ctx] = makeCanvas(w, h);
  const img = ctx.createImageData(w, h);
  const data = img.data;

  // Isotropic worn-plastic micro-grain (no directional ribs or lines)
  for (let i = 0; i < w * h; i++) {
    const n = ((i * 1103515245 + 12345) >>> 16) & 255;
    const lum = 122 + (n % 13);
    const idx = i * 4;
    data[idx] = lum;
    data[idx + 1] = lum;
    data[idx + 2] = lum;
    data[idx + 3] = 255;
  }
  ctx.putImageData(img, 0, 0);

  const tex = new THREE.CanvasTexture(canvas);
  tex.wrapS = THREE.ClampToEdgeWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.anisotropy = Math.min(4, maxAniso);
  return tex;
}

function drawCheckeredRegion(ctx: CanvasRenderingContext2D, x0: number, y0: number, w: number, h: number): void {
  ctx.save();
  ctx.translate(x0, y0);
  const cols = 16;
  const rows = 4;
  const cw = w / cols;
  const ch = h / rows;
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      ctx.fillStyle = (r + c) % 2 === 0 ? '#FFFFFF' : '#111827';
      ctx.fillRect(c * cw, r * ch, cw, ch);
    }
  }
  const barH = Math.max(4, Math.round(h * (10 / 128)));
  ctx.fillStyle = '#FF5A0A';
  ctx.fillRect(0, 0, w, barH);
  ctx.fillRect(0, h - barH, w, barH);
  ctx.restore();
}

function drawJumpLipRegion(ctx: CanvasRenderingContext2D, x0: number, y0: number, w: number, h: number): void {
  ctx.save();
  ctx.beginPath();
  ctx.rect(x0, y0, w, h);
  ctx.clip();
  ctx.translate(x0, y0);
  ctx.fillStyle = '#DFB94A';
  ctx.fillRect(0, 0, w, h);

  ctx.fillStyle = '#1E293B';
  for (let x = -64; x < w + 64; x += 36) {
    ctx.beginPath();
    ctx.moveTo(x, 0);
    ctx.lineTo(x + 18, 0);
    ctx.lineTo(x - 10, h);
    ctx.lineTo(x - 28, h);
    ctx.closePath();
    ctx.fill();
  }

  ctx.fillStyle = '#F1F5F9';
  ctx.fillRect(0, 0, w, Math.max(4, Math.round(h * (6 / 64))));
  ctx.restore();
}

/**
 * Packs static track decals (finish checkered banner + jump takeoff hazard lip)
 * into a single power-of-2 GPU atlas to minimize bindTexture switches.
 */
export function createTrackDecalAtlas(maxAniso: number): TrackDecalAtlas {
  const w = 256;
  const h = 256;
  const [canvas, ctx] = makeCanvas(w, h);
  ctx.fillStyle = '#1E293B';
  ctx.fillRect(0, 0, w, h);

  // Top half (canvas y 0..124 -> WebGL V ~0.51..0.99): checkered banner
  drawCheckeredRegion(ctx, 0, 2, w, 122);
  // Bottom half (canvas y 132..254 -> WebGL V ~0.01..0.48): jump lip hazard
  drawJumpLipRegion(ctx, 0, 132, w, 122);

  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.minFilter = THREE.LinearMipmapLinearFilter;
  texture.anisotropy = Math.min(8, maxAniso);

  const padV = 4 / h;
  return {
    texture,
    // Remember CanvasTexture has flipY = true, so canvas top (y=0) maps to v=1.0
    checkeredRect: { u0: 0, v0: 0.5 + padV, uScale: 1, vScale: 0.5 - padV * 2 },
    jumpLipRect: { u0: 0, v0: padV, uScale: 1, vScale: 0.5 - padV * 2 },
  };
}

export function createCheckeredTexture(maxAniso: number): THREE.CanvasTexture {
  const [canvas, ctx] = makeCanvas(256, 128);
  drawCheckeredRegion(ctx, 0, 0, 256, 128);
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = maxAniso;
  return tex;
}

function drawCarLiveryCell(
  ctx: CanvasRenderingContext2D,
  paintHex: string,
  accentHex: string,
  livery: LiveryId,
  x: number,
  y: number,
  size: number,
): void {
  ctx.save();
  ctx.beginPath();
  ctx.rect(x, y, size, size);
  ctx.clip();
  ctx.translate(x, y);
  ctx.scale(size / 512, size / 512);

  ctx.fillStyle = paintHex;
  ctx.fillRect(0, 0, 512, 512);

  // Spectraflame metallic micro-flake sheen
  for (let i = 0; i < 640; i++) {
    const fx = (i * 73 + 19) % 512;
    const fy = (i * 137 + 41) % 512;
    ctx.fillStyle = i % 3 === 0 ? 'rgba(255,255,255,0.11)' : 'rgba(255,255,255,0.05)';
    ctx.fillRect(fx, fy, 2, 2);
  }

  if (livery === 'rally-stripes') {
    ctx.fillStyle = accentHex;
    ctx.fillRect(216, 0, 30, 512);
    ctx.fillRect(266, 0, 30, 512);
    ctx.fillStyle = 'rgba(15, 23, 42, 0.45)';
    ctx.fillRect(210, 0, 5, 512);
    ctx.fillRect(297, 0, 5, 512);
  } else if (livery === 'flames') {
    const grad = ctx.createLinearGradient(0, 0, 0, 380);
    grad.addColorStop(0, '#FFF59D');
    grad.addColorStop(0.35, accentHex);
    grad.addColorStop(1, '#EA580C');
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.moveTo(0, 0);
    ctx.lineTo(512, 0);
    ctx.lineTo(512, 160);
    ctx.quadraticCurveTo(440, 290, 390, 210);
    ctx.quadraticCurveTo(340, 360, 285, 250);
    ctx.quadraticCurveTo(256, 420, 227, 250);
    ctx.quadraticCurveTo(172, 360, 122, 210);
    ctx.quadraticCurveTo(72, 290, 0, 160);
    ctx.closePath();
    ctx.fill();
  } else if (livery === 'checkered') {
    ctx.fillStyle = accentHex;
    ctx.fillRect(0, 210, 512, 92);
    const sq = 24;
    for (let cy = 210; cy < 302; cy += sq) {
      for (let cx = 0; cx < 512; cx += sq) {
        if (((cx / sq + cy / sq) | 0) % 2 === 0) {
          ctx.fillStyle = '#0F172A';
          ctx.fillRect(cx, cy, sq, sq);
        }
      }
    }
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(244, 0, 24, 512);
  } else if (livery === 'police') {
    // Crisp white/accent doors, center hood/trunk stripe, and bold POLICE side badge bar
    ctx.fillStyle = accentHex;
    ctx.fillRect(0, 148, 512, 212);
    ctx.fillStyle = '#0F172A';
    ctx.fillRect(0, 142, 512, 10);
    ctx.fillRect(0, 356, 512, 10);

    // Hood & trunk center stripe
    ctx.fillStyle = accentHex;
    ctx.fillRect(236, 0, 40, 512);
    ctx.fillStyle = '#FACC15';
    ctx.fillRect(228, 0, 6, 512);
    ctx.fillRect(278, 0, 6, 512);

    // Side door badge stripes & bold POLICE lettering on both flanks
    ctx.fillStyle = '#1D4ED8';
    ctx.fillRect(14, 178, 92, 152);
    ctx.fillRect(406, 178, 92, 152);

    ctx.fillStyle = '#FFFFFF';
    ctx.font = 'bold 34px sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.save();
    ctx.translate(60, 254);
    ctx.rotate(-Math.PI / 2);
    ctx.fillText('POLICE', 0, 0);
    ctx.restore();
    ctx.save();
    ctx.translate(452, 254);
    ctx.rotate(Math.PI / 2);
    ctx.fillText('POLICE', 0, 0);
    ctx.restore();
  } else if (livery === 'fire-rescue') {
    // Bold white & yellow diagonal rescue stripes + FIRE shield badge
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(0, 216, 512, 76);
    ctx.fillStyle = accentHex;
    ctx.fillRect(0, 200, 512, 16);
    ctx.fillRect(0, 292, 512, 16);

    // Diagonal hazard chevrons along rear body
    ctx.fillStyle = accentHex;
    for (let i = -2; i < 12; i++) {
      ctx.beginPath();
      ctx.moveTo(i * 52, 340);
      ctx.lineTo(i * 52 + 24, 340);
      ctx.lineTo(i * 52 - 18, 492);
      ctx.lineTo(i * 52 - 42, 492);
      ctx.closePath();
      ctx.fill();
    }

    // Center shield + FIRE lettering
    ctx.fillStyle = '#FACC15';
    ctx.beginPath();
    ctx.arc(256, 120, 44, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = '#991B1B';
    ctx.font = 'bold 30px sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText('FIRE', 256, 122);
  } else if (livery === 'ambulance') {
    // High-contrast red/orange EMS band + crisp medical cross emblem on sides & roof
    ctx.fillStyle = accentHex;
    ctx.fillRect(0, 198, 512, 104);
    ctx.fillStyle = '#F97316';
    ctx.fillRect(0, 184, 512, 14);
    ctx.fillRect(0, 302, 512, 14);

    // Roof white emblem plate & red medical cross
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(184, 176, 144, 148);
    ctx.fillStyle = '#DC2626';
    ctx.fillRect(238, 194, 36, 112);
    ctx.fillRect(200, 232, 112, 36);

    // Side cross accents
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(46, 224, 20, 52);
    ctx.fillRect(30, 240, 52, 20);
    ctx.fillRect(446, 224, 20, 52);
    ctx.fillRect(430, 240, 52, 20);
  }

  ctx.restore();
}

export function createCarLiveryTexture(
  paintHex: string,
  accentHex: string,
  livery: LiveryId,
  maxAniso: number,
  size = 512,
): THREE.CanvasTexture {
  const safeSize = size === 256 ? 256 : 512;
  const [canvas, ctx] = makeCanvas(safeSize, safeSize);
  drawCarLiveryCell(ctx, paintHex, accentHex, livery, 0, 0, safeSize);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.minFilter = THREE.LinearMipmapLinearFilter;
  tex.anisotropy = maxAniso;
  return tex;
}

/**
 * Packs up to 16 racer car liveries into ONE power-of-2 shared texture atlas
 * with inset gutters so mipmapping stays clean and batched chassis cars bind 1 texture total.
 */
export function createCarLiveryAtlas(
  entries: CarLiveryAtlasEntry[],
  maxAniso: number,
  targetCellSize = 256,
): CarLiveryAtlas {
  const count = Math.max(1, entries.length);
  const gridDim =
    count <= 1 ? 1 : count <= 4 ? 2 : count <= 16 ? 4 : Math.ceil(Math.sqrt(count));
  const cellSize = targetCellSize <= 128 ? 128 : 256;
  const atlasSize = gridDim * cellSize;
  const gutter = gridDim > 1 ? 4 : 0;

  const [canvas, ctx] = makeCanvas(atlasSize, atlasSize);
  ctx.fillStyle = '#1E293B';
  ctx.fillRect(0, 0, atlasSize, atlasSize);
  const rects: AtlasUvRect[] = [];

  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    const col = i % gridDim;
    const row = Math.floor(i / gridDim);
    const cellX = col * cellSize;
    const cellY = row * cellSize;

    // Fill outer gutter with base paint color so bilinear/mipmap taps at edges never bleed another car's paint
    ctx.fillStyle = entry.paintHex;
    ctx.fillRect(cellX, cellY, cellSize, cellSize);

    const innerSize = cellSize - gutter * 2;
    drawCarLiveryCell(
      ctx,
      entry.paintHex,
      entry.accentHex,
      entry.livery,
      cellX + gutter,
      cellY + gutter,
      innerSize,
    );

    const u0 = (cellX + gutter) / atlasSize;
    const uScale = innerSize / atlasSize;
    // flipY = true on CanvasTexture -> row 0 (top of canvas) sits at V = [1 - 1/gridDim, 1]
    const vTop = 1 - (cellY + gutter) / atlasSize;
    const vScale = innerSize / atlasSize;
    const v0 = vTop - vScale;
    rects.push({ u0, v0, uScale, vScale });
  }

  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.minFilter = THREE.LinearMipmapLinearFilter;
  texture.anisotropy = maxAniso;
  return { texture, rects };
}

export function createContactShadowTexture(): THREE.CanvasTexture {
  const [canvas, ctx] = makeCanvas(128, 128);
  const grad = ctx.createRadialGradient(64, 64, 10, 64, 64, 60);
  grad.addColorStop(0, 'rgba(15, 23, 42, 0.62)');
  grad.addColorStop(0.55, 'rgba(15, 23, 42, 0.28)');
  grad.addColorStop(1, 'rgba(15, 23, 42, 0)');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, 128, 128);
  const tex = new THREE.CanvasTexture(canvas);
  return tex;
}

export function createBoosterChevronTexture(maxAniso: number): THREE.CanvasTexture {
  const w = 256;
  const h = 512;
  const [canvas, ctx] = makeCanvas(w, h);
  ctx.clearRect(0, 0, w, h);

  // 1 tall, sharply-angled pale-yellow forward-pointing chevron (canvas top y = 0 -> +Z forward)
  const tipY = 44;
  const outerWingY = 360;
  const innerTipY = 140;
  const innerWingY = 432;
  const marginX = 24;

  const grad = ctx.createLinearGradient(0, tipY, 0, innerWingY);
  grad.addColorStop(0, 'rgba(255, 245, 200, 0.72)');
  grad.addColorStop(0.55, 'rgba(255, 232, 168, 0.48)');
  grad.addColorStop(1, 'rgba(255, 218, 138, 0.22)');

  ctx.beginPath();
  ctx.moveTo(w * 0.5, tipY);
  ctx.lineTo(w - marginX, outerWingY);
  ctx.lineTo(w - marginX - 28, innerWingY);
  ctx.lineTo(w * 0.5, innerTipY);
  ctx.lineTo(marginX + 28, innerWingY);
  ctx.lineTo(marginX, outerWingY);
  ctx.closePath();

  ctx.fillStyle = grad;
  ctx.fill();

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.wrapS = THREE.ClampToEdgeWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(1, 1.35);
  tex.anisotropy = Math.min(8, maxAniso);
  return tex;
}

export function createJumpLipTexture(maxAniso: number): THREE.CanvasTexture {
  const w = 256;
  const h = 64;
  const [canvas, ctx] = makeCanvas(w, h);
  drawJumpLipRegion(ctx, 0, 0, w, h);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = Math.min(4, maxAniso);
  return tex;
}

