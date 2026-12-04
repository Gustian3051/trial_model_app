import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/utils/math_utils.dart';
import '../data/models/bench_config.dart';
import '../data/models/bench_report.dart';
import '../data/models/labels_meta.dart';
import '../data/models/test_image.dart';
import '../data/models/variant.dart';
import '../data/models/variant_result.dart';
import '../data/services/ort_inference.dart';
import '../data/services/test_image_loader.dart';

/// Pesan progres + fraksi 0..1 (null = tidak diketahui).
typedef ProgressCallback = void Function(String message, double? fraction);

/// Logika benchmark murni (tanpa UI): memuat gambar, menjalankan tiap varian,
/// lalu menyusun [BenchReport]. Dua mode:
///  * [run]         : semua varian dalam satu proses (tampilan interaktif);
///  * [runIsolated] : satu varian per proses, agar RSS tidak tercampur.
class BenchmarkRunner {
  BenchmarkRunner({this.onProgress});
  final ProgressCallback? onProgress;

  void _log(String m, [double? f]) => onProgress?.call(m, f);

  final _loader = TestImageLoader();

  Map<String, dynamic> _deviceInfo() => {
        'os': Platform.operatingSystem,
        'os_version': Platform.operatingSystemVersion,
        'cpu_cores': Platform.numberOfProcessors,
      };

  Future<VariantResult> _runVariant(
    Variant v,
    List<TestImage> images,
    List<Float32List> timing,
    LabelsMeta meta,
    BenchConfig cfg,
    void Function(String msg, double sub) step,
  ) async {
    final rssBefore = bytesToMb(ProcessInfo.currentRss);

    step('[${v.label}] memuat model…', 0.0);
    final sw = Stopwatch()..start();
    final session = await OrtInference.createSession(v, cfg);
    sw.stop();
    final loadMs = sw.elapsedMicroseconds / 1000;
    final rssAfterLoad = bytesToMb(ProcessInfo.currentRss);

    // Akurasi/prediksi: satu lintasan atas semua gambar uji.
    final preds = <int>[];
    final probs = <List<double>>[];
    final imageMs = <double>[];
    var correct = 0;
    final perClassTotal = List<int>.filled(meta.codes.length, 0);
    final perClassHit = List<int>.filled(meta.codes.length, 0);
    for (var n = 0; n < images.length; n++) {
      final im = images[n];
      if (n % 20 == 0) {
        step('[${v.label}] menguji gambar $n/${images.length}…',
            0.05 + 0.65 * n / images.length);
      }
      final t = im.toTensor();
      final s = Stopwatch()..start();
      final (p, pr) = await OrtInference.infer(session, t);
      s.stop();
      imageMs.add(s.elapsedMicroseconds / 1000);
      preds.add(p);
      probs.add(pr);
      perClassTotal[im.label]++;
      if (p == im.label) {
        correct++;
        perClassHit[im.label]++;
      }
    }

    step('[${v.label}] warm-up ${cfg.warmup}×…', 0.70);
    for (var i = 0; i < cfg.warmup; i++) {
      await OrtInference.infer(session, timing[i % timing.length]);
    }

    final lat = <double>[];
    for (var i = 0; i < cfg.iterations; i++) {
      if (i % 10 == 0) {
        step('[${v.label}] mengukur latensi ${i + 1}/${cfg.iterations}…',
            0.75 + 0.25 * i / cfg.iterations);
      }
      final s = Stopwatch()..start();
      await OrtInference.infer(session, timing[i % timing.length]);
      s.stop();
      lat.add(s.elapsedMicroseconds / 1000);
    }

    final rssPeak = bytesToMb(ProcessInfo.maxRss);
    final size = bytesToMb((await rootBundle.load(v.asset)).lengthInBytes);
    await session.close();

    return VariantResult(
      variant: v,
      fileSizeMb: size,
      loadMs: loadMs,
      latenciesMs: lat,
      rssBeforeMb: rssBefore,
      rssAfterLoadMb: rssAfterLoad,
      rssPeakMb: rssPeak,
      accuracy: correct / images.length,
      recallPerClass: {
        for (var k = 0; k < meta.codes.length; k++)
          meta.labels[k]:
              perClassTotal[k] == 0 ? 0.0 : perClassHit[k] / perClassTotal[k],
      },
      predictions: preds,
      probs: probs,
      imageNames: [for (final im in images) im.name],
      trueLabels: [for (final im in images) im.label],
      imageMs: imageMs,
      labelNames: meta.labels,
      temperature: meta.temperature,
      threshold: meta.threshold,
    )..sampleCount = images.length;
  }

