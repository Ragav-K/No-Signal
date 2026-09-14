import 'package:flutter/material.dart';

final class AppTheme {
  static const Color ground = Color(0xFF06111D);
  static const Color ink = Color(0xFFF7E6C4);
  static const Color night = Color(0xFF020812);
  static const Color panel = Color(0xFF0B1B2A);
  static const Color panelLight = Color(0xFF102638);
  static const Color wordmarkShadow = Color(0xFF000000);
  static const Color offGround = Color(0xFF182737);
  static const Color offInk = Color(0xFF8D7962);
  static const Color ctaFill = Color(0xFFEF4F3F);
  static const Color ctaText = ink;
  static const Color cyan = Color(0xFF28C9DD);
  static const Color lime = Color(0xFFC8EF36);

  static const Color hueCards = Color(0xFFEF4F3F);
  static const Color hueTalking = Color(0xFF28C9DD);
  static const Color hueBoard = Color(0xFF1C8FC7);
  static const Color hueSecrets = Color(0xFF7B3FC7);
  static const Color hueClassic = Color(0xFFF5BD2F);

  static const double outlineWidth = 2;
  static const Offset shadowOffset = Offset(4, 5);
  static const double cornerRadius = 18;

  static BoxDecoration stickerBox({
    required Color fill,
    Color? borderColor,
  }) {
    final border = borderColor ?? ink;
    return BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(cornerRadius),
      border: Border.all(color: border, width: outlineWidth),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.55),
          offset: shadowOffset,
          blurRadius: 0,
        ),
      ],
    );
  }

  static BoxDecoration dashedPanel({Color fill = panel}) {
    return BoxDecoration(
      color: fill.withOpacity(0.82),
      borderRadius: BorderRadius.circular(cornerRadius),
      border: Border.all(color: ink.withOpacity(0.28), width: 1.4),
    );
  }

  static LinearGradient screenGradient() {
    return const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [night, ground],
    );
  }

  static ThemeData sticker() {
    const scheme = ColorScheme.dark(
      surface: ground,
      onSurface: ink,
      primary: ctaFill,
      onPrimary: ink,
      secondary: cyan,
      onSecondary: night,
      tertiary: lime,
      onTertiary: night,
      error: ctaFill,
      onError: ink,
    );

    const fredoka = 'Fredoka';
    const bungee = 'Bungee';

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: ground,
      canvasColor: ground,
      fontFamily: fredoka,
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontFamily: bungee, color: ink),
        displayMedium: TextStyle(fontFamily: bungee, color: ink),
        displaySmall: TextStyle(fontFamily: bungee, color: ink),
        headlineLarge: TextStyle(fontFamily: bungee, color: ink),
        headlineMedium: TextStyle(fontFamily: bungee, color: ink),
        headlineSmall: TextStyle(fontFamily: bungee, color: ink),
        titleLarge: TextStyle(
          fontFamily: fredoka,
          color: ink,
          fontWeight: FontWeight.w800,
        ),
        titleMedium: TextStyle(
          fontFamily: fredoka,
          color: ink,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: TextStyle(fontFamily: fredoka, color: ink),
        bodyMedium: TextStyle(fontFamily: fredoka, color: ink),
        bodySmall: TextStyle(fontFamily: fredoka, color: ink),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: night,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: bungee,
          color: ink,
          fontSize: 22,
        ),
        iconTheme: IconThemeData(color: ink),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ctaFill,
          foregroundColor: ctaText,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cornerRadius),
          ),
          textStyle: const TextStyle(
            fontFamily: fredoka,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
          minimumSize: const Size.fromHeight(54),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: BorderSide(color: ink.withOpacity(0.35)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cornerRadius),
          ),
          minimumSize: const Size.fromHeight(54),
        ),
      ),
      cardTheme: CardThemeData(
        color: panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          side: BorderSide(color: ink.withOpacity(0.18), width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        labelStyle: const TextStyle(color: ink),
        hintStyle: TextStyle(color: ink.withOpacity(0.55)),
        prefixIconColor: ink,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: ink.withOpacity(0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: ink.withOpacity(0.25)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: const BorderSide(color: cyan, width: 2),
        ),
      ),
    );
  }
}
