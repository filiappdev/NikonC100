import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import '../models/survey_models.dart';
import '../platform/export_saver.dart';
import '../platform/export_types.dart';
import '../platform/media_store.dart';
import 'crosshair_renderer.dart';
import 'dxf_writer.dart';
import 'survey_geometry.dart';
import 'xlsx_writer.dart';

class AnnotatedPlanimetriaFile {
  const AnnotatedPlanimetriaFile({
    required this.planIndex,
    required this.filename,
    required this.bytes,
    required this.widthPx,
    required this.heightPx,
  });

  final int planIndex;
  final String filename;
  final Uint8List bytes;
  final int widthPx;
  final int heightPx;
}

class ExportManager {
  List<SurveyStation> _normalizedStations(List<SurveyStation>? stations) {
    if (stations != null && stations.isNotEmpty) return stations;
    return const [SurveyStation(name: '', height: '')];
  }

  List<String> _buildHeaders(List<SurveyStation> stations) {
    final stationHeaders = <String>[
      for (var idx = 0; idx < stations.length; idx++) ...[
        'Stazione_${idx + 1}',
        'Stazione_${idx + 1}_Quota_Terra_m',
        'Stazione_${idx + 1}_Altezza_m',
      ],
    ];
    return [
      'ID',
      'Codice_Punto',
      'Data_Ora',
      'Modello_Disto',
      'VD_m',
      'HA',
      'HD_m',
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

  String sanitizeName(String raw) {
    final clean = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return clean.isEmpty ? 'rilievo_nikon_c100' : clean;
  }

  Future<List<AnnotatedPlanimetriaFile>> generateAnnotatedPlanimetrie({
    required List<SurveyPoint> points,
    required List<SurveyStation> stations,
    required String projectTitle,
    String? plan1ImgPath,
    String? plan2ImgPath,
    List<String?>? planImgPaths,
  }) async {
    final baseName = sanitizeName(projectTitle);
    final geometry = computeSurveyGeometry(points, stations);
    final plans = normalizePlanPathsList(
      planImgPaths: planImgPaths,
      plan1ImgPath: plan1ImgPath,
      plan2ImgPath: plan2ImgPath,
    );
    final results = <AnnotatedPlanimetriaFile>[];

    for (var i = 0; i < plans.length; i++) {
      final planNumber = i + 1;
      final path = plans[i];
      if (path == null || path.isEmpty) continue;

      final markers = <PlanCompositeMarker>[];

      for (var sIdx = 0; sIdx < stations.length; sIdx++) {
        final st = stations[sIdx];
        if (st.planParams != null &&
            normalizePlanIndex(st.planIndex, plans.length) == planNumber) {
          final pose =
              sIdx < geometry.stations.length ? geometry.stations[sIdx] : null;
          markers.add(
            PlanCompositeMarker(
              params: st.planParams!,
              label: st.name.trim().isNotEmpty
                  ? st.name.trim()
                  : 'STAZIONE ${sIdx + 1}',
              subLabel: formatStationGroundQuotaLabel(st, pose?.z),
              color: PlanMarkerColor.red,
              kind: PlanMarkerKind.station,
            ),
          );
        }
      }

      for (var pIdx = 0; pIdx < points.length; pIdx++) {
        final pt = points[pIdx];
        if (pt.planParams != null &&
            normalizePlanIndex(pt.planIndex, plans.length) == planNumber) {
          final label = pt.toPoint.trim().isNotEmpty
              ? pt.toPoint.trim()
              : _formatCode(pIdx);
          final pose =
              pIdx < geometry.points.length ? geometry.points[pIdx] : null;
          markers.add(
            PlanCompositeMarker(
              params: pt.planParams!,
              label: label,
              subLabel: pose != null
                  ? formatRelGroundQuotaLabel(pose.relGroundElevation)
                  : '',
              color: PlanMarkerColor.blue,
              kind: PlanMarkerKind.point,
            ),
          );
        }
      }

      final jpgBytes = await renderCompositePlanJpeg(path, markers);
      if (jpgBytes == null) continue;

      final decoded = img.decodeJpg(jpgBytes);
      final w = decoded?.width ?? 920;
      final h = decoded?.height ?? 620;

      final filename = '${baseName}_planimetria_$planNumber.jpg';
      results.add(
        AnnotatedPlanimetriaFile(
          planIndex: planNumber,
          filename: filename,
          bytes: jpgBytes,
          widthPx: w,
          heightPx: h,
        ),
      );
    }

    return results;
  }

  Future<List<ExportOutputFile>> generateExportFiles({
    required List<SurveyPoint> points,
    required List<SurveyStation> stations,
    required String projectTitle,
    required ExportFormat format,
    String surveyDateTime = '',
    String startCoordinates = '',
    String? plan1ImgPath,
    String? plan2ImgPath,
    List<String?>? planImgPaths,
  }) async {
    final safeStations = _normalizedStations(stations);
    final geometry = computeSurveyGeometry(points, safeStations);
    final baseName = sanitizeName(projectTitle);
    final effectivePlans = normalizePlanPathsList(
      planImgPaths: planImgPaths,
      plan1ImgPath: plan1ImgPath,
      plan2ImgPath: plan2ImgPath,
    );

    if (format == ExportFormat.dxf) {
      final dxfBytes = Uint8List.fromList(
        utf8.encode(buildSurveyDxfString(geometry)),
      );
      return [
        ExportOutputFile(
          filename: '$baseName.dxf',
          mimeType: format.mimeType,
          bytes: dxfBytes,
        ),
      ];
    }

    final annotatedPlans = await generateAnnotatedPlanimetrie(
      points: points,
      stations: safeStations,
      projectTitle: projectTitle,
      plan1ImgPath: plan1ImgPath,
      plan2ImgPath: plan2ImgPath,
      planImgPaths: effectivePlans,
    );

    final fileName = switch (format) {
      ExportFormat.xlsx => '$baseName.xlsx',
      ExportFormat.dxf => '$baseName.dxf',
      ExportFormat.csv => '$baseName.csv',
      ExportFormat.zip => '${baseName}_pacchetto_completo.zip',
    };

    switch (format) {
      case ExportFormat.xlsx:
        final bytes = await _buildXlsxBytes(
          points,
          safeStations,
          geometry,
          annotatedPlans,
        );
        return [
          ExportOutputFile(
            filename: fileName,
            mimeType: format.mimeType,
            bytes: bytes,
          ),
        ];
      case ExportFormat.dxf:
        return const [];
      case ExportFormat.csv:
        return [
          ExportOutputFile(
            filename: fileName,
            mimeType: format.mimeType,
            bytes: _buildCsvBytes(points, safeStations, geometry),
          ),
          for (final plan in annotatedPlans)
            ExportOutputFile(
              filename: plan.filename,
              mimeType: 'image/jpeg',
              bytes: plan.bytes,
            ),
        ];
      case ExportFormat.zip:
        final archive = Archive();
        final csvBytes = _buildCsvBytes(points, safeStations, geometry);
        final jsonBytes = _buildJsonBytes(
          points,
          safeStations,
          geometry,
          projectTitle,
          surveyDateTime: surveyDateTime,
          startCoordinates: startCoordinates,
          effectivePlans: effectivePlans,
          annotatedPlans: annotatedPlans,
        );
        final dxfBytes = utf8.encode(buildSurveyDxfString(geometry));
        final xlsxBytes = await _buildXlsxBytes(
          points,
          safeStations,
          geometry,
          annotatedPlans,
        );

        archive.addFile(ArchiveFile('$baseName.csv', csvBytes.length, csvBytes));
        archive.addFile(ArchiveFile('$baseName.json', jsonBytes.length, jsonBytes));
        archive.addFile(ArchiveFile('$baseName.dxf', dxfBytes.length, dxfBytes));
        archive.addFile(ArchiveFile('$baseName.xlsx', xlsxBytes.length, xlsxBytes));

        for (final plan in annotatedPlans) {
          archive.addFile(
            ArchiveFile('planimetrie/${plan.filename}', plan.bytes.length, plan.bytes),
          );
        }

        for (var i = 0; i < points.length; i++) {
          final pt = points[i];
          final code = _formatCode(i);
          await _addPhotoEntry(
            archive,
            'foto/${code}_schermo.jpg',
            pt.screenImgPath,
          );
          await _addPhotoEntry(
            archive,
            'foto/${code}_rif_DA.jpg',
            pt.refDaImgPath,
          );
          await _addPhotoEntry(
            archive,
            'foto/${code}_rif_A.jpg',
            pt.refAImgPath,
          );
        }

        final zipBytes = Uint8List.fromList(
          ZipEncoder().encode(archive) ?? const <int>[],
        );
        return [
          ExportOutputFile(
            filename: fileName,
            mimeType: format.mimeType,
            bytes: zipBytes,
          ),
        ];
    }
  }

  Future<void> shareFiles({
    required List<ExportOutputFile> files,
    required ExportFormat format,
    required String projectTitle,
  }) async {
    final subject =
        'Rilievo Nikon C-100 (${format.ext.toUpperCase()}) - ${projectTitle.trim().isEmpty ? 'Progetto' : projectTitle.trim()}';
    await deliverExportFiles(files: files, subject: subject);
  }

  (int widthPx, int heightPx) _fitSize(
      int natW, int natH, int maxW, int maxH) {
    final w = math.max(1, natW);
    final h = math.max(1, natH);
    final ratio = math.min(maxW / w, maxH / h);
    return (
      math.max(16, (w * ratio).round()),
      math.max(16, (h * ratio).round()),
    );
  }

  Future<Uint8List> _buildXlsxBytes(
    List<SurveyPoint> points,
    List<SurveyStation> stations,
    SurveyGeometryResult geometry,
    List<AnnotatedPlanimetriaFile> annotatedPlans,
  ) async {
    final headers = _buildHeaders(stations);
    final refAColIdx = headers.length - 1;

    final stationCells = <XlsxCell>[
      for (var sIdx = 0; sIdx < stations.length; sIdx++) ...[
        XlsxTextCell(stations[sIdx].name.trim()),
        () {
          final computedGround = sIdx < geometry.stations.length
              ? geometry.stations[sIdx].z
              : null;
          if (computedGround != null && computedGround.isFinite) {
            return XlsxNumberCell(
              double.parse(computedGround.toStringAsFixed(3)),
            );
          }
          return XlsxTextCell(
            stations[sIdx].groundElevation.trim().replaceAll(',', '.'),
          );
        }(),
        () {
          final numH = double.tryParse(
            stations[sIdx].height.trim().replaceAll(',', '.'),
          );
          return numH != null
              ? XlsxNumberCell(numH)
              : XlsxTextCell(stations[sIdx].height.trim());
        }(),
      ],
    ];

    final colWidths = List<double>.generate(headers.length, (idx) {
      if (idx == 0) return 6.0;
      if (idx == 1) return 14.0;
      if (idx == refAColIdx) return 26.0;
      if (idx >= 4 && idx <= 8) return 16.0;
      return 22.0;
    });

    final rowHeights = <int, double>{1: 24.0};
    final sheet1Images = <XlsxImageAnchor>[];
    final rows = <List<XlsxCell>>[];

    for (var idx = 0; idx < points.length; idx++) {
      final pt = points[idx];
      final code = _formatCode(idx);
      final hdStr = pt.effectiveHd;
      final vdStr = pt.vd.trim();
      final prismStr = pt.prismHeight.trim().replaceAll(',', '.');
      final numericHd = double.tryParse(hdStr.replaceAll(',', '.'));
      final numericVd = double.tryParse(vdStr.replaceAll(',', '.'));
      final numericPrism = double.tryParse(prismStr);
      final zVal =
          idx < geometry.points.length ? geometry.points[idx].z : 0.0;
      final relZVal = idx < geometry.points.length
          ? geometry.points[idx].relGroundElevation
          : 0.0;

      if (pt.refAImgPath != null && pt.refAImgPath!.isNotEmpty) {
        final bytes = await readMediaBytes(pt.refAImgPath);
        if (bytes != null && bytes.isNotEmpty) {
          final decoded = img.decodeImage(bytes);
          final dims =
              _fitSize(decoded?.width ?? 162, decoded?.height ?? 114, 162, 114);
          rowHeights[idx + 2] = 94.0;
          sheet1Images.add(
            XlsxImageAnchor(
              col: refAColIdx,
              row: idx + 1,
              widthPx: dims.$1,
              heightPx: dims.$2,
              colOffPx: 6,
              rowOffPx: 5,
              data: bytes,
            ),
          );
        }
      }

      rows.add([
        XlsxIntCell(idx + 1),
        XlsxTextCell(code),
        XlsxTextCell(_formatIso(pt.timestampMillis)),
        XlsxTextCell(pt.distoModel.label),
        numericVd != null ? XlsxNumberCell(numericVd) : XlsxTextCell(vdStr),
        XlsxTextCell(pt.ha.trim()),
        numericHd != null ? XlsxNumberCell(numericHd) : XlsxTextCell(hdStr),
        XlsxNumberCell(double.parse(zVal.toStringAsFixed(3))),
        XlsxNumberCell(double.parse(relZVal.toStringAsFixed(3))),
        ...stationCells,
        XlsxTextCell(pt.fromPoint),
        XlsxTextCell(pt.toPoint),
        numericPrism != null
            ? XlsxNumberCell(numericPrism)
            : XlsxTextCell(prismStr),
        XlsxTextCell(pt.notes),
        XlsxTextCell('PLAN ${pt.planIndex}'),
        pt.planParams != null
            ? XlsxNumberCell(
                double.parse(pt.planParams!.xPct.toStringAsFixed(1)))
            : const XlsxTextCell(''),
        pt.planParams != null
            ? XlsxNumberCell(
                double.parse(pt.planParams!.yPct.toStringAsFixed(1)))
            : const XlsxTextCell(''),
        XlsxTextCell(pt.screenImgPath != null ? 'foto/${code}_schermo.jpg' : ''),
        const XlsxTextCell(''),
      ]);
    }

    final planRows = <List<XlsxCell>>[];
    final planImages = <XlsxImageAnchor>[];
    var cursorRow0 = 1;
    if (annotatedPlans.isEmpty) {
      planRows.add([
        const XlsxTextCell('Nessuna planimetria caricata ad inizio lavoro.'),
      ]);
    } else {
      for (final plan in annotatedPlans) {
        while (planRows.length < cursorRow0 - 1) {
          planRows.add(const []);
        }
        planRows.add([
          XlsxTextCell('Planimetria ${plan.planIndex}', bold: true),
        ]);
        final imgRow0 = cursorRow0 + 1;
        final dims = _fitSize(plan.widthPx, plan.heightPx, 920, 620);
        planImages.add(
          XlsxImageAnchor(
            col: 0,
            row: imgRow0,
            widthPx: dims.$1,
            heightPx: dims.$2,
            colOffPx: 8,
            rowOffPx: 6,
            data: plan.bytes,
          ),
        );
        final spanRows = (dims.$2 / 20.0).ceil() + 2;
        for (var i = 0; i < spanRows; i++) {
          planRows.add(const []);
        }
        cursorRow0 += 1 + spanRows;
      }
    }

    return XlsxWriter.writeMultiSheetWorkbook([
      XlsxSheetInput(
        name: 'Rilievo',
        headers: headers,
        rows: rows,
        colWidths: colWidths,
        rowHeights: rowHeights,
        images: sheet1Images,
      ),
      XlsxSheetInput(
        name: 'Planimetria',
        headers: const [
          'Planimetria rilievo',
          'Triangolo ROSSO = Stazioni (nome + quota)',
          'Target BLU = Punti (nome + quota)',
        ],
        rows: planRows,
        colWidths: const [28.0, 32.0, 32.0],
        rowHeights: const {1: 24.0},
        images: planImages,
      ),
    ]);
  }

  Uint8List _buildCsvBytes(
    List<SurveyPoint> points,
    List<SurveyStation> stations,
    SurveyGeometryResult geometry,
  ) {
    final headers = _buildHeaders(stations);
    final sb = StringBuffer('\uFEFF')..writeln(headers.join(';'));
    final stationFields = <String>[
      for (var sIdx = 0; sIdx < stations.length; sIdx++) ...[
        stations[sIdx].name.trim(),
        sIdx < geometry.stations.length
            ? geometry.stations[sIdx].z.toStringAsFixed(3)
            : stations[sIdx].groundElevation.trim().replaceAll(',', '.'),
        stations[sIdx].height.trim().replaceAll(',', '.'),
      ],
    ];

    for (var idx = 0; idx < points.length; idx++) {
      final pt = points[idx];
      final code = _formatCode(idx);
      final zVal =
          idx < geometry.points.length ? geometry.points[idx].z : 0.0;
      final relZVal = idx < geometry.points.length
          ? geometry.points[idx].relGroundElevation
          : 0.0;
      final fields = [
        '${idx + 1}',
        code,
        _formatIso(pt.timestampMillis),
        pt.distoModel.label,
        pt.vd.trim().replaceAll(',', '.'),
        pt.ha.trim(),
        pt.effectiveHd.replaceAll(',', '.'),
        zVal.toStringAsFixed(3),
        relZVal.toStringAsFixed(3),
        ...stationFields,
        pt.fromPoint,
        pt.toPoint,
        pt.prismHeight.trim().replaceAll(',', '.'),
        pt.notes,
        'PLAN ${pt.planIndex}',
        pt.planParams != null ? pt.planParams!.xPct.toStringAsFixed(1) : '',
        pt.planParams != null ? pt.planParams!.yPct.toStringAsFixed(1) : '',
        pt.screenImgPath != null ? 'foto/${code}_schermo.jpg' : '',
        pt.refAImgPath != null ? 'foto/${code}_rif_A.jpg' : '',
      ];
      sb.writeln(
        fields.map((f) => '"${f.replaceAll('"', '""')}"').join(';'),
      );
    }
    return Uint8List.fromList(utf8.encode(sb.toString()));
  }

  Uint8List _buildJsonBytes(
    List<SurveyPoint> points,
    List<SurveyStation> stations,
    SurveyGeometryResult geometry,
    String projectTitle, {
    String surveyDateTime = '',
    String startCoordinates = '',
    List<String?> effectivePlans = const [],
    List<AnnotatedPlanimetriaFile> annotatedPlans = const [],
  }) {
    final stazioniPayload = List<Map<String, dynamic>>.generate(
      stations.length,
      (idx) {
        final st = stations[idx];
        final zVal =
            idx < geometry.stations.length ? geometry.stations[idx].z : 0.0;
        return {
          'stazione': idx + 1,
          'descrizione': st.name.trim(),
          'altezza_m':
              double.tryParse(st.height.trim().replaceAll(',', '.')) ??
                  st.height.trim(),
          'quota_terra_m': double.parse(zVal.toStringAsFixed(3)),
          'quota_z_m': double.parse(zVal.toStringAsFixed(3)),
          'planimetria': st.planParams != null ? 'PLAN ${st.planIndex}' : null,
          'plan_x_pct': st.planParams != null
              ? double.parse(st.planParams!.xPct.toStringAsFixed(1))
              : null,
          'plan_y_pct': st.planParams != null
              ? double.parse(st.planParams!.yPct.toStringAsFixed(1))
              : null,
        };
      },
    );

    final list = List<Map<String, dynamic>>.generate(points.length, (idx) {
      final pt = points[idx];
      final code = _formatCode(idx);
      final pose = idx < geometry.points.length ? geometry.points[idx] : null;
      return {
        'ID': idx + 1,
        'Codice_Punto': code,
        'Data_Ora': _formatIso(pt.timestampMillis),
        'Modello_Disto': pt.distoModel.label,
        'VD_m': double.tryParse(pt.vd.trim().replaceAll(',', '.')),
        'HA': pt.ha.trim(),
        'HD_m': double.tryParse(pt.effectiveHd.replaceAll(',', '.')),
        'Quota_Z_m': pose != null ? double.parse(pose.z.toStringAsFixed(3)) : 0,
        'Quota_terra_rel_ST1': pose != null
            ? double.parse(pose.relGroundElevation.toStringAsFixed(3))
            : 0,
        'X_m': pose != null ? double.parse(pose.x.toStringAsFixed(3)) : 0,
        'Y_m': pose != null ? double.parse(pose.y.toStringAsFixed(3)) : 0,
        'Stazioni': stazioniPayload,
        'Misura_da_punto': pt.fromPoint,
        'A_punto': pt.toPoint,
        'Altezza_Prisma_m':
            double.tryParse(pt.prismHeight.trim().replaceAll(',', '.')),
        'Note': pt.notes,
        'Planimetria': 'PLAN ${pt.planIndex}',
        'Plan_X_pct': pt.planParams != null
            ? double.parse(pt.planParams!.xPct.toStringAsFixed(1))
            : null,
        'Plan_Y_pct': pt.planParams != null
            ? double.parse(pt.planParams!.yPct.toStringAsFixed(1))
            : null,
        'Foto_dello_schermo':
            pt.screenImgPath != null ? 'foto/${code}_schermo.jpg' : '',
        'Riferimento_punto_A':
            pt.refAImgPath != null ? 'foto/${code}_rif_A.jpg' : '',
      };
    });

    final planimetrieMap = <String, String>{};
    for (var i = 0; i < effectivePlans.length; i++) {
      final p = effectivePlans[i];
      planimetrieMap['planimetria_${i + 1}'] =
          (p != null && p.isNotEmpty) ? 'planimetrie/planimetria_${i + 1}.jpg' : '';
    }

    final payload = {
      'cantiere': projectTitle.trim().isEmpty
          ? 'Stazione Totale'
          : projectTitle.trim(),
      'data_ora_rilievo': surveyDateTime.trim().isEmpty
          ? _formatIso(DateTime.now().millisecondsSinceEpoch)
          : surveyDateTime.trim(),
      'coordinate_inizio': startCoordinates.trim(),
      'stazioni': stazioniPayload,
      'planimetria_1':
          effectivePlans.isNotEmpty && (effectivePlans[0]?.isNotEmpty ?? false)
              ? 'planimetrie/planimetria_1.jpg'
              : '',
      'planimetria_2':
          effectivePlans.length > 1 && (effectivePlans[1]?.isNotEmpty ?? false)
              ? 'planimetrie/planimetria_2.jpg'
              : '',
      'planimetrie': planimetrieMap,
      'esportato_il': _formatIso(DateTime.now().millisecondsSinceEpoch),
      'planimetrie_annotate': annotatedPlans
          .map((p) => {
                'planimetria': p.planIndex,
                'file': 'planimetrie/${p.filename}',
              })
          .toList(),
      'punti': list,
    };
    const encoder = JsonEncoder.withIndent('  ');
    return Uint8List.fromList(utf8.encode(encoder.convert(payload)));
  }

  Future<void> _addPhotoEntry(
    Archive archive,
    String entryName,
    String? path,
  ) async {
    final bytes = await readMediaBytes(path);
    if (bytes == null || bytes.isEmpty) return;
    archive.addFile(ArchiveFile(entryName, bytes.length, bytes));
  }

  String _formatCode(int index) =>
      'P${(index + 1).toString().padLeft(2, '0')}';

  String _formatIso(int millis) {
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    String pad(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${pad(dt.month)}-${pad(dt.day)}T${pad(dt.hour)}:${pad(dt.minute)}:${pad(dt.second)}';
  }
}
