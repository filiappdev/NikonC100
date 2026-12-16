import { CrosshairParams } from '../types/survey';
import { loadImage } from './imageUtils';

export const CROSSHAIR_RETICLE_ASSET = '/assets/aistudio/image_35a7e8e8.png';
const DISTO_RED_HEX = '#DC2626';

let cachedReticleCanvas: HTMLCanvasElement | null = null;
let reticleLoadPromise: Promise<HTMLCanvasElement> | null = null;
const readyListeners = new Set<() => void>();

function buildTransparentReticleCanvas(img: HTMLImageElement): HTMLCanvasElement {
  const w = img.naturalWidth || img.width;
  const h = img.naturalHeight || img.height;
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;

  const ctx = canvas.getContext('2d');
  if (!ctx) return canvas;

  ctx.drawImage(img, 0, 0, w, h);
  const imageData = ctx.getImageData(0, 0, w, h);
  const data = imageData.data;

  for (let i = 0; i < data.length; i += 4) {
    const r = data[i];
    const g = data[i + 1];
    const b = data[i + 2];
    const origA = data[i + 3];

    // Convert white background to transparency while preserving smooth anti-aliased red strokes
    const minGB = Math.min(g, b);
    const rawAlpha = (255 - minGB) * 1.15;
    const alpha = rawAlpha < 10 ? 0 : Math.min(255, Math.round(rawAlpha));

    if (alpha === 0 || origA === 0) {
      data[i + 3] = 0;
      continue;
    }

    const a = alpha / 255;
    data[i] = Math.max(0, Math.min(255, Math.round((r - (1 - a) * 255) / a)));
    data[i + 1] = Math.max(0, Math.min(255, Math.round((g - (1 - a) * 255) / a)));
    data[i + 2] = Math.max(0, Math.min(255, Math.round((b - (1 - a) * 255) / a)));
    data[i + 3] = Math.round((origA * alpha) / 255);
  }

  ctx.putImageData(imageData, 0, 0);
  return canvas;
}

export function loadTransparentReticleCanvas(): Promise<HTMLCanvasElement> {
  if (cachedReticleCanvas) {
    return Promise.resolve(cachedReticleCanvas);
  }
  if (!reticleLoadPromise) {
    reticleLoadPromise = loadImage(CROSSHAIR_RETICLE_ASSET)
      .then((img) => {
        const processed = buildTransparentReticleCanvas(img);
        cachedReticleCanvas = processed;
        readyListeners.forEach((cb) => cb());
        readyListeners.clear();
        return processed;
      })
      .catch((err) => {
        reticleLoadPromise = null;
        throw err;
      });
  }
  return reticleLoadPromise;
}

export function subscribeReticleReady(onReady: () => void): () => void {
  if (cachedReticleCanvas) {
    onReady();
    return () => {};
  }
  readyListeners.add(onReady);
  void loadTransparentReticleCanvas().catch(() => {
    readyListeners.delete(onReady);
  });
  return () => {
    readyListeners.delete(onReady);
  };
}

export function drawCrosshairOverlay(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  params: CrosshairParams,
  sizeFactor = 0.56,
): void {
  if (w <= 0 || h <= 0) return;

  const cx = (w * params.xPct) / 100;
  const cy = (h * params.yPct) / 100;
  const minSide = Math.min(w, h);
  const reticleSize = minSide * sizeFactor * params.scale;

  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 0, w, h);
  ctx.clip();

  ctx.translate(cx, cy);
  ctx.rotate((params.angleDeg * Math.PI) / 180);

  if (cachedReticleCanvas) {
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.shadowColor = 'rgba(255, 255, 255, 0.35)';
    ctx.shadowBlur = Math.max(1.5, reticleSize * 0.008);
    ctx.drawImage(
      cachedReticleCanvas,
      -reticleSize / 2,
      -reticleSize / 2,
      reticleSize,
      reticleSize,
    );
  } else {
    void loadTransparentReticleCanvas().catch(() => {});
    const arm = reticleSize * 0.45;
    ctx.strokeStyle = DISTO_RED_HEX;
    ctx.lineWidth = Math.max(2.5, minSide * 0.006);
    ctx.beginPath();
    ctx.arc(0, 0, reticleSize * 0.42, 0, Math.PI * 2);
    ctx.moveTo(0, -arm);
    ctx.lineTo(0, arm);
    ctx.moveTo(-arm, 0);
    ctx.lineTo(arm, 0);
    ctx.stroke();
  }

  ctx.restore();
}

