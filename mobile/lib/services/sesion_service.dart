import 'dart:async';

import 'api_client.dart';
import 'api_exception.dart';

/// Adónde mandar al usuario cuando abre la app.
enum DestinoInicial {
  /// Sin sesión (o vencida): al login (KAN-232).
  login,

  /// Con sesión válida: directo a la app (inicio del marketplace, KAN-233).
  app,
}

/// Decide, al abrir la app, si hay una sesión que siga sirviendo (KAN-352).
class SesionService {
  // La bienvenida ya decide a dónde ir: no hace falta el aviso general.
  SesionService({ApiClient? api})
    : _api = api ?? ApiClient(avisaSesionPerdida: false);

  final ApiClient _api;

  /// La bienvenida no puede quedarse trabada esperando a un servidor que no
  /// contesta: si tarda más que esto, se sigue igual.
  static const esperaMaxima = Duration(seconds: 5);

  /// Al login solo si no hay sesión o el servidor dice que ya no sirve
  /// (venció o la cuenta fue inhabilitada). Si el servidor no contesta (sin
  /// señal en el campo, demora, error), se entra igual: el inicio avisa y deja
  /// reintentar. Mandar al login ahí sería pedir la contraseña sin motivo, y
  /// ingresar tampoco andaría sin conexión.
  Future<DestinoInicial> destinoAlAbrir() async {
    final token = await _api.tokens.leer();
    if (token == null) return DestinoInicial.login;

    try {
      await _api.get('/user').timeout(esperaMaxima);
      return DestinoInicial.app;
    } on SesionVencida {
      // ApiClient ya borró el token.
      return DestinoInicial.login;
    } on CuentaInhabilitada {
      await _api.tokens.borrar();
      return DestinoInicial.login;
    } on ApiException {
      return DestinoInicial.app;
    } on TimeoutException {
      return DestinoInicial.app;
    }
  }
}
