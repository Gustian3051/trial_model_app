import 'package:material_ui/material_ui.dart';

class AppTheme {
  AppTheme._();

  static const seed = Color(0xFF2E7D32);

  static ThemeData light() => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        visualDensity: VisualDensity.adaptivePlatformDensity,
      );

  /// Warna semantik hasil: benar / salah / peringatan.
  static const ok = Color(0xFF2E7D32);
  static const bad = Color(0xFFC62828);
  static const warn = Color(0xFFEF6C00);
}
