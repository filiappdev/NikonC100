import { CrosshairParams } from '../types/survey';
import { assetUrl } from '../utils/assetUrl';
import { loadImage } from './imageUtils';

export const CROSSHAIR_RETICLE_ASSET = assetUrl('/assets/aistudio/image_35a7e8e8.png');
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

const POINT_BLUE_HEX = '#2563EB';
const POINT_BLUE_DARK = '#1D4ED8';
const STATION_RED_HEX = '#DC2626';
const STATION_RED_DARK = '#991B1B';

/**
 * Classic topographic Station symbol (matches attached reference):
 * Red equilateral triangle outline + thin dashed red crosshair + small red center circle & solid dot.
 */
function drawStationTriangleSymbol(
  ctx: CanvasRenderingContext2D,
  cx: number,
  cy: number,
  size: number,
  primaryColor: string,
): void {
  const triR = size * 0.44;
  const topY = cy - triR;
  const baseY = cy + triR * 0.56;
  const halfBase = triR * 0.88;
  const armLength = size * 0.86;
  const centerCircleR = Math.max(3, size * 0.145);
  const centerDotR = Math.max(1.5, size * 0.055);
  const strokeW = Math.max(1.8, size * 0.052);
  const dashW = Math.max(1.0, size * 0.025);

  ctx.save();

  // Subtle white halo behind dashed lines & triangle for legibility over dark/busy plans
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';

  // Thin dashed crosshair extending past triangle edges
  ctx.setLineDash([Math.max(4, size * 0.14), Math.max(2.5, size * 0.085)]);
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.72)';
  ctx.lineWidth = dashW + 1.4;
  ctx.beginPath();
  ctx.moveTo(cx, cy - armLength);
  ctx.lineTo(cx, cy + armLength);
  ctx.moveTo(cx - armLength, cy);
  ctx.lineTo(cx + armLength, cy);
  ctx.stroke();

  ctx.globalAlpha = 0.78;
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = dashW;
  ctx.beginPath();
  ctx.moveTo(cx, cy - armLength);
  ctx.lineTo(cx, cy + armLength);
  ctx.moveTo(cx - armLength, cy);
  ctx.lineTo(cx + armLength, cy);
  ctx.stroke();

  ctx.setLineDash([]);
  ctx.globalAlpha = 1;

  // Equilateral triangle outline (white halo + solid red stroke)
  ctx.beginPath();
  ctx.moveTo(cx, topY);
  ctx.lineTo(cx + halfBase, baseY);
  ctx.lineTo(cx - halfBase, baseY);
  ctx.closePath();
  ctx.fillStyle = 'rgba(255, 255, 255, 0.52)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.85)';
  ctx.lineWidth = strokeW + 2;
  ctx.stroke();
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = strokeW;
  ctx.stroke();

  // Small inner circle outline + solid center dot
  ctx.beginPath();
  ctx.arc(cx, cy, centerCircleR, 0, Math.PI * 2);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = Math.max(1.2, size * 0.036);
  ctx.stroke();

  ctx.beginPath();
  ctx.arc(cx, cy, centerDotR, 0, Math.PI * 2);
  ctx.fillStyle = primaryColor;
  ctx.fill();

  ctx.restore();
}

/**
 * Classic topographic Survey Point target symbol (matches attached reference):
 * Blue quadrant-shaded circle (top-left & bottom-right filled) + solid crosshair + small white center circle.
 */
function drawQuarterShadedTarget(
  ctx: CanvasRenderingContext2D,
  cx: number,
  cy: number,
  size: number,
  primaryColor: string,
): void {
  ctx.save();
  const radius = size * 0.36;
  const armLength = size * 0.72;
  const hairW = Math.max(1.2, size * 0.032);
  const ringW = Math.max(1.5, size * 0.042);

  // Subtle white halo behind crosshair lines for legibility on dark drawings
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.8)';
  ctx.lineWidth = hairW + 1.6;
  ctx.beginPath();
  ctx.moveTo(cx, cy - armLength);
  ctx.lineTo(cx, cy + armLength);
  ctx.moveTo(cx - armLength, cy);
  ctx.lineTo(cx + armLength, cy);
  ctx.stroke();

  // Thin solid crosshairs extending out
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = hairW;
  ctx.beginPath();
  ctx.moveTo(cx, cy - armLength);
  ctx.lineTo(cx, cy + armLength);
  ctx.moveTo(cx - armLength, cy);
  ctx.lineTo(cx + armLength, cy);
  ctx.stroke();

  // Outer circle background (white) with white halo
  ctx.beginPath();
  ctx.arc(cx, cy, radius, 0, Math.PI * 2);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.85)';
  ctx.lineWidth = ringW + 1.6;
  ctx.stroke();

  // Quadrants: top-left (PI -> 3PI/2) and bottom-right (0 -> PI/2) filled with primaryColor (blue)
  ctx.fillStyle = primaryColor;

  // Top-left quadrant
  ctx.beginPath();
  ctx.moveTo(cx, cy);
  ctx.arc(cx, cy, radius, Math.PI, Math.PI * 1.5, false);
  ctx.closePath();
  ctx.fill();

  // Bottom-right quadrant
  ctx.beginPath();
  ctx.moveTo(cx, cy);
  ctx.arc(cx, cy, radius, 0, Math.PI / 2, false);
  ctx.closePath();
  ctx.fill();

  // Crisp outer ring stroke
  ctx.beginPath();
  ctx.arc(cx, cy, radius, 0, Math.PI * 2);
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = ringW;
  ctx.stroke();

  // Center hollow white circle with primaryColor outline
  ctx.beginPath();
  ctx.arc(cx, cy, Math.max(2.2, radius * 0.2), 0, Math.PI * 2);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  ctx.strokeStyle = primaryColor;
  ctx.lineWidth = Math.max(1.2, size * 0.032);
  ctx.stroke();

  ctx.restore();
}

