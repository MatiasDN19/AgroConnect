import 'dart:convert';

import 'package:agroconnect/main.dart';
import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/auth_service.dart';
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

/// Pantalla que reemplaza a la app en los tests: muestra con quién se entró.
Widget pantallaApp(Usuario usuario) =>
    Scaffold(body: Text('App de ${usuario.nombre}'));

/// La app con el tema real arrancando en [pantalla].
Widget app(Widget pantalla) => AgroConnectApp(home: pantalla);
