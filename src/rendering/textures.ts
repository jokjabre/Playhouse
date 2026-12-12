import * as THREE from 'three';
import type { LiveryId } from '../types';

function makeCanvas(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d')!;
  return [canvas, ctx];
}

export function createOrangeTrackTexture(maxAniso: number, lanes = 2): THREE.CanvasTexture {
  const safeLanes = Math.max(1, Math.min(10, Math.round(lanes)));
  const w = 512;
  const h = 256;
  const [canvas, ctx] = makeCanvas(w, h);

  // Sun-worn muted orange ABS track polymer so vibrant cars pop off the deck
  ctx.fillStyle = '#CE6632';
  ctx.fillRect(0, 0, w, h);

  // Subtle organic worn-plastic scuffs/patches (seamless vertical wrap, no geometric lines)
  for (let i = 0; i < 36; i++) {
    const cx = (i * 149 + 37) % w;
    const cy = (i * 83 + 19) % h;
    const rx = 18 + (i % 5) * 10;
    const ry = 14 + (i % 4) * 8;
    ctx.fillStyle = i % 2 === 0 ? 'rgba(182, 82, 34, 0.07)' : 'rgba(226, 134, 82, 0.06)';
    for (const oy of [-h, 0, h]) {
      ctx.beginPath();
      ctx.ellipse(cx, cy + oy, rx, ry, (i % 7) * 0.3, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  // Soft outer rail margin shading (u = 0..0.2 and 0.8..1.0)
  const railPx = Math.round(w * 0.2);
  const gradL = ctx.createLinearGradient(0, 0, railPx, 0);
  gradL.addColorStop(0, '#B15022');
  gradL.addColorStop(0.65, '#C35C2B');
  gradL.addColorStop(1, 'rgba(206, 102, 50, 0)');
  ctx.fillStyle = gradL;
  ctx.fillRect(0, 0, railPx, h);

  const gradR = ctx.createLinearGradient(w, 0, w - railPx, 0);
  gradR.addColorStop(0, '#B15022');
  gradR.addColorStop(0.65, '#C35C2B');
  gradR.addColorStop(1, 'rgba(206, 102, 50, 0)');
  ctx.fillStyle = gradR;
  ctx.fillRect(w - railPx, 0, railPx, h);

  // Clean white lane divider lines only (no grooves, no cross-ribs, no extra lines)
  const floorLeft = w * 0.2;
  const floorWidth = w * 0.6;
  const lanePx = floorWidth / safeLanes;
  const dividerW = Math.max(2.5, Math.min(6, lanePx * 0.065));

  ctx.fillStyle = 'rgba(255, 252, 245, 0.64)';
  for (let l = 1; l < safeLanes; l++) {
    const laneX = floorLeft + l * lanePx;
    ctx.fillRect(laneX - dividerW * 0.5, 0, dividerW, h);
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.wrapS = THREE.ClampToEdgeWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.anisotropy = maxAniso;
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

export function createCheckeredTexture(maxAniso: number): THREE.CanvasTexture {
  const [canvas, ctx] = makeCanvas(256, 128);
  const cols = 16;
  const rows = 4;
  const cw = 256 / cols;
  const ch = 128 / rows;
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      ctx.fillStyle = (r + c) % 2 === 0 ? '#FFFFFF' : '#111827';
      ctx.fillRect(c * cw, r * ch, cw, ch);
    }
  }
  // Crisp orange top/bottom trim bars
  ctx.fillStyle = '#FF5A0A';
  ctx.fillRect(0, 0, 256, 10);
  ctx.fillRect(0, 118, 256, 10);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = maxAniso;
  return tex;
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
  if (safeSize !== 512) {
    ctx.scale(safeSize / 512, safeSize / 512);
  }
  ctx.fillStyle = paintHex;
  ctx.fillRect(0, 0, 512, 512);

  // Spectraflame metallic micro-flake sheen
  for (let i = 0; i < 640; i++) {
    const x = (i * 73 + 19) % 512;
    const y = (i * 137 + 41) % 512;
    ctx.fillStyle = i % 3 === 0 ? 'rgba(255,255,255,0.11)' : 'rgba(255,255,255,0.05)';
    ctx.fillRect(x, y, 2, 2);
  }

  if (livery === 'rally-stripes') {
    ctx.fillStyle = accentHex;
    ctx.fillRect(216, 0, 30, 512);
    ctx.fillRect(266, 0, 30, 512);
    // Crisp dark pinstripe borders
    ctx.fillStyle = 'rgba(15, 23, 42, 0.45)';
    ctx.fillRect(210, 0, 5, 512);
    ctx.fillRect(297, 0, 5, 512);
  } else if (livery === 'flames') {
    // Classic HotWheels die-cast swept racing flame graphics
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
    // Motorsport checkered diagonal band & crisp side stripes
    ctx.fillStyle = accentHex;
    ctx.fillRect(0, 210, 512, 92);
    const sq = 24;
    for (let y = 210; y < 302; y += sq) {
      for (let x = 0; x < 512; x += sq) {
        if (((x / sq + y / sq) | 0) % 2 === 0) {
          ctx.fillStyle = '#0F172A';
          ctx.fillRect(x, y, sq, sq);
        }
      }
    }
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(244, 0, 24, 512);
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = maxAniso;
  return tex;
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
  ctx.fillStyle = '#DFB94A';
  ctx.fillRect(0, 0, w, h);

  // Muted diagonal motorsport hazard stripes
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

  // Soft off-white leading edge strip
  ctx.fillStyle = '#F1F5F9';
  ctx.fillRect(0, 0, w, 6);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = Math.min(4, maxAniso);
  return tex;
}
