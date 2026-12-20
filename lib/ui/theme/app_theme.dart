import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFF050A15);
  static const bgDeep = Color(0xFF03060E);
  static const surface = Color(0xFF0B1526);
  static const surfaceHi = Color(0xFF122138);
  static const cyan = Color(0xFF22D3EE);
  static const cyanSoft = Color(0xFF67E8F9);
  static const teal = Color(0xFF2DD4BF);
  static const indigo = Color(0xFF818CF8);
  static const amber = Color(0xFFFFB45C);
  static const rose = Color(0xFFFB7185);
  static const green = Color(0xFF4ADE80);
  static const text = Color(0xFFE8F4FF);
  static const muted = Color(0xFF8FA7C0);
  static const faint = Color(0xFF5C748E);
}

class AppTheme {
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AppColors.cyan,
      onPrimary: Color(0xFF03212A),
      secondary: AppColors.teal,
      onSecondary: Color(0xFF03211D),
      tertiary: AppColors.indigo,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: AppColors.rose,
      onError: Color(0xFF2B0710),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      fontFamily: 'Rubik',
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: AppColors.bg,
      splashFactory: InkSparkle.splashFactory,
    );

    final textTheme = base.textTheme
        .apply(
          fontFamily: 'Rubik',
          bodyColor: AppColors.text,
          displayColor: AppColors.text,
        )
        .copyWith(
          displaySmall: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 34,
            height: 1.1,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            color: AppColors.text,
          ),
          headlineMedium: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 26,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppColors.text,
          ),
          titleLarge: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: AppColors.text,
          ),
          titleMedium: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
          bodyMedium: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 14,
            height: 1.4,
            color: AppColors.text,
          ),
          bodySmall: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 12,
            height: 1.35,
            color: AppColors.muted,
          ),
          labelLarge: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            color: AppColors.text,
          ),
        );

    return base.copyWith(
      textTheme: textTheme,
      iconTheme: const IconThemeData(color: AppColors.text, size: 22),
      dividerColor: Colors.white.withValues(alpha: 0.08),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.045),
        hintStyle: const TextStyle(color: AppColors.faint, fontSize: 14),
        labelStyle: const TextStyle(color: AppColors.muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.cyan, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceHi,
        contentTextStyle: const TextStyle(color: AppColors.text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.cyan,
        linearTrackColor: Color(0x2222D3EE),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: AppColors.cyan,
        inactiveTrackColor: Colors.white.withValues(alpha: 0.10),
        thumbColor: AppColors.cyanSoft,
        overlayColor: AppColors.cyan.withValues(alpha: 0.16),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.bgDeep
              : const Color(0xFFA8B9CB),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.cyan
              : Colors.white.withValues(alpha: 0.12),
        ),
        trackOutlineColor: WidgetStateProperty.all(
          Colors.white.withValues(alpha: 0.06),
        ),
      ),
    );
  }
}
