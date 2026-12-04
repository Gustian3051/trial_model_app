import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/math_utils.dart';
import '../../../data/models/bench_report.dart';
import '../../../data/models/labels_meta.dart';
import '../../../data/models/variant_result.dart';
import '../benchmark_controller.dart';
import '../widgets/section_card.dart';

/// Tab 2: ringkasan per varian dalam kartu (bukan tabel lebar).
class SummaryTab extends StatelessWidget {
  const SummaryTab({super.key, required this.controller});
  final BenchmarkController controller;

  @override
  Widget build(BuildContext context) {
    final r = controller.report;
    if (r == null) {
      return const EmptyState(
          icon: Icons.insights,
          text: 'Belum ada hasil.\nJalankan benchmark di tab "Jalankan".');
    }
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Hasil pada ${r.imageCount} gambar uji',
            style: t.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          '${r.config.threads} thread · ${r.config.iterations}× ukur · '
          'praproses ${r.preprocessMsPerImage.toStringAsFixed(1)} ms/gambar '
          '(tidak termasuk di latensi)',
          style: t.textTheme.bodySmall
              ?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        _Highlights(report: r),
        const SizedBox(height: 12),
        for (final v in r.results) ...[
          _VariantCard(result: v, isReference: v == r.reference),
          const SizedBox(height: 12),
        ],
        if (controller.files != null) _FilesCard(controller: controller),
      ],
    );
  }
}

class _Highlights extends StatelessWidget {
  const _Highlights({required this.report});
  final BenchReport report;

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String label, String who) => Chip(
          avatar: Icon(icon, size: 18),
          label: Text('$label: $who'),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        chip(Icons.verified, 'Paling akurat',
            report.mostAccurate.variant.label),
        chip(Icons.bolt, 'Tercepat', report.fastest.variant.label),
        chip(Icons.compress, 'Terkecil', report.smallest.variant.label),
      ],
    );
  }
}

class _VariantCard extends StatelessWidget {
  const _VariantCard({required this.result, required this.isReference});
  final VariantResult result;
  final bool isReference;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final v = result;
    final (lo, hi) = v.accuracyCi95;
    final agree = v.agreementVsFp32;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text(v.variant.label.toUpperCase(),
                  style: t.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(v.variant.description,
                      style: t.textTheme.bodySmall?.copyWith(
                          color: t.colorScheme.onSurfaceVariant))),
              if (isReference) const Chip(label: Text('Acuan')),
            ]),
            const SizedBox(height: 12),
            Text('Akurasi ${percentText(v.accuracy)}',
                style: t.textTheme.headlineSmall),
            Text(
              '${v.correctCount} dari ${v.sampleCount} benar · '
              'CI 95%: ${percentText(lo)}–${percentText(hi)}',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: v.accuracy, minHeight: 8),
            const SizedBox(height: 16),
            Wrap(
              runSpacing: 12,
              children: [
                MetricTile(
                    label: 'Ukuran', value: '${v.fileSizeMb.toStringAsFixed(2)} MB'),
                MetricTile(
                    label: 'Muat model',
                    value: '${v.loadMs.toStringAsFixed(0)} ms'),
                MetricTile(
                    label: 'Latensi median',
                    value: '${v.medianMs.toStringAsFixed(1)} ms'),
                MetricTile(
                    label: 'Latensi p95',
                    value: '${v.p95Ms.toStringAsFixed(1)} ms'),
                MetricTile(
                    label: 'RSS puncak',
                    value: '${v.rssPeakMb.toStringAsFixed(0)} MB'),
                MetricTile(
                    label: 'Cocok vs fp32',
                    value: agree == null ? '-' : percentText(agree)),
              ],
            ),
            if (!isReference && agree != null && agree < 0.95) ...[
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.warning_amber,
                    size: 18, color: AppTheme.warn),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(
                        'Prediksi banyak berbeda dari fp32 (selisih probabilitas maks ${v.maxProbDiffVsFp32?.toStringAsFixed(2)}).',
                        style: t.textTheme.bodySmall)),
              ]),
            ],
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Recall per kelas'),
              children: [
                for (final e in v.recallPerClass.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(child: Text(LabelsMeta.display(e.key))),
                          Text(percentText(e.value)),
                        ]),
                        LinearProgressIndicator(value: e.value),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilesCard extends StatelessWidget {
  const _FilesCard({required this.controller});
  final BenchmarkController controller;

  @override
  Widget build(BuildContext context) {
    final f = controller.files!;
    Widget row(String label, String path) => ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(label),
          subtitle: Text(path),
          trailing: IconButton(
            icon: const Icon(Icons.copy),
            tooltip: 'Salin path',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: path));
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Path disalin')));
            },
          ),
        );
    return SectionCard(
      icon: Icons.folder_open,
      title: 'Berkas hasil',
      subtitle: 'Tersimpan di folder dokumen aplikasi.',
      child: Column(children: [
        row('Laporan per gambar (CSV)', f.perImageCsv),
        row('Ringkasan (CSV)', f.summaryCsv),
        row('Lengkap (JSON)', f.json),
      ]),
    );
  }
}
