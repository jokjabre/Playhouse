/**
 * Compact zero-dependency ISO/IEC 18004 QR Code SVG data URL generator
 * Supports Byte mode, Error Correction Level L, Versions 1..5 (up to 106 UTF-8 bytes),
 * with a clean fallback SVG badge for inputs exceeding 106 bytes.
 */

interface QrVersionSpec {
  version: number;
  size: number;
  dataCodewords: number;
  ecCodewords: number;
  alignmentPos: number | null;
}

const QR_SPECS_L: readonly QrVersionSpec[] = [
  { version: 1, size: 21, dataCodewords: 19, ecCodewords: 7, alignmentPos: null },
  { version: 2, size: 25, dataCodewords: 34, ecCodewords: 10, alignmentPos: 18 },
  { version: 3, size: 29, dataCodewords: 55, ecCodewords: 15, alignmentPos: 22 },
  { version: 4, size: 33, dataCodewords: 80, ecCodewords: 20, alignmentPos: 26 },
  { version: 5, size: 37, dataCodewords: 108, ecCodewords: 26, alignmentPos: 30 },
];

// Format info 15-bit sequence for EC level L (01) + mask pattern 0 (000) -> 01000 -> BCH + XOR 0x5412 = 0x77C4
const FORMAT_BITS_L_MASK0 = 0x77c4;

function gfMultiply(a: number, b: number): number {
  let x = a;
  let y = b;
  let result = 0;
  while (y > 0) {
    if (y & 1) result ^= x;
    x <<= 1;
    if (x & 0x100) x ^= 0x11d;
    y >>= 1;
  }
  return result;
}

function buildRsGenerator(degree: number): number[] {
  let poly = [1];
  let root = 1;
  for (let i = 0; i < degree; i += 1) {
    const next = new Array<number>(poly.length + 1).fill(0);
    for (let j = 0; j < poly.length; j += 1) {
      next[j] ^= poly[j];
      next[j + 1] ^= gfMultiply(poly[j], root);
    }
    poly = next;
    root = gfMultiply(root, 2);
  }
  return poly;
}

function computeRsRemainder(data: number[], ecCount: number): number[] {
  const gen = buildRsGenerator(ecCount);
  const rem = new Array<number>(ecCount).fill(0);
  for (const byte of data) {
    const factor = byte ^ rem[0];
    rem.shift();
    rem.push(0);
    for (let i = 0; i < ecCount; i += 1) {
      rem[i] ^= gfMultiply(gen[i + 1], factor);
    }
  }
  return rem;
}

function encodeUtf8Bytes(text: string): number[] {
  if (typeof TextEncoder !== 'undefined') {
    return Array.from(new TextEncoder().encode(text));
  }
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i += 1) {
    bytes.push(text.charCodeAt(i) & 0xff);
  }
  return bytes;
}

function selectVersion(byteLen: number): QrVersionSpec | null {
  for (const spec of QR_SPECS_L) {
    // Byte mode header = 4 bits mode + 8 bits length = 12 bits, plus up to 4 bits terminator => needs <= dataCodewords - 2 bytes
    if (byteLen <= spec.dataCodewords - 2) {
      return spec;
    }
  }
  return null;
}

function buildCodewords(bytes: number[], spec: QrVersionSpec): number[] {
  const bits: number[] = [];
  const pushBits = (val: number, count: number) => {
    for (let i = count - 1; i >= 0; i -= 1) {
      bits.push((val >> i) & 1);
    }
  };

  // Mode indicator: Byte mode (0100)
  pushBits(0b0100, 4);
  // Character count (8 bits for versions 1..9)
  pushBits(bytes.length, 8);
  for (const b of bytes) {
    pushBits(b, 8);
  }

  const maxDataBits = spec.dataCodewords * 8;
  const terminatorLen = Math.min(4, maxDataBits - bits.length);
  pushBits(0, terminatorLen);

  while (bits.length % 8 !== 0) {
    bits.push(0);
  }

  const data: number[] = [];
  for (let i = 0; i < bits.length; i += 8) {
    let val = 0;
    for (let j = 0; j < 8; j += 1) {
      val = (val << 1) | bits[i + j];
    }
    data.push(val);
  }

  const padBytes = [0xec, 0x11];
  let padIdx = 0;
  while (data.length < spec.dataCodewords) {
    data.push(padBytes[padIdx % 2]);
    padIdx += 1;
  }

  const ec = computeRsRemainder(data, spec.ecCodewords);
  return [...data, ...ec];
}

