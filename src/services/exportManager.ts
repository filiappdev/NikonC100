import JSZip from 'jszip';
import {
  ExportFormat,
  SurveyPoint,
  SurveyStation,
  getDistoLabel,
} from '../types/survey';
import {
  PlanCompositeMarker,
  renderCompositePlanDataUrl,
} from './crosshairRenderer';
import { buildSurveyDxfString } from './dxfWriter';
import { dataUrlToUint8Array, loadImage } from './imageUtils';
import {
  computeSurveyGeometry,
  formatRelGroundQuotaLabel,
  formatStationGroundQuotaLabel,
  SurveyGeometryResult,
} from './surveyGeometry';
import {
  writeMultiSheetXlsxBytes,
  XlsxCell,
  XlsxImageAnchor,
  XlsxSheetInput,
} from './xlsxWriter';

function getNormalizedExportStations(metadata?: SurveyExportMetadata): SurveyStation[] {
  const list = metadata?.stations;
  if (list && list.length > 0) return list;
  return [{ name: '', height: '' }];
}

function buildHeaders(stations: SurveyStation[]): string[] {
  const stationHeaders = stations.flatMap((_, idx) => [
    `Stazione_${idx + 1}`,
    `Stazione_${idx + 1}_Quota_Terra_m`,
    `Stazione_${idx + 1}_Altezza_m`,
  ]);
  return [
    'ID',
    'Codice_Punto',
    'Data_Ora',
    'Modello_Disto',
    'HA',
    'HD_m',
    'VD_m',
    'Quota_Z_m',
    'Quota_terra_rel_ST1',
    ...stationHeaders,
    'Misura_da_punto',
    'A_punto',
    'Altezza_Prisma_m',
    'Note',
    'Planimetria',
    'Plan_X_pct',
    'Plan_Y_pct',
    'Foto_dello_schermo',
    'Riferimento_punto_A',
  ];
}

export function sanitizeName(raw: string): string {
  const clean = raw
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '');
  return clean || 'rilievo_disto';
}

function formatIsoLocal(timestampMillis: number): string {
  const d = new Date(timestampMillis);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
}

function formatCode(index: number): string {
  return `P${String(index + 1).padStart(2, '0')}`;
}

function parseNumericMeasure(measure: string | undefined | null): number | null {
  if (!measure) return null;
  const normalized = measure.trim().replace(',', '.');
  if (!normalized) return null;
  const num = Number(normalized);
  return Number.isFinite(num) ? num : null;
}

async function getFittedDimensions(
  dataUrl: string,
  maxWidth: number,
  maxHeight: number,
): Promise<{ widthPx: number; heightPx: number }> {
  try {
    const img = await loadImage(dataUrl);
    const natW = Math.max(1, img.naturalWidth || maxWidth);
    const natH = Math.max(1, img.naturalHeight || maxHeight);
    const ratio = Math.min(maxWidth / natW, maxHeight / natH);
    return {
      widthPx: Math.max(16, Math.round(natW * ratio)),
      heightPx: Math.max(16, Math.round(natH * ratio)),
    };
  } catch {
    return { widthPx: maxWidth, heightPx: maxHeight };
  }
}