  Future<BenchReport> run(BenchConfig cfg) async {
    _log('Memuat dan memproses gambar uji…', 0.02);
    final loaded = await _loader.load(
      onProgress: (done, total) =>
          _log('Praproses gambar $done/$total…', 0.02 + 0.13 * done / total),
    );
    final images = loaded.images;
    if (images.isEmpty) {
      throw StateError('Tidak ada gambar uji di assets/test_images/');
    }

    // Himpunan kecil (maks 40, tersebar merata) yang sudah Float32, dipakai
    // untuk warm-up dan pengukuran latensi agar konversi tidak ikut terukur.
    final step = math.max(1, images.length ~/ 40);
    final timing = <Float32List>[
      for (var i = 0; i < images.length && i ~/ step < 40; i += step)
        images[i].toTensor(),
    ];

    final results = <VariantResult>[];
    const variants = Variant.values;
    const start = 0.15;
    const span = (1 - start) / 4;
    for (var i = 0; i < variants.length; i++) {
      final base = start + span * i;
      results.add(await _runVariant(
        variants[i],
        images,
        timing,
        loaded.meta,
        cfg,
        (msg, sub) => _log('${i + 1}/${variants.length}  $msg', base + span * sub),
      ));
    }

    // Kecocokan terhadap fp32.
    final ref = results.first;
    for (final r in results) {
      var agree = 0;
      var maxDiff = 0.0;
      for (var i = 0; i < images.length; i++) {
        if (r.predictions[i] == ref.predictions[i]) agree++;
        for (var k = 0; k < r.probs[i].length; k++) {
          maxDiff = math.max(maxDiff, (r.probs[i][k] - ref.probs[i][k]).abs());
        }
      }
      r.agreementVsFp32 = agree / images.length;
      r.maxProbDiffVsFp32 = maxDiff;
    }

    _log('Selesai.', 1.0);
    return BenchReport(
      config: cfg,
      imageCount: images.length,
      preprocessMsPerImage: loaded.preprocessMsPerImage,
      results: results,
      device: _deviceInfo(),
    );
  }

