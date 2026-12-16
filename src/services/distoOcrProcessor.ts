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
        // Exclude 'e'/'E' so small monospace '0' digits are never misread as 'e'
        tessedit_char_whitelist: '0123456789.,+-°º\'"’‘`:;mMHADVNhadvn ',
        tessedit_pageseg_mode: '6' as never,
        preserve_interword_spaces: '1',
      });
      return worker;
    })();
  }
  return workerPromise;
}

type PreprocessMode = 'UPSCALED_CONTRAST' | 'UPSCALED_ORIGINAL' | 'OTSU_BINARY';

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

  // Upscale small images/screenshots so glyph height reaches Tesseract's 35-60px sweet spot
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

  // Fill padding with white so border characters never clip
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

  // OTSU_BINARY: convert to grayscale, threshold, ensure dark text on white background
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
    .replace(/[º˚*]/g, '°')
    .replace(/[’‘`]/g, "'")
    .replace(/[”″“]/g, '"')
    .replace(/''/g, '"')
    .replace(/[oO]/g, (_m, offset, str) => {
      // Only treat o/O as degree symbol if preceded by 1-3 digits and followed by 2 digits
      const prev = str[offset - 1] ?? '';
      const next = str[offset + 1] ?? '';
      if (/\d/.test(prev) && /\d/.test(next)) return '°';
      return '0';
    })
    .trim();

  // Gon or decimal angle check (e.g. "399.9998 G" or "123.4567")
  const gonMatch = cleaned.match(/^(\d{1,3}\.\d{2,4})\s*[gG]?$/);
  if (gonMatch) {
    const val = Number(gonMatch[1]);
    if (val <= 400.0) {
      return `${gonMatch[1]} G`;
    }
  }

  // Pattern 1: explicit DMS symbols (or missing quotes at end)
  const dmsMatch = cleaned.match(
    /(\d{1,4})\s*[°]?\s*(\d{2})\s*['’,]\s*(\d{2})\s*"?/,
  );
  if (dmsMatch) {
    let deg = dmsMatch[1];
    const min = dmsMatch[2];
    const sec = dmsMatch[3];
    // Handle case where '°' was OCR'd as '0' creating 4 digits like 3110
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

function normalizeDistanceValue(raw: string): string | null {
  const cleaned = raw
    .replace(/,/g, '.')
    .replace(/[oO]/g, '0')
    .replace(/([+-])\s+(\d)/g, '$1$2')
    .replace(/(\d)\s*\.\s*(\d)/g, '$1.$2')
    .replace(/[mM]/g, ' ')
    .trim();

  const decMatch = cleaned.match(/[+-]?\d{1,4}\.\d{1,4}/);
  if (decMatch) return decMatch[0];

  const intMatch = cleaned.match(/[+-]?\d{1,4}/);
  if (intMatch) return intMatch[0];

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
  // Build ordered text lines (fallback to splitting fullText if blocks were empty)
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

  // Also split any line that accidentally merged multiple labels (e.g. "HA: ... HD: ... VD: ...")
  const expandedLines: string[] = [];
  for (const line of orderedLines) {
    const parts = line
      .split(/(?=(?:HA|HD|VD)\s*[:;])/i)
      .map((p) => p.trim())
      .filter(Boolean);
    expandedLines.push(...parts);
  }

  let ha = '';
  let hd = '';
  let vd = '';
  let score = 0;

  const consumedIndexes = new Set<number>();

  // Pass A: Match explicit HA / HD / VD labels (including common OCR confusions)
  expandedLines.forEach((line, idx) => {
    const haMatch = line.match(
      /^(?:H\s*[A4]|4\s*A|N\s*A)\s*[:;.-]?\s*(.+)$/i,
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
      /^(?:H\s*[DO0]|4\s*D|M\s*D)\s*[:;.-]?\s*(.+)$/i,
    );
    if (hdMatch && !hd) {
      const parsed = normalizeDistanceValue(hdMatch[1]);
      if (parsed) {
        hd = parsed;
        score += parsed.includes('.') ? 4 : 2;
        consumedIndexes.add(idx);
        return;
      }
    }

    const vdMatch = line.match(
      /^(?:V\s*[DO0]|U\s*D)\s*[:;.-]?\s*(.+)$/i,
    );
    if (vdMatch && !vd) {
      const parsed = normalizeDistanceValue(vdMatch[1]);
      if (parsed) {
        vd = parsed;
        score += parsed.includes('.') ? 4 : 2;
        consumedIndexes.add(idx);
        return;
      }
    }
  });

  // Pass B: Positional / pattern fallback for any missing value (strict top-to-bottom order: HA, HD, VD)
  if (!ha || !hd || !vd) {
    const remaining = expandedLines
      .map((line, idx) => ({ line, idx }))
      .filter(({ idx }) => !consumedIndexes.has(idx));

    // 1) Look for an angle candidate anywhere remaining if HA is missing
    if (!ha) {
      for (const item of remaining) {
        const ang = normalizeAngleValue(item.line);
        if (ang) {
          ha = ang;
          score += 2.5;
          consumedIndexes.add(item.idx);
          break;
        }
      }
    }

    // 2) Remaining distance lines in top-to-bottom order fill HD then VD
    const distCandidates: string[] = [];
    for (let i = 0; i < expandedLines.length; i++) {
      if (consumedIndexes.has(i)) continue;
      const dist = normalizeDistanceValue(expandedLines[i]);
      if (dist) {
        distCandidates.push(dist);
      }
    }

    if (!hd && distCandidates.length > 0) {
      hd = distCandidates.shift()!;
      score += hd.includes('.') ? 2 : 1;
    }
    if (!vd && distCandidates.length > 0) {
      vd = distCandidates.shift()!;
      score += vd.includes('.') ? 2 : 1;
    }
  }

  return {
    reading: { ha, hd, vd },
    score,
  };
}

export async function extractTotalStationReading(
  imageDataUrl: string,
  model: DistoModel,
): Promise<TotalStationOcrResult> {
  const img = await loadImage(imageDataUrl);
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
    'UPSCALED_CONTRAST',
    'UPSCALED_ORIGINAL',
    'OTSU_BINARY',
  ];

  const passes: ParsedPass[] = [];
  for (const mode of modes) {
    const canvas = preprocessCanvasForScreen(img, model, mode);
    const pass = await runOnCanvas(canvas);
    passes.push(pass);
    // Stop early if all 3 values are cleanly extracted with labels
    if (
      pass.reading.ha &&
      pass.reading.hd.includes('.') &&
      pass.reading.vd.includes('.') &&
      pass.score >= 11
    ) {
      return pass.reading;
    }
  }

  passes.sort((a, b) => b.score - a.score);
  const best = passes[0]?.reading ?? { ha: '', hd: '', vd: '' };

  // Merge any missing field from secondary passes
  const merged: TotalStationOcrResult = {
    ha: best.ha || passes.find((p) => p.reading.ha)?.reading.ha || '',
    hd: best.hd || passes.find((p) => p.reading.hd)?.reading.hd || '',
    vd: best.vd || passes.find((p) => p.reading.vd)?.reading.vd || '',
  };

  return merged;
}

export async function extractDistoMeasure(
  imageDataUrl: string,
  model: DistoModel,
): Promise<string | null> {
  const res = await extractTotalStationReading(imageDataUrl, model);
  return res.hd || null;
}
