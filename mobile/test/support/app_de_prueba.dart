import 'dart:convert';

import 'package:agroconnect/main.dart';
import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens_en_memoria.dart';

/// Un AuthService que habla con un servidor falso.
AuthService authDePrueba(
  Future<http.Response> Function(http.Request) responder, {
  TokensEnMemoria? tokens,
}) => AuthService(
  api: ApiClient(
    cliente: MockClient(responder),
    tokens: tokens ?? TokensEnMemoria(),
    baseUrl: 'http://api.test/api',
  ),
);

/// Respuesta JSON de la API.
http.Response json(Object cuerpo, [int estado = 200]) => http.Response(
  jsonEncode(cuerpo),
  estado,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Quien mira una pantalla en los tests (null si [id] es null).
Usuario? usuarioDePrueba(
  int? id, {
  bool emailVerificado = true,
  String rol = Roles.comprador,
}) => id == null
    ? null
    : Usuario(
        id: id,
        nombre: 'Carlos Gómez',
        email: 'carlos@ejemplo.com',
        rol: rol,
        emailVerificado: emailVerificado,
      );

/// Pantalla que reemplaza a la app en los tests: muestra con quién se entró.
Widget pantallaApp(Usuario usuario) =>
    Scaffold(body: Text('App de ${usuario.nombre}'));

/// La app con el tema real arrancando en [pantalla].
Widget app(Widget pantalla) => AgroConnectApp(home: pantalla);

/// Pantalla del tamaño de un celular (como el Samsung A53: 1080×2400 a 3x =
/// 360×800), en vez de la de 800×600 que usan los tests por defecto.
void comoCelular(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}
