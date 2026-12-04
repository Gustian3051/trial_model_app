import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/math_utils.dart';
import '../../../data/models/bench_report.dart';
import '../../../data/models/labels_meta.dart';
import '../../../data/models/variant_result.dart';
import '../benchmark_controller.dart';
import '../widgets/image_detail_sheet.dart';
import '../widgets/section_card.dart';

enum _Mode {
  all('Semua'),
  wrong('Salah'),
  differs('Beda dari fp32'),
  rejected('Ditolak ambang');

  const _Mode(this.label);
  final String label;
}

/// Tab 3: laporan per gambar dengan filter varian/kelas/status dan pencarian.
class ImagesTab extends StatefulWidget {
  const ImagesTab({super.key, required this.controller});
  final BenchmarkController controller;

  @override
  State<ImagesTab> createState() => _ImagesTabState();
}

class _ImagesTabState extends State<ImagesTab> {
  int _variant = 0;
  _Mode _mode = _Mode.wrong;
  int? _classIndex; // null = semua kelas
  String _query = '';

  bool _matches(BenchReport r, VariantResult v, int i) {
    if (_classIndex != null && v.trueLabels[i] != _classIndex) return false;
    if (_query.isNotEmpty &&
        !v.imageNames[i].toLowerCase().contains(_query.toLowerCase())) {
      return false;
    }
    switch (_mode) {
      case _Mode.all:
        return true;
      case _Mode.wrong:
        return v.predictions[i] != v.trueLabels[i];
      case _Mode.differs:
        return v.predictions[i] != r.reference.predictions[i];
      case _Mode.rejected:
        return v.accepted(i) == false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.controller.report;
    if (r == null) {
      return const EmptyState(
          icon: Icons.photo_library_outlined,
          text: 'Belum ada hasil per gambar.\nJalankan benchmark dulu.');
    }
    final t = Theme.of(context);
    final v = r.results[_variant];
    final names = v.labelNames;
    final shown = [
      for (var i = 0; i < v.imageNames.length; i++)
        if (_matches(r, v, i)) i,
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Cari nama berkas (mis. 02_0012)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (s) => setState(() => _query = s.trim()),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (var k = 0; k < r.results.length; k++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(r.results[k].variant.label),
                        selected: _variant == k,
                        onSelected: (_) => setState(() => _variant = k),
                      ),
                    ),
                ]),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final m in _Mode.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(m.label),
                        selected: _mode == m,
                        onSelected: (_) => setState(() => _mode = m),
                      ),
                    ),
                ]),
              ),
              DropdownButton<int?>(
                isExpanded: true,
                value: _classIndex,
                items: [
                  const DropdownMenuItem(value: null, child: Text('Semua kelas')),
                  for (var k = 0; k < names.length; k++)
                    DropdownMenuItem(
                        value: k,
                        child: Text('Asli: ${LabelsMeta.display(names[k])}')),
                ],
                onChanged: (s) => setState(() => _classIndex = s),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${shown.length} dari ${v.imageNames.length} gambar · '
                  '${v.variant.label}: akurasi ${percentText(v.accuracy)}',
                  style: t.textTheme.bodySmall
                      ?.copyWith(color: t.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? const EmptyState(
                  icon: Icons.search_off,
                  text: 'Tidak ada gambar yang cocok dengan filter.')
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, k) =>
                      _ImageTile(report: r, variant: v, index: shown[k]),
                ),
        ),
      ],
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile(
      {required this.report, required this.variant, required this.index});
  final BenchReport report;
  final VariantResult variant;
  final int index;

  @override
  Widget build(BuildContext context) {
    final v = variant;
    final names = v.labelNames;
    final ok = v.predictions[index] == v.trueLabels[index];
    final differs =
        v.predictions[index] != report.reference.predictions[index];
    return ListTile(
      onTap: () => showImageDetail(context, report, index),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(
          'assets/test_images/${v.imageNames[index]}',
          width: 52,
          height: 52,
          fit: BoxFit.cover,
          cacheWidth: 104,
        ),
      ),
      title: Text(v.imageNames[index]),
      subtitle: Text(
        'Asli: ${LabelsMeta.display(names[v.trueLabels[index]])}\n'
        'Prediksi: ${LabelsMeta.display(names[v.predictions[index]])} '
        '(${percentText(v.probs[index][v.predictions[index]], digits: 0)})'
        '${differs ? ' · beda dari fp32' : ''}',
      ),
      isThreeLine: true,
      trailing: Icon(ok ? Icons.check_circle : Icons.cancel,
          color: ok ? AppTheme.ok : AppTheme.bad),
    );
  }
}
