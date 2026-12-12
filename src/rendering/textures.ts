import * as THREE from 'three';
import type { LiveryId } from '../types';

function makeCanvas(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d')!;
  return [canvas, ctx];
}

export function createOakFloorTextures(maxAniso: number): {
  map: THREE.CanvasTexture;
  roughnessMap: THREE.CanvasTexture;
} {
  const [cColor, ctx] = makeCanvas(512, 512);
  const [cRough, rCtx] = makeCanvas(512, 512);

  // Warm sunlit natural honey oak planks
  ctx.fillStyle = '#CFA172';
  ctx.fillRect(0, 0, 512, 512);
  rCtx.fillStyle = '#9A9A9A';
  rCtx.fillRect(0, 0, 512, 512);

  const plankRows = 8;
  const plankH = 512 / plankRows;

  for (let row = 0; row < plankRows; row++) {
    const y0 = row * plankH;
    const offset = (row % 2) * 140 + ((row * 57) % 90);
    const tones = ['#CFA070', '#C69362', '#D7AC7E', '#C99869', '#D2A474'];
    const baseHex = tones[row % tones.length];

    ctx.fillStyle = baseHex;
    ctx.fillRect(0, y0, 512, plankH);

    // Subtle wood grain fibers
    for (let g = 0; g < 22; g++) {
      const gy = y0 + (g / 22) * plankH;
      ctx.strokeStyle = g % 3 === 0 ? 'rgba(115, 72, 36, 0.14)' : 'rgba(255, 232, 198, 0.12)';
      ctx.lineWidth = 1.2 + (g % 2);
      ctx.beginPath();
      ctx.moveTo(0, gy);
      for (let x = 0; x <= 512; x += 64) {
        ctx.lineTo(x, gy + Math.sin(x * 0.025 + row * 1.7 + g) * 1.6);
      }
      ctx.stroke();

      rCtx.strokeStyle = g % 2 === 0 ? 'rgba(120,120,120,0.22)' : 'rgba(180,180,180,0.18)';
      rCtx.beginPath();
      rCtx.moveTo(0, gy);
      rCtx.lineTo(512, gy);
      rCtx.stroke();
    }

    // Plank horizontal seam
    ctx.fillStyle = 'rgba(84, 52, 26, 0.42)';
    ctx.fillRect(0, y0, 512, 2);
    rCtx.fillStyle = '#E0E0E0';
    rCtx.fillRect(0, y0, 512, 3);

    // Plank vertical butt joint
    const jx = offset % 512;
    ctx.fillRect(jx, y0, 2, plankH);
    rCtx.fillRect(jx, y0, 2, plankH);
  }

  const map = new THREE.CanvasTexture(cColor);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = map.wrapT = THREE.RepeatWrapping;
  map.repeat.set(9, 7);
  map.anisotropy = maxAniso;

  const roughnessMap = new THREE.CanvasTexture(cRough);
  roughnessMap.wrapS = roughnessMap.wrapT = THREE.RepeatWrapping;
  roughnessMap.repeat.set(9, 7);
  roughnessMap.anisotropy = maxAniso;

  return { map, roughnessMap };
}

export function createPlayRugTexture(maxAniso: number): THREE.CanvasTexture {
  const [canvas, ctx] = makeCanvas(512, 512);

  // Clean modern Scandinavian-inspired kid's bedroom woven rug (slate blue, warm cream, terracotta accent)
  ctx.fillStyle = '#ECE6DA';
  ctx.fillRect(0, 0, 512, 512);

  // Outer woven border
  ctx.strokeStyle = '#2B4C7E';
  ctx.lineWidth = 28;
  ctx.strokeRect(24, 24, 464, 464);

  // Inner geometric racing track motif bands
  ctx.strokeStyle = '#D96B27';
  ctx.lineWidth = 8;
  ctx.strokeRect(52, 52, 408, 408);

  // Subtle geometric diamond grid in center
  ctx.strokeStyle = 'rgba(43, 76, 126, 0.22)';
  ctx.lineWidth = 3;
  for (let i = -512; i < 1024; i += 48) {
    ctx.beginPath();
    ctx.moveTo(i, 64);
    ctx.lineTo(i + 384, 448);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(i, 448);
    ctx.lineTo(i + 384, 64);
    ctx.stroke();
  }

  // Woven fabric stipple grain
  for (let y = 0; y < 512; y += 4) {
    ctx.fillStyle = y % 8 === 0 ? 'rgba(0,0,0,0.035)' : 'rgba(255,255,255,0.04)';
    ctx.fillRect(0, y, 512, 2);
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = maxAniso;
  return tex;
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
): THREE.CanvasTexture {
  const [canvas, ctx] = makeCanvas(512, 512);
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

export function createPosterTexture(variant: 0 | 1 | 2, maxAniso: number): THREE.CanvasTexture {
  const [canvas, ctx] = makeCanvas(384, 512);
  const palettes = [
    { bg: '#16243E', stripe: '#FF5A0A', accent: '#FACC15', title: 'GRAND PRIX', sub: 'LOOP CIRCUIT 64' },
    { bg: '#F8F4EA', stripe: '#D91E36', accent: '#1D4ED8', title: 'APEX TURBO', sub: 'DIE-CAST SERIES' },
    { bg: '#132A24', stripe: '#F59E0B', accent: '#38BDF8', title: 'GRAVITY LAB', sub: '360° VELOCITY' },
  ];
  const p = palettes[variant];

  ctx.fillStyle = p.bg;
  ctx.fillRect(0, 0, 384, 512);

  // Dynamic diagonal motorsport stripes
  ctx.fillStyle = p.stripe;
  ctx.beginPath();
  ctx.moveTo(0, 310);
  ctx.lineTo(384, 150);
  ctx.lineTo(384, 245);
  ctx.lineTo(0, 405);
  ctx.closePath();
  ctx.fill();

  // Iconic loop silhouette circle
  ctx.strokeStyle = p.accent;
  ctx.lineWidth = 22;
  ctx.beginPath();
  ctx.arc(192, 230, 108, 0, Math.PI * 2);
  ctx.stroke();

  // Stylized wedge car silhouette inside circle
  ctx.fillStyle = variant === 1 ? '#111827' : '#FFFFFF';
  ctx.beginPath();
  ctx.moveTo(105, 255);
  ctx.lineTo(155, 215);
  ctx.lineTo(255, 215);
  ctx.lineTo(285, 248);
  ctx.lineTo(285, 268);
  ctx.lineTo(105, 268);
  ctx.closePath();
  ctx.fill();

  // Typography
  ctx.fillStyle = variant === 1 ? '#111827' : '#FFFFFF';
  ctx.font = 'bold 42px sans-serif';
  ctx.textAlign = 'center';
  ctx.fillText(p.title, 192, 74);

  ctx.fillStyle = p.accent;
  ctx.font = 'bold 20px monospace';
  ctx.fillText(p.sub, 192, 466);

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
