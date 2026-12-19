import { useCallback, useEffect, useRef } from 'react';
import {
  Camera,
  Check,
  Copy,
  Crosshair,
  Image as ImageIcon,
  Loader2,
  Map as MapIcon,
  Mic,
  PlusCircle,
  ScanText,
  SlidersHorizontal,
  Square,
  X,
} from 'lucide-react';
import {
  drawPlanMarkerOverlay,
  subscribeReticleReady,
} from '../services/crosshairRenderer';
import {
  ComputedStationPose,
  computePointRelGroundElevation,
  formatRelGroundQuotaLabel,
} from '../services/surveyGeometry';
import {
  CrosshairParams,
  getPlanImageAt,
  PhotoSource,
  PlanIndex,
  ProjectStatus,
  SurveyDraftState,
  SurveyStation,
  VoiceField,
} from '../types/survey';

interface CapturePaneProps {
  draft: SurveyDraftState;
  stations?: SurveyStation[];
  computedStations?: ComputedStationPose[];
  projectStatus: ProjectStatus;
  photoSource: PhotoSource;
  planImgPaths: (string | null)[];
  hasLastToPoint: boolean;
  isOcrRunning: boolean;
  listeningField: VoiceField | null;
  onOpenCameraForScreen: () => void;
  onPickScreenFromGallery: () => void;
  onRerunOcr: () => void;
  onRemoveScreenPhoto: () => void;
  onHaChanged: (value: string) => void;
  onHdChanged: (value: string) => void;
  onVdChanged: (value: string) => void;
  onFromPointChanged: (value: string) => void;
  onToPointChanged: (value: string) => void;
  onPrismHeightChanged: (value: string) => void;
  onNotesChanged: (value: string) => void;
  onPlanIndexChanged: (planIndex: PlanIndex) => void;
  onOpenPlanMarkerEditor: () => void;
  onClearDraftPlanMarker: () => void;
  onCopyLastToPoint: () => void;
  onToggleVoice: (field: VoiceField) => void;
  onOpenCameraForRef: (isDa: boolean) => void;
  onPickRefFromGallery: (isDa: boolean) => void;
  onEditRefCrosshair: (isDa: boolean) => void;
  onRemoveRefPhoto: (isDa: boolean) => void;
  onPreviewPhoto: (path: string, title: string) => void;
  onAddPoint: () => void;
}

