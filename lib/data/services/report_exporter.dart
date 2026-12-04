import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/bench_report.dart';

class ExportedFiles {
  ExportedFiles(this.json, this.summaryCsv, this.perImageCsv);
  final String json;
  final String summaryCsv;
  final String perImageCsv;
}

/// Simpan JSON ringkasan, CSV ringkasan, dan CSV per gambar ke folder dokumen app.
class ReportExporter {
  static Future<ExportedFiles> export(BenchReport report) async {
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final json = File('${dir.path}/benchmark_$stamp.json');
    final csv = File('${dir.path}/benchmark_$stamp.csv');
    final perImage = File('${dir.path}/per_image_$stamp.csv');
    await json.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report.toJson()),
    );
    await csv.writeAsString(report.toCsv());
    await perImage.writeAsString(report.perImageCsv());
    return ExportedFiles(json.path, csv.path, perImage.path);
  }
}
