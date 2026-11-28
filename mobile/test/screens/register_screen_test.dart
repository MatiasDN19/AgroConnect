import 'dart:convert';

import 'package:agroconnect/screens/auth/register_screen.dart';
import 'package:agroconnect/utils/validaciones.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';

void main() {
  final campos = find.byType(TextField);

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto));
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
  }

  Future<void> completar(
    WidgetTester tester, {
    String confirmacion = 'campo2026',
  }) async {
    await tester.enterText(campos.at(0), 'Juana Pérez');
    await tester.enterText(campos.at(1), 'juana@ejemplo.com');
    await tester.enterText(campos.at(2), 'campo2026');
    await tester.enterText(campos.at(3), confirmacion);
    await tester.pump();
  }

  testWidgets('sin elegir rol no se envía y pide elegirlo (KAN-85)', (
    tester,
  ) async {
    var pedidos = 0;
    final auth = authDePrueba((_) async {
      pedidos++;
      return json({});
    });
    await tester.pumpWidget(
      app(RegisterScreen(auth: auth, alIngresar: pantallaApp)),
    );

    await completar(tester);
    await tocar(tester, 'Crear mi cuenta');

    expect(find.text(Mensajes.rol), findsOneWidget);
    expect(pedidos, 0);
  });

  testWidgets('las contraseñas tienen que coincidir', (tester) async {
    await tester.pumpWidget(
      app(RegisterScreen(auth: authDePrueba((_) async => json({})))),
    );

    await tocar(tester, 'Comprador');
    await completar(tester, confirmacion: 'campo2025');
    await tocar(tester, 'Crear mi cuenta');

    expect(find.text(Mensajes.confirmacion), findsOneWidget);
  });

  testWidgets('la lista de la contraseña se va tildando', (tester) async {
    await tester.pumpWidget(
      app(RegisterScreen(auth: authDePrueba((_) async => json({})))),
    );

    await tester.enterText(campos.at(2), 'campo');
    await tester.pump();
    expect(find.bySemanticsLabel('Una letra (cumplido)'), findsOneWidget);
    expect(find.bySemanticsLabel('Un número (falta)'), findsOneWidget);

    await tester.enterText(campos.at(2), 'Campo2026');
    await tester.pump();
    expect(find.bySemanticsLabel('Un número (cumplido)'), findsOneWidget);
    expect(find.text('Seguridad: Buena'), findsOneWidget);
  });

  testWidgets('con todo bien crea la cuenta con el rol elegido y entra', (
    tester,
  ) async {
    late http.Request enviado;
    final auth = authDePrueba((pedido) async {
      enviado = pedido;
      return json({
        'token': '2|xyz',
        'user': {
          'id': 9,
          'name': 'Juana Pérez',
          'email': 'juana@ejemplo.com',
          'rol': 'productor',
        },
      }, 201);
    });
    await tester.pumpWidget(
      app(RegisterScreen(auth: auth, alIngresar: pantallaApp)),
    );

    await tocar(tester, 'Productor');
    await completar(tester);
    await tocar(tester, 'Crear mi cuenta');

    expect(jsonDecode(enviado.body)['rol'], 'productor');
    expect(find.text('App de Juana Pérez'), findsOneWidget);
  });

  testWidgets('email ya registrado: el error del servidor bajo el email', (
    tester,
  ) async {
    final auth = authDePrueba(
      (_) async => json({
        'message': 'El correo electrónico ya está en uso.',
        'errors': {
          'email': ['El correo electrónico ya está en uso.'],
        },
      }, 422),
    );
    await tester.pumpWidget(
      app(RegisterScreen(auth: auth, alIngresar: pantallaApp)),
    );

    await tocar(tester, 'Comprador');
    await completar(tester);
    await tocar(tester, 'Crear mi cuenta');

    expect(find.text('El correo electrónico ya está en uso.'), findsOneWidget);
  });
}
