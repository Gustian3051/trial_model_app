import 'dart:math' as math;

import '../../core/utils/math_utils.dart';
import 'variant.dart';

class VariantResult {
  VariantResult({
    required this.variant,
    required this.fileSizeMb,
    required this.loadMs,
    required this.latenciesMs,
    required this.rssBeforeMb,
    required this.rssAfterLoadMb,
    required this.rssPeakMb,
    required this.accuracy,
    required this.recallPerClass,
    required this.predictions,
    required this.probs,
    required this.imageNames,
    required this.trueLabels,
    required this.imageMs,
    required this.labelNames,
    this.temperature,
    this.threshold,
  });

  final Variant variant;
  final double fileSizeMb;
  final double loadMs;
  final List<double> latenciesMs;
  final double rssBeforeMb;
  final double rssAfterLoadMb;
  final double rssPeakMb;
  final double accuracy;
  final Map<String, double> recallPerClass;
  final List<int> predictions;
  final List<List<double>> probs;

  /// Data per gambar (sejajar dengan [predictions]).
  final List<String> imageNames;
  final List<int> trueLabels;

  /// Latensi satu kali inferensi per gambar (ms), diukur pada lintasan akurasi.
  final List<double> imageMs;
  final List<String> labelNames;

  /// Kalibrasi dari labels.json: p_kal = softmax(log(p)/T); tolak bila max < ambang.
  final double? temperature;
  final double? threshold;

  /// Diisi setelah semua varian selesai (acuan = fp32).
  double? agreementVsFp32;
  double? maxProbDiffVsFp32;

  int sampleCount = 0;

  int get correctCount {
    var n = 0;
    for (var i = 0; i < predictions.length; i++) {
      if (predictions[i] == trueLabels[i]) n++;
    }
    return n;
  }

  double get meanMs => latenciesMs.reduce((a, b) => a + b) / latenciesMs.length;
  double get medianMs => percentile(latenciesMs, 50);
  double get p95Ms => percentile(latenciesMs, 95);
  double get minMs => latenciesMs.reduce(math.min);
  double get maxMs => latenciesMs.reduce(math.max);

  /// Confidence setelah temperature scaling (bila ada kalibrasi).
  List<double> calibrated(List<double> p) {
    final t = temperature;
    if (t == null) return p;
    final l = [for (final x in p) math.log(math.max(x, 1e-12)) / t];
    final m = l.reduce(math.max);
    final e = [for (final x in l) math.exp(x - m)];
    final sum = e.reduce((a, b) => a + b);
    return [for (final x in e) x / sum];
  }

  double calibratedConfidence(int i) => calibrated(probs[i]).reduce(math.max);

  /// null bila tidak ada ambang; true bila lolos ambang confidence.
  bool? accepted(int i) =>
      threshold == null ? null : calibratedConfidence(i) >= threshold!;

  /// Selang kepercayaan 95% Wilson untuk akurasi.
  (double, double) get accuracyCi95 {
    const z = 1.96;
    final n = sampleCount.toDouble();
    final p = accuracy;
    final d = 1 + z * z / n;
    final c = p + z * z / (2 * n);
    final h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n));
    return ((c - h) / d, (c + h) / d);
  }

  /// Satu baris per gambar untuk varian ini.
  List<Map<String, dynamic>> perImageRows() {
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < predictions.length; i++) {
      final p = probs[i];
      rows.add({
        'image': imageNames[i],
        'precision': variant.label,
        'true_index': trueLabels[i],
        'true_label': labelNames[trueLabels[i]],
        'pred_index': predictions[i],
        'pred_label': labelNames[predictions[i]],
        'correct': predictions[i] == trueLabels[i],
        'confidence': roundTo(p[predictions[i]], 5),
        'calibrated_confidence': roundTo(calibratedConfidence(i), 5),
        'accepted': accepted(i),
        for (var k = 0; k < labelNames.length; k++)
          'prob_${labelNames[k]}': roundTo(p[k], 5),
        'latency_ms': roundTo(imageMs[i], 2),
      });
    }
    return rows;
  }

  Map<String, dynamic> toJson() => {
        'precision': variant.label,
        'size_mb': roundTo(fileSizeMb, 3),
        'load_ms': roundTo(loadMs, 1),
        'latency_ms_mean': roundTo(meanMs, 2),
        'latency_ms_median': roundTo(medianMs, 2),
        'latency_ms_p95': roundTo(p95Ms, 2),
        'latency_ms_min': roundTo(minMs, 2),
        'latency_ms_max': roundTo(maxMs, 2),
        'rss_before_mb': roundTo(rssBeforeMb, 1),
        'rss_after_load_mb': roundTo(rssAfterLoadMb, 1),
        'rss_peak_mb': roundTo(rssPeakMb, 1),
        'accuracy': roundTo(accuracy, 4),
        'accuracy_ci95_low': roundTo(accuracyCi95.$1, 4),
        'accuracy_ci95_high': roundTo(accuracyCi95.$2, 4),
        'recall_per_class':
            recallPerClass.map((k, v) => MapEntry(k, roundTo(v, 4))),
        'eval_samples': sampleCount,
        'argmax_agreement_vs_fp32':
            agreementVsFp32 == null ? null : roundTo(agreementVsFp32!, 4),
        'max_prob_diff_vs_fp32':
            maxProbDiffVsFp32 == null ? null : roundTo(maxProbDiffVsFp32!, 4),
      };
}
