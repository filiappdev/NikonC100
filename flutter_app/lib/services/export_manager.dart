import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/survey_models.dart';
import 'crosshair_renderer.dart';
import 'xlsx_writer.dart';

class AnnotatedPlanimetriaFile {
  const AnnotatedPlanimetriaFile({
    required this.planIndex,
    required this.filename,
    required this.file,
  });

  final int planIndex;
  final String filename;
  final File file;
}

class ExportManager {
  static const List<String> _headers = [
    'ID',
    'Codice_Punto',
    'Data_Ora',
    'Modello_Disto',
    'Misura_m',
    'Misura_da_punto',
    'A_punto',
    'Note',
    'Planimetria',
    'Plan_X_pct',
    'Plan_Y_pct',
    'Foto_dello_schermo',
    'Riferimento_punto_DA',
    'Riferimento_punto_A',
  ];

  String sanitizeName(String raw) {
    final clean = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return clean.isEmpty ? 'rilievo_disto' : clean;
  }

  Future<List<AnnotatedPlanimetriaFile>> generateAnnotatedPlanimetrie({
    required List<SurveyPoint> points,
    required String projectTitle,
    String? plan1ImgPath,
    String? plan2ImgPath,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final exportsDir = Directory(p.join(tempDir.path, 'exports'));
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }
    final baseName = sanitizeName(projectTitle);
    final results = <AnnotatedPlanimetriaFile>[];

    for (final planNumber in const [1, 2]) {
      final path = planNumber == 1 ? plan1ImgPath : plan2ImgPath;
      if (path == null || path.isEmpty) continue;

      final markers = <PlanCompositeMarker>[];
      for (var i = 0; i < points.length; i++) {
        final pt = points[i];
        if (pt.planIndex == planNumber && pt.planParams != null) {
          final label = pt.toPoint.trim().isNotEmpty
              ? pt.toPoint.trim()
              : _formatCode(i);
          markers.add(
            PlanCompositeMarker(
              params: pt.planParams!,
              label: label,
            ),
          );
        }
      }

      final jpgBytes = await renderCompositePlanJpeg(path, markers);
      if (jpgBytes == null) continue;

      final filename = '${baseName}_planimetria_$planNumber.jpg';
      final outFile = File(p.join(exportsDir.path, filename));
      await outFile.writeAsBytes(jpgBytes, flush: true);
      results.add(
        AnnotatedPlanimetriaFile(
          planIndex: planNumber,
          filename: filename,
          file: outFile,
        ),
      );
    }

    return results;
  }

