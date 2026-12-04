import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_example_model/app.dart';

void main() {
  testWidgets('halaman benchmark tampil dengan tombol jalankan',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BenchmarkApp());
    await tester.scrollUntilVisible(find.text('Jalankan benchmark'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Jalankan benchmark'), findsOneWidget);
  });

  testWidgets('tab hasil menampilkan keadaan kosong sebelum benchmark',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BenchmarkApp());
    await tester.tap(find.text('Ringkasan'));
    await tester.pump();
    expect(find.textContaining('Belum ada hasil'), findsOneWidget);
    await tester.tap(find.text('Per Gambar'));
    await tester.pump();
    expect(find.textContaining('Belum ada hasil per gambar'), findsOneWidget);
  });
}
