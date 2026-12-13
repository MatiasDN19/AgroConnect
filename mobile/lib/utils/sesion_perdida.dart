import 'package:material_ui/material_ui.dart';

import '../screens/auth/login_screen.dart';
import '../widgets/auth/partes_auth.dart';

/// Claves para navegar y avisar desde fuera de una pantalla. Las usa
/// AgroConnectApp.
final claveNavegador = GlobalKey<NavigatorState>();
final claveAvisos = GlobalKey<ScaffoldMessengerState>();

/// La sesión venció o la cuenta fue inhabilitada (KAN-329): desde cualquier
/// pantalla, al login con el motivo. Lo llama ApiClient (ver main.dart).
///
/// Algunas pantallas ya van al login por su cuenta cuando reciben
/// SesionVencida: se las deja terminar (por eso el Future) y acá solo se
/// navega si hace falta, así no se abre dos veces.
void volverAlLogin(String mensaje) {
  Future<void>(() {
    final navegador = claveNavegador.currentState;
    if (navegador == null) return;

    // popUntil con `true` no saca nada: sirve para mirar la de arriba.
    var enLogin = false;
    navegador.popUntil((ruta) {
      enLogin = ruta.settings.name == nombreDeRuta(LoginScreen);
      return true;
    });
    if (!enLogin) {
      navegador.pushAndRemoveUntil(rutaAuth(const LoginScreen()), (_) => false);
    }
    claveAvisos.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  });
}
