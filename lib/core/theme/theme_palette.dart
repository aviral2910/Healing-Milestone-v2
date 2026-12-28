import 'package:flutter/material.dart';

enum AppThemeType {
  goldenDark,
  lavenderDark,
  slateDark,
  goldenLight,
  lavenderLight,
  slateLight,
  sapphireDark,
  greyscaleDark,
  sapphireLight,
  greyscaleLight,
}

class ThemePalette {
  final AppThemeType type;
  final String name;
  final bool isDark;

  final Color background;
  final Color surface;
  final Color surfaceLight;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentPrimary;
  final Color accentSecondary;

  const ThemePalette({
    required this.type,
    required this.name,
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceLight,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentPrimary,
    required this.accentSecondary,
  });

  static const ThemePalette goldenDark = ThemePalette(
    type: AppThemeType.goldenDark,
    name: 'Golden Dark (Default)',
    isDark: true,
    background: Color(0xFF000000), // True OLED Black
    surface: Color(0xFF0F0F0F), // Deep Charcoal
    surfaceLight: Color(0xFF1E1E1E), // Lighter grey
    textPrimary: Color(0xFFF5F5F7), // Frost White
    textSecondary: Color(0xFFA1A1A6), // Titanium Silver
    accentPrimary: Color(0xFFD4AF37), // Premium Gold
    accentSecondary: Color(0xFF878681), // Natural Titanium
  );

