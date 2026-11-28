import 'package:material_ui/material_ui.dart';

import 'screens/inicio_screen.dart';
import 'theme/app_theme.dart';

/// Punto de entrada de la app: Flutter llama a main() al abrirla.
void main() {
  runApp(const AgroConnectApp());
}

/// La raíz de la app. MaterialApp configura el tema, el idioma y la
/// navegación; `home` es la primera pantalla que se ve.
class AgroConnectApp extends StatelessWidget {
  const AgroConnectApp({super.key, this.home});

  /// Permite que los tests arranquen con otra pantalla.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AgroConnect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.claro,
      home: home ?? const InicioScreen(),
    );
  }
}
