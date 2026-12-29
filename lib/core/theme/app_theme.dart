import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'theme_palette.dart';

class AppTheme {
  // We keep the old static constants pointing to the default Golden Dark for any legacy code,
  // but ideally widgets should start using Theme.of(context).
  static const Color background = Color(0xFF000000);
  static const Color surface = Color(0xFF0F0F0F);
  static const Color surfaceLight = Color(0xFF1E1E1E);
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0xFFA1A1A6);
  static const Color accentPrimary = Color(0xFFD4AF37);
  static const Color accentSecondary = Color(0xFF878681);

  static const LinearGradient goldButtonGradient = LinearGradient(
    colors: [
      Color(0xFFD4AF37),
      Color(0xFFF3D878),
      Color(0xFFC89B2B),
    ],
  );

  /// Returns the signature metallic primary button gradient for the active theme.
  static LinearGradient primaryGradient(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final argb = primary.toARGB32();
    if (argb == ThemePalette.goldenDark.accentPrimary.toARGB32()) {
      return ThemePalette.goldenDark.primaryButtonGradient;
    }
    if (argb == ThemePalette.goldenLight.accentPrimary.toARGB32()) {
      return ThemePalette.goldenLight.primaryButtonGradient;
    }
    if (argb == ThemePalette.eyeCareLight.accentPrimary.toARGB32()) {
      return ThemePalette.eyeCareLight.primaryButtonGradient;
    }
    final hsl = HSLColor.fromColor(primary);
    final highlight = hsl
        .withLightness((hsl.lightness + 0.12).clamp(0.0, 0.92))
        .toColor();
    final deep = hsl
        .withLightness((hsl.lightness - 0.07).clamp(0.08, 1.0))
        .toColor();
    return LinearGradient(colors: [primary, highlight, deep]);
  }

  static bool _isPrimarySolidColor(Color? bg, Color primary) {
    if (bg == null) return false;
    // Skip translucent fills (tinted buttons, disabled states, etc.)
    if ((bg.a * 255).round() < 245) return false;
    final argb = bg.toARGB32();
    if (argb == primary.toARGB32()) return true;
    const legacyGold = <int>{0xFFD4AF37, 0xFFD49A37, 0xFFE5C158};
    return legacyGold.contains(argb);
  }

  static ButtonLayerBuilder _primaryGradientBackgroundBuilder(
    ThemePalette palette,
  ) {
    return (BuildContext context, Set<WidgetState> states, Widget? child) {
      if (states.contains(WidgetState.disabled) || child == null) {
        return child ?? const SizedBox.shrink();
      }
      return Builder(
        builder: (matCtx) {
          final mat = Material.maybeOf(matCtx);
          final bgColor = mat?.color;
          if (!_isPrimarySolidColor(bgColor, palette.accentPrimary)) {
            return child;
          }
          final matWidget = matCtx.findAncestorWidgetOfExactType<Material>();
          final rawShape = matWidget?.shape ?? const StadiumBorder();
          final fillShape = rawShape is OutlinedBorder
              ? rawShape.copyWith(side: BorderSide.none)
              : rawShape;
          return Ink(
            decoration: ShapeDecoration(
              shape: fillShape,
              gradient: palette.primaryButtonGradient,
            ),
            child: child,
          );
        },
      );
    };
  }

  /// Restores the editorial Lora serif body typography for the Story section
  /// (cards, swipe deck, reader, and story editor) while the rest of the app
  /// uses clean Outfit typography.
  static ThemeData storyTheme(BuildContext context) {
    final base = Theme.of(context);
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        bodyLarge: GoogleFonts.lora(
          textStyle: base.textTheme.bodyLarge?.copyWith(
            height: 1.7,
            letterSpacing: 0.2,
          ),
        ),
        bodyMedium: GoogleFonts.lora(
          textStyle: base.textTheme.bodyMedium?.copyWith(
            height: 1.7,
            letterSpacing: 0.1,
          ),
        ),
        bodySmall: GoogleFonts.lora(
          textStyle: base.textTheme.bodySmall?.copyWith(height: 1.5),
        ),
      ),
    );
  }

  static ThemeData getThemeData(ThemePalette palette) {
    final baseTextTheme = GoogleFonts.outfitTextTheme(palette.isDark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme);

    return (palette.isDark ? ThemeData.dark() : ThemeData.light()).copyWith(
      scaffoldBackgroundColor: palette.background,
      primaryColor: palette.accentPrimary,
      colorScheme: (palette.isDark
              ? const ColorScheme.dark()
              : const ColorScheme.light())
          .copyWith(
        primary: palette.accentPrimary,
        secondary: palette.accentSecondary,
        surface: palette.surface,
        onSurface: palette.textPrimary,
        onSurfaceVariant: palette.textSecondary,
        onPrimary: palette.accentPrimary.computeLuminance() > 0.25
            ? Colors.black
            : Colors.white,
      ),
      dividerColor:
          palette.isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE5E5EA),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
            color: palette.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5),
        iconTheme: IconThemeData(color: palette.textPrimary),
      ),
      textTheme: baseTextTheme.copyWith(
        headlineLarge: GoogleFonts.outfit(
            textStyle: TextStyle(
          color: palette.textPrimary,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.0,
          height: 1.1,
        )),
        bodyLarge: GoogleFonts.outfit(
          textStyle: TextStyle(
            color: palette.textPrimary,
            height: 1.55,
            fontSize: 16,
            letterSpacing: 0.1,
          ),
        ),
        bodyMedium: GoogleFonts.outfit(
          textStyle: TextStyle(
            color: palette.textPrimary,
            height: 1.5,
            fontSize: 14,
            letterSpacing: 0.05,
          ),
        ),
        bodySmall: GoogleFonts.outfit(
          textStyle: TextStyle(
            color: palette.textSecondary,
            height: 1.45,
            fontSize: 12,
          ),
        ),
        titleLarge: GoogleFonts.outfit(
          textStyle: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        titleMedium: GoogleFonts.outfit(
          textStyle: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(32),
          side: BorderSide(
              color: palette.isDark
                  ? const Color(0xFF2A2A2A)
                  : const Color(0xFFE5E5EA),
              width: 1),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.textPrimary,
          foregroundColor: palette.isDark ? Colors.black : Colors.white,
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 24),
        ).copyWith(
          backgroundBuilder: _primaryGradientBackgroundBuilder(palette),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundBuilder: _primaryGradientBackgroundBuilder(palette),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          backgroundBuilder: _primaryGradientBackgroundBuilder(palette),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: palette.accentPrimary,
        foregroundColor: palette.isDark ? Colors.black : Colors.white,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceLight,
        contentTextStyle: TextStyle(color: palette.textPrimary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Fallback for parts of the app that haven't been updated to use Provider yet
  static ThemeData get darkTheme => getThemeData(ThemePalette.goldenDark);
}
