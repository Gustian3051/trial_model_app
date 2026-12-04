import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/benchmark_runner.dart';
import '../models/bench_config.dart';
import '../models/variant.dart';

/// Mode terisolasi: bila ada `bench_config.json` di folder dokumen app, jalankan
/// SATU varian lalu tulis hasilnya ke file `out` dan berhenti. File konfigurasi
/// dihapus lebih dulu agar proses berikutnya tidak mengulang.
/// Dipakai oleh scripts/run_isolated.py (yang memulai proses baru tiap varian).
class IsolatedLauncher {
  /// Mengembalikan true bila mode terisolasi dijalankan (berhasil atau gagal).
  /// [onStatus] menerima teks status untuk ditampilkan di UI.
  static Future<bool> tryRun(void Function(String) onStatus) async {
    final File cfgFile;
    try {
      final dir = await getApplicationDocumentsDirectory();
      cfgFile = File('${dir.path}/bench_config.json');
      if (!await cfgFile.exists()) return false;
    } catch (_) {
      return false; // mis. plugin tidak tersedia (lingkungan tes)
    }
    final dir = cfgFile.parent;
    final raw = await cfgFile.readAsString();
    await cfgFile.delete();

    // Berkas hasil dicari lebih dulu agar kegagalan parse/varian tetap
    // dilaporkan ke run_isolated.py (bukan menunggu timeout).
    File? out;
    try {
      final cfg = jsonDecode(raw) as Map<String, dynamic>;
      out = File('${dir.path}/${cfg['out']}');
      final variant = Variant.values.byName(cfg['variant'] as String);
      onStatus('Mode terisolasi: ${variant.label}…');
      final result = await BenchmarkRunner(onProgress: (m, _) {
        debugPrint('BENCH $m');
        onStatus(m);
      }).runIsolated(
        variant,
        BenchConfig(
          threads: (cfg['threads'] as num?)?.toInt() ?? 2,
          iterations: (cfg['iterations'] as num?)?.toInt() ?? 100,
          warmup: (cfg['warmup'] as num?)?.toInt() ?? 10,
        ),
      );
      await out.writeAsString(jsonEncode(result));
      onStatus('Selesai (terisolasi): ${out.path}');
    } catch (e, st) {
      debugPrint('BENCH_ERROR $e\n$st');
      await out?.writeAsString(jsonEncode({'error': '$e'}));
      onStatus('Gagal: $e');
    }
    return true;
  }
}
