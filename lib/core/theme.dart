import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ألوان التطبيق (الهوية الحمراء المطابقة لتصميم صنعاء كاش).
class AppColors {
  static const primary = Color(0xFFD02A2E);
  static const primaryDark = Color(0xFFA6121A);
  static const primaryLight = Color(0xFFFE5722);
  static const accent = Color(0xFFFE5722);
  static const softPrimary = Color(0xFFFDECEE);
  static const yellow = Color(0xFFFFC107);
  static const bg = Color(0xFFF4F5F9);
  static const card = Colors.white;
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF233C);
  static const info = Color(0xFF3B82F6);
  static const text = Color(0xFF161823);
  static const muted = Color(0xFF8A8B91);
  static const field = Color(0xFFF3F4F6);

  static const gradient = LinearGradient(
    colors: [Color(0xFFC61D23), Color(0xFFFE5722)],
    begin: Alignment.centerRight,
    end: Alignment.centerLeft,
  );

  /// تدرج البطاقات البارزة (أحمر قرمزي إلى أخضر زيتوني كما في صنعاء كاش)
  static const cardGradient = LinearGradient(
    colors: [Color(0xFFC61D23), Color(0xFF75A830)],
    begin: Alignment.centerRight,
    end: Alignment.centerLeft,
  );
}

class AppTheme {
  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: AppColors.bg,
    );
    final textTheme = GoogleFonts.cairoTextTheme(base.textTheme);
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        titleTextStyle: GoogleFonts.cairo(
            fontSize: 19, fontWeight: FontWeight.w700, color: Colors.white),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.field,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE3E3E8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          textStyle:
              GoogleFonts.cairo(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        contentTextStyle: GoogleFonts.cairo(fontSize: 14),
      ),
    );
  }
}
