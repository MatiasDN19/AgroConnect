import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Colores de la marca: los mismos tokens que `tailwind.config.js` de la web.
class AppColors {
  AppColors._();

  static const azulClaro = Color(0xFF3BA8F0);
  static const azul = Color(0xFF1E88E5);
  static const azulProfundo = Color(0xFF0B6AAE);
  static const ambar = Color(0xFFF0A73C);
  static const dorado = Color(0xFFB7791F);
  static const fondo = Color(0xFFE8EEF5);
  static const tinta = Color(0xFF0F2540);

  // Grises de Tailwind que usa la web (slate).
  static const texto2 = Color(0xFF475569); // slate-600: texto secundario
  static const borde = Color(0xFFCBD5E1); // slate-300: bordes de campos
  static const foco = Color(0xFF0284C7); // sky-600: foco de campos
  static const error = Color(0xFFDC2626); // red-600
  static const exito = Color(0xFF16A34A); // green-600
}

/// Familias declaradas en pubspec.yaml (assets/fonts).
class AppFonts {
  AppFonts._();

  static const texto = 'Manrope';
  static const titulos = 'BricolageGrotesque';
}

/// Tema de la app: el equivalente al sistema visual de la web (KAN-211).
class AppTheme {
  AppTheme._();

  /// Barras del sistema (estado arriba, navegación abajo) transparentes, con
  /// íconos oscuros para los fondos claros de la app.
  static const barrasSistema = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark, // Android
    statusBarBrightness: Brightness.light, // iOS (al revés que Android)
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  /// El degradé de la marca: el mismo del login web (GuestLayout).
  static const degradeMarca = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.azulClaro, AppColors.azul, AppColors.azulProfundo],
  );

  /// Lo mismo con íconos blancos, para fondos oscuros (la bienvenida).
  static final barrasSistemaClaras = barrasSistema.copyWith(
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static ThemeData get claro {
    final colores = ColorScheme.fromSeed(
      seedColor: AppColors.azul,
      primary: AppColors.azulProfundo,
      secondary: AppColors.ambar,
      surface: Colors.white,
      onSurface: AppColors.tinta,
      error: AppColors.error,
    );

    TextStyle titulo(double tamano, FontWeight peso) => TextStyle(
      fontFamily: AppFonts.titulos,
      fontSize: tamano,
      fontWeight: peso,
      color: AppColors.tinta,
      letterSpacing: -0.3,
    );

    final bordeCampo = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.borde),
    );

    return ThemeData(
      colorScheme: colores,
      scaffoldBackgroundColor: AppColors.fondo,
      fontFamily: AppFonts.texto,
      textTheme: TextTheme(
        headlineLarge: titulo(32, FontWeight.w800),
        headlineMedium: titulo(26, FontWeight.w800),
        headlineSmall: titulo(22, FontWeight.w700),
        titleLarge: titulo(19, FontWeight.w700),
        titleMedium: const TextStyle(fontWeight: FontWeight.w700),
        bodyMedium: const TextStyle(color: AppColors.tinta),
        bodySmall: const TextStyle(color: AppColors.texto2),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.tinta,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: titulo(20, FontWeight.w700),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE2E8F0)), // slate-200
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.azulProfundo,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: AppFonts.texto,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: bordeCampo,
        enabledBorder: bordeCampo,
        focusedBorder: bordeCampo.copyWith(
          borderSide: const BorderSide(color: AppColors.foco, width: 2),
        ),
        errorBorder: bordeCampo.copyWith(
          borderSide: const BorderSide(color: AppColors.error),
        ),
      ),
    );
  }
}
