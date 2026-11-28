import 'dart:convert';

import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/api_exception.dart';
import 'package:agroconnect/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/tokens_en_memoria.dart';

const _usuario = {
  'id': 7,
  'name': 'Juana Pérez',
  'email': 'juana@ejemplo.com',
  'rol': 'productor',
  'telefono': null,
};

void main() {
  late TokensEnMemoria tokens;
  late List<http.Request> pedidos;

  AuthService servicio(Future<http.Response> Function(http.Request) responder) {
    pedidos = [];
    final servidor = MockClient((pedido) {
      pedidos.add(pedido);
      return responder(pedido);
    });
    return AuthService(
      api: ApiClient(
        cliente: servidor,
        tokens: tokens,
        baseUrl: 'http://api.test/api',
      ),
    );
  }

  setUp(() => tokens = TokensEnMemoria());

  test('ingresar guarda el token y devuelve el usuario', () async {
    final auth = servicio(
      (_) async =>
          http.Response(jsonEncode({'token': '1|abc', 'user': _usuario}), 200),
    );

    final usuario = await auth.ingresar(
      email: ' juana@ejemplo.com ',
      contrasena: 'campo2026',
    );

    expect(usuario.nombre, 'Juana Pérez');
    expect(usuario.esProductor, isTrue);
    expect(tokens.token, '1|abc');
    expect(pedidos.single.url.path, '/api/login');
    expect(jsonDecode(pedidos.single.body), {
      'email': 'juana@ejemplo.com',
      'password': 'campo2026',
    });
  });

  test('credenciales incorrectas: ErrorValidacion y no guarda nada', () async {
    final auth = servicio(
      (_) async => http.Response(
        jsonEncode({
          'message': 'Estas credenciales no coinciden con nuestros registros.',
          'errors': {
            'email': [
              'Estas credenciales no coinciden con nuestros registros.',
            ],
          },
        }),
        422,
      ),
    );

    await expectLater(
      auth.ingresar(email: 'juana@ejemplo.com', contrasena: 'mal'),
      throwsA(isA<ErrorValidacion>()),
    );
    expect(tokens.token, isNull);
  });

  test(
    'registrarse manda el rol, la confirmación y el email en minúsculas',
    () async {
      final auth = servicio(
        (_) async => http.Response(
          jsonEncode({'token': '2|xyz', 'user': _usuario}),
          201,
        ),
      );

      await auth.registrarse(
        nombre: ' Juana Pérez ',
        email: 'Juana@Ejemplo.com',
        contrasena: 'campo2026',
        confirmacion: 'campo2026',
        rol: 'productor',
      );

      expect(pedidos.single.url.path, '/api/register');
      expect(jsonDecode(pedidos.single.body), {
        'name': 'Juana Pérez',
        'email': 'juana@ejemplo.com',
        'password': 'campo2026',
        'password_confirmation': 'campo2026',
        'rol': 'productor',
      });
      expect(tokens.token, '2|xyz');
    },
  );

  test('cerrar sesión revoca el token en el servidor y lo borra', () async {
    tokens.token = '1|abc';
    final auth = servicio((_) async => http.Response('', 204));

    await auth.cerrarSesion();

    expect(pedidos.single.url.path, '/api/logout');
    expect(pedidos.single.headers['Authorization'], 'Bearer 1|abc');
    expect(tokens.token, isNull);
  });

  test('sin conexión, cerrar sesión igual borra el token', () async {
    tokens.token = '1|abc';
    final auth = servicio(
      (_) async => throw http.ClientException('Connection refused'),
    );

    await auth.cerrarSesion();

    expect(tokens.token, isNull);
  });
}
