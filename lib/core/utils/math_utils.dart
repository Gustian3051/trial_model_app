import 'dart:math' as math;

/// Pembulatan ke [digits] desimal (untuk keluaran JSON/CSV yang rapi).
double roundTo(double v, int digits) {
  final f = math.pow(10, digits);
  return (v * f).round() / f;
}

/// Persentil dengan interpolasi linear.
double percentile(List<double> values, double p) {
  final s = [...values]..sort();
  final rank = (p / 100) * (s.length - 1);
  final lo = rank.floor();
  final hi = rank.ceil();
  return s[lo] + (s[hi] - s[lo]) * (rank - lo);
}

double bytesToMb(int bytes) => bytes / 1048576;

String percentText(double fraction, {int digits = 1}) =>
    '${(fraction * 100).toStringAsFixed(digits)}%';