async function buildXlsxBytes(
  points: SurveyPoint[],
  metadata: SurveyExportMetadata | undefined,
  geometry: SurveyGeometryResult,
  plan1Composite: string | null,
  plan2Composite: string | null,
): Promise<Uint8Array> {
  const stations = getNormalizedExportStations(metadata);
  const headers = buildHeaders(stations);
  const refAColIdx = headers.length - 1;

  const stationCells: XlsxCell[] = stations.flatMap((st) => {
    const gStr = (st.groundElevation ?? '').trim().replace(',', '.');
    const gNum = parseNumericMeasure(gStr);
    const hStr = st.height.trim().replace(',', '.');
    const hNum = parseNumericMeasure(hStr);
    return [
      { type: 'text', value: st.name.trim() },
      gNum !== null ? { type: 'number', value: gNum } : { type: 'text', value: gStr },
      hNum !== null ? { type: 'number', value: hNum } : { type: 'text', value: hStr },
    ];
  });

  const colWidths = headers.map((_, idx) => {
    if (idx === 0) return 6;
    if (idx === 1) return 14;
    if (idx === refAColIdx) return 26;
    if (idx >= 4 && idx <= 8) return 16;
    return 22;
  });

  const rowHeights: Record<number, number> = { 1: 24 };
  const sheet1Images: XlsxImageAnchor[] = [];

  const rows: XlsxCell[][] = await Promise.all(
    points.map(async (pt, idx) => {
      const code = formatCode(idx);
      const hdStr = pt.hd.trim() || pt.measure.trim();
      const vdStr = pt.vd.trim();
      const prismStr = pt.prismHeight.trim().replace(',', '.');
      const numericHd = parseNumericMeasure(hdStr);
      const numericVd = parseNumericMeasure(vdStr);
      const numericPrism = parseNumericMeasure(prismStr);
      const zVal = geometry.points[idx]?.z ?? 0;
      const relZVal = geometry.points[idx]?.relGroundElevation ?? 0;

      if (pt.refAImgPath) {
        const dims = await getFittedDimensions(pt.refAImgPath, 162, 114);
        const excelRow1Based = idx + 2;
        rowHeights[excelRow1Based] = 94;
        sheet1Images.push({
          col: refAColIdx,
          row: idx + 1,
          widthPx: dims.widthPx,
          heightPx: dims.heightPx,
          colOffPx: 6,
          rowOffPx: 5,
          data: dataUrlToUint8Array(pt.refAImgPath),
          ext: 'jpg',
        });
      }

      return [
        { type: 'integer', value: idx + 1 },
        { type: 'text', value: code },
        { type: 'text', value: formatIsoLocal(pt.timestampMillis) },
        { type: 'text', value: getDistoLabel(pt.distoModel) },
        { type: 'text', value: pt.ha.trim() },
        numericHd !== null
          ? { type: 'number', value: numericHd }
          : { type: 'text', value: hdStr },
        numericVd !== null
          ? { type: 'number', value: numericVd }
          : { type: 'text', value: vdStr },
        { type: 'number', value: Number(zVal.toFixed(3)) },
        { type: 'number', value: Number(relZVal.toFixed(3)) },
        ...stationCells,
        { type: 'text', value: pt.fromPoint },
        { type: 'text', value: pt.toPoint },
        numericPrism !== null
          ? { type: 'number', value: numericPrism }
          : { type: 'text', value: prismStr },
        { type: 'text', value: pt.notes },
        { type: 'text', value: `PLAN ${pt.planIndex}` },
        pt.planParams
          ? { type: 'number', value: Number(pt.planParams.xPct.toFixed(1)) }
          : { type: 'text', value: '' },
        pt.planParams
          ? { type: 'number', value: Number(pt.planParams.yPct.toFixed(1)) }
          : { type: 'text', value: '' },
        { type: 'text', value: pt.screenImgPath ? `foto/${code}_schermo.jpg` : '' },
        { type: 'text', value: '' },
      ];
    }),
  );

  // Sheet 2: Planimetria with blue station pins & red point pins (name + quota)
  const planRows: XlsxCell[][] = [];
  const planImages: XlsxImageAnchor[] = [];
  const planRowHeights: Record<number, number> = { 1: 24 };
  let cursorRow0 = 1;

  if (!plan1Composite && !plan2Composite) {
    planRows.push([
      {
        type: 'text',
        value: 'Nessuna planimetria caricata ad inizio lavoro.',
      },
    ]);
  } else {
    if (plan1Composite) {
      planRows.push([{ type: 'text', value: 'Planimetria 1', bold: true }]);
      const imgRow0 = cursorRow0 + 1;
      const dims1 = await getFittedDimensions(plan1Composite, 920, 620);
      planImages.push({
        col: 0,
        row: imgRow0,
        widthPx: dims1.widthPx,
        heightPx: dims1.heightPx,
        colOffPx: 8,
        rowOffPx: 6,
        data: dataUrlToUint8Array(plan1Composite),
        ext: 'jpg',
      });
      const spanRows = Math.ceil(dims1.heightPx / 20) + 2;
      for (let i = 0; i < spanRows; i++) {
        planRows.push([]);
      }
      cursorRow0 += 1 + spanRows;
    }

    if (plan2Composite) {
      while (planRows.length < cursorRow0) {
        planRows.push([]);
      }
      planRows.push([{ type: 'text', value: 'Planimetria 2', bold: true }]);
      const imgRow0 = cursorRow0 + 1;
      const dims2 = await getFittedDimensions(plan2Composite, 920, 620);
      planImages.push({
        col: 0,
        row: imgRow0,
        widthPx: dims2.widthPx,
        heightPx: dims2.heightPx,
        colOffPx: 8,
        rowOffPx: 6,
        data: dataUrlToUint8Array(plan2Composite),
        ext: 'jpg',
      });
    }
  }

  const sheets: XlsxSheetInput[] = [
    {
      name: 'Rilievo',
      headers,
      rows,
      colWidths,
      rowHeights,
      images: sheet1Images,
    },
    {
      name: 'Planimetria',
      headers: [
        'Planimetria rilievo',
        'Pin BLU = Stazioni (nome + quota)',
        'Pin ROSSO = Punti (nome + quota)',
      ],
      rows: planRows,
      colWidths: [28, 32, 32],
      rowHeights: planRowHeights,
      images: planImages,
    },
  ];

  return writeMultiSheetXlsxBytes(sheets);
}

