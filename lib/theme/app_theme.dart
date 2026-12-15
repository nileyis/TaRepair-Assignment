import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const blue = Color(0xFF2456CC);
  static const navy = Color(0xFF142956);
  static const ink = Color(0xFF15213A);
  static const muted = Color(0xFF50617B);
  static const border = Color(0xFFDDE5F0);
  static const canvas = Color(0xFFF5F7FB);

  static Color accent(BuildContext context, Color color) {
    if (Theme.of(context).brightness == Brightness.dark) {
      return Color.lerp(color, Colors.white, 0.58)!;
    }
    return color;
  }

  static ThemeData get dark {
    const darkCanvas = Color(0xFF101827);
    const darkSurface = Color(0xFF1B2638);
    const darkBorder = Color(0xFF35445A);

    final colors =
        ColorScheme.fromSeed(
          seedColor: blue,
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFFAAC5FF),
          onPrimary: const Color(0xFF142956),
          surface: darkSurface,
          onSurface: const Color(0xFFF0F4FC),
          onSurfaceVariant: const Color(0xFFB9C5D7),
          outline: const Color(0xFF8998AF),
          outlineVariant: darkBorder,
        );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      brightness: Brightness.dark,
    );

    OutlineInputBorder fieldBorder(Color color) => OutlineInputBorder(
      borderSide: BorderSide(color: color),
      borderRadius: BorderRadius.circular(14),
    );

    return base.copyWith(
      scaffoldBackgroundColor: darkCanvas,
      textTheme: base.textTheme.copyWith(
        headlineLarge: base.textTheme.headlineLarge?.copyWith(
          fontSize: 38,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -.5,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: darkSurface,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        height: 72,
        backgroundColor: darkSurface,
        indicatorColor: Color(0xFF354F82),
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: light.filledButtonTheme,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurface,
        border: fieldBorder(darkBorder),
        enabledBorder: fieldBorder(darkBorder),
        focusedBorder: fieldBorder(colors.primary),
      ),
      dividerColor: darkBorder,
    );
  }

  static ThemeData get light {
    final colors = ColorScheme.fromSeed(seedColor: blue).copyWith(
      primary: blue,
      surface: Colors.white,
      onSurface: ink,
      outlineVariant: border,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    OutlineInputBorder fieldBorder(Color color) => OutlineInputBorder(
      borderSide: BorderSide(color: color),
      borderRadius: BorderRadius.circular(14),
    );
    return base.copyWith(
      scaffoldBackgroundColor: canvas,
      textTheme: base.textTheme.copyWith(
        headlineLarge: base.textTheme.headlineLarge?.copyWith(
          color: ink,
          fontSize: 38,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          color: ink,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -.5,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -.25,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          color: ink,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: border),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        height: 72,
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFDFE9FF),
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: fieldBorder(border),
        enabledBorder: fieldBorder(border),
        focusedBorder: fieldBorder(blue),
      ),
    );
  }
}
