String _csvCell(Object? v) {
  final t = v == null ? '' : '$v';
  return t.contains(RegExp(r'[",\n]')) ? '"${t.replaceAll('"', '""')}"' : t;
}

/// Ubah daftar baris (map berurutan) menjadi teks CSV dengan header.
String rowsToCsv(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) return '';
  final keys = rows.first.keys.toList();
  final b = StringBuffer()..writeln(keys.join(','));
  for (final row in rows) {
    b.writeln(keys.map((k) => _csvCell(row[k])).join(','));
  }
  return b.toString();
}
