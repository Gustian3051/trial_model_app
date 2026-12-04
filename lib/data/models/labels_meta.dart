import 'dart:convert';

import 'package:flutter/services.dart';

/// Isi assets/labels.json: nama kelas, kode, dan kalibrasi (T + ambang).
class LabelsMeta {
  LabelsMeta({
    required this.labels,
    required this.codes,
    this.temperature,
    this.threshold,
  });

  final List<String> labels;
  final List<String> codes;
  final double? temperature;
  final double? threshold;

  static Future<LabelsMeta> load() async {
    final m = jsonDecode(await rootBundle.loadString('assets/labels.json'))
        as Map<String, dynamic>;
    final cal = m['calibration'] as Map<String, dynamic>?;
    return LabelsMeta(
      labels: (m['labels'] as List).cast<String>(),
      codes: (m['codes'] as List).cast<String>(),
      temperature: (cal?['temperature'] as num?)?.toDouble(),
      threshold: (cal?['confidence_threshold'] as num?)?.toDouble(),
    );
  }

  /// "wereng_batang_cokelat" -> "Wereng Batang Cokelat".
  static String display(String label) => label
      .split('_')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}
