import type { Worker } from 'tesseract.js';
import { DistoModel } from '../types/survey';
import { loadImage } from './imageUtils';

export interface TotalStationOcrResult {
  ha: string;
  hd: string;
  vd: string;
}

let workerPromise: Promise<Worker> | null = null;

async function getOcrWorker(): Promise<Worker> {
  if (!workerPromise) {
    workerPromise = (async () => {
      const { createWorker } = await import('tesseract.js');
      const worker = await createWorker('eng');
      await worker.setParameters({
        // Include G/g for Gon, U/u for potential V confusions, signs and units
        tessedit_char_whitelist: '0123456789.,+-°º\'"’‘`:;mMHADVNhadvnUuGg ',
        tessedit_pageseg_mode: '6' as never,
        preserve_interword_spaces: '1',
      });
      return worker;
    })();
  }
  return workerPromise;
}

// Standard HD44780 / KS0066 5x7 dot-matrix LCD glyphs used on the Nikon C-100 display
const HD44780_GLYPHS: Record<string, readonly string[]> = {
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11111', '00010', '00100', '00010', '00001', '10001', '01110'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  V: ['10001', '10001', '10001', '10001', '10001', '01010', '00100'],
  D: ['11110', '10001', '10001', '10001', '10001', '10001', '11110'],
  H: ['10001', '10001', '10001', '11111', '10001', '10001', '10001'],
  A: ['01110', '10001', '10001', '10001', '11111', '10001', '10001'],
  G: ['01110', '10001', '10000', '10111', '10001', '10001', '01111'],
  m: ['00000', '00000', '11010', '10101', '10101', '10001', '10001'],
  ':': ['00000', '01100', '01100', '00000', '01100', '01100', '00000'],
};

interface BinaryLcdImage {
  width: number;
  height: number;
  /** 1 = dark LCD dot, 0 = light background */
  bin: Uint8Array;
}

/**
 * Local adaptive mean thresholding using an integral image.
 * Completely immune to uneven flash glare across the Nikon C-100 LCD.
 */
function buildAdaptiveBinaryFromRegion(
  img: HTMLImageElement,
  rx: number,
  ry: number,
  rw: number,
  rh: number,
  ratio = 0.87,
  targetW = 960,
): BinaryLcdImage {
  const scale = targetW / Math.max(1, rw);
  const width = Math.max(64, Math.round(rw * scale));
  const height = Math.max(32, Math.round(rh * scale));

  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas 2D context unavailable');

  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(img, rx, ry, rw, rh, 0, 0, width, height);

  const rgba = ctx.getImageData(0, 0, width, height).data;
  const gray = new Uint8Array(width * height);
  for (let i = 0, p = 0; i < rgba.length; i += 4, p++) {
    gray[p] = Math.round(
      0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2],
    );
  }

  const stride = width + 1;
  const integral = new Float64Array(stride * (height + 1));
  for (let y = 0; y < height; y++) {
    let rowSum = 0;
    const rowOff = (y + 1) * stride;
    const prevOff = y * stride;
    const gOff = y * width;
    for (let x = 0; x < width; x++) {
      rowSum += gray[gOff + x];
      integral[rowOff + x + 1] = integral[prevOff + x + 1] + rowSum;
    }
  }

  const radius = Math.max(12, Math.round(Math.min(width, height) * 0.05));
  const raw = new Uint8Array(width * height);
  for (let y = 0; y < height; y++) {
    const y0 = Math.max(0, y - radius);
    const y1 = Math.min(height - 1, y + radius);
    const r0 = y0 * stride;
    const r1 = (y1 + 1) * stride;
    for (let x = 0; x < width; x++) {
      const x0 = Math.max(0, x - radius);
      const x1 = Math.min(width - 1, x + radius);
      const area = (x1 - x0 + 1) * (y1 - y0 + 1);
      const sum =
        integral[r1 + x1 + 1] -
        integral[r0 + x1 + 1] -
        integral[r1 + x0] +
        integral[r0 + x0];
      if (gray[y * width + x] < (sum / area) * ratio) {
        raw[y * width + x] = 1;
      }
    }
  }

  // Filter isolated 1-px dust specks while keeping all 2x2 LCD dots intact
  const bin = new Uint8Array(width * height);
  for (let y = 1; y < height - 1; y++) {
    for (let x = 1; x < width - 1; x++) {
      const idx = y * width + x;
      if (!raw[idx]) continue;
      let nb = 0;
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          if (raw[(y + dy) * width + (x + dx)]) nb++;
        }
      }
      if (nb >= 3) bin[idx] = 1;
    }
  }

  return { width, height, bin };
}