  static const ThemePalette lavenderDark = ThemePalette(
    type: AppThemeType.lavenderDark,
    name: 'Lavender',
    isDark: true,
    background: Color(0xFF08040A), // Very dark lavender
    surface: Color(0xFF13091A), // Dark lavender surface
    surfaceLight: Color(0xFF251233),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFFA1A1A6),
    accentPrimary: Color(0xFF8C7A9E), // Soft muted lavender
    accentSecondary: Color(0xFF5E5E60),
  );

  static const ThemePalette slateDark = ThemePalette(
    type: AppThemeType.slateDark,
    name: 'Slate Dark',
    isDark: true,
    background: Color(0xFF030303), // Almost black with a tiny hint of cool grey
    surface: Color(0xFF111112), // Very dark slate surface
    surfaceLight: Color(0xFF1C1C1E),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFFA1A1A6),
    accentPrimary: Color(0xFF9E9E9E), // Muted neutral silver/slate
    accentSecondary: Color(0xFF5E5E60),
  );

  static const ThemePalette goldenLight = ThemePalette(
    type: AppThemeType.goldenLight,
    name: 'Golden Light',
    isDark: false,
    background: Color(0xFFF2F2F7), // Light clean grey background
    surface: Color(0xFFFFFFFF), // Pure white surface
    surfaceLight: Color(0xFFE5E5EA), // Light grey for elements
    textPrimary: Color(0xFF1C1C1E), // Near black text
    textSecondary: Color(0xFF8E8E93), // Mid grey
    accentPrimary: Color.fromARGB(255, 212, 154, 55), // Premium Gold
    accentSecondary: Color(0xFFA1A1A6),
  );

  static const ThemePalette lavenderLight = ThemePalette(
    type: AppThemeType.lavenderLight,
    name: 'Lavender Light',
    isDark: false,
    background: Color(0xFFF9F7FC), // Very light lavender tint
    surface: Color(0xFFFFFFFF), // Pure white
    surfaceLight: Color(0xFFF0EBF5), // Slightly darker lavender grey
    textPrimary: Color(0xFF1C1C1E),
    textSecondary: Color(0xFF8E8E93),
    accentPrimary: Color(0xFF8C7A9E), // Soft muted lavender
    accentSecondary: Color(0xFFA1A1A6),
  );

  static const ThemePalette slateLight = ThemePalette(
    type: AppThemeType.slateLight,
    name: 'Slate Light',
    isDark: false,
    background: Color(0xFFF5F5F6), // Light cool grey
    surface: Color(0xFFFFFFFF), // Pure white
    surfaceLight: Color(0xFFEBEBEC), // Slightly darker slate grey
    textPrimary: Color(0xFF1C1C1E),
    textSecondary: Color(0xFF8E8E93),
    accentPrimary: Color(0xFF9E9E9E), // Muted neutral silver/slate
    accentSecondary: Color(0xFFA1A1A6),
  );

  static const ThemePalette sapphireDark = ThemePalette(
    type: AppThemeType.sapphireDark,
    name: 'Sapphire Dark',
    isDark: true,
    background: Color(0xFF010205), // Extremely dark blue/black
    surface: Color(0xFF060B14), // Dark sapphire surface
    surfaceLight: Color(0xFF0E1726), // Lighter sapphire surface
    textPrimary: Color(0xFFF5F5F7), // Frost White
    textSecondary: Color(0xFFA1A1A6), // Titanium Silver
    accentPrimary: Color(0xFF0A84FF), // Vibrant Sapphire Blue
    accentSecondary: Color(0xFF878681), // Natural Titanium
  );

  static const ThemePalette sapphireLight = ThemePalette(
    type: AppThemeType.sapphireLight,
    name: 'Sapphire Light',
    isDark: false,
    background: Color(0xFFF2F5F9), // Very light icy blue/grey
    surface: Color(0xFFFFFFFF), // Pure white
    surfaceLight: Color(0xFFE6ECF2), // Slightly darker icy grey
    textPrimary: Color(0xFF1C1C1E),
    textSecondary: Color(0xFF8E8E93),
    accentPrimary: Color(0xFF007AFF), // Vibrant Sapphire Blue
    accentSecondary: Color(0xFFA1A1A6), // Titanium
  );

  static const ThemePalette eyeCareDark = ThemePalette(
    type: AppThemeType.greyscaleDark,
    name: 'Eye Care Dark',
    isDark: true,
    background: Color(0xFF1C1C1C), // Deep, dark gray
    surface: Color(0xFF262626),
    surfaceLight: Color(0xFF333333),
    textPrimary: Color.fromARGB(255, 171, 171, 171), // Soft, mid-tone gray
    textSecondary: Color(0xFF666666), // Darker grey
    accentPrimary: Color(0xFFE0E0E0), // Light grey for CTAs
    accentSecondary: Color(0xFF7A7A7A),
  );

  static const ThemePalette eyeCareLight = ThemePalette(
    type: AppThemeType.greyscaleLight,
    name: 'Eye Care Light',
    isDark: false,
    background: Color(0xFFF5F5F5), // Soft grey background (reduces glare)
    surface: Color(0xFFFFFFFF), // Pure white surface
    surfaceLight: Color(0xFFE0E0E0),
    textPrimary: Color(0xFF212121), // Off-black for high readability
    textSecondary: Color(0xFF616161), // Legible mid-grey
    accentPrimary: Color(0xFF000000), // Pure black for CTAs
    accentSecondary: Color(0xFFA1A1A6),
  );

  /// Metallic 3-stop sheen gradient for primary CTA buttons & FABs.
  /// Matches the signature luxury gold gradient on Golden Dark/Light and
  /// generates a harmonious metallic sheen for every other theme palette.
  LinearGradient get primaryButtonGradient {
    if (type == AppThemeType.goldenDark) {
      return const LinearGradient(
        colors: [
          Color(0xFFD4AF37),
          Color(0xFFF3D878),
          Color(0xFFC89B2B),
        ],
      );
    }
    if (type == AppThemeType.goldenLight) {
      return const LinearGradient(
        colors: [
          Color(0xFFC99028),
          Color(0xFFEBC962),
          Color(0xFFB87E1E),
        ],
      );
    }
    if (type == AppThemeType.greyscaleLight) {
      return const LinearGradient(
        colors: [
          Color(0xFF1C1C1E),
          Color(0xFF3A3A3C),
          Color(0xFF000000),
        ],
      );
    }
    final hsl = HSLColor.fromColor(accentPrimary);
    final highlight = hsl
        .withLightness((hsl.lightness + 0.12).clamp(0.0, 0.92))
        .toColor();
    final deep = hsl
        .withLightness((hsl.lightness - 0.07).clamp(0.08, 1.0))
        .toColor();
    return LinearGradient(
      colors: [accentPrimary, highlight, deep],
    );
  }

  static const List<ThemePalette> allThemes = [
    goldenDark,
    lavenderDark,
    slateDark,
    sapphireDark,
    goldenLight,
    lavenderLight,
    slateLight,
    sapphireLight,
  ];
}
