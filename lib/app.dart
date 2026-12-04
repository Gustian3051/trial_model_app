import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/benchmark/benchmark_page.dart';

class BenchmarkApp extends StatelessWidget {
  const BenchmarkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Benchmark Presisi Model',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const BenchmarkPage(),
    );
  }
}
