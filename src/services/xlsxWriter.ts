import JSZip from 'jszip';

export type XlsxCell =
  | { type: 'text'; value: string; bold?: boolean }
  | { type: 'number'; value: number }
  | { type: 'integer'; value: number };

export interface XlsxImageAnchor {
  col: number; // 0-based
  row: number; // 0-based
  widthPx: number;
  heightPx: number;
  colOffPx?: number;
  rowOffPx?: number;
  data: Uint8Array;
  ext: 'jpg' | 'png';
}

export interface XlsxSheetInput {
  name: string;
  headers?: string[];
  rows: XlsxCell[][];
  colWidths?: number[];
  rowHeights?: Record<number, number>; // 1-based Excel row number -> height in pt
  images?: XlsxImageAnchor[];
}

const EMU_PER_PX = 9525;

function escapeXml(input: string): string {
  return input
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function sanitizeSheetName(name: string, index: number): string {
  const clean = name.replace(/[\\/*?:[\]]/g, '_').trim().slice(0, 31);
  return clean || `Foglio_${index + 1}`;
}

function colLetter(index: number): string {
  let n = index + 1;
  let result = '';
  while (n > 0) {
    const rem = (n - 1) % 26;
    result = String.fromCharCode(65 + rem) + result;
    n = Math.floor((n - 1) / 26);
  }
  return result;
}

const ROOT_RELS_XML = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>`;

const STYLES_XML = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="3">
    <font><sz val="11"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FF1C1917"/><name val="Calibri"/></font>
  </fonts>
  <fills count="3">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FFEA580C"/></patternFill></fill>
  </fills>
  <borders count="1">
    <border><left/><right/><top/><bottom/><diagonal/></border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="3">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
    <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
  </cellXfs>
</styleSheet>`;

function buildContentTypesXml(
  sheetCount: number,
  drawingCount: number,
  usedExts: Set<'jpg' | 'png'>,
): string {
  const parts: string[] = [
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
    '<Default Extension="xml" ContentType="application/xml"/>',
  ];

  if (usedExts.has('jpg')) {
    parts.push('<Default Extension="jpg" ContentType="image/jpeg"/>');
  }
  if (usedExts.has('png')) {
    parts.push('<Default Extension="png" ContentType="image/png"/>');
  }

  parts.push(
    '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>',
    '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>',
  );

  for (let i = 1; i <= sheetCount; i++) {
    parts.push(
      `<Override PartName="/xl/worksheets/sheet${i}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`,
    );
  }
  for (let d = 1; d <= drawingCount; d++) {
    parts.push(
      `<Override PartName="/xl/drawings/drawing${d}.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>`,
    );
  }

  parts.push('</Types>');
  return parts.join('');
}

function buildWorkbookXml(sheetNames: string[]): string {
  const sheetsXml = sheetNames
    .map(
      (name, idx) =>
        `<sheet name="${escapeXml(sanitizeSheetName(name, idx))}" sheetId="${idx + 1}" r:id="rId${idx + 1}"/>`,
    )
    .join('');

  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>${sheetsXml}</sheets>
</workbook>`;
}

function buildWorkbookRelsXml(sheetCount: number): string {
  const rels: string[] = [];
  for (let i = 1; i <= sheetCount; i++) {
    rels.push(
      `<Relationship Id="rId${i}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i}.xml"/>`,
    );
  }
  rels.push(
    `<Relationship Id="rId${sheetCount + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>`,
  );
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${rels.join('')}</Relationships>`;
}

function buildSheetXml(sheet: XlsxSheetInput, hasDrawing: boolean): string {
  const parts: string[] = [
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
  ];

  const colCount =
    sheet.colWidths?.length ??
    sheet.headers?.length ??
    sheet.rows.reduce((max, r) => Math.max(max, r.length), 0);

  if (colCount > 0) {
    parts.push('<cols>');
    for (let idx = 0; idx < colCount; idx++) {
      const col = idx + 1;
      const width = sheet.colWidths?.[idx] ?? (idx === 0 ? 6 : idx >= 4 && idx <= 7 ? 20 : 24);
      parts.push(`<col min="${col}" max="${col}" width="${width}" customWidth="1"/>`);
    }
    parts.push('</cols>');
  }

  parts.push('<sheetData>');

  let rowOffset = 0;
  if (sheet.headers && sheet.headers.length > 0) {
    rowOffset = 1;
    const hHt = sheet.rowHeights?.[1];
    parts.push(hHt ? `<row r="1" ht="${hHt}" customHeight="1">` : '<row r="1">');
    sheet.headers.forEach((title, cIdx) => {
      const ref = `${colLetter(cIdx)}1`;
      parts.push(`<c r="${ref}" s="1" t="inlineStr"><is><t>${escapeXml(title)}</t></is></c>`);
    });
    parts.push('</row>');
  }

  sheet.rows.forEach((row, rIdx) => {
    const rowNum = rIdx + 1 + rowOffset;
    const ht = sheet.rowHeights?.[rowNum];
    parts.push(
      ht ? `<row r="${rowNum}" ht="${ht}" customHeight="1">` : `<row r="${rowNum}">`,
    );
    row.forEach((cell, cIdx) => {
      const ref = `${colLetter(cIdx)}${rowNum}`;
      if (cell.type === 'integer' || cell.type === 'number') {
        parts.push(`<c r="${ref}"><v>${cell.value}</v></c>`);
      } else if (cell.value.length > 0) {
        const sAttr = cell.bold ? ' s="2"' : '';
        parts.push(
          `<c r="${ref}"${sAttr} t="inlineStr"><is><t>${escapeXml(cell.value)}</t></is></c>`,
        );
      } else {
        parts.push(`<c r="${ref}"/>`);
      }
    });
    parts.push('</row>');
  });

  parts.push('</sheetData>');
  if (hasDrawing) {
    parts.push('<drawing r:id="rId1"/>');
  }
  parts.push('</worksheet>');
  return parts.join('');
}

function buildSheetRelsXml(drawingNum: number): string {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing${drawingNum}.xml"/>
</Relationships>`;
}

function buildDrawingXml(
  anchors: XlsxImageAnchor[],
  startPicId: number,
): string {
  const parts: string[] = [
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
  ];

  anchors.forEach((img, idx) => {
    const picId = startPicId + idx;
    const relId = idx + 1;
    const colOff = Math.round((img.colOffPx ?? 4) * EMU_PER_PX);
    const rowOff = Math.round((img.rowOffPx ?? 4) * EMU_PER_PX);
    const cx = Math.max(EMU_PER_PX, Math.round(img.widthPx * EMU_PER_PX));
    const cy = Math.max(EMU_PER_PX, Math.round(img.heightPx * EMU_PER_PX));

    parts.push(
      '<xdr:oneCellAnchor>',
      `<xdr:from><xdr:col>${img.col}</xdr:col><xdr:colOff>${colOff}</xdr:colOff><xdr:row>${img.row}</xdr:row><xdr:rowOff>${rowOff}</xdr:rowOff></xdr:from>`,
      `<xdr:ext cx="${cx}" cy="${cy}"/>`,
      '<xdr:pic>',
      `<xdr:nvPicPr><xdr:cNvPr id="${picId}" name="Picture ${picId}"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>`,
      `<xdr:blipFill><a:blip r:embed="rId${relId}"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>`,
      `<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${cx}" cy="${cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr>`,
      '</xdr:pic>',
      '<xdr:clientData/>',
      '</xdr:oneCellAnchor>',
    );
  });

  parts.push('</xdr:wsDr>');
  return parts.join('');
}

function buildDrawingRelsXml(imagePaths: string[]): string {
  const rels = imagePaths
    .map(
      (target, idx) =>
        `<Relationship Id="rId${idx + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/${target}"/>`,
    )
    .join('');

  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${rels}</Relationships>`;
}

export async function writeMultiSheetXlsxBytes(
  sheets: XlsxSheetInput[],
): Promise<Uint8Array> {
  const zip = new JSZip();
  const usedExts = new Set<'jpg' | 'png'>();
  let drawingCount = 0;
  let mediaCount = 0;
  let picIdCounter = 1;

  sheets.forEach((sheet, idx) => {
    const sheetNum = idx + 1;
    const images = sheet.images ?? [];
    const hasDrawing = images.length > 0;

    zip.file(
      `xl/worksheets/sheet${sheetNum}.xml`,
      buildSheetXml(sheet, hasDrawing),
    );

    if (hasDrawing) {
      drawingCount += 1;
      const drawingNum = drawingCount;
      const mediaNames: string[] = [];

      images.forEach((img) => {
        mediaCount += 1;
        usedExts.add(img.ext);
        const fileName = `image${mediaCount}.${img.ext}`;
        mediaNames.push(fileName);
        zip.file(`xl/media/${fileName}`, img.data);
      });

      zip.file(
        `xl/worksheets/_rels/sheet${sheetNum}.xml.rels`,
        buildSheetRelsXml(drawingNum),
      );
      zip.file(
        `xl/drawings/drawing${drawingNum}.xml`,
        buildDrawingXml(images, picIdCounter),
      );
      zip.file(
        `xl/drawings/_rels/drawing${drawingNum}.xml.rels`,
        buildDrawingRelsXml(mediaNames),
      );
      picIdCounter += images.length;
    }
  });

  zip.file(
    '[Content_Types].xml',
    buildContentTypesXml(sheets.length, drawingCount, usedExts),
  );
  zip.file('_rels/.rels', ROOT_RELS_XML);
  zip.file('xl/workbook.xml', buildWorkbookXml(sheets.map((s) => s.name)));
  zip.file('xl/_rels/workbook.xml.rels', buildWorkbookRelsXml(sheets.length));
  zip.file('xl/styles.xml', STYLES_XML);

  return zip.generateAsync({ type: 'uint8array' });
}

export async function writeXlsxBytes(
  sheetName: string,
  headers: string[],
  rows: XlsxCell[][],
): Promise<Uint8Array> {
  return writeMultiSheetXlsxBytes([
    {
      name: sheetName,
      headers,
      rows,
    },
  ]);
}