const STATION_BLUE_HEX = '#2563EB';
const STATION_BLUE_DARK = '#1D4ED8';

function drawMapPinShape(
  ctx: CanvasRenderingContext2D,
  cx: number,
  cy: number,
  pinHeight: number,
  fillHex: string,
  strokeHex: string,
): void {
  const r = pinHeight * 0.34;
  const headY = cy - pinHeight + r;

  ctx.save();
  ctx.shadowColor = 'rgba(0, 0, 0, 0.36)';
  ctx.shadowBlur = Math.max(2, pinHeight * 0.14);
  ctx.shadowOffsetY = Math.max(1, pinHeight * 0.06);

  ctx.beginPath();
  ctx.moveTo(cx, cy);
  ctx.bezierCurveTo(
    cx - r * 0.45,
    cy - pinHeight * 0.32,
    cx - r,
    headY + r * 0.55,
    cx - r,
    headY,
  );
  ctx.arc(cx, headY, r, Math.PI, 0, false);
  ctx.bezierCurveTo(
    cx + r,
    headY + r * 0.55,
    cx + r * 0.45,
    cy - pinHeight * 0.32,
    cx,
    cy,
  );
  ctx.closePath();

  ctx.fillStyle = fillHex;
  ctx.fill();

  ctx.shadowColor = 'transparent';
  ctx.lineWidth = Math.max(1.5, pinHeight * 0.08);
  ctx.strokeStyle = '#FFFFFF';
  ctx.stroke();

  ctx.beginPath();
  ctx.arc(cx, headY, r * 0.38, 0, Math.PI * 2);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();

  ctx.beginPath();
  ctx.arc(cx, cy, Math.max(1.8, pinHeight * 0.075), 0, Math.PI * 2);
  ctx.fillStyle = strokeHex;
  ctx.fill();
  ctx.strokeStyle = '#FFFFFF';
  ctx.lineWidth = Math.max(1, pinHeight * 0.04);
  ctx.stroke();
  ctx.restore();
}

function drawQuarterShadedTarget(
  ctx: CanvasRenderingContext2D,
  cx: number,
  cy: number,
  size: number,
  primaryColor: string,
): void {
  ctx.save();
  const radius = size * 0.42;

  // Outer circle background (white)
  ctx.beginPath();
  ctx.arc(cx, cy, radius, 0, Math.PI * 2);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = Math.max(2, size * 0.05);
  ctx.stroke();

  // Quadrants: top-right and bottom-left shaded with primaryColor (red)
  ctx.fillStyle = primaryColor;
  
  // Top-right quadrant
  ctx.beginPath();
  ctx.moveTo(cx, cy);
  ctx.arc(cx, cy, radius, -Math.PI / 2, 0, false);
  ctx.closePath();
  ctx.fill();

  // Bottom-left quadrant
  ctx.beginPath();
  ctx.moveTo(cx, cy);
  ctx.arc(cx, cy, radius, Math.PI / 2, Math.PI, false);
  ctx.closePath();
  ctx.fill();

  // Crosshairs extending out
  const armLength = size * 0.78;
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = Math.max(2, size * 0.045);
  ctx.beginPath();
  ctx.moveTo(cx, cy - armLength);
  ctx.lineTo(cx, cy + armLength);
  ctx.moveTo(cx - armLength, cy);
  ctx.lineTo(cx + armLength, cy);
  ctx.stroke();

  // Center dot
  ctx.beginPath();
  ctx.arc(cx, cy, radius * 0.16, 0, Math.PI * 2);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = Math.max(1.5, size * 0.03);
  ctx.stroke();

  ctx.restore();
}

