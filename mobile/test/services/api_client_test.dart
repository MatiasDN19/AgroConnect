import 'dart:convert';

import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/tokens_en_memoria.dart';

void main() {
  // Arma un cliente con un "servidor" falso que siempre contesta lo mismo.
  ApiClient clienteQueResponde(
    int estado,
    Object? cuerpo, {
    TokensEnMemoria? tokens,
    void Function(http.Request)? alRecibir,
  }) {
    final servidor = MockClient((pedido) async {
      alRecibir?.call(pedido);
      return http.Response(
        cuerpo == null ? '' : jsonEncode(cuerpo),
        estado,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    return ApiClient(
      cliente: servidor,
      tokens: tokens ?? TokensEnMemoria(),
      baseUrl: 'http://api.test/api',
    );
  }

  test('arma la URL y manda Accept y el token de Sanctum', () async {
    late http.Request recibido;
    final api = clienteQueResponde(
      200,
      {'data': []},
      tokens: TokensEnMemoria('abc123'),
      alRecibir: (p) => recibido = p,
    );

    await api.get('/publicaciones', query: {'page': '2'});

    expect(recibido.url.toString(), 'http://api.test/api/publicaciones?page=2');
    expect(recibido.headers['Accept'], 'application/json');
    expect(recibido.headers['Authorization'], 'Bearer abc123');
  });

  test('sin sesión no manda Authorization', () async {
    late http.Request recibido;
    final api = clienteQueResponde(200, {}, alRecibir: (p) => recibido = p);

    await api.get('/categorias');

    expect(recibido.headers.containsKey('Authorization'), isFalse);
  });

  test('manda el cuerpo como JSON', () async {
    late http.Request recibido;
    final api = clienteQueResponde(200, {}, alRecibir: (p) => recibido = p);

    await api.post('/login', datos: {'email': 'a@b.c', 'password': 'x'});

    expect(recibido.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(recibido.body), {'email': 'a@b.c', 'password': 'x'});
  });

  test('devuelve el JSON de una respuesta correcta', () async {
    final api = clienteQueResponde(200, {
      'data': [
        {'id': 1, 'nombre': 'Verduras'},
      ],
    });

    final respuesta = await api.get('/categorias');

    expect(respuesta['data'][0]['nombre'], 'Verduras');
  });

  test('401: sesión vencida y borra el token guardado', () async {
    final tokens = TokensEnMemoria('vencido');
    final api = clienteQueResponde(401, {
      'message': 'Unauthenticated.',
    }, tokens: tokens);

    await expectLater(api.get('/user'), throwsA(isA<SesionVencida>()));
    expect(tokens.token, isNull);
  });

  test('403 con code cuenta_inhabilitada: CuentaInhabilitada', () async {
    final api = clienteQueResponde(403, {
      'message': 'Tu cuenta fue inhabilitada.',
      'code': 'cuenta_inhabilitada',
    });

    await expectLater(
      api.get('/user'),
      throwsA(
        isA<CuentaInhabilitada>().having(
          (e) => e.mensaje,
          'mensaje',
          'Tu cuenta fue inhabilitada.',
        ),
      ),
    );
  });

  test('403 común: SinPermiso con el mensaje del servidor', () async {
    final api = clienteQueResponde(403, {
      'message': 'Tu dirección de email no está verificada.',
    });

    await expectLater(
      api.post('/publicaciones'),
      throwsA(
        isA<SinPermiso>().having(
          (e) => e.mensaje,
          'mensaje',
          'Tu dirección de email no está verificada.',
        ),
      ),
    );
  });

  test('409 con code email_no_verificado: EmailSinVerificar', () async {
    final api = clienteQueResponde(409, {
      'message': 'Tu correo electrónico no está verificado.',
      'code': 'email_no_verificado',
    });

    await expectLater(
      api.post('/publicaciones/4/resenas'),
      throwsA(isA<EmailSinVerificar>()),
    );
  });

  test('404: NoEncontrado', () async {
    final api = clienteQueResponde(404, {'message': 'No encontrado.'});

    await expectLater(
      api.get('/publicaciones/99'),
      throwsA(isA<NoEncontrado>()),
    );
  });

  test('422: ErrorValidacion con los mensajes por campo', () async {
    final api = clienteQueResponde(422, {
      'message': 'Estas credenciales no coinciden con nuestros registros.',
      'errors': {
        'email': ['Estas credenciales no coinciden con nuestros registros.'],
      },
    });

    try {
      await api.post('/login', datos: {});
      fail('Tendría que haber tirado ErrorValidacion');
    } on ErrorValidacion catch (e) {
      expect(
        e.de('email'),
        'Estas credenciales no coinciden con nuestros registros.',
      );
      expect(e.de('password'), isNull);
    }
  });

  test('429: DemasiadosIntentos', () async {
    final api = clienteQueResponde(429, {'message': 'Too Many Attempts.'});

    await expectLater(api.post('/login'), throwsA(isA<DemasiadosIntentos>()));
  });

  test('500 (aunque no sea JSON): ErrorServidor', () async {
    final servidor = MockClient(
      (_) async => http.Response('<html>Server Error</html>', 500),
    );
    final api = ApiClient(
      cliente: servidor,
      tokens: TokensEnMemoria(),
      baseUrl: 'http://api.test/api',
    );

    await expectLater(
      api.get('/categorias'),
      throwsA(isA<ErrorServidor>().having((e) => e.estado, 'estado', 500)),
    );
  });

  test('sin conexión: SinConexion', () async {
    final servidor = MockClient(
      (_) async => throw http.ClientException('Connection refused'),
    );
    final api = ApiClient(
      cliente: servidor,
      tokens: TokensEnMemoria(),
      baseUrl: 'http://api.test/api',
    );

    await expectLater(api.get('/categorias'), throwsA(isA<SinConexion>()));
  });
}
