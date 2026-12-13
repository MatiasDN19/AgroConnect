import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/screens/auth/login_screen.dart';
import 'package:agroconnect/screens/auth/verificar_email_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/api_exception.dart';
import 'package:agroconnect/utils/sesion_perdida.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

Map<String, dynamic> _usuario({bool verificado = false}) => {
  'id': 4,
  'name': 'Carlos Gómez',
  'email': 'carlos@ejemplo.com',
  'rol': 'comprador',
  'email_verified_at': verificado ? '2026-12-12T12:00:00.000000Z' : null,
};

void main() {
  group('verificar el email (KAN-330)', () {
    Future<List<Usuario>> abrir(
      WidgetTester tester,
      Future<http.Response> Function(http.Request) responder,
    ) async {
      comoCelular(tester);
      final siguio = <Usuario>[];
      await tester.pumpWidget(
        app(
          VerificarEmailScreen(
            usuario: usuarioDePrueba(4, emailVerificado: false)!,
            auth: authDePrueba(responder, tokens: TokensEnMemoria('1|abc')),
            alSeguir: (_, usuario) => siguio.add(usuario),
          ),
        ),
      );
      return siguio;
    }

    testWidgets('"Ya lo verifiqué" sigue solo si es cierto', (tester) async {
      var verificado = false;
      final siguio = await abrir(
        tester,
        (_) async => json(_usuario(verificado: verificado)),
      );

      await tester.tap(find.text('Ya lo verifiqué'));
      await tester.pumpAndSettle();
      expect(siguio, isEmpty);
      expect(find.textContaining('Todavía no figura'), findsOneWidget);

      verificado = true;
      await tester.tap(find.text('Ya lo verifiqué'));
      await tester.pumpAndSettle();
      expect(siguio.single.emailVerificado, isTrue);
    });

    testWidgets('reenviar: hay que esperar un minuto para pedir otro', (
      tester,
    ) async {
      await abrir(tester, (_) async => json({'message': 'Enviado.'}));

      await tester.tap(find.text('Reenviar el mail'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Podés pedir otro en 60 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Podés pedir otro en 59 s'), findsOneWidget);
      for (var i = 0; i < 59; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Reenviar el mail'), findsOneWidget);
    });

    testWidgets('"Ahora no" deja seguir', (tester) async {
      final siguio = await abrir(tester, (_) async => json({}));
      await tester.tap(find.text('Ahora no'));
      expect(siguio.single.emailVerificado, isFalse);
    });
  });

  group('sesión perdida (KAN-329)', () {
    setUp(() => ApiClient.alPerderSesion = volverAlLogin);
    tearDown(() => ApiClient.alPerderSesion = null);

    Future<TokensEnMemoria> pedir(
      WidgetTester tester,
      http.Response respuesta, {
      bool avisa = true,
    }) async {
      comoCelular(tester);
      await tester.pumpWidget(app(const Scaffold(body: Text('Una pantalla'))));
      final tokens = TokensEnMemoria('1|abc');
      final api = ApiClient(
        cliente: MockClient((_) async => respuesta),
        tokens: tokens,
        baseUrl: 'http://api.test/api',
        avisaSesionPerdida: avisa,
      );
      await expectLater(api.get('/algo'), throwsA(isA<ApiException>()));
      await tester.pumpAndSettle();
      return tokens;
    }

    testWidgets('vencida: al login, avisando, y borra el token', (
      tester,
    ) async {
      final tokens = await pedir(tester, json({'message': 'x'}, 401));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Una pantalla'), findsNothing);
      expect(find.text('Tu sesión venció. Ingresá de nuevo.'), findsOneWidget);
      expect(tokens.token, isNull);
    });

    testWidgets('cuenta inhabilitada: al login con el motivo', (tester) async {
      final tokens = await pedir(
        tester,
        json({
          'message': 'Tu cuenta fue inhabilitada por un administrador.',
          'code': 'cuenta_inhabilitada',
        }, 403),
      );
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text('Tu cuenta fue inhabilitada por un administrador.'),
        findsOneWidget,
      );
      expect(tokens.token, isNull);
    });

    testWidgets('si ya se está en el login, no se abre otra vez', (
      tester,
    ) async {
      await pedir(tester, json({'message': 'x'}, 401));
      volverAlLogin('Tu sesión venció. Ingresá de nuevo.');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(LoginScreen, skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('al abrir la app no avisa: lo decide la bienvenida', (
      tester,
    ) async {
      await pedir(tester, json({'message': 'x'}, 401), avisa: false);
      expect(find.text('Una pantalla'), findsOneWidget);
    });
  });
}
