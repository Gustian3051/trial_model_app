import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../benchmark_controller.dart';
import '../widgets/section_card.dart';

/// Tab 1: pengaturan + tombol jalan + progres.
class RunTab extends StatelessWidget {
  const RunTab({super.key, required this.controller, required this.onShowResults});
  final BenchmarkController controller;
  final VoidCallback onShowResults;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          icon: Icons.info_outline,
          title: 'Apa yang diuji?',
          child: Text(
            'Aplikasi menjalankan 4 varian model klasifikasi hama padi '
            '(fp32, fp16, int8, int16) pada seluruh gambar uji, lalu '
            'membandingkan akurasi, kecepatan, ukuran, dan memori. '
            'Hasil per gambar juga disimpan sebagai berkas CSV.',
            style: t.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          icon: Icons.tune,
          title: 'Pengaturan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Thread CPU', style: t.textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1')),
                  ButtonSegment(value: 2, label: Text('2')),
                  ButtonSegment(value: 4, label: Text('4')),
                ],
                selected: {c.threads},
                onSelectionChanged:
                    c.running ? null : (s) => c.setThreads(s.first),
              ),
              const SizedBox(height: 16),
              Text('Jumlah pengukuran latensi', style: t.textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 30, label: Text('30')),
                  ButtonSegment(value: 100, label: Text('100')),
                  ButtonSegment(value: 300, label: Text('300')),
                ],
                selected: {c.iterations},
                onSelectionChanged:
                    c.running ? null : (s) => c.setIterations(s.first),
              ),
              const SizedBox(height: 4),
              Text(
                'Lebih banyak = hasil lebih stabil, tetapi lebih lama.',
                style: t.textTheme.bodySmall
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: c.running ? null : c.run,
            icon: c.running
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.play_arrow),
            label: Text(c.running ? 'Berjalan…' : 'Jalankan benchmark'),
          ),
        ),
        const SizedBox(height: 16),
        _StatusCard(controller: c, onShowResults: onShowResults),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.controller, required this.onShowResults});
  final BenchmarkController controller;
  final VoidCallback onShowResults;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = Theme.of(context);
    switch (c.status) {
      case BenchStatus.idle:
        return Text('Siap. Tekan "Jalankan benchmark" untuk mulai.',
            textAlign: TextAlign.center,
            style: t.textTheme.bodyMedium
                ?.copyWith(color: t.colorScheme.onSurfaceVariant));
      case BenchStatus.running:
        return SectionCard(
          icon: Icons.hourglass_top,
          title: c.isolatedMode ? 'Mode terisolasi berjalan' : 'Sedang berjalan',
          subtitle: 'Jangan tutup aplikasi sampai selesai.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(value: c.progress),
              const SizedBox(height: 8),
              Text(c.message, style: t.textTheme.bodyMedium),
              if (c.progress != null)
                Text('${(c.progress! * 100).toStringAsFixed(0)}%',
                    style: t.textTheme.bodySmall),
            ],
          ),
        );
      case BenchStatus.done:
        return SectionCard(
          icon: Icons.check_circle,
          title: 'Selesai',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.isolatedMode ? c.message : 'Hasil sudah disimpan.',
                  style: t.textTheme.bodyMedium),
              if (c.report != null) ...[
                const SizedBox(height: 12),
                FilledButton.tonal(
                    onPressed: onShowResults,
                    child: const Text('Lihat hasil')),
              ],
            ],
          ),
        );
      case BenchStatus.error:
        return SectionCard(
          icon: Icons.error_outline,
          title: 'Terjadi kesalahan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(c.error ?? 'Tidak diketahui',
                  style: t.textTheme.bodyMedium
                      ?.copyWith(color: AppTheme.bad)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: c.run, child: const Text('Coba lagi')),
            ],
          ),
        );
    }
  }
}
