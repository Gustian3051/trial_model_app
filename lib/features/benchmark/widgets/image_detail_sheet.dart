import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/math_utils.dart';
import '../../../data/models/bench_report.dart';
import '../../../data/models/labels_meta.dart';

/// Detail satu gambar: foto besar + prediksi dan probabilitas tiap varian.
Future<void> showImageDetail(
    BuildContext context, BenchReport report, int index) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => _Detail(report: report, index: index, scroll: scroll),
    ),
  );
}

class _Detail extends StatelessWidget {
  const _Detail({required this.report, required this.index, required this.scroll});
  final BenchReport report;
  final int index;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final ref = report.reference;
    final names = ref.labelNames;
    final trueLabel = LabelsMeta.display(names[ref.trueLabels[index]]);
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 220,
            child: Image.asset(
              'assets/test_images/${ref.imageNames[index]}',
              fit: BoxFit.cover,
              width: double.infinity,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(ref.imageNames[index], style: t.textTheme.titleMedium),
        Text('Label asli: $trueLabel', style: t.textTheme.bodyMedium),
        const SizedBox(height: 12),
        for (final v in report.results) ...[
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(
                      v.predictions[index] == v.trueLabels[index]
                          ? Icons.check_circle
                          : Icons.cancel,
                      color: v.predictions[index] == v.trueLabels[index]
                          ? AppTheme.ok
                          : AppTheme.bad,
                    ),
                    const SizedBox(width: 8),
                    Text(v.variant.label.toUpperCase(),
                        style: t.textTheme.titleSmall),
                    const Spacer(),
                    Text('${v.imageMs[index].toStringAsFixed(1)} ms',
                        style: t.textTheme.bodySmall),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    'Prediksi: ${LabelsMeta.display(names[v.predictions[index]])} '
                    '(${percentText(v.probs[index][v.predictions[index]])})',
                  ),
                  Text(
                    'Confidence terkalibrasi ${percentText(v.calibratedConfidence(index))}'
                    '${v.accepted(index) == null ? '' : v.accepted(index)! ? ' · diterima' : ' · ditolak ambang'}',
                    style: t.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  for (var k = 0; k < names.length; k++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(children: [
                        SizedBox(
                          width: 120,
                          child: Text(LabelsMeta.display(names[k]),
                              style: t.textTheme.bodySmall,
                              overflow: TextOverflow.ellipsis),
                        ),
                        Expanded(
                            child: LinearProgressIndicator(
                                value: v.probs[index][k].clamp(0.0, 1.0))),
                        SizedBox(
                          width: 48,
                          child: Text(percentText(v.probs[index][k], digits: 0),
                              textAlign: TextAlign.end,
                              style: t.textTheme.bodySmall),
                        ),
                      ]),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
