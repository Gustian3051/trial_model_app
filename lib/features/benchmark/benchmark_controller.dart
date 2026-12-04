import 'package:flutter/foundation.dart';

import '../../data/models/bench_config.dart';
import '../../data/models/bench_report.dart';
import '../../data/services/isolated_launcher.dart';
import '../../data/services/report_exporter.dart';
import '../../domain/benchmark_runner.dart';

/// Jalankan benchmark otomatis saat start: flutter run --dart-define=AUTORUN=true
const bool _autoRun = bool.fromEnvironment('AUTORUN');

enum BenchStatus { idle, running, done, error }

/// State + aksi layar benchmark (tanpa widget). UI hanya mendengarkan ini.
class BenchmarkController extends ChangeNotifier {
  int threads = 2;
  int iterations = 100;

  BenchStatus status = BenchStatus.idle;
  String message = '';
  double? progress;
  BenchReport? report;
  ExportedFiles? files;
  String? error;
  bool isolatedMode = false;

  bool get running => status == BenchStatus.running;

  void setThreads(int v) {
    if (running) return;
    threads = v;
    notifyListeners();
  }

  void setIterations(int v) {
    if (running) return;
    iterations = v;
    notifyListeners();
  }

  /// Dipanggil sekali setelah frame pertama: mode terisolasi (dari
  /// scripts/run_isolated.py) atau AUTORUN.
  Future<void> bootstrap() async {
    final handled = await IsolatedLauncher.tryRun((m) {
      isolatedMode = true;
      status = BenchStatus.running;
      message = m;
      if (m.startsWith('Selesai')) status = BenchStatus.done;
      if (m.startsWith('Gagal')) {
        status = BenchStatus.error;
        error = m;
      }
      notifyListeners();
    });
    if (handled) return;
    if (_autoRun) await run();
  }

  Future<void> run() async {
    if (running) return;
    status = BenchStatus.running;
    message = 'Menyiapkan…';
    progress = 0;
    error = null;
    report = null;
    files = null;
    notifyListeners();
    try {
      final runner = BenchmarkRunner(onProgress: (m, f) {
        debugPrint('BENCH $m');
        message = m;
        progress = f;
        notifyListeners();
      });
      final result = await runner
          .run(BenchConfig(threads: threads, iterations: iterations));
      files = await ReportExporter.export(result);
      debugPrint('BENCH_DONE ${files!.json}');
      report = result;
      status = BenchStatus.done;
      message = 'Selesai.';
    } catch (e, st) {
      debugPrint('BENCH_ERROR $e\n$st');
      error = '$e';
      status = BenchStatus.error;
      message = 'Gagal.';
    }
    notifyListeners();
  }
}