function findLcdRowBands(lcd: BinaryLcdImage): Array<[number, number]> {
  const { width: w, height: h, bin } = lcd;
  const x0 = Math.round(w * 0.06);
  const x1 = Math.round(w * 0.94);
  // Strictly restrict to top 3 rows (VD, HA, HD) and exclude Row 4 (MSR 1/5 BAT)
  const yStart = Math.round(h * 0.08);
  const yEnd = Math.round(h * 0.74);

  const rowSums = new Int32Array(h);
  for (let y = yStart; y < yEnd; y++) {
    let s = 0;
    const off = y * w;
    for (let x = x0; x < x1; x++) s += bin[off + x];
    rowSums[y] = s;
  }

  const thresh = Math.max(12, Math.round((x1 - x0) * 0.025));
  const bands: Array<[number, number]> = [];
  let inBand = false;
  let bStart = 0;
  let gap = 0;

  for (let y = yStart; y < yEnd; y++) {
    if (rowSums[y] >= thresh) {
      if (!inBand) {
        inBand = true;
        bStart = y;
      }
      gap = 0;
    } else if (inBand) {
      gap++;
      if (gap > 6) {
        const bEnd = y - gap;
        if (bEnd - bStart >= h * 0.08) {
          bands.push([bStart, bEnd + 1]);
        }
        inBand = false;
      }
    }
  }
  if (inBand) {
    const bEnd = yEnd - gap - 1;
    if (bEnd - bStart >= h * 0.08) {
      bands.push([bStart, bEnd + 1]);
    }
  }

  return bands;
}

function findCharSpansInBand(
  lcd: BinaryLcdImage,
  ry0: number,
  ry1: number,
  x0: number,
  x1: number,
): Array<[number, number]> {
  const { width: w, bin } = lcd;
  const ch = ry1 - ry0;
  const colSums = new Int32Array(x1 - x0);
  for (let x = x0; x < x1; x++) {
    let s = 0;
    for (let y = ry0; y < ry1; y++) s += bin[y * w + x];
    colSums[x - x0] = s;
  }

  const maxGap = Math.max(2, Math.round(ch * 0.055));
  const minW = Math.max(5, Math.round(ch * 0.14));
  const spans: Array<[number, number]> = [];
  let inSpan = false;
  let start = 0;
  let gap = 0;

  for (let i = 0; i < colSums.length; i++) {
    if (colSums[i] >= 3) {
      if (!inSpan) {
        inSpan = true;
        start = i;
      }
      gap = 0;
    } else if (inSpan) {
      gap++;
      if (gap > maxGap) {
        const end = i - gap;
        if (end - start + 1 >= minW) {
          spans.push([x0 + start, x0 + end + 1]);
        }
        inSpan = false;
      }
    }
  }
  if (inSpan) {
    const end = colSums.length - gap - 1;
    if (end - start + 1 >= minW) {
      spans.push([x0 + start, x0 + end + 1]);
    }
  }
  return spans;
}

function matchDotMatrixGlyph(
  lcd: BinaryLcdImage,
  cx0: number,
  cx1: number,
  ry0: number,
  ry1: number,
  allowed: string,
): { ch: string; score: number } {
  const { width: w, bin } = lcd;
  const cw = cx1 - cx0;
  const ch = ry1 - ry0;

  let iy0 = ry1;
  let iy1 = ry0;
  let ink = 0;
  let bottomInk = 0;
  let midInk = 0;
  const bottomCut = ry0 + ch * 0.55;
  const midTop = ry0 + ch * 0.25;
  const midBot = ry0 + ch * 0.78;
  for (let y = ry0; y < ry1; y++) {
    for (let x = cx0; x < cx1; x++) {
      if (bin[y * w + x]) {
        ink++;
        if (y >= bottomCut) bottomInk++;
        if (y >= midTop && y <= midBot) midInk++;
        if (y < iy0) iy0 = y;
        if (y > iy1) iy1 = y;
      }
    }
  }

  const ih = iy1 - iy0 + 1;
  if (ink < Math.max(12, ch * 0.3)) {
    return { ch: '', score: -1 };
  }

  const relTop = (iy0 - ry0) / Math.max(1, ch);
  const relBottom = (iy1 - ry0) / Math.max(1, ch);

  // Solid dot '.' sits on the bottom baseline of the 5x7 cell (immune to stray top specks)
  if (
    allowed.includes('.') &&
    cw <= ch * 0.48 &&
    ink <= ch * ch * 0.16 &&
    ((ih <= ch * 0.44 && relTop >= 0.46) || bottomInk >= ink * 0.85)
  ) {
    return { ch: '.', score: 0.99 };
  }

  // Minus sign '-' sits vertically centered across the 5x7 cell
  if (
    allowed.includes('-') &&
    cw >= ch * 0.32 &&
    ink <= ch * ch * 0.22 &&
    ((ih <= ch * 0.28 && relTop >= 0.24 && relBottom <= 0.78) ||
      midInk >= ink * 0.9)
  ) {
    return { ch: '-', score: 0.99 };
  }

  const sampleGrid = (yStart: number, yEnd: number): Float32Array => {
    const g = new Float32Array(35);
    const cellW = cw / 5;
    const cellH = (yEnd - yStart) / 7;
    for (let r = 0; r < 7; r++) {
      for (let c = 0; c < 5; c++) {
        let on = 0;
        let tot = 0;
        const px0 = Math.floor(cx0 + c * cellW);
        const px1 = Math.max(px0 + 1, Math.floor(cx0 + (c + 1) * cellW));
        const py0 = Math.floor(yStart + r * cellH);
        const py1 = Math.max(py0 + 1, Math.floor(yStart + (r + 1) * cellH));
        for (let py = py0; py < py1; py++) {
          const rowOff = py * w;
          for (let px = px0; px < px1; px++) {
            tot++;
            if (bin[rowOff + px]) on++;
          }
        }
        g[r * 5 + c] = tot > 0 ? on / tot : 0;
      }
    }
    return g;
  };

  const gTight = sampleGrid(iy0, iy1 + 1);
  const gFull = sampleGrid(ry0, ry1);

  let bestCh = '';
  let bestScore = -1;
  for (const key of allowed) {
    const pat = HD44780_GLYPHS[key];
    if (!pat) continue;
    const g = key === 'm' || key === ':' ? gFull : gTight;
    let dot = 0;
    let normG = 0;
    let normP = 0;
    for (let r = 0; r < 7; r++) {
      for (let c = 0; c < 5; c++) {
        const p = pat[r][c] === '1' ? 1 : 0;
        const v = g[r * 5 + c];
        dot += v * p;
        normG += v * v;
        normP += p * p;
      }
    }
    const score = dot / Math.sqrt(Math.max(1e-6, normG * normP));
    if (score > bestScore) {
      bestScore = score;
      bestCh = key;
    }
  }

  return { ch: bestCh, score: bestScore };
}

