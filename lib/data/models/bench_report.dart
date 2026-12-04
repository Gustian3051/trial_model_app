import 'dart:convert';

import '../../core/utils/csv.dart';
import '../../core/utils/math_utils.dart';
import 'bench_config.dart';
import 'variant_result.dart';

class BenchReport {
  BenchReport({
    required this.config,
    required this.imageCount,
    required this.preprocessMsPerImage,
    required this.results,
    required this.device,
  });

  final BenchConfig config;
  final int imageCount;
  final double preprocessMsPerImage;
  final List<VariantResult> results;
  final Map<String, dynamic> device;

  /// Acuan perbandingan (varian pertama = fp32).
  VariantResult get reference => results.first;

  VariantResult get mostAccurate =>
      results.reduce((a, b) => b.accuracy > a.accuracy ? b : a);
  VariantResult get fastest =>
      results.reduce((a, b) => b.medianMs < a.medianMs ? b : a);
  VariantResult get smallest =>
      results.reduce((a, b) => b.fileSizeMb < a.fileSizeMb ? b : a);

  Map<String, dynamic> toJson() => {
        'timestamp': DateTime.now().toIso8601String(),
        'device': device,
        'config': {
          'warmup': config.warmup,
          'iterations': config.iterations,
          'intra_op_threads': config.threads,
          'timed_scope':
              'OrtValue.fromList + session.run + baca output (end-to-end sisi Dart, tanpa decode/resize)',
        },
        'image_count': imageCount,
        'preprocess_ms_per_image': roundTo(preprocessMsPerImage, 2),
        'results': results.map((r) => r.toJson()).toList(),
        'per_image': perImageRows(),
      };

  /// Laporan per gambar semua varian (format panjang: satu baris per
  /// gambar x varian), dengan kecocokan terhadap fp32.
  List<Map<String, dynamic>> perImageRows() {
    final ref = reference.predictions;
    final rows = <Map<String, dynamic>>[];
    for (final r in results) {
      final part = r.perImageRows();
      for (var i = 0; i < part.length; i++) {
        part[i]['agrees_with_fp32'] = r.predictions[i] == ref[i];
      }
      rows.addAll(part);
    }
    return rows;
  }

  String perImageCsv() => rowsToCsv(perImageRows());

  String toCsv() {
    final rows = results.map((r) => r.toJson()).toList();
    final keys = rows.first.keys.toList();
    final b = StringBuffer()..writeln(keys.join(','));
    for (final row in rows) {
      b.writeln(
        keys
            .map((k) => row[k] is Map
                ? jsonEncode(row[k]).replaceAll(',', ';')
                : (row[k] ?? ''))
            .join(','),
      );
    }
    return b.toString();
  }
}
