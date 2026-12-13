import 'dart:convert';

import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/screens/perfil/eliminar_cuenta_screen.dart';
import 'package:agroconnect/screens/perfil/perfil_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

const _productora = Usuario(
  id: 4,
  nombre: 'Juana Benítez',
  email: 'juana@ejemplo.com',
  rol: Roles.productor,
);

/// Abre la pantalla de eliminar con un servidor que responde [alBorrar] al
/// DELETE /api/user.
Future<({List<http.Request> pedidos, TokensEnMemoria tokens})> _abrir(
  WidgetTester tester,
  http.Response Function() alBorrar,
) async {
  comoCelular(tester);
  final pedidos = <http.Request>[];
  final tokens = TokensEnMemoria('1|abc');
  final auth = authDePrueba((pedido) async {
    pedidos.add(pedido);
    return alBorrar();
  }, tokens: tokens);
  await tester.pumpWidget(app(EliminarCuentaScreen(auth: auth)));
  await tester.pumpAndSettle();
  return (pedidos: pedidos, tokens: tokens);
}

Future<void> _confirmar(WidgetTester tester, {String contrasena = ''}) async {
  final boton = find.text('Eliminar mi cuenta definitivamente');
  await tester.scrollUntilVisible(
    boton,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  if (contrasena.isNotEmpty) {
    await tester.enterText(find.byType(TextField), contrasena);
  }
  await tester.tap(boton);
  await tester.pumpAndSettle();
}

void main() {
  group('Mi perfil (KAN-366)', () {
    testWidgets('muestra los datos de la cuenta y deja cerrar sesión', (
      tester,
    ) async {
      comoCelular(tester);
      var cerro = false;
      await tester.pumpWidget(
        app(
          PerfilScreen(
            usuario: _productora,
            alCerrarSesion: () => cerro = true,
            alEliminarCuenta: () {},
          ),
        ),
      );

      expect(find.text('Juana Benítez'), findsOneWidget);
      expect(find.text('juana@ejemplo.com'), findsOneWidget);
      expect(find.text('Productor'), findsOneWidget);
      expect(find.text('JB'), findsOneWidget);

      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      expect(cerro, isTrue);
    });

    testWidgets('si vuelve de eliminar sin eliminar, no avisa nada', (
      tester,
    ) async {
      comoCelular(tester);
      var eliminada = false;
      await tester.pumpWidget(
        app(
          PerfilScreen(
            usuario: _productora,
            alCerrarSesion: () {},
            alEliminarCuenta: () => eliminada = true,
          ),
        ),
      );
      await tester.ensureVisible(find.text('Eliminar mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar mi cuenta'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Cancelar'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.byType(PerfilScreen), findsOneWidget);
      expect(eliminada, isFalse);
    });
  });

  group('eliminar la cuenta (KAN-366)', () {
    testWidgets('explica qué se borra antes de pedir la contraseña', (
      tester,
    ) async {
      await _abrir(tester, () => json({}));

      expect(find.textContaining('No se puede deshacer'), findsOneWidget);
      expect(find.text('Tus publicaciones, con sus fotos.'), findsOneWidget);
      expect(find.textContaining('14 días'), findsOneWidget);
    });

    testWidgets('sin contraseña no manda nada', (tester) async {
      final s = await _abrir(tester, () => json({}));
      await _confirmar(tester);

      expect(
        find.text('Ingresá tu contraseña para confirmar la eliminación.'),
        findsOneWidget,
      );
      expect(s.pedidos, isEmpty);
    });

    testWidgets('contraseña incorrecta: el error queda en el campo', (
      tester,
    ) async {
      final s = await _abrir(
        tester,
        () => json({
          'message': 'La contraseña ingresada es incorrecta.',
          'errors': {
            'password': ['La contraseña ingresada es incorrecta.'],
          },
        }, 422),
      );
      await _confirmar(tester, contrasena: 'equivocada');

      expect(s.pedidos.single.method, 'DELETE');
      expect(jsonDecode(s.pedidos.single.body), {'password': 'equivocada'});
      expect(
        find.text('La contraseña ingresada es incorrecta.'),
        findsOneWidget,
      );
      expect(find.byType(EliminarCuentaScreen), findsOneWidget);
      expect(await s.tokens.leer(), '1|abc'); // la sesión sigue
    });

    testWidgets('el único admin activo no puede: muestra el motivo', (
      tester,
    ) async {
      await _abrir(
        tester,
        () => json({
          'message':
              'No podés eliminar tu cuenta porque sos el único administrador '
              'activo de la plataforma.',
          'code': 'ultimo_administrador',
        }, 403),
      );
      await _confirmar(tester, contrasena: 'secreta123');

      expect(
        find.textContaining('sos el único administrador activo'),
        findsOneWidget,
      );
      expect(find.byType(EliminarCuentaScreen), findsOneWidget);
    });
  });
}