function buildCsvString(
  points: SurveyPoint[],
  metadata: SurveyExportMetadata | undefined,
  geometry: SurveyGeometryResult,
): string {
  const stations = getNormalizedExportStations(metadata);
  const headers = buildHeaders(stations);
  const lines: string[] = [`\uFEFF${headers.join(';')}`];
  const stationFields = stations.flatMap((st) => [
    st.name.trim(),
    (st.groundElevation ?? '').trim().replace(',', '.'),
    st.height.trim().replace(',', '.'),
  ]);

  points.forEach((pt, idx) => {
    const code = formatCode(idx);
    const hdStr = (pt.hd.trim() || pt.measure.trim()).replace(',', '.');
    const vdStr = pt.vd.trim().replace(',', '.');
    const zVal = geometry.points[idx]?.z ?? 0;
    const relZVal = geometry.points[idx]?.relGroundElevation ?? 0;
    const fields = [
      String(idx + 1),
      code,
      formatIsoLocal(pt.timestampMillis),
      getDistoLabel(pt.distoModel),
      pt.ha.trim(),
      hdStr,
      vdStr,
      zVal.toFixed(3),
      relZVal.toFixed(3),
      ...stationFields,
      pt.fromPoint,
      pt.toPoint,
      pt.prismHeight.trim().replace(',', '.'),
      pt.notes,
      `PLAN ${pt.planIndex}`,
      pt.planParams ? pt.planParams.xPct.toFixed(1) : '',
      pt.planParams ? pt.planParams.yPct.toFixed(1) : '',
      pt.screenImgPath ? `foto/${code}_schermo.jpg` : '',
      pt.refAImgPath ? `foto/${code}_rif_A.jpg` : '',
    ];
    lines.push(fields.map((f) => `"${f.replace(/"/g, '""')}"`).join(';'));
  });
  return `${lines.join('\n')}\n`;
}

export interface SurveyExportMetadata {
  surveyDateTime?: string;
  startCoordinates?: string;
  stations?: SurveyStation[];
  plan1ImgPath?: string | null;
  plan2ImgPath?: string | null;
}