export function CapturePane({
  draft,
  stations = [],
  computedStations,
  projectStatus,
  photoSource,
  planImgPaths,
  hasLastToPoint,
  isOcrRunning,
  listeningField,
  onOpenCameraForScreen,
  onPickScreenFromGallery,
  onRerunOcr,
  onRemoveScreenPhoto,
  onHaChanged,
  onHdChanged,
  onVdChanged,
  onFromPointChanged,
  onToPointChanged,
  onPrismHeightChanged,
  onNotesChanged,
  onPlanIndexChanged,
  onOpenPlanMarkerEditor,
  onClearDraftPlanMarker,
  onCopyLastToPoint,
  onToggleVoice,
  onOpenCameraForRef,
  onPickRefFromGallery,
  onEditRefCrosshair,
  onRemoveRefPhoto,
  onPreviewPhoto,
  onAddPoint,
}: CapturePaneProps) {
  const vdInputRef = useRef<HTMLInputElement | null>(null);
  const haInputRef = useRef<HTMLInputElement | null>(null);
  const hdInputRef = useRef<HTMLInputElement | null>(null);

  const focusInput = (ref: React.RefObject<HTMLInputElement | null>) => {
    if (ref.current) {
      ref.current.focus();
      ref.current.select();
    }
  };

  const relGroundElevation = computePointRelGroundElevation(
    draft.vd,
    draft.prismHeight,
    draft.fromPoint,
    stations,
    computedStations,
  );
  const draftQuotaLabel = formatRelGroundQuotaLabel(relGroundElevation);
  const isClosed = projectStatus === 'CLOSED';
  const handleCaptureScreen =
    photoSource === 'GALLERY' ? onPickScreenFromGallery : onOpenCameraForScreen;
  const selectedPlanImg = getPlanImageAt(planImgPaths, draft.planIndex);

  return (
    <section className="rounded-[18px] border border-[#A8A29E]/45 bg-[#FAF9F6] p-2.5 sm:p-4 dark:border-[#57534E]/60 dark:bg-[#1E1B18]">
      <div className="space-y-1.5 sm:space-y-3">
        <h2 className="text-xs font-bold tracking-wide text-[#57534E] sm:text-[13px] dark:text-[#A8A29E]">
          Nuova battuta / punto
        </h2>

        {/* 1. Foto dello schermo + 3 stacked OCR cells (VD, HA, HD) */}
        <div className="space-y-1.5 rounded-[12px] border border-[#A8A29E]/40 bg-[#F1EFEA] p-2 sm:space-y-2.5 sm:rounded-[14px] sm:p-3 dark:border-[#57534E]/50 dark:bg-[#292420]">
          <p className="text-xs font-bold text-[#57534E] sm:text-[13px] dark:text-[#A8A29E]">
            1. Foto dello schermo Nikon C-100 (VD / HA / HD)
          </p>

          <div className="flex items-stretch gap-2">
            <div className="min-w-0 flex-1 space-y-1 sm:space-y-1.5">
              {/* Row 1: VD (Dislivello in metri) */}
              <div className="relative flex items-center">
                <span className="pointer-events-none absolute left-2.5 font-mono text-[11px] font-extrabold tracking-wide text-[#57534E] sm:left-3 sm:text-xs dark:text-[#A8A29E]">
                  VD:
                </span>
                <input
                  ref={vdInputRef}
                  type="text"
                  inputMode="text"
                  value={draft.vd}
                  disabled={isClosed}
                  onChange={(e) => onVdChanged(e.target.value)}
                  placeholder="0.000"
                  aria-label="VD Dislivello in metri"
                  className="h-8 w-full rounded-[9px] border border-[#A8A29E]/60 bg-[#FAF9F6] pr-6 pl-9 text-right font-mono text-sm font-bold tabular-nums text-[#EA580C] placeholder:text-[#A8A29E]/80 focus:border-[#EA580C] focus:outline-none disabled:opacity-60 sm:h-10 sm:rounded-[10px] sm:pr-7 sm:pl-11 sm:text-[15px] dark:border-[#57534E] dark:bg-[#1E1B18] dark:text-[#FB923C] dark:focus:border-[#FB923C]"
                />
                <span className="pointer-events-none absolute right-2 font-mono text-[11px] font-bold text-[#57534E] sm:right-2.5 sm:text-xs dark:text-[#A8A29E]">
                  m
                </span>
              </div>

              {/* Row 2: HA (Angolo orizzontale in Gon / Gradi) */}
              <div className="relative flex items-center">
                <span className="pointer-events-none absolute left-2.5 font-mono text-[11px] font-extrabold tracking-wide text-[#57534E] sm:left-3 sm:text-xs dark:text-[#A8A29E]">
                  HA:
                </span>
                <input
                  ref={haInputRef}
                  type="text"
                  value={draft.ha}
                  disabled={isClosed}
                  onChange={(e) => onHaChanged(e.target.value)}
                  placeholder="0.0000 G"
                  aria-label="HA Angolo orizzontale in Gon o Gradi"
                  className="h-8 w-full rounded-[9px] border border-[#A8A29E]/60 bg-[#FAF9F6] pr-2.5 pl-9 text-right font-mono text-sm font-bold tabular-nums text-[#EA580C] placeholder:text-[#A8A29E]/80 focus:border-[#EA580C] focus:outline-none disabled:opacity-60 sm:h-10 sm:rounded-[10px] sm:pr-3 sm:pl-11 sm:text-[15px] dark:border-[#57534E] dark:bg-[#1E1B18] dark:text-[#FB923C] dark:focus:border-[#FB923C]"
                />
              </div>

              {/* Row 3: HD (Distanza orizzontale in metri) */}
              <div className="relative flex items-center">
                <span className="pointer-events-none absolute left-2.5 font-mono text-[11px] font-extrabold tracking-wide text-[#57534E] sm:left-3 sm:text-xs dark:text-[#A8A29E]">
                  HD:
                </span>
                <input
                  ref={hdInputRef}
                  type="text"
                  inputMode="decimal"
                  value={draft.hd}
                  disabled={isClosed}
                  onChange={(e) => onHdChanged(e.target.value)}
                  placeholder="0.000"
                  aria-label="HD Distanza orizzontale in metri"
                  className="h-8 w-full rounded-[9px] border border-[#A8A29E]/60 bg-[#FAF9F6] pr-6 pl-9 text-right font-mono text-sm font-bold tabular-nums text-[#EA580C] placeholder:text-[#A8A29E]/80 focus:border-[#EA580C] focus:outline-none disabled:opacity-60 sm:h-10 sm:rounded-[10px] sm:pr-7 sm:pl-11 sm:text-[15px] dark:border-[#57534E] dark:bg-[#1E1B18] dark:text-[#FB923C] dark:focus:border-[#FB923C]"
                />
                <span className="pointer-events-none absolute right-2 font-mono text-[11px] font-bold text-[#57534E] sm:right-2.5 sm:text-xs dark:text-[#A8A29E]">
                  m
                </span>
              </div>
            </div>

            <div className="flex w-[122px] shrink-0 flex-col justify-between gap-1.5 sm:w-[132px] sm:gap-2">
              <button
                type="button"
                disabled={isClosed}
                onClick={handleCaptureScreen}
                title={
                  photoSource === 'GALLERY'
                    ? 'Scegli foto schermo da Galleria'
                    : 'Scatta foto schermo con Fotocamera'
                }
                className="flex flex-1 min-h-10 w-full items-center justify-center gap-1 rounded-[9px] bg-[#EA580C] px-2 text-xs font-bold text-white whitespace-nowrap transition-colors hover:bg-[#D44E0A] disabled:opacity-50 sm:rounded-[10px] sm:px-2.5 sm:text-[13px] dark:bg-[#FB923C] dark:text-[#2B1204] dark:hover:bg-[#F97316]"
              >
                {photoSource === 'GALLERY' ? (
                  <ImageIcon className="h-3.5 w-3.5 shrink-0 sm:h-4 sm:w-4" />
                ) : (
                  <Camera className="h-3.5 w-3.5 shrink-0 sm:h-4 sm:w-4" />
                )}
                <span>Foto Schermo</span>
              </button>

              <button
                type="button"
                onClick={onRerunOcr}
                disabled={isOcrRunning || isClosed}
                className="flex flex-1 min-h-10 w-full items-center justify-center gap-1 rounded-[9px] bg-[#6E8B6B] px-2 text-xs font-bold text-white whitespace-nowrap transition-colors hover:bg-[#5E785B] disabled:opacity-60 sm:rounded-[10px] sm:px-2.5 sm:text-[13px] dark:bg-[#8CAE88] dark:text-[#142414]"
              >
                {isOcrRunning ? (
                  <Loader2 className="h-3.5 w-3.5 shrink-0 animate-spin sm:h-4 sm:w-4" />
                ) : (
                  <ScanText className="h-3.5 w-3.5 shrink-0 sm:h-4 sm:w-4" />
                )}
                <span>{isOcrRunning ? 'OCR...' : 'Leggi OCR'}</span>
              </button>
            </div>
          </div>

          {/* Quick verification bar (tap-to-correct single field instantly) */}
          <div className="rounded-[10px] border border-[#A8A29E]/35 bg-[#FAF9F6] p-2 dark:border-[#57534E]/45 dark:bg-[#1E1B18]">
            <div className="flex items-center justify-between gap-1 text-[11px] font-semibold text-[#57534E] dark:text-[#A8A29E]">
              <span>Verifica rapida (tocca per correggere):</span>
              <span className="font-mono text-[10px] text-[#A8A29E]">Nikon C-100</span>
            </div>
            <div className="mt-1.5 grid grid-cols-3 gap-1.5">
              <button
                type="button"
                disabled={isClosed}
                onClick={() => focusInput(vdInputRef)}
                title="Tocca per correggere VD"
                className="flex flex-col items-center justify-center rounded-[8px] border border-[#EA580C]/40 bg-[#EA580C]/5 p-1 transition-colors hover:bg-[#EA580C]/15 active:scale-98 disabled:opacity-60 dark:border-[#FB923C]/50 dark:bg-[#FB923C]/10"
              >
                <span className="text-[10px] font-extrabold text-[#57534E] dark:text-[#A8A29E]">
                  1ª VD
                </span>
                <span className="font-mono text-xs font-black tabular-nums text-[#EA580C] dark:text-[#FB923C]">
                  {draft.vd.trim()
                    ? `${draft.vd.trim().replace(/\s*m$/i, '')} m`
                    : '---'}
                </span>
              </button>

              <button
                type="button"
                disabled={isClosed}
                onClick={() => focusInput(haInputRef)}
                title="Tocca per correggere HA"
                className="flex flex-col items-center justify-center rounded-[8px] border border-[#EA580C]/40 bg-[#EA580C]/5 p-1 transition-colors hover:bg-[#EA580C]/15 active:scale-98 disabled:opacity-60 dark:border-[#FB923C]/50 dark:bg-[#FB923C]/10"
              >
                <span className="text-[10px] font-extrabold text-[#57534E] dark:text-[#A8A29E]">
                  2ª HA
                </span>
                <span className="truncate max-w-full font-mono text-xs font-black tabular-nums text-[#EA580C] dark:text-[#FB923C]">
                  {draft.ha.trim() || '---'}
                </span>
              </button>

              <button
                type="button"
                disabled={isClosed}
                onClick={() => focusInput(hdInputRef)}
                title="Tocca per correggere HD"
                className="flex flex-col items-center justify-center rounded-[8px] border border-[#EA580C]/40 bg-[#EA580C]/5 p-1 transition-colors hover:bg-[#EA580C]/15 active:scale-98 disabled:opacity-60 dark:border-[#FB923C]/50 dark:bg-[#FB923C]/10"
              >
                <span className="text-[10px] font-extrabold text-[#57534E] dark:text-[#A8A29E]">
                  3ª HD
                </span>
                <span className="font-mono text-xs font-black tabular-nums text-[#EA580C] dark:text-[#FB923C]">
                  {draft.hd.trim()
                    ? `${draft.hd.trim().replace(/\s*m$/i, '')} m`
                    : '---'}
                </span>
              </button>
            </div>
          </div>

          {draft.screenImgPath && (
            <div className="relative h-14 w-full overflow-hidden rounded-[8px] bg-[#1C1917] sm:h-24 sm:rounded-[10px]">
              <button
                type="button"
                onClick={() =>
                  onPreviewPhoto(draft.screenImgPath!, '1. Foto dello schermo')
                }
                className="h-full w-full cursor-zoom-in"
              >
                <img
                  src={draft.screenImgPath}
                  alt="Anteprima schermo stazione totale"
                  className="h-full w-full object-contain"
                />
              </button>
              {!isClosed && (
                <button
                  type="button"
                  onClick={onRemoveScreenPhoto}
                  aria-label="Rimuovi foto schermo"
                  className="absolute top-1 right-1 flex h-6 w-6 items-center justify-center rounded-full bg-[#DC2626] text-white transition-transform hover:scale-105 sm:top-1.5 sm:right-1.5 sm:h-8 sm:w-8"
                >
                  <X className="h-3.5 w-3.5 sm:h-4 sm:w-4" />
                </button>
              )}
            </div>
          )}
        </div>

        {/* 2. Misura da punto */}
        <div className="space-y-0.5 sm:space-y-1">
          <div className="flex items-center justify-between gap-2">
            <label
              htmlFor="from-point-input"
              className="text-xs font-bold text-[#57534E] sm:text-[13px] dark:text-[#A8A29E]"
            >
              2. Misura da punto
            </label>
            {hasLastToPoint && !isClosed && (
              <button
                type="button"
                onClick={onCopyLastToPoint}
                className="inline-flex items-center gap-1 rounded-lg px-1.5 py-0.5 text-[11px] font-semibold text-[#EA580C] whitespace-nowrap transition-colors hover:bg-[#EA580C]/10 sm:px-2 sm:py-1 sm:text-xs dark:text-[#FB923C]"
              >
                <Copy className="h-3 w-3 sm:h-3.5 sm:w-3.5" />
                <span>Copia ultimo &quot;Punto rilevato&quot;</span>
              </button>
            )}
          </div>
          <VoiceFieldRow
            id="from-point-input"
            value={draft.fromPoint}
            disabled={isClosed}
            onChange={onFromPointChanged}
            placeholder="Es. Stazione 1 / Spigolo Nord"
            isListening={listeningField === 'FROM_POINT'}
            onToggleVoice={() => onToggleVoice('FROM_POINT')}
          />
        </div>

        {/* 3. PUNTO RILEVATO */}
        <div className="space-y-0.5 sm:space-y-1">
          <label
            htmlFor="to-point-input"
            className="block text-xs font-bold text-[#57534E] sm:text-[13px] dark:text-[#A8A29E]"
          >
            3. PUNTO RILEVATO
          </label>
          <VoiceFieldRow
            id="to-point-input"
            value={draft.toPoint}
            disabled={isClosed}
            onChange={onToPointChanged}
            placeholder="Es. Spigolo Sud / Stipite finestra"
            isListening={listeningField === 'TO_POINT'}
            onToggleVoice={() => onToggleVoice('TO_POINT')}
          />
        </div>

        {/* ALTEZZA PRISMA row right after 3. A punto */}
        <div className="flex items-center justify-between gap-3 rounded-[10px] border border-[#A8A29E]/40 bg-[#F1EFEA] px-2.5 py-1.5 sm:rounded-[12px] sm:px-3 sm:py-2 dark:border-[#57534E]/50 dark:bg-[#292420]">
          <label
            htmlFor="prism-height-input"
            className="shrink-0 text-xs font-bold tracking-wide text-[#57534E] sm:text-[13px] dark:text-[#A8A29E]"
          >
            ALTEZZA PRISMA
          </label>
          <div className="flex shrink-0 items-center gap-1.5">
            <input
              id="prism-height-input"
              type="text"
              inputMode="decimal"
              value={draft.prismHeight}
              disabled={isClosed}
              onChange={(e) => onPrismHeightChanged(e.target.value)}
              placeholder="Es. 1.600"
              aria-label="Altezza prisma in metri"
              className="h-8 w-[112px] rounded-[9px] border border-[#A8A29E]/60 bg-[#FAF9F6] px-2.5 text-right font-mono text-sm font-bold tabular-nums text-[#1C1917] placeholder:font-sans placeholder:text-xs placeholder:font-normal placeholder:text-[#57534E]/70 focus:border-[#EA580C] focus:outline-none disabled:opacity-60 sm:h-10 sm:w-[152px] sm:rounded-[10px] sm:px-3 sm:text-[15px] dark:border-[#57534E] dark:bg-[#1E1B18] dark:text-[#F5F5F4] dark:placeholder:text-[#A8A29E]/70 dark:focus:border-[#FB923C]"
            />
            <span
              aria-hidden="true"
              className="shrink-0 font-mono text-xs font-bold text-[#57534E] select-none dark:text-[#A8A29E]"
            >
              m
            </span>
          </div>
        </div>

        {/* QUOTA TERRA REL. ST1 row */}
        <div className="flex items-center justify-between gap-3 rounded-[10px] border border-[#EA580C]/40 bg-[#EA580C]/10 px-2.5 py-1.5 sm:rounded-[12px] sm:px-3 sm:py-2 dark:border-[#FB923C]/45 dark:bg-[#FB923C]/15">
          <span className="text-xs font-bold tracking-wide text-[#EA580C] sm:text-[13px] dark:text-[#FB923C]">
            QUOTA TERRA REL. ST1
          </span>
          <span className="font-mono text-sm font-black tabular-nums text-[#EA580C] dark:text-[#FB923C]">
            {draftQuotaLabel}
          </span>
        </div>

        {/* 4. Note */}
        <div className="space-y-0.5 sm:space-y-1">
          <label
            htmlFor="notes-input"
            className="block text-xs font-bold text-[#57534E] sm:text-[13px] dark:text-[#A8A29E]"
          >
            4. Note
          </label>
          <VoiceFieldRow
            id="notes-input"
            value={draft.notes}
            disabled={isClosed}
            onChange={onNotesChanged}
            placeholder="Detta o scrivi una nota..."
            isListening={listeningField === 'NOTES'}
            onToggleVoice={() => onToggleVoice('NOTES')}
          />
        </div>

        {/* Compact 2-column row: Planimetria punto + 5. Rif. punto AL PUNTO */}
        <div className="grid grid-cols-2 gap-2">
          {/* Planimetria punto */}
          <div className="flex flex-col justify-between gap-1.5 rounded-[12px] border border-[#A8A29E]/45 bg-[#F1EFEA] p-2 sm:rounded-[14px] sm:p-3 dark:border-[#57534E]/55 dark:bg-[#292420]">
            <div className="space-y-1">
              <span className="block truncate text-[11px] font-bold text-[#57534E] sm:text-xs dark:text-[#A8A29E]">
                Planimetria punto
              </span>

              <div
                role="group"
                aria-label="Selezione planimetria"
                className="flex w-full flex-wrap gap-0.5 rounded-lg border border-[#A8A29E]/50 bg-[#FAF9F6] p-0.5 dark:border-[#57534E] dark:bg-[#1E1B18]"
              >
                {planImgPaths.map((_, i) => {
                  const idx = i + 1;
                  const selected = draft.planIndex === idx;
                  return (
                    <button
                      key={idx}
                      type="button"
                      disabled={isClosed}
                      onClick={() => onPlanIndexChanged(idx)}
                      aria-pressed={selected}
                      className={`inline-flex min-h-7 flex-1 min-w-[54px] items-center justify-center gap-0.5 rounded-md px-1.5 py-0.5 text-[11px] whitespace-nowrap transition-colors disabled:opacity-60 ${
                        selected
                          ? 'border border-[#2563EB]/65 bg-white font-bold text-[#2563EB] shadow-xs dark:border-[#60A5FA]/65 dark:bg-[#292420] dark:text-[#60A5FA]'
                          : 'border border-transparent font-medium text-[#57534E] hover:text-[#1C1917] dark:text-[#A8A29E] dark:hover:text-[#F5F5F4]'
                      }`}
                    >
                      {selected && <Check className="h-2.5 w-2.5 shrink-0 stroke-[2.75]" />}
                      <span>PLAN {idx}</span>
                    </button>
                  );
                })}
              </div>
            </div>

            {selectedPlanImg ? (
              <div className="space-y-1">
                <div className="relative h-10 w-full overflow-hidden rounded-lg border border-[#A8A29E]/60 bg-[#1C1917] shadow-xs sm:h-14">
                  <button
                    type="button"
                    disabled={isClosed}
                    onClick={onOpenPlanMarkerEditor}
                    title={`Posiziona simbolo su Planimetria ${draft.planIndex}`}
                    className="group relative h-full w-full cursor-pointer disabled:cursor-not-allowed"
                  >
                    <PlanThumbnailCanvas
                      planImgPath={selectedPlanImg}
                      markerParams={draft.planParams}
                      labelText={draft.toPoint.trim() || 'Punto'}
                      subLabel={draftQuotaLabel}
                    />
                    <span className="pointer-events-none absolute right-1 bottom-0.5 left-1 rounded bg-black/75 px-1 py-0.5 text-center text-[10px] font-bold text-white">
                      {draft.planParams ? 'Modifica pin' : 'Segna su plan'}
                    </span>
                  </button>
                  {draft.planParams && !isClosed && (
                    <button
                      type="button"
                      onClick={onClearDraftPlanMarker}
                      aria-label="Rimuovi pin da planimetria"
                      className="absolute top-0.5 right-0.5 flex h-4 w-4 items-center justify-center rounded-full bg-[#DC2626] text-white"
                    >
                      <X className="h-2.5 w-2.5" />
                    </button>
                  )}
                </div>

                <button
                  type="button"
                  disabled={isClosed}
                  onClick={onOpenPlanMarkerEditor}
                  className="flex h-8 w-full items-center justify-center gap-1 rounded-lg bg-[#EA580C] px-2 text-[11px] font-bold text-white transition-colors hover:bg-[#D44E0A] disabled:opacity-50 dark:bg-[#FB923C] dark:text-[#2B1204]"
                >
                  <MapIcon className="h-3.5 w-3.5 shrink-0" />
                  <span>Segna su plan</span>
                </button>
              </div>
            ) : (
              <div className="space-y-1">
                <div className="flex h-10 w-full items-center justify-center gap-1 rounded-lg border border-dashed border-[#A8A29E]/70 bg-[#FAF9F6]/70 px-2 text-center text-[10px] leading-tight font-medium text-[#57534E] sm:h-14 dark:border-[#57534E] dark:bg-[#1E1B18]/70 dark:text-[#A8A29E]">
                  <MapIcon className="h-3.5 w-3.5 shrink-0 opacity-70" />
                  <span>Carica Plan {draft.planIndex} in alto</span>
                </div>
                <button
                  type="button"
                  disabled={isClosed || !selectedPlanImg}
                  onClick={onOpenPlanMarkerEditor}
                  className="flex h-8 w-full items-center justify-center gap-1 rounded-lg bg-[#EA580C] px-2 text-[11px] font-bold text-white transition-colors hover:bg-[#D44E0A] disabled:opacity-40"
                >
                  <MapIcon className="h-3.5 w-3.5 shrink-0" />
                  <span>Segna su plan</span>
                </button>
              </div>
            )}
          </div>

          {/* 5. Reference Photo (PUNTO RILEVATO) */}
          <ReferencePhotoCard
            title="5. Rif. PUNTO RILEVATO"
            imagePath={draft.refAImgPath}
            photoSource={photoSource}
            canEdit={draft.refARawPath !== null && !isClosed}
            disabled={isClosed}
            onCapture={() =>
              photoSource === 'GALLERY'
                ? onPickRefFromGallery(false)
                : onOpenCameraForRef(false)
            }
            onEdit={() => onEditRefCrosshair(false)}
            onRemove={() => onRemoveRefPhoto(false)}
            onPreview={() => {
              if (draft.refAImgPath) {
                onPreviewPhoto(draft.refAImgPath, '5. Riferimento PUNTO RILEVATO');
              }
            }}
          />
        </div>

        <button
          type="button"
          disabled={isClosed}
          onClick={onAddPoint}
          className="flex h-11 w-full items-center justify-center gap-2 rounded-[12px] bg-[#6E8B6B] px-4 text-sm font-bold text-white transition-colors hover:bg-[#5E785B] disabled:cursor-not-allowed disabled:opacity-50 sm:h-[50px] sm:rounded-[14px] sm:text-base dark:bg-[#8CAE88] dark:text-[#142414]"
        >
          <PlusCircle className="h-4 w-4 sm:h-5 sm:w-5" />
          <span>
            {isClosed ? 'Progetto chiuso (riapri con Modifica)' : 'Aggiungi punto a tabella'}
          </span>
        </button>
      </div>
    </section>
  );
}

