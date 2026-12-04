import 'package:material_ui/material_ui.dart';

import 'benchmark_controller.dart';
import 'tabs/images_tab.dart';
import 'tabs/run_tab.dart';
import 'tabs/summary_tab.dart';

/// Halaman utama: tiga tab (Jalankan, Ringkasan, Per Gambar).
class BenchmarkPage extends StatefulWidget {
  const BenchmarkPage({super.key});

  @override
  State<BenchmarkPage> createState() => _BenchmarkPageState();
}

class _BenchmarkPageState extends State<BenchmarkPage> {
  final _controller = BenchmarkController();
  int _tab = 0;
  BenchStatus _last = BenchStatus.idle;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChange);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _controller.bootstrap());
  }

  /// Pindah otomatis ke Ringkasan begitu benchmark interaktif selesai.
  void _onChange() {
    final c = _controller;
    if (_last == BenchStatus.running &&
        c.status == BenchStatus.done &&
        c.report != null &&
        mounted) {
      setState(() => _tab = 1);
    }
    _last = c.status;
  }

  @override
  void dispose() {
    _controller.removeListener(_onChange);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Benchmark Model', 'Ringkasan Hasil', 'Hasil per Gambar'];
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final hasReport = _controller.report != null;
        return Scaffold(
          appBar: AppBar(title: Text(titles[_tab])),
          body: IndexedStack(
            index: _tab,
            children: [
              RunTab(
                controller: _controller,
                onShowResults: () => setState(() => _tab = 1),
              ),
              SummaryTab(controller: _controller),
              ImagesTab(controller: _controller),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(
                  icon: Icon(Icons.play_circle_outline),
                  selectedIcon: Icon(Icons.play_circle),
                  label: 'Jalankan'),
              NavigationDestination(
                  icon: Badge(
                      isLabelVisible: hasReport,
                      smallSize: 8,
                      child: const Icon(Icons.insights_outlined)),
                  selectedIcon: const Icon(Icons.insights),
                  label: 'Ringkasan'),
              const NavigationDestination(
                  icon: Icon(Icons.photo_library_outlined),
                  selectedIcon: Icon(Icons.photo_library),
                  label: 'Per Gambar'),
            ],
          ),
        );
      },
    );
  }
}