interface DotMatrixReadingResult {
  reading: TotalStationOcrResult;
  confidence: number;
  matchedLabels: number;
}

function tryReadNikonDotMatrixRegion(
  img: HTMLImageElement,
  rx: number,
  ry: number,
  rw: number,
  rh: number,
): DotMatrixReadingResult | null {
  if (rw < 120 || rh < 50) return null;
  const lcd = buildAdaptiveBinaryFromRegion(img, rx, ry, rw, rh, 0.87, 960);
  const rows = findLcdRowBands(lcd);
  if (rows.length < 3) return null;

  const { width: w } = lcd;
  const sx0 = Math.round(w * 0.06);
  const sx1 = Math.round(w * 0.94);

  let vd = '';
  let ha = '';
  let hd = '';
  let matchedLabels = 0;
  let scoreSum = 0;
  let scoredRows = 0;

  // Strictly process top 3 rows: 1ª = VD (m), 2ª = HA (G), 3ª = HD (m). Row 4 (MSR) excluded.
  for (let i = 0; i < 3; i++) {
    const [ry0, ry1] = rows[i];
    const spans = findCharSpansInBand(lcd, ry0, ry1, sx0, sx1);
    if (spans.length < 3) continue;

    // Inspect row label on the left (< 22% width)
    const labelSpans = spans.filter(([, b]) => b <= w * 0.22);
    const labelChars = labelSpans
      .map(([a, b]) => matchDotMatrixGlyph(lcd, a, b, ry0, ry1, 'VDHA:'))
      .filter((m) => m.score >= 0.6)
      .map((m) => m.ch)
      .join('');

    const isVdLabel = /^V?D|^VD/i.test(labelChars);
    const isHaLabel = /^HA/i.test(labelChars);
    const isHdLabel = /^HD/i.test(labelChars);

    // Inspect right unit (column 15, >= 85% width) and exclude only the matched unit span
    // so full 16-char values (-1250.450, 399.9998, 9999.999) never lose their last digit.
    const lastSpan = spans[spans.length - 1];
    const hasRightUnit = lastSpan && lastSpan[0] >= w * 0.85;
    const unitChar = hasRightUnit
      ? matchDotMatrixGlyph(lcd, lastSpan[0], lastSpan[1], ry0, ry1, 'mG')
      : { ch: '', score: 0 };
    const unitSpan = hasRightUnit && unitChar.score >= 0.45 ? lastSpan : null;

    // Extract numeric characters strictly between label and unit
    const numSpans = spans.filter(
      (s) => s[0] > w * 0.22 && s !== unitSpan && s[1] < w * 0.9,
    );
    const numMatches = numSpans
      .map(([a, b]) => matchDotMatrixGlyph(lcd, a, b, ry0, ry1, '0123456789.-'))
      .filter((m) => m.ch && m.score >= 0.72);

    const rawNum = numMatches.map((m) => m.ch).join('');
    if (!rawNum) continue;

    const avgRowScore =
      numMatches.reduce((acc, m) => acc + m.score, 0) / numMatches.length;

    if (i === 0) {
      const normalized = normalizeDistanceValue(rawNum, true);
      if (normalized) {
        vd = normalized;
        if (isVdLabel) matchedLabels++;
        scoreSum += avgRowScore;
        scoredRows++;
      }
    } else if (i === 1) {
      const angle = normalizeAngleValue(
        `${rawNum}${unitChar.ch === 'G' ? ' G' : ''}`,
      );
      if (angle) {
        ha = angle;
        if (isHaLabel || unitChar.ch === 'G') matchedLabels++;
        scoreSum += avgRowScore;
        scoredRows++;
      }
    } else if (i === 2) {
      const normalized = normalizeDistanceValue(rawNum, false);
      if (normalized) {
        hd = normalized;
        if (isHdLabel) matchedLabels++;
        scoreSum += avgRowScore;
        scoredRows++;
      }
    }
  }

  if (scoredRows === 0) return null;
  return {
    reading: { vd, ha, hd },
    confidence: scoreSum / scoredRows,
    matchedLabels,
  };
}

