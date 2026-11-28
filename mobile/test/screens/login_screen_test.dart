import 'package:agroconnect/screens/auth/login_screen.dart';
import 'package:agroconnect/screens/auth/register_screen.dart';
import 'package:agroconnect/utils/validaciones.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

void main() {
  final campos = find.byType(TextField);

  Future<void> ingresar(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Ingresar'));
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
  }

  testWidgets('vacío: marca los dos campos y no llama a la API', (
    tester,
  ) async {
    var pedidos = 0;
    final auth = authDePrueba((_) async {
      pedidos++;
      return json({});
    });
    await tester.pumpWidget(
      app(LoginScreen(auth: auth, alIngresar: pantallaApp)),
    );

    await ingresar(tester);

    expect(find.text(Mensajes.email), findsOneWidget);
    expect(find.text(Mensajes.requerido), findsOneWidget);
    expect(pedidos, 0);
  });

  testWidgets('con datos correctos entra a la app y guarda el token', (
    tester,
  ) async {
    final tokens = TokensEnMemoria();
    final auth = authDePrueba(
      (_) async => json({
        'token': '1|abc',
        'user': {
          'id': 1,
          'name': 'Juana Pérez',
          'email': 'juana@ejemplo.com',
          'rol': 'comprador',
        },
      }),
      tokens: tokens,
    );
    await tester.pumpWidget(
      app(LoginScreen(auth: auth, alIngresar: pantallaApp)),
    );

    await tester.enterText(campos.at(0), 'juana@ejemplo.com');
    await tester.enterText(campos.at(1), 'campo2026');
    await ingresar(tester);

    expect(find.text('App de Juana Pérez'), findsOneWidget);
    expect(tokens.token, '1|abc');
  });

  testWidgets(
    'credenciales incorrectas: el mensaje del servidor bajo el email',
    (tester) async {
      final auth = authDePrueba(
        (_) async => json({
          'message': 'Estas credenciales no coinciden con nuestros registros.',
          'errors': {
            'email': [
              'Estas credenciales no coinciden con nuestros registros.',
            ],
          },
        }, 422),
      );
      await tester.pumpWidget(
        app(LoginScreen(auth: auth, alIngresar: pantallaApp)),
      );

      await tester.enterText(campos.at(0), 'juana@ejemplo.com');
      await tester.enterText(campos.at(1), 'otra2026');
      await ingresar(tester);

      expect(
        find.text('Estas credenciales no coinciden con nuestros registros.'),
        findsOneWidget,
      );

      // Al corregir el email, ese error ya no aplica y se va.
      await tester.enterText(campos.at(0), 'juana2@ejemplo.com');
      await tester.pump();
      expect(
        find.text('Estas credenciales no coinciden con nuestros registros.'),
        findsNothing,
      );
    },
  );

  testWidgets('sin conexión: aviso general arriba del formulario', (
    tester,
  ) async {
    final auth = authDePrueba(
      (_) async => throw http.ClientException('Connection refused'),
    );
    await tester.pumpWidget(
      app(LoginScreen(auth: auth, alIngresar: pantallaApp)),
    );

    await tester.enterText(campos.at(0), 'juana@ejemplo.com');
    await tester.enterText(campos.at(1), 'campo2026');
    await ingresar(tester);

    expect(
      find.text('No pudimos conectarnos. Revisá tu conexión y probá de nuevo.'),
      findsOneWidget,
    );
  });

  testWidgets('"Registrate" lleva al registro', (tester) async {
    await tester.pumpWidget(
      app(LoginScreen(auth: authDePrueba((_) async => json({})))),
    );

    await tester.ensureVisible(find.text('Registrate'));
    await tester.tap(find.text('Registrate'));
    await tester.pumpAndSettle();

    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.text('Creá tu cuenta'), findsOneWidget);
  });
}
