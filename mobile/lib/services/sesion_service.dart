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
  SesionService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// La bienvenida no puede quedarse trabada esperando a un servidor que no
  /// contesta: si tarda más que esto, se sigue al login.
  static const esperaMaxima = Duration(seconds: 5);

  Future<DestinoInicial> destinoAlAbrir() async {
    final token = await _api.tokens.leer();
    if (token == null) return DestinoInicial.login;

    try {
      // Si el token venció, ApiClient tira SesionVencida y ya lo borra.
      await _api.get('/user').timeout(esperaMaxima);
      return DestinoInicial.app;
    } on ApiException {
      return DestinoInicial.login;
    } on TimeoutException {
      return DestinoInicial.login;
    }
  }
}