  /// Mode "satu varian per proses": dijalankan di proses yang baru dimulai dan
  /// hanya memuat SATU model, sehingga memori tidak tercampur antar varian.
  ///
  /// Urutan dibuat agar RSS bersih: (1) hanya 40 gambar pewaktu yang dimuat,
  /// (2) model dimuat, (3) warm-up + pengukuran latensi dan RSS puncak dicatat,
  /// (4) BARU SETELAH ITU akurasi pada seluruh test set (tidak memengaruhi RSS
  /// yang sudah dicatat). Kecocokan vs fp32 dihitung di luar app dari
  /// `predictions`/`probs`.
  Future<Map<String, dynamic>> runIsolated(Variant v, BenchConfig cfg) async {
    final rssStart = bytesToMb(ProcessInfo.currentRss);

    _log('[${v.label}] memuat 40 gambar pewaktu…');
    final timingLoad = await _loader.load(stride: 16, limit: 40);
    final timing = [for (final im in timingLoad.images) im.toTensor()];
    final rssAfterImages = bytesToMb(ProcessInfo.currentRss);

    _log('[${v.label}] memuat model…');
    final sw = Stopwatch()..start();
    final session = await OrtInference.createSession(v, cfg);
    sw.stop();
    final loadMs = sw.elapsedMicroseconds / 1000;
    final rssAfterLoad = bytesToMb(ProcessInfo.currentRss);

    _log('[${v.label}] warm-up ${cfg.warmup}×…');
    for (var i = 0; i < cfg.warmup; i++) {
      await OrtInference.infer(session, timing[i % timing.length]);
    }
    final rssAfterWarmup = bytesToMb(ProcessInfo.currentRss);

    _log('[${v.label}] mengukur ${cfg.iterations}×…');
    final lat = <double>[];
    var rssMaxSampled = rssAfterWarmup;
    for (var i = 0; i < cfg.iterations; i++) {
      final s = Stopwatch()..start();
      await OrtInference.infer(session, timing[i % timing.length]);
      s.stop();
      lat.add(s.elapsedMicroseconds / 1000);
      if (i % 10 == 0) {
        rssMaxSampled =
            math.max(rssMaxSampled, bytesToMb(ProcessInfo.currentRss));
      }
    }
    final rssAfterTiming = bytesToMb(ProcessInfo.currentRss);
    final rssPeakInference = bytesToMb(ProcessInfo.maxRss);

    // Akurasi (di luar jendela pengukuran memori).
    _log('[${v.label}] akurasi pada seluruh test set…');
    final full = await _loader.load();
    final all = full.images;
    final meta = full.meta;
    final preds = <int>[];
    final probs = <List<double>>[];
    final imageMs = <double>[];
    var correct = 0;
    final tot = List<int>.filled(meta.codes.length, 0);
    final hit = List<int>.filled(meta.codes.length, 0);
    for (final im in all) {
      final t = im.toTensor();
      final s = Stopwatch()..start();
      final (p, pr) = await OrtInference.infer(session, t);
      s.stop();
      imageMs.add(s.elapsedMicroseconds / 1000);
      preds.add(p);
      probs.add(pr.map((x) => roundTo(x, 5)).toList());
      tot[im.label]++;
      if (p == im.label) {
        correct++;
        hit[im.label]++;
      }
    }
    await session.close();

    final result = VariantResult(
      variant: v,
      fileSizeMb: bytesToMb((await rootBundle.load(v.asset)).lengthInBytes),
      loadMs: loadMs,
      latenciesMs: lat,
      rssBeforeMb: rssStart,
      rssAfterLoadMb: rssAfterLoad,
      rssPeakMb: rssPeakInference,
      accuracy: correct / all.length,
      recallPerClass: {
        for (var k = 0; k < meta.codes.length; k++)
          meta.labels[k]: tot[k] == 0 ? 0.0 : hit[k] / tot[k],
      },
      predictions: preds,
      probs: probs,
      imageNames: [for (final im in all) im.name],
      trueLabels: [for (final im in all) im.label],
      imageMs: imageMs,
      labelNames: meta.labels,
      temperature: meta.temperature,
      threshold: meta.threshold,
    )..sampleCount = all.length;

    return {
      'mode': 'isolated_process',
      'timestamp': DateTime.now().toIso8601String(),
      'device': _deviceInfo(),
      'config': {
        'warmup': cfg.warmup,
        'iterations': cfg.iterations,
        'intra_op_threads': cfg.threads,
      },
      'memory_mb': {
        'rss_process_start': roundTo(rssStart, 1),
        'rss_after_timing_images': roundTo(rssAfterImages, 1),
        'rss_after_model_load': roundTo(rssAfterLoad, 1),
        'rss_after_warmup': roundTo(rssAfterWarmup, 1),
        'rss_max_sampled_during_timing': roundTo(rssMaxSampled, 1),
        'rss_after_timing': roundTo(rssAfterTiming, 1),
        'rss_peak_before_accuracy_pass': roundTo(rssPeakInference, 1),
        'model_load_delta': roundTo(rssAfterLoad - rssAfterImages, 1),
        'inference_delta': roundTo(rssAfterTiming - rssAfterLoad, 1),
      },
      ...result.toJson(),
      'predictions': preds,
      'probs': probs,
      // Laporan per gambar varian ini (tanpa agrees_with_fp32; dihitung di luar app).
      'per_image': result.perImageRows(),
    };
  }
}