function PlanThumbnailCanvas({
  planImgPath,
  markerParams,
  labelText,
  subLabel,
}: {
  planImgPath: string;
  markerParams: CrosshairParams | null;
  labelText: string;
  subLabel?: string;
}) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const boxRef = useRef<HTMLDivElement | null>(null);

  const drawOverlay = useCallback(() => {
    const canvas = canvasRef.current;
    const box = boxRef.current;
    if (!canvas || !box) return;
    const rect = box.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    const w = Math.max(1, Math.round(rect.width));
    const h = Math.max(1, Math.round(rect.height));

    if (canvas.width !== w * dpr || canvas.height !== h * dpr) {
      canvas.width = w * dpr;
      canvas.height = h * dpr;
    }

    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);
    if (markerParams) {
      drawPlanMarkerOverlay(ctx, w, h, markerParams, labelText, {
        subLabel,
        color: 'blue',
        kind: 'point',
      });
    }
  }, [markerParams, labelText, subLabel]);

  useEffect(() => {
    drawOverlay();
    const unsub = subscribeReticleReady(() => drawOverlay());
    const observer = new ResizeObserver(() => drawOverlay());
    if (boxRef.current) observer.observe(boxRef.current);
    return () => {
      unsub();
      observer.disconnect();
    };
  }, [drawOverlay]);

  return (
    <div ref={boxRef} className="relative h-full w-full">
      <img
        src={planImgPath}
        alt="Miniatura planimetria selezionata"
        className="h-full w-full object-cover"
      />
      <canvas
        ref={canvasRef}
        className="pointer-events-none absolute inset-0 h-full w-full"
      />
    </div>
  );
}