  Future<List<File>> generateExportFiles({
    required List<SurveyPoint> points,
    required String projectTitle,
    required ExportFormat format,
    String surveyDateTime = '',
    String startCoordinates = '',
    String? plan1ImgPath,
    String? plan2ImgPath,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final exportsDir = Directory(p.join(tempDir.path, 'exports'));
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }

    final baseName = sanitizeName(projectTitle);
    final annotatedPlans = await generateAnnotatedPlanimetrie(
      points: points,
      projectTitle: projectTitle,
      plan1ImgPath: plan1ImgPath,
      plan2ImgPath: plan2ImgPath,
    );

    final fileName = switch (format) {
      ExportFormat.xlsx => '$baseName.xlsx',
      ExportFormat.csv => '$baseName.csv',
      ExportFormat.zip => '${baseName}_pacchetto_completo.zip',
    };

    final outFile = File(p.join(exportsDir.path, fileName));
    switch (format) {
      case ExportFormat.xlsx:
        await outFile.writeAsBytes(_buildXlsxBytes(points), flush: true);
        return [outFile, ...annotatedPlans.map((p) => p.file)];
      case ExportFormat.csv:
        await outFile.writeAsBytes(_buildCsvBytes(points), flush: true);
        return [outFile, ...annotatedPlans.map((p) => p.file)];
      case ExportFormat.zip:
        final archive = Archive();
        final csvBytes = _buildCsvBytes(points);
        final jsonBytes = _buildJsonBytes(
          points,
          projectTitle,
          surveyDateTime: surveyDateTime,
          startCoordinates: startCoordinates,
          annotatedPlans: annotatedPlans,
        );
        final xlsxBytes = _buildXlsxBytes(points);

        archive.addFile(ArchiveFile('$baseName.csv', csvBytes.length, csvBytes));
        archive.addFile(ArchiveFile('$baseName.json', jsonBytes.length, jsonBytes));
        archive.addFile(ArchiveFile('$baseName.xlsx', xlsxBytes.length, xlsxBytes));

        for (final plan in annotatedPlans) {
          final bytes = await plan.file.readAsBytes();
          archive.addFile(
            ArchiveFile('planimetrie/${plan.filename}', bytes.length, bytes),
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

        final zipBytes = ZipEncoder().encode(archive) ?? const <int>[];
        await outFile.writeAsBytes(zipBytes, flush: true);
        return [outFile];
    }
  }

  Future<void> shareFiles({
    required List<File> files,
    required ExportFormat format,
    required String projectTitle,
  }) async {
    final subject =
        'Rilievo Disto (${format.ext.toUpperCase()}) - ${projectTitle.trim().isEmpty ? 'Progetto' : projectTitle.trim()}';
    final xFiles = <XFile>[
      for (var i = 0; i < files.length; i++)
        XFile(
          files[i].path,
          mimeType: i == 0 ? format.mimeType : 'image/jpeg',
        ),
    ];
    await Share.shareXFiles(xFiles, subject: subject);
  }

  Uint8List _buildXlsxBytes(List<SurveyPoint> points) {
    final rows = List<List<XlsxCell>>.generate(points.length, (idx) {
      final pt = points[idx];
      final code = _formatCode(idx);
      final numericMeasure = double.tryParse(pt.measure.replaceAll(',', '.'));
      return [
        XlsxIntCell(idx + 1),
        XlsxTextCell(code),
        XlsxTextCell(_formatIso(pt.timestampMillis)),
        XlsxTextCell(pt.distoModel.label),
        numericMeasure != null
            ? XlsxNumberCell(numericMeasure)
            : XlsxTextCell(pt.measure),
        XlsxTextCell(pt.fromPoint),
        XlsxTextCell(pt.toPoint),
        XlsxTextCell(pt.notes),
        XlsxTextCell('PLAN ${pt.planIndex}'),
        pt.planParams != null
            ? XlsxTextCell(pt.planParams!.xPct.toStringAsFixed(1))
            : const XlsxTextCell(''),
        pt.planParams != null
            ? XlsxTextCell(pt.planParams!.yPct.toStringAsFixed(1))
            : const XlsxTextCell(''),
        XlsxTextCell(pt.screenImgPath != null ? 'foto/${code}_schermo.jpg' : ''),
        XlsxTextCell(pt.refDaImgPath != null ? 'foto/${code}_rif_DA.jpg' : ''),
        XlsxTextCell(pt.refAImgPath != null ? 'foto/${code}_rif_A.jpg' : ''),
      ];
    });

    return XlsxWriter.writeWorkbook(
      sheetName: 'Rilievo_Disto',
      headers: _headers,
      rows: rows,
    );
  }

  Uint8List _buildCsvBytes(List<SurveyPoint> points) {
    final sb = StringBuffer('\uFEFF')..writeln(_headers.join(';'));
    for (var idx = 0; idx < points.length; idx++) {
      final pt = points[idx];
      final code = _formatCode(idx);
      final fields = [
        '${idx + 1}',
        code,
        _formatIso(pt.timestampMillis),
        pt.distoModel.label,
        pt.measure.replaceAll(',', '.'),
        pt.fromPoint,
        pt.toPoint,
        pt.notes,
        'PLAN ${pt.planIndex}',
        pt.planParams != null ? pt.planParams!.xPct.toStringAsFixed(1) : '',
        pt.planParams != null ? pt.planParams!.yPct.toStringAsFixed(1) : '',
        pt.screenImgPath != null ? 'foto/${code}_schermo.jpg' : '',
        pt.refDaImgPath != null ? 'foto/${code}_rif_DA.jpg' : '',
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
    String projectTitle, {
    String surveyDateTime = '',
    String startCoordinates = '',
    List<AnnotatedPlanimetriaFile> annotatedPlans = const [],
  }) {
    final list = List<Map<String, dynamic>>.generate(points.length, (idx) {
      final pt = points[idx];
      final code = _formatCode(idx);
      return {
        'ID': idx + 1,
        'Codice_Punto': code,
        'Data_Ora': _formatIso(pt.timestampMillis),
        'Modello_Disto': pt.distoModel.label,
        'Misura_m': double.tryParse(pt.measure.replaceAll(',', '.')),
        'Misura_da_punto': pt.fromPoint,
        'A_punto': pt.toPoint,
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
        'Riferimento_punto_DA':
            pt.refDaImgPath != null ? 'foto/${code}_rif_DA.jpg' : '',
        'Riferimento_punto_A':
            pt.refAImgPath != null ? 'foto/${code}_rif_A.jpg' : '',
      };
    });

    final payload = {
      'cantiere':
          projectTitle.trim().isEmpty ? 'Rilievo Disto' : projectTitle.trim(),
      'data_ora_rilievo': surveyDateTime.trim().isEmpty
          ? _formatIso(DateTime.now().millisecondsSinceEpoch)
          : surveyDateTime.trim(),
      'coordinate_inizio': startCoordinates.trim(),
      'esportato_il': _formatIso(DateTime.now().millisecondsSinceEpoch),
      'planimetrie': annotatedPlans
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
    if (path == null || path.isEmpty) return;
    final f = File(path);
    if (!await f.exists()) return;
    final bytes = await f.readAsBytes();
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