function drawCadHaloText(
  ctx: CanvasRenderingContext2D,
  text: string,
  x: number,
  y: number,
  fillColor: string,
  maxWidth: number,
  haloWidth: number,
): void {
  ctx.lineJoin = 'round';
  ctx.miterLimit = 2;
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.94)';
  ctx.lineWidth = haloWidth;
  ctx.strokeText(text, x, y, maxWidth);
  ctx.fillStyle = fillColor;
  ctx.fillText(text, x, y, maxWidth);
}

export function drawPlanMarkerOverlay(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  params: CrosshairParams,
  labelText: string,
  options?: {
    isSecondary?: boolean;
    color?: 'red' | 'blue';
    kind?: 'station' | 'point';
    subLabel?: string;
  },
): void {
  if (w <= 0 || h <= 0) return;
  const isSecondary = Boolean(options?.isSecondary);
  // Convention: Station = RED triangle; Point = BLUE quadrant target
  const isStation = options?.kind
    ? options.kind === 'station'
    : options?.color !== 'blue';
  const fillHex = isStation ? STATION_RED_HEX : POINT_BLUE_HEX;
  const labelHex = isStation ? (isSecondary ? '#7F1D1D' : '#111827') : isSecondary ? '#1E3A8A' : '#111827';
  const subHex = isStation ? STATION_RED_DARK : POINT_BLUE_DARK;

  ctx.save();
  if (isSecondary) {
    ctx.globalAlpha = 0.88;
  }

  const cx = (w * params.xPct) / 100;
  const cy = (h * params.yPct) / 100;
  const minSide = Math.min(w, h);
  const symbolSize = Math.max(24, Math.min(96, minSide * 0.088 * params.scale));

  if (isStation) {
    drawStationTriangleSymbol(ctx, cx, cy, symbolSize, fillHex);
  } else {
    drawQuarterShadedTarget(ctx, cx, cy, symbolSize, fillHex);
  }

  const cleanLabel = labelText.trim();
  const rawSub = options?.subLabel?.trim() ?? '';
  // Display clean CAD elevation value (e.g. "+0.00" or "-0.82") without leading "q="
  const cleanSub = rawSub.replace(/^q\s*=\s*/i, '');

  if (cleanLabel || cleanSub) {
    const mainFontSize = Math.max(11, Math.min(28, Math.round(symbolSize * 0.4)));
    const subFontSize = Math.max(9, Math.min(22, Math.round(symbolSize * 0.3)));
    const haloW = Math.max(3, Math.round(mainFontSize * 0.28));
    const maxTextW = Math.max(70, w * 0.35);

    ctx.font = `700 ${mainFontSize}px system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`;
    const mainWidth = cleanLabel ? Math.min(maxTextW, ctx.measureText(cleanLabel).width) : 0;

    ctx.font = `600 ${subFontSize}px ui-monospace, SFMono-Regular, Menlo, monospace`;
    const subWidth = cleanSub ? Math.min(maxTextW, ctx.measureText(cleanSub).width) : 0;
    const neededW = Math.max(mainWidth, subWidth);

    const sideOffset = symbolSize * (isStation ? 0.52 : 0.46);
    const placeLeft = cx + sideOffset + neededW + 6 > w && cx - sideOffset - neededW - 6 >= 4;
    const textX = placeLeft ? cx - sideOffset : cx + sideOffset;

    ctx.textAlign = placeLeft ? 'right' : 'left';
    ctx.textBaseline = 'middle';

    if (cleanLabel) {
      const labelY = Math.max(
        mainFontSize * 0.65,
        Math.min(h - mainFontSize * 0.65, cy - symbolSize * (isStation ? 0.42 : 0.46)),
      );
      ctx.font = `700 ${mainFontSize}px system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`;
      drawCadHaloText(ctx, cleanLabel, textX, labelY, labelHex, maxTextW, haloW);
    }

    if (cleanSub) {
      const subY = Math.max(
        subFontSize * 0.65,
        Math.min(h - subFontSize * 0.65, cy + symbolSize * (isStation ? 0.48 : 0.48)),
      );
      ctx.font = `600 ${subFontSize}px ui-monospace, SFMono-Regular, Menlo, monospace`;
      drawCadHaloText(ctx, cleanSub, textX, subY, subHex, maxTextW, Math.max(2.5, haloW * 0.85));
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
  kind?: 'station' | 'point';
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
      kind: m.kind,
      subLabel: m.subLabel,
    });
  });
  return canvas.toDataURL('image/jpeg', quality);
}