function drawElevationSymbol(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  size: number,
  color: string,
): void {
  const w = size * 1.1;
  const triH = size * 0.82;
  const cx = x + w / 2;
  const apexY = y + triH;
  const datumY = y + size * 0.92;

  ctx.save();
  // White fill for whole inverted triangle
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(x + w, y);
  ctx.lineTo(cx, apexY);
  ctx.closePath();
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();

  // Left half shaded solid (classic CAD/survey elevation benchmark symbol)
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(cx, y);
  ctx.lineTo(cx, apexY);
  ctx.closePath();
  ctx.fillStyle = color;
  ctx.fill();

  // Triangle outline
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(x + w, y);
  ctx.lineTo(cx, apexY);
  ctx.closePath();
  ctx.strokeStyle = color;
  ctx.lineWidth = Math.max(1.1, size * 0.11);
  ctx.lineJoin = 'round';
  ctx.stroke();

  // Horizontal elevation datum bar at apex
  ctx.beginPath();
  ctx.moveTo(x - w * 0.1, datumY);
  ctx.lineTo(x + w * 1.1, datumY);
  ctx.stroke();
  ctx.restore();
}

export function drawPlanMarkerOverlay(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  params: CrosshairParams,
  labelText: string,
  options?: { isSecondary?: boolean; color?: 'red' | 'blue'; subLabel?: string },
): void {
  if (w <= 0 || h <= 0) return;
  const isSecondary = Boolean(options?.isSecondary);
  const isBlue = options?.color === 'blue';
  const fillHex = isBlue ? STATION_BLUE_HEX : DISTO_RED_HEX;
  const textHex = isBlue ? STATION_BLUE_DARK : isSecondary ? '#991B1B' : DISTO_RED_HEX;

  ctx.save();
  if (isSecondary) {
    ctx.globalAlpha = 0.85;
  }

  const cx = (w * params.xPct) / 100;
  const cy = (h * params.yPct) / 100;
  const minSide = Math.min(w, h);
  const symbolSize = Math.max(22, Math.min(90, minSide * 0.08 * params.scale));

  if (isBlue) {
    drawMapPinShape(ctx, cx, cy, symbolSize, fillHex, textHex);
  } else {
    drawQuarterShadedTarget(ctx, cx, cy, symbolSize, fillHex);
  }

  const cleanLabel = labelText.trim();
  const cleanSub = options?.subLabel?.trim() ?? '';
  if (cleanLabel || cleanSub) {
    const fontSize = Math.max(11, Math.min(30, Math.round(minSide * 0.023)));
    const subFontSize = Math.max(9, Math.round(fontSize * 0.84));
    const padX = Math.max(6, Math.round(fontSize * 0.45));
    const padY = Math.max(3, Math.round(fontSize * 0.28));
    const lineGap = cleanLabel && cleanSub ? Math.max(3, Math.round(fontSize * 0.2)) : 0;
    const maxTextW = Math.max(80, w * 0.44);

    const elevIconSize = cleanSub ? Math.max(8, Math.round(subFontSize * 0.95)) : 0;
    const elevIconW = cleanSub ? elevIconSize * 1.15 : 0;
    const elevGap = cleanSub ? Math.max(4, Math.round(subFontSize * 0.35)) : 0;

    ctx.font = `700 ${fontSize}px system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`;
    const mainWidth = cleanLabel ? Math.min(maxTextW, ctx.measureText(cleanLabel).width) : 0;

    ctx.font = `600 ${subFontSize}px ui-monospace, SFMono-Regular, Menlo, monospace`;
    const subTextMaxW = Math.max(40, maxTextW - elevIconW - elevGap);
    const subTextWidth = cleanSub
      ? Math.min(subTextMaxW, ctx.measureText(cleanSub).width)
      : 0;
    const subRowWidth = cleanSub ? elevIconW + elevGap + subTextWidth : 0;

    const textW = Math.max(mainWidth, subRowWidth);
    const boxW = textW + padX * 2;
    const contentH =
      (cleanLabel ? fontSize : 0) + lineGap + (cleanSub ? subFontSize : 0);
    const boxH = contentH + padY * 2;

    // Position caption centered horizontally UNDER the pin/target
    const bottomExtent = isBlue ? 0 : symbolSize * 0.78;
    const topExtent = isBlue ? symbolSize : symbolSize * 0.78;
    const gap = Math.max(5, symbolSize * 0.18);

    let boxX = cx - boxW / 2;
    boxX = Math.max(4, Math.min(w - boxW - 4, boxX));

    let boxY = cy + bottomExtent + gap;
    if (boxY + boxH > h - 4) {
      boxY = cy - topExtent - gap - boxH;
    }
    boxY = Math.max(4, Math.min(h - boxH - 4, boxY));

    const radius = Math.max(4, Math.round(fontSize * 0.3));
    ctx.fillStyle = isSecondary
      ? 'rgba(255, 255, 255, 0.9)'
      : 'rgba(255, 255, 255, 0.97)';
    ctx.strokeStyle = fillHex;
    ctx.lineWidth = Math.max(1.5, minSide * 0.0028);

    ctx.beginPath();
    ctx.roundRect(boxX, boxY, boxW, boxH, radius);
    ctx.fill();
    ctx.stroke();

    let textCursorY = boxY + padY;
    ctx.textBaseline = 'top';
    if (cleanLabel) {
      ctx.font = `700 ${fontSize}px system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`;
      ctx.fillStyle = textHex;
      const labelDrawX = boxX + (boxW - mainWidth) / 2;
      ctx.fillText(cleanLabel, labelDrawX, textCursorY, maxTextW);
      textCursorY += fontSize + lineGap;
    }
    if (cleanSub) {
      const subStartX = boxX + (boxW - subRowWidth) / 2;
      const iconTopY = textCursorY + Math.max(0, (subFontSize - elevIconSize) / 2);
      drawElevationSymbol(ctx, subStartX, iconTopY, elevIconSize, '#334155');
      ctx.font = `600 ${subFontSize}px ui-monospace, SFMono-Regular, Menlo, monospace`;
      ctx.fillStyle = '#1E293B';
      ctx.fillText(cleanSub, subStartX + elevIconW + elevGap, textCursorY, subTextMaxW);
    }
  }

  ctx.restore();
}

