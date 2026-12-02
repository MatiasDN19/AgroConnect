import 'dart:convert';

import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/sesion_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/tokens_en_memoria.dart';

void main() {
  SesionService servicio(TokensEnMemoria tokens, MockClient servidor) =>
      SesionService(
        api: ApiClient(
          cliente: servidor,
          tokens: tokens,
          baseUrl: 'http://api.test/api',
        ),
      );

  test('sin token va al login sin consultar al servidor', () async {
    var consultas = 0;
    final servidor = MockClient((_) async {
      consultas++;
      return http.Response('{}', 200);
    });

    final destino = await servicio(
      TokensEnMemoria(),
      servidor,
    ).destinoAlAbrir();

    expect(destino, DestinoInicial.login);
    expect(consultas, 0);
  });

  test('con token válido va a la app', () async {
    late http.Request recibido;
    final servidor = MockClient((pedido) async {
      recibido = pedido;
      return http.Response(jsonEncode({'id': 1, 'name': 'Ana'}), 200);
    });

    final destino = await servicio(
      TokensEnMemoria('abc'),
      servidor,
    ).destinoAlAbrir();

    expect(destino, DestinoInicial.app);
    expect(recibido.url.path, '/api/user');
    expect(recibido.headers['Authorization'], 'Bearer abc');
  });

  test('con token vencido va al login y lo borra', () async {
    final tokens = TokensEnMemoria('vencido');
    final servidor = MockClient(
      (_) async =>
          http.Response(jsonEncode({'message': 'Unauthenticated.'}), 401),
    );

    final destino = await servicio(tokens, servidor).destinoAlAbrir();

    expect(destino, DestinoInicial.login);
    expect(tokens.token, isNull);
  });

  test('con sesión guardada y sin conexión entra igual (no pide la '
      'contraseña) y conserva el token', () async {
    final tokens = TokensEnMemoria('abc');
    final servidor = MockClient(
      (_) async => throw http.ClientException('Connection refused'),
    );

    final destino = await servicio(tokens, servidor).destinoAlAbrir();

    expect(destino, DestinoInicial.app);
    expect(tokens.token, 'abc');
  });

  test('con sesión guardada y el servidor con error, entra igual', () async {
    final servidor = MockClient(
      (_) async => http.Response('<html>Server Error</html>', 500),
    );

    final destino = await servicio(
      TokensEnMemoria('abc'),
      servidor,
    ).destinoAlAbrir();

    expect(destino, DestinoInicial.app);
  });

  test('cuenta inhabilitada: al login y borra el token', () async {
    final tokens = TokensEnMemoria('abc');
    final servidor = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'message': 'Tu cuenta fue inhabilitada.',
          'code': 'cuenta_inhabilitada',
        }),
        403,
      ),
    );

    final destino = await servicio(tokens, servidor).destinoAlAbrir();

    expect(destino, DestinoInicial.login);
    expect(tokens.token, isNull);
  });
}
