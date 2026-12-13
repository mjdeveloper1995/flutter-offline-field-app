import 'package:material_ui/material_ui.dart';

const brandSeed = Color(0xFF0F766E);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: brandSeed,
    brightness: brightness,
  );
  final dark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? const Color(0xFF0E1514)
        : const Color(0xFFF4F7F6),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF0E1514) : const Color(0xFFF4F7F6),
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: dark ? const Color(0xFF172120) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: dark ? 0.4 : 0.6),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1D2928) : const Color(0xFFF1F5F4),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      isDense: true,
    ),
    chipTheme: const ChipThemeData(side: BorderSide.none),
  );
}

/// Status colours that read well in light and dark mode.
abstract final class StatusColors {
  static const pending = Color(0xFFF59E0B);
  static const failed = Color(0xFFEF4444);
  static const conflict = Color(0xFFE11D48);
  static const synced = Color(0xFF10B981);
  static const high = Color(0xFFEF4444);
  static const normal = Color(0xFF3B82F6);
  static const low = Color(0xFF94A3B8);
}
