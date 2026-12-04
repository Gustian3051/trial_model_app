import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../models/bench_config.dart';
import '../models/variant.dart';

/// Pembungkus ONNX Runtime: buat sesi dan jalankan satu inferensi.
class OrtInference {
  static Future<OrtSession> createSession(Variant v, BenchConfig cfg) {
    return OnnxRuntime().createSessionFromAsset(
      v.asset,
      options: OrtSessionOptions(
        intraOpNumThreads: cfg.threads,
        interOpNumThreads: 1,
        providers: [OrtProvider.CPU],
      ),
    );
  }

  /// Mengembalikan (indeks kelas terbaik, probabilitas). Tensor selalu dibuang,
  /// juga saat inferensi gagal.
  static Future<(int, List<double>)> infer(
    OrtSession session,
    Float32List tensor,
  ) async {
    final input = await OrtValue.fromList(tensor, [1, 3, 224, 224]);
    final List<double> probs;
    try {
      final outputs = await session.run({session.inputNames.first: input});
      try {
        final out = outputs[session.outputNames.first]!;
        probs = (await out.asFlattenedList())
            .map((e) => (e as num).toDouble())
            .toList();
      } finally {
        for (final t in outputs.values) {
          await t.dispose();
        }
      }
    } finally {
      await input.dispose();
    }
    var best = 0;
    for (var i = 1; i < probs.length; i++) {
      if (probs[i] > probs[best]) best = i;
    }
    return (best, probs);
  }
}