function tryNikonDotMatrix(img: HTMLImageElement): TotalStationOcrResult | null {
  const sw = Math.max(1, img.naturalWidth);
  const sh = Math.max(1, img.naturalHeight);

  // 1) Try full image first (ideal when captured through the tight camera LCD guide)
  const candidates: Array<[number, number, number, number]> = [
    [0, 0, sw, sh],
  ];

  // 2) If uncropped portrait photo of the Nikon C-100 instrument, probe common LCD regions
  if (sh >= sw) {
    candidates.push(
      [sw * 0.14, sh * 0.36, sw * 0.56, sh * 0.19],
      [sw * 0.12, sh * 0.34, sw * 0.72, sh * 0.24],
      [sw * 0.10, sh * 0.30, sw * 0.80, sh * 0.36],
    );
  } else {
    candidates.push([sw * 0.12, sh * 0.18, sw * 0.76, sh * 0.64]);
  }

  let best: DotMatrixReadingResult | null = null;
  for (const [rx, ry, rw, rh] of candidates) {
    const res = tryReadNikonDotMatrixRegion(img, rx, ry, rw, rh);
    if (!res) continue;

    const complete =
      Boolean(res.reading.vd && res.reading.ha && res.reading.hd) &&
      res.reading.vd.includes('.') &&
      res.reading.hd.includes('.');

    if (complete && res.matchedLabels >= 2 && res.confidence >= 0.85) {
      return res.reading;
    }

    if (
      !best ||
      res.matchedLabels > best.matchedLabels ||
      (res.matchedLabels === best.matchedLabels &&
        res.confidence > best.confidence)
    ) {
      best = res;
    }
  }

  if (
    best &&
    best.matchedLabels >= 2 &&
    best.confidence >= 0.82 &&
    (best.reading.vd || best.reading.ha || best.reading.hd)
  ) {
    return best.reading;
  }
  return null;
}

type PreprocessMode =
  | 'ADAPTIVE_BINARY'
  | 'DOT_MATRIX_CLOSING'
  | 'UPSCALED_CONTRAST'
  | 'UPSCALED_ORIGINAL'
  | 'OTSU_BINARY';

function computeOtsuThreshold(gray: Uint8ClampedArray): number {
  const hist = new Uint32Array(256);
  for (let i = 0; i < gray.length; i++) {
    hist[gray[i]]++;
  }
  const total = gray.length;
  let sum = 0;
  for (let t = 0; t < 256; t++) sum += t * hist[t];

  let sumB = 0;
  let wB = 0;
  let maxVar = -1;
  let threshold = 128;

  for (let t = 0; t < 256; t++) {
    wB += hist[t];
    if (wB === 0) continue;
    const wF = total - wB;
    if (wF === 0) break;

    sumB += t * hist[t];
    const mB = sumB / wB;
    const mF = (sum - sumB) / wF;
    const betweenVar = wB * wF * (mB - mF) * (mB - mF);
    if (betweenVar > maxVar) {
      maxVar = betweenVar;
      threshold = t;
    }
  }
  return threshold;
}

