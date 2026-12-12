import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/bienvenida_screen.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'utils/sesion_perdida.dart';

/// Punto de entrada de la app: Flutter llama a main() al abrirla.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // "De borde a borde": la app se dibuja también detrás de la barra de estado
  // y de la de navegación (◁ ○ |||), que quedan transparentes. Sin esto, la de
  // abajo se ve negra y corta el fondo. SafeArea evita tapar contenido.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  ApiClient.alPerderSesion = volverAlLogin;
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
      navigatorKey: claveNavegador,
      scaffoldMessengerKey: claveAvisos,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.claro,
      home: home ?? const BienvenidaScreen(),
      // Estilo de las barras del sistema por defecto (íconos oscuros). Las
      // pantallas con fondo oscuro, como la bienvenida, lo cambian.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.barrasSistema,
        child: child!,
      ),
    );
  }
}