function buildJsonString(
  points: SurveyPoint[],
  projectTitle: string,
  metadata: SurveyExportMetadata | undefined,
  geometry: SurveyGeometryResult,
): string {
  const stations = getNormalizedExportStations(metadata);
  const stazioniPayload = stations.map((st, idx) => {
    const gVal = parseNumericMeasure(st.groundElevation ?? '') ?? 0;
    return {
      stazione: idx + 1,
      descrizione: st.name.trim(),
      quota_terra_m: gVal,
      altezza_m: parseNumericMeasure(st.height.trim()) ?? st.height.trim(),
      quota_z_m: Number((geometry.stations[idx]?.z ?? 0).toFixed(3)),
      planimetria: st.planParams ? `PLAN ${st.planIndex === 2 ? 2 : 1}` : null,
      plan_x_pct: st.planParams ? Number(st.planParams.xPct.toFixed(1)) : null,
      plan_y_pct: st.planParams ? Number(st.planParams.yPct.toFixed(1)) : null,
    };
  });

  const payload = {
    cantiere: projectTitle.trim() || 'Stazione Totale',
    data_ora_rilievo: metadata?.surveyDateTime?.trim() || formatIsoLocal(Date.now()),
    coordinate_inizio: metadata?.startCoordinates?.trim() || '',
    stazioni: stazioniPayload,
    planimetria_1: metadata?.plan1ImgPath ? 'planimetrie/planimetria_1.jpg' : '',
    planimetria_2: metadata?.plan2ImgPath ? 'planimetrie/planimetria_2.jpg' : '',
    esportato_il: formatIsoLocal(Date.now()),
    punti: points.map((pt, idx) => {
      const code = formatCode(idx);
      const hdStr = pt.hd.trim() || pt.measure.trim();
      const numericHd = parseNumericMeasure(hdStr);
      const numericVd = parseNumericMeasure(pt.vd.trim());
      const pose = geometry.points[idx];
      return {
        ID: idx + 1,
        Codice_Punto: code,
        Data_Ora: formatIsoLocal(pt.timestampMillis),
        Modello_Disto: getDistoLabel(pt.distoModel),
        HA: pt.ha.trim(),
        HD_m: numericHd,
        VD_m: numericVd,
        Quota_Z_m: pose ? Number(pose.z.toFixed(3)) : 0,
        Quota_terra_rel_ST1: pose ? Number(pose.relGroundElevation.toFixed(3)) : 0,
        X_m: pose ? Number(pose.x.toFixed(3)) : 0,
        Y_m: pose ? Number(pose.y.toFixed(3)) : 0,
        Stazioni: stazioniPayload,
        Misura_da_punto: pt.fromPoint,
        A_punto: pt.toPoint,
        Altezza_Prisma_m: parseNumericMeasure(pt.prismHeight.trim()),
        Note: pt.notes,
        Planimetria: `PLAN ${pt.planIndex}`,
        Plan_X_pct: pt.planParams ? Number(pt.planParams.xPct.toFixed(1)) : null,
        Plan_Y_pct: pt.planParams ? Number(pt.planParams.yPct.toFixed(1)) : null,
        Foto_dello_schermo: pt.screenImgPath ? `foto/${code}_schermo.jpg` : '',
        Riferimento_punto_A: pt.refAImgPath ? `foto/${code}_rif_A.jpg` : '',
      };
    }),
  };
  return JSON.stringify(payload, null, 2);
}

function triggerDownload(blob: Blob, fileName: string): void {
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = fileName;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  window.setTimeout(() => URL.revokeObjectURL(url), 1500);
}

export async function generateAnnotatedPlanimetrie(
  points: SurveyPoint[],
  stations: SurveyStation[],
  plan1ImgPath: string | null | undefined,
  plan2ImgPath: string | null | undefined,
): Promise<{ plan1Composite: string | null; plan2Composite: string | null }> {
  const geometry = computeSurveyGeometry(points, stations);

  const stationMarkersFor = (planIdx: 1 | 2): PlanCompositeMarker[] =>
    stations
      .map((st, idx) => ({ st, idx, pose: geometry.stations[idx] }))
      .filter(
        (entry) =>
          entry.st.planParams != null &&
          (entry.st.planIndex === 2 ? 2 : 1) === planIdx,
      )
      .map((entry) => ({
        params: entry.st.planParams!,
        label: entry.st.name.trim() || `STAZIONE ${entry.idx + 1}`,
        subLabel: formatStationGroundQuotaLabel(entry.st),
        color: 'blue' as const,
      }));

  const pointMarkersFor = (planIdx: 1 | 2): PlanCompositeMarker[] =>
    points
      .map((pt, idx) => ({
        pt,
        code: formatCode(idx),
        pose: geometry.points[idx],
      }))
      .filter((entry) => entry.pt.planIndex === planIdx && entry.pt.planParams !== null)
      .map((entry) => ({
        params: entry.pt.planParams!,
        label: entry.pt.toPoint.trim() || entry.code,
        subLabel: formatRelGroundQuotaLabel(entry.pose?.relGroundElevation ?? 0),
        color: 'red' as const,
      }));

  const plan1Markers: PlanCompositeMarker[] = [
    ...stationMarkersFor(1),
    ...pointMarkersFor(1),
  ];
  const plan2Markers: PlanCompositeMarker[] = [
    ...stationMarkersFor(2),
    ...pointMarkersFor(2),
  ];

  const [plan1Composite, plan2Composite] = await Promise.all([
    plan1ImgPath
      ? renderCompositePlanDataUrl(plan1ImgPath, plan1Markers, 0.9)
      : Promise.resolve(null),
    plan2ImgPath
      ? renderCompositePlanDataUrl(plan2ImgPath, plan2Markers, 0.9)
      : Promise.resolve(null),
  ]);

  return { plan1Composite, plan2Composite };
}

