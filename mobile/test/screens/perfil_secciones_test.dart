import 'dart:convert' show jsonDecode;

import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/screens/perfil/perfil_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/perfil_service.dart';
import 'package:agroconnect/widgets/publicacion_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

const _productor = Usuario(
  id: 2,
  nombre: 'Juana Pérez',
  email: 'juana@ejemplo.com',
  rol: Roles.productor,
);

/// Guarda los cambios como la API. Con [falla], contesta un error.
({PerfilService servicio, List<http.Request> pedidos}) _servidor({
  bool falla = false,
}) {
  final datos = <String, dynamic>{
    'id': 2,
    'name': 'Juana Pérez',
    'email': 'juana@ejemplo.com',
    'rol': 'productor',
  };
  final pedidos = <http.Request>[];
  final cliente = MockClient((pedido) async {
    pedidos.add(pedido);
    if (falla) return json({'message': 'Server Error'}, 500);
    datos.addAll(jsonDecode(pedido.body) as Map<String, dynamic>);
    if (pedido.url.path.endsWith('/perfil/socio')) {
      datos['socio_validado'] = false;
    }
    return json({'data': datos});
  });
  return (
    servicio: PerfilService(
      api: ApiClient(
        cliente: cliente,
        tokens: TokensEnMemoria('1|abc'),
        baseUrl: 'http://api.test/api',
      ),
    ),
    pedidos: pedidos,
  );
}

Future<void> _abrir(
  WidgetTester tester,
  PerfilService servicio, {
  Usuario usuario = _productor,
  ValueChanged<Usuario>? alCambiar,
}) async {
  comoCelular(tester);
  await tester.pumpWidget(
    app(
      PerfilScreen(
        usuario: usuario,
        servicio: servicio,
        alCambiar: alCambiar,
        alCerrarSesion: () {},
        alEliminarCuenta: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tocar(WidgetTester tester, Finder que) async {
  await tester.ensureVisible(que);
  await tester.pumpAndSettle();
  await tester.tap(que);
  await tester.pumpAndSettle();
}

Map<String, dynamic> _cuerpo(http.Request pedido) =>
    jsonDecode(pedido.body) as Map<String, dynamic>;

void main() {
  testWidgets('teléfono (KAN-88): avisa si sirve para WhatsApp y lo guarda', (
    tester,
  ) async {
    final s = _servidor();
    Usuario? nuevo;
    await _abrir(tester, s.servicio, alCambiar: (u) => nuevo = u);

    final campo = find.byType(TextField).first;
    await tester.enterText(campo, '123');
    await tester.pump();
    expect(find.textContaining('No lo reconocemos'), findsOneWidget);
    await tester.enterText(campo, '3718 123456');
    await tester.pump();
    expect(find.textContaining('por WhatsApp.'), findsOneWidget);

    await _tocar(tester, find.text('Guardar teléfono'));
    expect(s.pedidos.single.method, 'PATCH');
    expect(_cuerpo(s.pedidos.single), {
      'name': 'Juana Pérez',
      'email': 'juana@ejemplo.com',
      'telefono': '3718 123456',
    });
    expect(nuevo?.telefono, '3718 123456');
    expect(find.text('Guardamos tu teléfono.'), findsOneWidget);
  });

  testWidgets('avisos por mail (KAN-143): se apagan al tocar', (tester) async {
    final s = _servidor();
    Usuario? nuevo;
    await _abrir(tester, s.servicio, alCambiar: (u) => nuevo = u);

    await _tocar(tester, find.byType(Switch));
    expect(_cuerpo(s.pedidos.single)['notificar_por_mail'], false);
    expect(nuevo?.avisosPorMail, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('avisos por mail: si falla, el interruptor vuelve', (
    tester,
  ) async {
    await _abrir(tester, _servidor(falla: true).servicio);

    await _tocar(tester, find.byType(Switch));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  group('socio (KAN-136)', () {
    testWidgets('manda el número y queda pendiente', (tester) async {
      final s = _servidor();
      await _abrir(tester, s.servicio);

      await tester.enterText(find.byType(TextField).last, 'S-104');
      await _tocar(tester, find.text('Solicitar validación'));

      expect(s.pedidos.single.url.path, endsWith('/perfil/socio'));
      expect(_cuerpo(s.pedidos.single), {'numero_socio': 'S-104'});
      expect(find.textContaining('Pendiente:'), findsOneWidget);
    });

    testWidgets('validado: insignia, y avisa antes de cambiar el número', (
      tester,
    ) async {
      await _abrir(
        tester,
        _servidor().servicio,
        usuario: const Usuario(
          id: 2,
          nombre: 'Juana Pérez',
          email: 'juana@ejemplo.com',
          rol: Roles.productor,
          numeroSocio: 'S-104',
          socioValidado: true,
        ),
      );

      expect(find.byType(InsigniaSocio), findsNWidgets(2));
      expect(find.text('Guardar número'), findsNothing);
      await _tocar(tester, find.text('Cambiar número'));
      expect(
        find.textContaining('dejás de figurar como socio'),
        findsOneWidget,
      );
    });

    testWidgets('el comprador no la ve', (tester) async {
      await _abrir(tester, _servidor().servicio, usuario: usuarioDePrueba(4)!);
      expect(find.text('Número de socio'), findsNothing);
    });
  });
}