function preprocessCanvasForScreen(
  img: HTMLImageElement,
  model: DistoModel,
  mode: PreprocessMode,
): HTMLCanvasElement {
  const srcW = Math.max(1, img.naturalWidth);
  const srcH = Math.max(1, img.naturalHeight);

  if (mode === 'ADAPTIVE_BINARY') {
    const lcd = buildAdaptiveBinaryFromRegion(img, 0, 0, srcW, srcH, 0.87, 960);
    const pad = 28;
    const canvas = document.createElement('canvas');
    canvas.width = lcd.width + pad * 2;
    canvas.height = lcd.height + pad * 2;
    const ctx = canvas.getContext('2d');
    if (!ctx) throw new Error('Canvas 2D context unavailable');
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    const out = ctx.createImageData(lcd.width, lcd.height);
    for (let p = 0, i = 0; p < lcd.bin.length; p++, i += 4) {
      // Gentle 1px dark dilation closes dot-matrix gaps for Tesseract
      let black = lcd.bin[p] === 1;
      if (!black) {
        const y = Math.floor(p / lcd.width);
        const x = p - y * lcd.width;
        if (x > 0 && x < lcd.width - 1 && y > 0 && y < lcd.height - 1) {
          black =
            lcd.bin[p - 1] === 1 ||
            lcd.bin[p + 1] === 1 ||
            lcd.bin[p - lcd.width] === 1 ||
            lcd.bin[p + lcd.width] === 1;
        }
      }
      const v = black ? 0 : 255;
      out.data[i] = v;
      out.data[i + 1] = v;
      out.data[i + 2] = v;
      out.data[i + 3] = 255;
    }
    ctx.putImageData(out, pad, pad);
    return canvas;
  }

  const minTargetW = 800;
  const minTargetH = 420;
  let scale = 1;
  if (srcW < minTargetW || srcH < minTargetH) {
    scale = Math.min(4.5, Math.max(minTargetW / srcW, minTargetH / srcH));
  } else if (Math.max(srcW, srcH) > 1600) {
    scale = 1600 / Math.max(srcW, srcH);
  }

  const drawW = Math.max(1, Math.round(srcW * scale));
  const drawH = Math.max(1, Math.round(srcH * scale));
  const pad = 28;

  const canvas = document.createElement('canvas');
  canvas.width = drawW + pad * 2;
  canvas.height = drawH + pad * 2;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas 2D context unavailable');

  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(img, pad, pad, drawW, drawH);

  if (mode === 'UPSCALED_ORIGINAL') {
    return canvas;
  }

  const imageData = ctx.getImageData(0, 0, canvas.width, canvas.height);
  const data = imageData.data;

  if (mode === 'DOT_MATRIX_CLOSING') {
    const contrast = 1.6;
    const translate = (-0.5 * contrast + 0.5) * 255;
    const copy = new Uint8ClampedArray(data.length);
    for (let i = 0; i < data.length; i += 4) {
      const lum = 0.299 * data[i] + 0.587 * data[i + 1] + 0.114 * data[i + 2];
      const v = Math.max(0, Math.min(255, lum * contrast + translate));
      copy[i] = v;
    }
    const w = canvas.width;
    const h = canvas.height;
    for (let y = 1; y < h - 1; y++) {
      for (let x = 2; x < w - 2; x++) {
        const idx = (y * w + x) * 4;
        let minV = copy[idx];
        for (let dy = -1; dy <= 1; dy++) {
          for (let dx = -2; dx <= 2; dx++) {
            const nIdx = ((y + dy) * w + (x + dx)) * 4;
            if (copy[nIdx] < minV) minV = copy[nIdx];
          }
        }
        data[idx] = minV;
        data[idx + 1] = minV;
        data[idx + 2] = minV;
      }
    }
    ctx.putImageData(imageData, 0, 0);
    return canvas;
  }

  if (mode === 'UPSCALED_CONTRAST') {
    const contrast = model === 'CLASSIC' ? 1.45 : 1.3;
    const translate = (-0.5 * contrast + 0.5) * 255;
    for (let i = 0; i < data.length; i += 4) {
      const lum = 0.299 * data[i] + 0.587 * data[i + 1] + 0.114 * data[i + 2];
      const v = Math.max(0, Math.min(255, lum * contrast + translate));
      data[i] = v;
      data[i + 1] = v;
      data[i + 2] = v;
    }
    ctx.putImageData(imageData, 0, 0);
    return canvas;
  }

  // OTSU_BINARY
  const pixelCount = canvas.width * canvas.height;
  const gray = new Uint8ClampedArray(pixelCount);
  for (let i = 0, p = 0; i < data.length; i += 4, p++) {
    gray[p] = Math.round(
      0.299 * data[i] + 0.587 * data[i + 1] + 0.114 * data[i + 2],
    );
  }
  const thresh = computeOtsuThreshold(gray);
  let darkCount = 0;
  for (let p = 0; p < pixelCount; p++) {
    if (gray[p] < thresh) darkCount++;
  }
  const invert = darkCount > pixelCount * 0.55;

  for (let i = 0, p = 0; i < data.length; i += 4, p++) {
    const isDark = gray[p] < thresh;
    const black = invert ? !isDark : isDark;
    const v = black ? 0 : 255;
    data[i] = v;
    data[i + 1] = v;
    data[i + 2] = v;
  }
  ctx.putImageData(imageData, 0, 0);
  return canvas;
}

interface OcrLineBox {
  text: string;
  centerY: number;
}

