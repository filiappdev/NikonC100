import { useCallback, useEffect, useRef, useState } from 'react';
import { ArrowLeft, Check, Crosshair, MapPin, Trash2 } from 'lucide-react';
import {
  drawPlanMarkerOverlay,
  subscribeReticleReady,
} from '../services/crosshairRenderer';
import { getImageAspectRatio } from '../services/imageUtils';
import {
  CrosshairParams,
  DEFAULT_PLAN_CROSSHAIR_PARAMS,
  PlanEditTarget,
  PlanIndex,
} from '../types/survey';

interface PlanPointModalProps {
  target: PlanEditTarget;
  onConfirm: (params: CrosshairParams, planIndex: PlanIndex) => void;
  onSwitchPlan?: (planIndex: PlanIndex) => void;
  onRemoveMarker?: () => void;
  onCancel: () => void;
}

export function PlanPointModal({
  target,
  onConfirm,
  onSwitchPlan,
  onRemoveMarker,
  onCancel,
}: PlanPointModalProps) {
  const [params, setParams] = useState<CrosshairParams>(
    target.initialParams ?? { ...DEFAULT_PLAN_CROSSHAIR_PARAMS },
  );
  const [aspectRatio, setAspectRatio] = useState<number>(4 / 3);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const containerRef = useRef<HTMLDivElement | null>(null);
  const draggingRef = useRef(false);

  const isStation = target.kind
    ? target.kind === 'station'
    : target.markerColor === 'red';
  const uploadedPlanIndices = (target.availablePlans ?? [])
    .map((img, i) => (img ? i + 1 : 0))
    .filter((n) => n > 0);
  const hasMultiplePlans = uploadedPlanIndices.length >= 2;

  useEffect(() => {
    setParams(target.initialParams ?? { ...DEFAULT_PLAN_CROSSHAIR_PARAMS });
    let active = true;
    getImageAspectRatio(target.planImgPath).then((ratio) => {
      if (active) setAspectRatio(ratio);
    });
    return () => {
      active = false;
    };
  }, [target]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onCancel();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [onCancel]);

  const redrawOverlay = useCallback(() => {
    const canvas = canvasRef.current;
    const container = containerRef.current;
    if (!canvas || !container) return;
    const rect = container.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    const width = Math.max(1, Math.round(rect.width));
    const height = Math.max(1, Math.round(rect.height));

    if (canvas.width !== width * dpr || canvas.height !== height * dpr) {
      canvas.width = width * dpr;
      canvas.height = height * dpr;
    }

    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, width, height);

    // Draw existing saved markers (red stations + blue points) on this floor plan first
    target.existingMarkers.forEach((marker) => {
      drawPlanMarkerOverlay(
        ctx,
        width,
        height,
        marker.params,
        marker.label || marker.code,
        {
          isSecondary: true,
          color: marker.color ?? 'blue',
          kind: marker.kind ?? (marker.color === 'red' ? 'station' : 'point'),
          subLabel: marker.subLabel,
        },
      );
    });

    // Draw active symbol (red triangle for station, blue quadrant target for point)
    drawPlanMarkerOverlay(
      ctx,
      width,
      height,
      params,
      target.labelText.trim() || (isStation ? 'ST1' : 'Punto'),
      {
        color: isStation ? 'red' : 'blue',
        kind: isStation ? 'station' : 'point',
        subLabel: target.subLabel,
      },
    );
  }, [params, target, isStation]);

  useEffect(() => {
    redrawOverlay();
    const unsubReticle = subscribeReticleReady(() => redrawOverlay());
    const observer = new ResizeObserver(() => redrawOverlay());
    if (containerRef.current) observer.observe(containerRef.current);
    return () => {
      unsubReticle();
      observer.disconnect();
    };
  }, [redrawOverlay]);

  const updatePositionFromPointer = (clientX: number, clientY: number) => {
    const container = containerRef.current;
    if (!container) return;
    const rect = container.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return;
    const xPct = Math.min(97, Math.max(3, ((clientX - rect.left) / rect.width) * 100));
    const yPct = Math.min(97, Math.max(3, ((clientY - rect.top) / rect.height) * 100));
    setParams((prev) => ({ ...prev, xPct, yPct }));
  };

  return (
    <div
      role="dialog"
      aria-modal="true"
      className="fixed inset-0 z-50 flex flex-col bg-black text-white"
    >
      <div className="flex flex-wrap items-center justify-between gap-2 px-3 py-2.5">
        <div className="flex min-w-0 items-center gap-2">
          <button
            type="button"
            onClick={onCancel}
            aria-label="Chiudi editor planimetria"
            className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl text-white transition-colors hover:bg-white/10"
          >
            <ArrowLeft className="h-5 w-5" />
          </button>
          <div className="min-w-0">
            <h2 className="flex items-center gap-1.5 truncate text-base font-bold">
              <MapPin
                className={`h-4 w-4 shrink-0 ${
                  isStation ? 'text-[#F87171]' : 'text-[#60A5FA]'
                }`}
              />
              <span className="truncate">
                {isStation
                  ? `Stazione su Planimetria ${target.planIndex}`
                  : `Punto su Planimetria ${target.planIndex}`}
              </span>
            </h2>
            <p className="truncate text-xs text-[#D6D3D1]">
              {isStation
                ? `Triangolo ROSSO stazione: "${target.labelText.trim() || 'ST1'}"${target.subLabel ? ` · ${target.subLabel}` : ''}`
                : `Target BLU punto: "${target.labelText.trim() || 'Punto'}"${target.subLabel ? ` · ${target.subLabel}` : ''}`}
            </p>
          </div>
        </div>

        <div className="flex items-center gap-2">
          {hasMultiplePlans && onSwitchPlan && (
            <div className="inline-flex flex-wrap gap-0.5 rounded-xl border border-white/20 bg-white/10 p-0.5">
              {uploadedPlanIndices.map((idx) => (
                <button
                  key={idx}
                  type="button"
                  onClick={() => onSwitchPlan(idx)}
                  className={`rounded-lg px-2.5 py-1 text-xs font-bold whitespace-nowrap transition-colors ${
                    target.planIndex === idx
                      ? isStation
                        ? 'bg-[#DC2626] text-white'
                        : 'bg-[#2563EB] text-white'
                      : 'text-[#D6D3D1] hover:text-white'
                  }`}
                >
                  PLAN {idx}
                </button>
              ))}
            </div>
          )}

          {onRemoveMarker && target.initialParams && (
            <button
              type="button"
              onClick={onRemoveMarker}
              title="Rimuovi simbolo dalla planimetria"
              className="flex h-10 shrink-0 items-center gap-1.5 rounded-xl border border-[#F87171]/50 px-3 text-xs font-bold text-[#FCA5A5] transition-colors hover:bg-[#DC2626]/20"
            >
              <Trash2 className="h-4 w-4" />
              <span>Rimuovi</span>
            </button>
          )}
        </div>
      </div>

      <p className="px-4 pb-2 text-center text-[13px] text-[#D6D3D1]">
        Tocca o trascina sulla planimetria per posizionare il simbolo{' '}
        <span className={isStation ? 'font-bold text-[#F87171]' : 'font-bold text-[#60A5FA]'}>
          {isStation ? 'ROSSO (stazione)' : 'BLU (punto)'}
        </span>
      </p>

      <div className="flex min-h-0 flex-1 items-center justify-center p-3">
        <div
          ref={containerRef}
          style={{ aspectRatio: String(aspectRatio) }}
          onPointerDown={(e) => {
            draggingRef.current = true;
            e.currentTarget.setPointerCapture(e.pointerId);
            updatePositionFromPointer(e.clientX, e.clientY);
          }}
          onPointerMove={(e) => {
            if (!draggingRef.current) return;
            updatePositionFromPointer(e.clientX, e.clientY);
          }}
          onPointerUp={() => {
            draggingRef.current = false;
          }}
          onPointerCancel={() => {
            draggingRef.current = false;
          }}
          className={`relative max-h-full max-w-full cursor-crosshair touch-none overflow-hidden rounded-[14px] border-2 bg-[#1C1917] ${
            isStation ? 'border-[#DC2626]' : 'border-[#2563EB]'
          }`}
        >
          <img
            src={target.planImgPath}
            alt={`Planimetria ${target.planIndex}`}
            draggable={false}
            className="h-full w-full select-none object-contain"
          />
          <canvas
            ref={canvasRef}
            className="pointer-events-none absolute inset-0 h-full w-full"
          />
        </div>
      </div>

      <div className="rounded-t-[20px] bg-[#1C1917] px-4 py-4">
        <div className="mx-auto max-w-2xl space-y-2.5">
          <div className="grid grid-cols-2 gap-3">
            <PlanSliderRow
              label="Posizione X"
              valueText={`${params.xPct.toFixed(1)}%`}
              value={params.xPct}
              min={3}
              max={97}
              step={0.2}
              onChange={(xPct) => setParams((p) => ({ ...p, xPct }))}
            />
            <PlanSliderRow
              label="Posizione Y"
              valueText={`${params.yPct.toFixed(1)}%`}
              value={params.yPct}
              min={3}
              max={97}
              step={0.2}
              onChange={(yPct) => setParams((p) => ({ ...p, yPct }))}
            />
          </div>

          <PlanSliderRow
            label="Dimensione pin"
            valueText={`${params.scale.toFixed(2)}x`}
            value={params.scale}
            min={0.3}
            max={2.0}
            step={0.05}
            onChange={(scale) => setParams((p) => ({ ...p, scale }))}
          />

          <div className="flex items-center gap-2.5 pt-1.5">
            <button
              type="button"
              onClick={() => setParams({ ...DEFAULT_PLAN_CROSSHAIR_PARAMS })}
              className="flex h-12 items-center justify-center gap-1.5 rounded-xl border border-[#A8A29E]/50 px-4 text-sm font-bold text-white transition-colors hover:bg-white/10"
            >
              <Crosshair className="h-4 w-4" />
              <span>Centra</span>
            </button>

            <button
              type="button"
              onClick={() => onConfirm(params, target.planIndex)}
              className={`flex h-12 flex-1 items-center justify-center gap-1.5 rounded-xl px-4 text-sm font-extrabold text-white transition-colors ${
                isStation
                  ? 'bg-[#DC2626] hover:bg-[#B91C1C]'
                  : 'bg-[#2563EB] hover:bg-[#1D4ED8]'
              }`}
            >
              <Check className="h-4 w-4" />
              <span>Conferma su Planimetria {target.planIndex}</span>
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}

function PlanSliderRow({
  label,
  valueText,
  value,
  min,
  max,
  step,
  onChange,
}: {
  label: string;
  valueText: string;
  value: number;
  min: number;
  max: number;
  step: number;
  onChange: (val: number) => void;
}) {
  return (
    <div className="space-y-1">
      <div className="flex items-center justify-between text-[11px] font-bold">
        <span className="text-[#D6D3D1]">{label}</span>
        <span className="font-mono tabular-nums text-[#FB923C]">{valueText}</span>
      </div>
      <input
        type="range"
        min={min}
        max={max}
        step={step}
        value={value}
        onChange={(e) => onChange(parseFloat(e.target.value))}
        className="h-2 w-full cursor-pointer accent-[#EA580C]"
      />
    </div>
  );
}