export function buildQrMatrix(text: string): boolean[][] | null {
  const bytes = encodeUtf8Bytes(text);
  const spec = selectVersion(bytes.length);
  if (!spec) return null;

  const { size } = spec;
  const modules: boolean[][] = Array.from({ length: size }, () =>
    new Array<boolean>(size).fill(false),
  );
  const isFunction: boolean[][] = Array.from({ length: size }, () =>
    new Array<boolean>(size).fill(false),
  );

  const setFn = (r: number, c: number, dark: boolean) => {
    if (r < 0 || c < 0 || r >= size || c >= size) return;
    modules[r][c] = dark;
    isFunction[r][c] = true;
  };

  const drawFinder = (top: number, left: number) => {
    for (let dr = -1; dr <= 7; dr += 1) {
      for (let dc = -1; dc <= 7; dc += 1) {
        const r = top + dr;
        const c = left + dc;
        if (r < 0 || c < 0 || r >= size || c >= size) continue;
        const inBorder = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
        const dist = Math.max(Math.abs(dr - 3), Math.abs(dc - 3));
        const dark = inBorder && (dist === 0 || dist === 1 || dist === 3);
        setFn(r, c, dark);
      }
    }
  };

  drawFinder(0, 0);
  drawFinder(0, size - 7);
  drawFinder(size - 7, 0);

  // Timing patterns
  for (let i = 8; i < size - 8; i += 1) {
    setFn(6, i, i % 2 === 0);
    setFn(i, 6, i % 2 === 0);
  }

  // Alignment pattern for versions 2..5
  if (spec.alignmentPos !== null) {
    const center = spec.alignmentPos;
    for (let dr = -2; dr <= 2; dr += 1) {
      for (let dc = -2; dc <= 2; dc += 1) {
        const dist = Math.max(Math.abs(dr), Math.abs(dc));
        setFn(center + dr, center + dc, dist !== 1);
      }
    }
  }

  // Dark module
  setFn(size - 8, 8, true);

  // Reserve format info strips
  for (let i = 0; i <= 8; i += 1) {
    if (!isFunction[8][i]) setFn(8, i, false);
    if (!isFunction[i][8]) setFn(i, 8, false);
  }
  for (let i = size - 8; i < size; i += 1) {
    if (!isFunction[8][i]) setFn(8, i, false);
    if (!isFunction[i][8]) setFn(i, 8, false);
  }

  // Place data bits in upward/downward 2-column zig-zag with mask 0 ((r + c) % 2 === 0)
  const codewords = buildCodewords(bytes, spec);
  let bitIdx = 0;
  const totalBits = codewords.length * 8;
  let upward = true;

  for (let rightCol = size - 1; rightCol >= 1; rightCol -= 2) {
    if (rightCol === 6) rightCol = 5;
    for (let step = 0; step < size; step += 1) {
      const r = upward ? size - 1 - step : step;
      for (let colOffset = 0; colOffset < 2; colOffset += 1) {
        const c = rightCol - colOffset;
        if (isFunction[r][c]) continue;
        let bit = false;
        if (bitIdx < totalBits) {
          bit = ((codewords[bitIdx >> 3] >> (7 - (bitIdx & 7))) & 1) === 1;
          bitIdx += 1;
        }
        const masked = (r + c) % 2 === 0 ? !bit : bit;
        modules[r][c] = masked;
      }
    }
    upward = !upward;
  }

  // Write format info bits (bit 14 is MSB -> bit 0 is LSB)
  const formatBit = (idx: number) => ((FORMAT_BITS_L_MASK0 >> idx) & 1) === 1;
  for (let i = 0; i <= 5; i += 1) setFn(8, i, formatBit(14 - i));
  setFn(8, 7, formatBit(8));
  setFn(8, 8, formatBit(7));
  setFn(7, 8, formatBit(6));
  for (let i = 9; i <= 14; i += 1) setFn(14 - i, 8, formatBit(14 - i));

  for (let i = 0; i <= 7; i += 1) setFn(size - 1 - i, 8, formatBit(14 - i));
  for (let i = 8; i <= 14; i += 1) setFn(8, size - 15 + i, formatBit(14 - i));

  return modules;
}

function escapeXml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

export function buildQrSvgDataUrl(text: string): string {
  const matrix = buildQrMatrix(text);
  if (!matrix) {
    const label = escapeXml(text.slice(-16));
    const fallbackSvg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 180 180" width="180" height="180"><rect width="180" height="180" rx="12" fill="#FFFFFF"/><rect x="10" y="10" width="160" height="160" rx="8" fill="#F8FAFC" stroke="#CBD5E1" stroke-width="2"/><text x="90" y="84" text-anchor="middle" font-family="sans-serif" font-size="13" font-weight="700" fill="#0F172A">Open Pairing URL</text><text x="90" y="106" text-anchor="middle" font-family="monospace" font-size="11" fill="#475569">${label}</text></svg>`;
    return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(fallbackSvg)}`;
  }

  const quietZone = 4;
  const n = matrix.length;
  const total = n + quietZone * 2;
  const rects: string[] = [];

  for (let r = 0; r < n; r += 1) {
    for (let c = 0; c < n; c += 1) {
      if (matrix[r][c]) {
        rects.push(`<rect x="${c + quietZone}" y="${r + quietZone}" width="1" height="1"/>`);
      }
    }
  }

  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${total} ${total}" shape-rendering="crispEdges"><rect width="${total}" height="${total}" fill="#FFFFFF"/><g fill="#0F172A">${rects.join('')}</g></svg>`;
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
}