function normalizeAngleValue(raw: string): string | null {
  const cleaned = raw
    .replace(/,/g, '.')
    .replace(/[º˚*]/g, '°')
    .replace(/[’‘`]/g, "'")
    .replace(/[”″“]/g, '"')
    .replace(/''/g, '"')
    .replace(/[oO]/g, (_m, offset, str) => {
      const prev = str[offset - 1] ?? '';
      const next = str[offset + 1] ?? '';
      if (/\d/.test(prev) && /\d/.test(next)) return '°';
      return '0';
    })
    .trim();

  // Gon angle (0.0000 G to 399.9998 G), tolerant of OCR-corrupted trailing G/6/C.
  // Leading boundary prevents matching substrings inside 4-digit or negative distances (e.g. -1250.450).
  const gonMatch = cleaned.match(
    /(?:^|[^\d+-])(\d{1,3}\.\d{2,4})\s*(?:([gG6C])\b)?/,
  );
  if (gonMatch && !/[°'"]/.test(cleaned)) {
    const val = Number(gonMatch[1]);
    const hasExplicitG = Boolean(gonMatch[2]);
    const maxGon = hasExplicitG ? 400.0 : 399.9999;
    if (Number.isFinite(val) && val >= 0 && val <= maxGon) {
      return `${gonMatch[1]} G`;
    }
  }

  // Pattern 1: explicit DMS symbols
  const dmsMatch = cleaned.match(
    /(\d{1,4})\s*[°]?\s*(\d{2})\s*['’,]\s*(\d{2})\s*"?/,
  );
  if (dmsMatch) {
    let deg = dmsMatch[1];
    const min = dmsMatch[2];
    const sec = dmsMatch[3];
    if (deg.length === 4 && Number(deg) > 360 && deg.endsWith('0')) {
      deg = deg.slice(0, 3);
    }
    if (Number(deg) <= 360 && Number(min) < 60 && Number(sec) < 60) {
      return `${deg}°${min}'${sec}"`;
    }
  }

  // Pattern 2: degree symbol present without prime
  const degOnlyMatch = cleaned.match(/(\d{1,3})\s*°\s*(\d{2})\s*['\s]*(\d{2})/);
  if (degOnlyMatch) {
    const deg = degOnlyMatch[1];
    const min = degOnlyMatch[2];
    const sec = degOnlyMatch[3];
    if (Number(deg) <= 360 && Number(min) < 60 && Number(sec) < 60) {
      return `${deg}°${min}'${sec}"`;
    }
  }

  // Pattern 3: 3 space-separated groups (e.g. "311 26 00")
  const spacedMatch = cleaned.match(/(\d{1,3})\s+(\d{2})\s+(\d{2})/);
  if (spacedMatch) {
    const deg = spacedMatch[1];
    const min = spacedMatch[2];
    const sec = spacedMatch[3];
    if (Number(deg) <= 360 && Number(min) < 60 && Number(sec) < 60) {
      return `${deg}°${min}'${sec}"`;
    }
  }

  return null;
}

function normalizeDistanceValue(
  raw: string,
  allowNegative = true,
): string | null {
  const cleaned = raw
    .replace(/,/g, '.')
    .replace(/[oO]/g, '0')
    .replace(/([+-])\s+(\d)/g, '$1$2')
    .replace(/(\d)\s*\.\s*(\d)/g, '$1.$2')
    .replace(/[mM]/g, ' ')
    .trim();

  // Nikon C-100: max 4 integer digits + 3 decimals (0.000..9999.999 m, signed for VD)
  const decMatch = cleaned.match(/(?:^|[^\d])([+-]?\d{1,4}\.\d{1,3})(?!\d)/);
  if (decMatch) {
    const token = decMatch[1];
    const val = Number(token);
    if (
      Number.isFinite(val) &&
      Math.abs(val) <= 9999.999 &&
      (allowNegative || val >= 0)
    ) {
      return allowNegative ? token : token.replace(/^[+-]/, '');
    }
  }

  const intMatch = cleaned.match(/(?:^|[^\d.])([+-]?\d{1,4})(?![\d.])/);
  if (intMatch) {
    const token = intMatch[1];
    const val = Number(token);
    if (
      Number.isFinite(val) &&
      Math.abs(val) <= 9999 &&
      (allowNegative || val >= 0)
    ) {
      return allowNegative ? token : token.replace(/^[+-]/, '');
    }
  }

  return null;
}

interface ParsedPass {
  reading: TotalStationOcrResult;
  score: number;
}

function parseTotalStationLines(
  lines: OcrLineBox[],
  fullText: string,
): ParsedPass {
  let orderedLines = lines
    .slice()
    .sort((a, b) => a.centerY - b.centerY)
    .map((l) => l.text.trim())
    .filter((t) => t.length > 0);

  if (orderedLines.length === 0 && fullText.trim()) {
    orderedLines = fullText
      .split(/\r?\n/)
      .map((t) => t.trim())
      .filter((t) => t.length > 0);
  }

  const expandedLines: string[] = [];
  for (const line of orderedLines) {
    const parts = line
      .split(/(?=(?:VD|HA|HD|UD)\s*[:;])/i)
      .map((p) => p.trim())
      .filter(Boolean);
    expandedLines.push(...parts);
  }

  // Strictly exclude Row 4 (MSR 1/5 BAT status bar)
  const dataLines = expandedLines.filter(
    (l) => !/(?:MSR|BAT|\b1\/5\b)/i.test(l.trim()),
  );

  let vd = '';
  let ha = '';
  let hd = '';
  let score = 0;

  const consumedIndexes = new Set<number>();

  // Pass A: Match explicit labels (1ª riga VD, 2ª riga HA, 3ª riga HD)
  dataLines.forEach((line, idx) => {
    const vdMatch = line.match(
      /^(?:V\s*[DO0]|U\s*[DO0]|Y\s*[DO0]|7\s*[DO0]|1\s*D)\s*[:;.-]?\s*(.+)$/i,
    );
    if (vdMatch && !vd) {
      const parsed = normalizeDistanceValue(vdMatch[1], true);
      if (parsed) {
        vd = parsed;
        score += parsed.includes('.') ? 4 : 2;
        consumedIndexes.add(idx);
        return;
      }
    }

    const haMatch = line.match(
      /^(?:H\s*[A4]|4\s*A|N\s*A|11\s*A)\s*[:;.-]?\s*(.+)$/i,
    );
    if (haMatch && !ha) {
      const parsed = normalizeAngleValue(haMatch[1]);
      if (parsed) {
        ha = parsed;
        score += 4;
        consumedIndexes.add(idx);
        return;
      }
    }

    const hdMatch = line.match(
      /^(?:H\s*[DO0]|4\s*[DO0]|M\s*[DO0]|N\s*[DO0])\s*[:;.-]?\s*(.+)$/i,
    );
    if (hdMatch && !hd) {
      const parsed = normalizeDistanceValue(hdMatch[1], false);
      if (parsed) {
        hd = parsed;
        score += parsed.includes('.') ? 4 : 2;
        consumedIndexes.add(idx);
        return;
      }
    }
  });

  // Pass B: Strict top-to-bottom Nikon C-100 positional order:
  // 1ª riga = VD (Dislivello, m) · 2ª riga = HA (Angolo, G) · 3ª riga = HD (Distanza, m)
  if (!vd || !ha || !hd) {
    if (!ha) {
      for (let i = 0; i < dataLines.length; i++) {
        if (consumedIndexes.has(i)) continue;
        // Prefer lines carrying explicit G/° or middle row when 3 rows exist
        if (/\bG\b|°/i.test(dataLines[i]) || (dataLines.length >= 3 && i === 1)) {
          const ang = normalizeAngleValue(dataLines[i]);
          if (ang) {
            ha = ang;
            score += 2.5;
            consumedIndexes.add(i);
            break;
          }
        }
      }
    }

    const distCandidates: { val: string; idx: number }[] = [];
    for (let i = 0; i < dataLines.length; i++) {
      if (consumedIndexes.has(i)) continue;
      const dist = normalizeDistanceValue(dataLines[i]);
      if (dist) distCandidates.push({ val: dist, idx: i });
    }

    // Top remaining line fills VD (1ª riga)
    if (!vd && distCandidates.length > 0) {
      const topCand = distCandidates.shift()!;
      vd = topCand.val;
      consumedIndexes.add(topCand.idx);
      score += vd.includes('.') ? 2 : 1;
    }

    // Bottom remaining line fills HD (3ª riga)
    if (!hd && distCandidates.length > 0) {
      const btmCand = distCandidates.shift()!;
      hd = btmCand.val;
      consumedIndexes.add(btmCand.idx);
      score += hd.includes('.') ? 2 : 1;
    }

    if (!ha) {
      for (let i = 0; i < dataLines.length; i++) {
        if (consumedIndexes.has(i)) continue;
        const ang = normalizeAngleValue(dataLines[i]);
        if (ang) {
          ha = ang;
          score += 2;
          consumedIndexes.add(i);
          break;
        }
      }
    }
  }

  return {
    reading: { ha, hd, vd },
    score,
  };
}

function cropHorizontalBand(
  img: HTMLImageElement,
  topPct: number,
  bottomPct: number,
): HTMLCanvasElement {
  const srcW = Math.max(1, img.naturalWidth);
  const srcH = Math.max(1, img.naturalHeight);
  const cropY = Math.max(0, Math.floor(srcH * topPct));
  const cropH = Math.min(srcH - cropY, Math.ceil(srcH * (bottomPct - topPct)));

  const lcd = buildAdaptiveBinaryFromRegion(img, 0, cropY, srcW, cropH, 0.87, 920);
  const pad = 24;
  const canvas = document.createElement('canvas');
  canvas.width = lcd.width + pad * 2;
  canvas.height = lcd.height + pad * 2;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas 2D context unavailable');
  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  const out = ctx.createImageData(lcd.width, lcd.height);
  for (let p = 0, i = 0; p < lcd.bin.length; p++, i += 4) {
    let black = lcd.bin[p] === 1;
    if (!black) {
      const y = Math.floor(p / lcd.width);
      const x = p - y * lcd.width;
      if (x > 0 && x < lcd.width - 1 && y > 0 && y < lcd.height - 1) {
        black =
          lcd.bin[p - 1] === 1 ||
          lcd.bin[p + 1] === 1 ||
          lcd.bin[p - lcd.width] === 1 ||
          lcd.bin[p + lcd.width] === 1;
      }
    }
    const v = black ? 0 : 255;
    out.data[i] = v;
    out.data[i + 1] = v;
    out.data[i + 2] = v;
    out.data[i + 3] = 255;
  }
  ctx.putImageData(out, pad, pad);
  return canvas;
}

export async function extractTotalStationReading(
  imageDataUrl: string,
  model: DistoModel,
): Promise<TotalStationOcrResult> {
  const img = await loadImage(imageDataUrl);

  // Fast offline primary path: exact Nikon C-100 HD44780 5x7 dot-matrix reader
  // Immune to flash glare and slashed-zero ('0' vs '8') OCR confusion.
  const dotMatrixHit = tryNikonDotMatrix(img);
  if (
    dotMatrixHit &&
    dotMatrixHit.vd &&
    dotMatrixHit.ha &&
    dotMatrixHit.hd
  ) {
    return dotMatrixHit;
  }

  const worker = await getOcrWorker();

  const runOnCanvas = async (canvas: HTMLCanvasElement): Promise<ParsedPass> => {
    const result = await worker.recognize(canvas, {}, { blocks: true });
    const lines: OcrLineBox[] = [];

    const blocks = result.data.blocks ?? [];
    for (const block of blocks) {
      for (const paragraph of block.paragraphs) {
        for (const line of paragraph.lines) {
          const centerY = (line.bbox.y0 + line.bbox.y1) / 2;
          lines.push({ text: line.text, centerY });
        }
      }
    }

    return parseTotalStationLines(lines, result.data.text);
  };

  const modes: PreprocessMode[] = [
    'ADAPTIVE_BINARY',
    'DOT_MATRIX_CLOSING',
    'UPSCALED_CONTRAST',
    'UPSCALED_ORIGINAL',
    'OTSU_BINARY',
  ];

  const passes: ParsedPass[] = [];
  if (dotMatrixHit) {
    passes.push({ reading: dotMatrixHit, score: 8 });
  }

  for (const mode of modes) {
    const canvas = preprocessCanvasForScreen(img, model, mode);
    const pass = await runOnCanvas(canvas);
    passes.push(pass);
    if (
      pass.reading.vd &&
      pass.reading.ha &&
      pass.reading.hd &&
      pass.score >= 10
    ) {
      return pass.reading;
    }
  }

  passes.sort((a, b) => b.score - a.score);
  const best = passes[0]?.reading ?? { ha: '', hd: '', vd: '' };

  const merged: TotalStationOcrResult = {
    vd: best.vd || passes.find((p) => p.reading.vd)?.reading.vd || '',
    ha: best.ha || passes.find((p) => p.reading.ha)?.reading.ha || '',
    hd: best.hd || passes.find((p) => p.reading.hd)?.reading.hd || '',
  };

  // 3-Band targeted geometric ROI fallback (Row 1: VD, Row 2: HA, Row 3: HD)
  // Row 4 (MSR 1/5 BAT) is strictly excluded. Generous bottom margin preserves decimal '.'
  if (!merged.vd || !merged.ha || !merged.hd) {
    try {
      await worker.setParameters({ tessedit_pageseg_mode: '7' as never });
      if (!merged.vd) {
        const c1 = cropHorizontalBand(img, 0.06, 0.34);
        const r1 = await worker.recognize(c1);
        const p1 = parseTotalStationLines([], r1.data.text);
        merged.vd = p1.reading.vd || normalizeDistanceValue(r1.data.text, true) || '';
      }
      if (!merged.ha) {
        const c2 = cropHorizontalBand(img, 0.28, 0.55);
        const r2 = await worker.recognize(c2);
        const p2 = parseTotalStationLines([], r2.data.text);
        merged.ha = p2.reading.ha || normalizeAngleValue(r2.data.text) || '';
      }
      if (!merged.hd) {
        const c3 = cropHorizontalBand(img, 0.49, 0.76);
        const r3 = await worker.recognize(c3);
        const p3 = parseTotalStationLines([], r3.data.text);
        merged.hd = p3.reading.hd || normalizeDistanceValue(r3.data.text, false) || '';
      }
    } catch {
      // Keep merged from full passes
    } finally {
      await worker.setParameters({ tessedit_pageseg_mode: '6' as never }).catch(() => {});
    }
  }

  return merged;
}

export async function extractDistoMeasure(
  imageDataUrl: string,
  model: DistoModel,
): Promise<string | null> {
  const res = await extractTotalStationReading(imageDataUrl, model);
  return res.hd || null;
}