export async function renderBurnedCrosshairDataUrl(
  rawDataUrl: string,
  params: CrosshairParams,
  quality = 0.88,
): Promise<string> {
  const [img] = await Promise.all([
    loadImage(rawDataUrl),
    loadTransparentReticleCanvas(),
  ]);
  const w = img.naturalWidth;
  const h = img.naturalHeight;
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas 2D context unavailable');

  ctx.drawImage(img, 0, 0, w, h);
  drawCrosshairOverlay(ctx, w, h, params);
  return canvas.toDataURL('image/jpeg', quality);
}

export interface PlanCompositeMarker {
  params: CrosshairParams;
  label: string;
  subLabel?: string;
  color?: 'red' | 'blue';
}

export async function renderCompositePlanDataUrl(
  planDataUrl: string,
  markers: PlanCompositeMarker[],
  quality = 0.9,
): Promise<string> {
  const img = await loadImage(planDataUrl);
  const w = img.naturalWidth;
  const h = img.naturalHeight;
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas 2D context unavailable');

  ctx.drawImage(img, 0, 0, w, h);
  markers.forEach((m) => {
    drawPlanMarkerOverlay(ctx, w, h, m.params, m.label, {
      color: m.color,
      subLabel: m.subLabel,
    });
  });
  return canvas.toDataURL('image/jpeg', quality);
}
