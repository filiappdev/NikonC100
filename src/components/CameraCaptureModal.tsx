import { ChangeEvent, useCallback, useEffect, useRef, useState } from 'react';
import { Camera, Crosshair, Image as ImageIcon, X } from 'lucide-react';
import {
  drawCrosshairOverlay,
  subscribeReticleReady,
} from '../services/crosshairRenderer';
import { normalizeImageFileToJpeg } from '../services/imageUtils';
import {
  CameraCaptureMode,
  CrosshairParams,
  DEFAULT_CROSSHAIR_PARAMS,
} from '../types/survey';

interface CameraCaptureModalProps {
  mode: CameraCaptureMode;
  onCaptured: (dataUrl: string, liveParams: CrosshairParams) => void;
  onPickFromGallery: () => void;
  onClose: () => void;
}

export function CameraCaptureModal({
  mode,
  onCaptured,
  onPickFromGallery,
  onClose,
}: CameraCaptureModalProps) {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const previewBoxRef = useRef<HTMLDivElement | null>(null);
  const nativeCameraInputRef = useRef<HTMLInputElement | null>(null);
  const draggingRef = useRef(false);

  const [crosshairParams, setCrosshairParams] = useState<CrosshairParams>({
    ...DEFAULT_CROSSHAIR_PARAMS,
  });
  const [cameraError, setCameraError] = useState<string | null>(null);
  const [isCameraReady, setIsCameraReady] = useState(false);

  const isCrosshairMode =
    mode === 'REF_DA_CROSSHAIR' || mode === 'REF_A_CROSSHAIR';
  const isPlanMode = mode.startsWith('PLAN_');
  const planNumber = isPlanMode ? Number(mode.slice(5)) || 1 : 0;

  // Handle Android native hardware back button via Capacitor App plugin
  useEffect(() => {
    let capListener: { remove: () => void } | null = null;
    import('@capacitor/app').then(({ App }) => {
      App.addListener('backButton', () => {
        onClose();
      }).then((listener: { remove: () => void }) => {
        capListener = listener;
      });
    }).catch(() => {
      // Capacitor App plugin not available in pure web browser
    });

    return () => {
      capListener?.remove();
    };
  }, [onClose]);

  useEffect(() => {
    let stream: MediaStream | null = null;
    let cancelled = false;

    async function startCamera() {
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        setCameraError('Fotocamera non supportata dal browser.');
        return;
      }
      try {
        stream = await navigator.mediaDevices.getUserMedia({
          video: { facingMode: { ideal: 'environment' } },
          audio: false,
        });
        if (cancelled) {
          stream.getTracks().forEach((t) => t.stop());
          return;
        }
        if (videoRef.current) {
          videoRef.current.srcObject = stream;
          await videoRef.current.play();
          setIsCameraReady(true);
        }
      } catch (err) {
        if (!cancelled) {
          const msg =
            err instanceof Error ? err.message : 'Fotocamera non disponibile.';
          setCameraError(msg);
        }
      }
    }

    startCamera();
    return () => {
      cancelled = true;
      if (stream) {
        stream.getTracks().forEach((t) => t.stop());
      }
    };
  }, []);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [onClose]);

  const redrawOverlay = useCallback(() => {
    const canvas = canvasRef.current;
    const box = previewBoxRef.current;
    if (!canvas || !box) return;
    const rect = box.getBoundingClientRect();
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

    if (isCrosshairMode) {
      drawCrosshairOverlay(ctx, width, height, crosshairParams);
    } else if (isPlanMode) {
      const margin = 18;
      ctx.strokeStyle = 'rgba(234, 88, 12, 0.85)';
      ctx.lineWidth = 2;
      ctx.setLineDash([8, 6]);
      ctx.strokeRect(margin, margin, width - margin * 2, height - margin * 2);
      ctx.setLineDash([]);
    } else {
      // Nikon C-100 display guide: 16:7.5 aspect ratio with 3 data rows
      const targetRatio = 16 / 7.5;
      let boxW = width * 0.88;
      let boxH = boxW / targetRatio;
      if (boxH > height * 0.65) {
        boxH = height * 0.65;
        boxW = boxH * targetRatio;
      }
      const left = (width - boxW) / 2;
      const top = (height - boxH) / 2;

      // Darkened vignette outside LCD frame
      ctx.fillStyle = 'rgba(0, 0, 0, 0.42)';
      ctx.fillRect(0, 0, width, top);
      ctx.fillRect(0, top + boxH, width, height - (top + boxH));
      ctx.fillRect(0, top, left, boxH);
      ctx.fillRect(left + boxW, top, width - (left + boxW), boxH);

      // Outer LCD frame
      ctx.strokeStyle = '#EA580C';
      ctx.lineWidth = 2.5;
      ctx.beginPath();
      ctx.roundRect(left, top, boxW, boxH, 10);
      ctx.stroke();

      // 4 horizontal row guides (1ª VD, 2ª HA, 3ª HD, 4ª MSR excluded)
      const rowH = boxH / 4;
      const rowLabels = [
        '1ª VD (Dislivello · m)',
        '2ª HA (Angolo · G)',
        '3ª HD (Distanza · m)',
        '4ª MSR 1/5 (Esclusa da OCR)',
      ];

      for (let r = 0; r < 4; r++) {
        const rowY = top + r * rowH;
        if (r > 0) {
          ctx.strokeStyle =
            r === 3 ? 'rgba(255, 255, 255, 0.35)' : 'rgba(234, 88, 12, 0.55)';
          ctx.lineWidth = 1;
          ctx.setLineDash(r === 3 ? [4, 4] : [6, 4]);
          ctx.beginPath();
          ctx.moveTo(left + 8, rowY);
          ctx.lineTo(left + boxW - 8, rowY);
          ctx.stroke();
          ctx.setLineDash([]);
        }

        ctx.fillStyle =
          r === 3 ? 'rgba(255, 255, 255, 0.6)' : 'rgba(234, 88, 12, 0.95)';
        ctx.font = 'bold 11px system-ui, sans-serif';
        ctx.fillText(rowLabels[r], left + 10, rowY + 16);
      }
    }
  }, [crosshairParams, isCrosshairMode, isPlanMode]);

  useEffect(() => {
    redrawOverlay();
    const unsubReticle = isCrosshairMode
      ? subscribeReticleReady(() => redrawOverlay())
      : () => {};
    const observer = new ResizeObserver(() => redrawOverlay());
    if (previewBoxRef.current) observer.observe(previewBoxRef.current);
    return () => {
      unsubReticle();
      observer.disconnect();
    };
  }, [redrawOverlay, isCrosshairMode]);

  const updateCrosshairFromPointer = (clientX: number, clientY: number) => {
    if (!isCrosshairMode) return;
    const box = previewBoxRef.current;
    if (!box) return;
    const rect = box.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return;
    const xPct = Math.min(95, Math.max(5, ((clientX - rect.left) / rect.width) * 100));
    const yPct = Math.min(95, Math.max(5, ((clientY - rect.top) / rect.height) * 100));
    setCrosshairParams((prev) => ({ ...prev, xPct, yPct }));
  };

  const maxDimForMode =
    mode === 'SCREEN_OCR' ? 1280 : isPlanMode ? 2048 : 1440;

  const handleCapture = () => {
    const video = videoRef.current;
    const box = previewBoxRef.current;
    if (!video || video.videoWidth <= 0 || video.videoHeight <= 0) return;

    const vW = video.videoWidth;
    const vH = video.videoHeight;

    // In SCREEN_OCR mode, crop strictly to the Nikon C-100 16:7.5 guide box
    // (accounting for CSS object-cover mapping from video -> preview container)
    if (mode === 'SCREEN_OCR' && box) {
      const rect = box.getBoundingClientRect();
      const viewW = Math.max(1, rect.width);
      const viewH = Math.max(1, rect.height);
      const targetRatio = 16 / 7.5;
      let guideW = viewW * 0.88;
      let guideH = guideW / targetRatio;
      if (guideH > viewH * 0.65) {
        guideH = viewH * 0.65;
        guideW = guideH * targetRatio;
      }
      const guideLeft = (viewW - guideW) / 2;
      const guideTop = (viewH - guideH) / 2;

      const coverScale = Math.max(viewW / vW, viewH / vH);
      const renderedW = vW * coverScale;
      const renderedH = vH * coverScale;
      const offsetX = (renderedW - viewW) / 2;
      const offsetY = (renderedH - viewH) / 2;

      // Tiny 2% safety pad around the guide bezel so no outer character/decimal clips
      const padX = guideW * 0.02;
      const padY = guideH * 0.02;
      const srcX = Math.max(0, Math.floor((guideLeft - padX + offsetX) / coverScale));
      const srcY = Math.max(0, Math.floor((guideTop - padY + offsetY) / coverScale));
      const srcW = Math.min(vW - srcX, Math.ceil((guideW + padX * 2) / coverScale));
      const srcH = Math.min(vH - srcY, Math.ceil((guideH + padY * 2) / coverScale));

      if (srcW >= 80 && srcH >= 40) {
        const scale = srcW > maxDimForMode ? maxDimForMode / srcW : 1;
        const targetW = Math.max(1, Math.round(srcW * scale));
        const targetH = Math.max(1, Math.round(srcH * scale));
        const offscreen = document.createElement('canvas');
        offscreen.width = targetW;
        offscreen.height = targetH;
        const ctx = offscreen.getContext('2d');
        if (ctx) {
          ctx.drawImage(video, srcX, srcY, srcW, srcH, 0, 0, targetW, targetH);
          const dataUrl = offscreen.toDataURL('image/jpeg', 0.92);
          onCaptured(dataUrl, crosshairParams);
          return;
        }
      }
    }

    const maxSide = Math.max(vW, vH);
    const scale = maxSide > maxDimForMode ? maxDimForMode / maxSide : 1;
    const targetW = Math.max(1, Math.round(vW * scale));
    const targetH = Math.max(1, Math.round(vH * scale));

    const offscreen = document.createElement('canvas');
    offscreen.width = targetW;
    offscreen.height = targetH;
    const ctx = offscreen.getContext('2d');
    if (!ctx) return;
    ctx.drawImage(video, 0, 0, targetW, targetH);
    const dataUrl = offscreen.toDataURL('image/jpeg', 0.88);
    onCaptured(dataUrl, crosshairParams);
  };

  const handleNativeCameraFile = async (e: ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const dataUrl = await normalizeImageFileToJpeg(file, maxDimForMode, 0.88);
      onCaptured(dataUrl, crosshairParams);
    } catch {
      setCameraError('Impossibile elaborare la foto scattata.');
    }
  };

  const titleText = (() => {
    if (mode === 'SCREEN_OCR') {
      return '1. Inquadra schermo Nikon C-100 (VD / HA / HD)';
    }
    if (mode === 'REF_DA_CROSSHAIR') {
      return '5. Collima Rif. punto DAL PUNTO';
    }
    if (mode === 'REF_A_CROSSHAIR') {
      return '5. Collima Rif. PUNTO RILEVATO';
    }
    return `Acquisisci Planimetria ${planNumber}`;
  })();

  return (
    <div
      role="dialog"
      aria-modal="true"
      className="fixed inset-0 z-50 flex flex-col bg-black text-white pt-safe"
    >
      {/* Top Bar */}
      <div className="flex items-center justify-between gap-2 px-3 py-2.5">
        <h2 className="min-w-0 flex-1 truncate text-base font-bold">{titleText}</h2>
        {isCrosshairMode && (
          <button
            type="button"
            onClick={() => setCrosshairParams({ ...DEFAULT_CROSSHAIR_PARAMS })}
            aria-label="Centra mirino"
            title="Centra mirino"
            className="flex h-11 w-11 items-center justify-center rounded-xl text-white hover:bg-white/10"
          >
            <Crosshair className="h-5 w-5" />
          </button>
        )}
        <button
          type="button"
          onClick={onClose}
          aria-label="Chiudi fotocamera"
          className="flex h-11 w-11 items-center justify-center rounded-xl text-white hover:bg-white/10"
        >
          <X className="h-5 w-5" />
        </button>
      </div>

      {/* Camera Preview Container */}
      <div
        ref={previewBoxRef}
        onPointerDown={(e) => {
          if (!isCrosshairMode) return;
          draggingRef.current = true;
          e.currentTarget.setPointerCapture(e.pointerId);
          updateCrosshairFromPointer(e.clientX, e.clientY);
        }}
        onPointerMove={(e) => {
          if (!draggingRef.current) return;
          updateCrosshairFromPointer(e.clientX, e.clientY);
        }}
        onPointerUp={() => {
          draggingRef.current = false;
        }}
        onPointerCancel={() => {
          draggingRef.current = false;
        }}
        className="relative mx-3 min-h-0 flex-1 overflow-hidden rounded-[18px] bg-[#1C1917]"
      >
        {cameraError === null ? (
          <>
            <video
              ref={videoRef}
              playsInline
              muted
              autoPlay
              className="h-full w-full object-cover"
            />
            <canvas
              ref={canvasRef}
              className="pointer-events-none absolute inset-0 h-full w-full"
            />
          </>
        ) : (
          <div className="flex h-full flex-col items-center justify-center p-6 text-center">
            <input
              ref={nativeCameraInputRef}
              type="file"
              accept="image/*"
              capture="environment"
              onChange={handleNativeCameraFile}
              className="hidden"
            />
            <p className="text-base font-bold text-white">
              Fotocamera live non disponibile ({cameraError})
            </p>
            <div className="mt-4 flex flex-wrap items-center justify-center gap-2.5">
              <button
                type="button"
                onClick={() => nativeCameraInputRef.current?.click()}
                className="inline-flex h-11 items-center gap-2 rounded-xl bg-[#EA580C] px-5 text-sm font-bold text-white hover:bg-[#D44E0A]"
              >
                <Camera className="h-4 w-4" />
                <span>Apri Fotocamera</span>
              </button>
              <button
                type="button"
                onClick={onPickFromGallery}
                className="inline-flex h-11 items-center gap-2 rounded-xl bg-[#6E8B6B] px-5 text-sm font-bold text-white hover:bg-[#5E785B]"
              >
                <ImageIcon className="h-4 w-4" />
                <span>Galleria</span>
              </button>
            </div>
          </div>
        )}
      </div>

      {/* Bottom Controls */}
      <div className="flex flex-col items-center gap-3 p-4">
        <p className="text-center text-[13px] text-[#D6D3D1]">
          {isCrosshairMode
            ? 'Tocca o trascina per spostare il mirino live, poi scatta.'
            : isPlanMode
              ? 'Inquadra tutta la planimetria in modo uniforme, poi scatta.'
              : 'Allinea le 3 righe nel riquadro: 1ª VD (m), 2ª HA (G), 3ª HD (m).'}
        </p>

        <div className="flex w-full max-w-md items-center justify-center">
          <button
            type="button"
            disabled={!isCameraReady || cameraError !== null}
            onClick={handleCapture}
            aria-label="Scatta foto"
            className="flex h-[72px] w-[72px] items-center justify-center rounded-full border-[3px] border-white bg-[#EA580C] text-white transition-transform hover:scale-105 disabled:cursor-not-allowed disabled:opacity-45"
          >
            <Camera className="h-7 w-7" />
          </button>
        </div>
      </div>
    </div>
  );
}