export async function exportSurveyFile(
  points: SurveyPoint[],
  projectTitle: string,
  format: ExportFormat,
  metadata?: SurveyExportMetadata,
): Promise<string> {
  const baseName = sanitizeName(projectTitle);
  const stations = getNormalizedExportStations(metadata);
  const geometry = computeSurveyGeometry(points, stations);

  if (format === 'DXF') {
    const dxfContent = buildSurveyDxfString(geometry);
    const fileName = `${baseName}.dxf`;
    const blob = new Blob([dxfContent], { type: 'application/dxf' });
    triggerDownload(blob, fileName);
    return fileName;
  }

  const { plan1Composite, plan2Composite } = await generateAnnotatedPlanimetrie(
    points,
    stations,
    metadata?.plan1ImgPath,
    metadata?.plan2ImgPath,
  );

  if (format === 'XLSX') {
    const bytes = await buildXlsxBytes(
      points,
      metadata,
      geometry,
      plan1Composite,
      plan2Composite,
    );
    const fileName = `${baseName}.xlsx`;
    const blob = new Blob([bytes.buffer as ArrayBuffer], {
      type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    });
    triggerDownload(blob, fileName);
    return fileName;
  }

  if (format === 'CSV') {
    const csv = buildCsvString(points, metadata, geometry);
    const fileName = `${baseName}.csv`;
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' });
    triggerDownload(blob, fileName);

    if (plan1Composite) {
      window.setTimeout(() => {
        const arr = dataUrlToUint8Array(plan1Composite);
        triggerDownload(
          new Blob([arr.buffer as ArrayBuffer], { type: 'image/jpeg' }),
          `${baseName}_planimetria_1.jpg`,
        );
      }, 250);
    }
    if (plan2Composite) {
      window.setTimeout(() => {
        const arr = dataUrlToUint8Array(plan2Composite);
        triggerDownload(
          new Blob([arr.buffer as ArrayBuffer], { type: 'image/jpeg' }),
          `${baseName}_planimetria_2.jpg`,
        );
      }, 500);
    }
    return fileName;
  }

  const zip = new JSZip();
  zip.file(`${baseName}.csv`, buildCsvString(points, metadata, geometry));
  zip.file(
    `${baseName}.json`,
    buildJsonString(points, projectTitle, metadata, geometry),
  );
  zip.file(`${baseName}.dxf`, buildSurveyDxfString(geometry));
  zip.file(
    `${baseName}.xlsx`,
    await buildXlsxBytes(points, metadata, geometry, plan1Composite, plan2Composite),
  );

  points.forEach((pt, idx) => {
    const code = formatCode(idx);
    if (pt.screenImgPath) {
      zip.file(`foto/${code}_schermo.jpg`, dataUrlToUint8Array(pt.screenImgPath));
    }
    if (pt.refDaImgPath) {
      zip.file(`foto/${code}_rif_DA.jpg`, dataUrlToUint8Array(pt.refDaImgPath));
    }
    if (pt.refAImgPath) {
      zip.file(`foto/${code}_rif_A.jpg`, dataUrlToUint8Array(pt.refAImgPath));
    }
  });

  if (plan1Composite) {
    zip.file(
      `planimetrie/${baseName}_planimetria_1.jpg`,
      dataUrlToUint8Array(plan1Composite),
    );
  }
  if (plan2Composite) {
    zip.file(
      `planimetrie/${baseName}_planimetria_2.jpg`,
      dataUrlToUint8Array(plan2Composite),
    );
  }

  const zipBlob = await zip.generateAsync({ type: 'blob' });
  const fileName = `${baseName}_pacchetto_completo.zip`;
  triggerDownload(zipBlob, fileName);
  return fileName;
}