interface VoiceFieldRowProps {
  id: string;
  value: string;
  disabled?: boolean;
  onChange: (value: string) => void;
  placeholder: string;
  isListening: boolean;
  onToggleVoice: () => void;
}

function VoiceFieldRow({
  id,
  value,
  disabled,
  onChange,
  placeholder,
  isListening,
  onToggleVoice,
}: VoiceFieldRowProps) {
  return (
    <div className="flex items-center gap-1.5 sm:gap-2">
      <input
        id={id}
        type="text"
        value={value}
        disabled={disabled}
        onChange={(e) => onChange(e.target.value)}
        placeholder={placeholder}
        className="h-9 min-w-0 flex-1 rounded-[9px] border border-[#A8A29E]/60 bg-[#FAF9F6] px-2.5 text-sm text-[#1C1917] placeholder:text-xs placeholder:text-[#57534E]/70 focus:border-[#EA580C] focus:outline-none disabled:opacity-60 sm:h-11 sm:rounded-[10px] sm:px-3.5 sm:text-[15px] dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:placeholder:text-[#A8A29E]/70 dark:focus:border-[#FB923C]"
      />
      <button
        type="button"
        disabled={disabled}
        onClick={onToggleVoice}
        aria-label={isListening ? 'Ferma dettatura' : 'Detta con microfono'}
        title={isListening ? 'Ferma dettatura' : 'Detta con microfono'}
        className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-[9px] text-white transition-colors disabled:opacity-50 sm:h-11 sm:w-11 sm:rounded-xl ${
          isListening
            ? 'bg-[#DC2626] hover:bg-[#B91C1C]'
            : 'bg-[#EA580C] hover:bg-[#D44E0A] dark:bg-[#FB923C] dark:text-[#2B1204]'
        }`}
      >
        {isListening ? (
          <Square className="h-4 w-4 sm:h-5 sm:w-5" />
        ) : (
          <Mic className="h-4 w-4 sm:h-5 sm:w-5" />
        )}
      </button>
    </div>
  );
}

interface ReferencePhotoCardProps {
  title: string;
  imagePath: string | null;
  photoSource: PhotoSource;
  canEdit: boolean;
  disabled?: boolean;
  onCapture: () => void;
  onEdit: () => void;
  onRemove: () => void;
  onPreview: () => void;
}

function ReferencePhotoCard({
  title,
  imagePath,
  photoSource,
  canEdit,
  disabled,
  onCapture,
  onEdit,
  onRemove,
  onPreview,
}: ReferencePhotoCardProps) {
  return (
    <div className="flex flex-col justify-between gap-1.5 rounded-[12px] border border-[#A8A29E]/40 bg-[#F1EFEA] p-2 sm:rounded-[14px] sm:p-3 dark:border-[#57534E]/50 dark:bg-[#292420]">
      <p className="truncate text-[11px] leading-tight font-bold text-[#57534E] sm:text-xs dark:text-[#A8A29E]">
        {title}
      </p>

      {imagePath && (
        <div className="relative h-12 w-full overflow-hidden rounded-lg bg-[#1C1917] sm:h-16">
          <button
            type="button"
            onClick={onPreview}
            className="h-full w-full cursor-zoom-in"
          >
            <img
              src={imagePath}
              alt={title}
              className="h-full w-full object-cover"
            />
          </button>

          {!disabled && (
            <button
              type="button"
              onClick={onRemove}
              aria-label={`Rimuovi foto ${title}`}
              className="absolute top-0.5 right-0.5 flex h-5 w-5 items-center justify-center rounded-full bg-[#DC2626] text-white transition-transform hover:scale-105"
            >
              <X className="h-3 w-3" />
            </button>
          )}

          {canEdit && (
            <button
              type="button"
              onClick={onEdit}
              className="absolute bottom-0.5 left-0.5 inline-flex items-center gap-0.5 rounded bg-black/80 px-1.5 py-0.5 text-[9px] font-bold text-white transition-colors hover:bg-black"
            >
              <SlidersHorizontal className="h-2.5 w-2.5" />
              <span>Mirino</span>
            </button>
          )}
        </div>
      )}

      <button
        type="button"
        disabled={disabled}
        onClick={onCapture}
        className="flex h-10 w-full items-center justify-center gap-1.5 rounded-lg bg-[#EA580C] px-2 text-xs font-bold text-white whitespace-nowrap transition-colors hover:bg-[#D44E0A] disabled:opacity-50 sm:h-11 sm:rounded-[10px] dark:bg-[#FB923C] dark:text-[#2B1204]"
      >
        {photoSource === 'GALLERY' ? (
          <ImageIcon className="h-3.5 w-3.5 shrink-0 sm:h-4 sm:w-4" />
        ) : (
          <Crosshair className="h-3.5 w-3.5 shrink-0 sm:h-4 sm:w-4" />
        )}
        <span>{photoSource === 'GALLERY' ? 'Galleria' : 'Scatta'}</span>
      </button>
    </div>
  );
}
