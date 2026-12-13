import 'package:agroconnect/screens/publicaciones/publicacion_detail_screen.dart';
import 'package:agroconnect/screens/solicitudes/mis_solicitudes_screen.dart';
import 'package:agroconnect/screens/solicitudes/solicitudes_recibidas_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:agroconnect/screens/alertas/alertas_screen.dart';
import 'package:agroconnect/services/alertas_service.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

/// Una alerta como la manda AlertaResource, de hace [antes].
Map<String, dynamic> _alerta(
  int id,
  String mensaje, {
  bool leida = false,
  String tipo = 'nueva_solicitud_compra',
  Duration antes = const Duration(hours: 2),
}) => {
  'id': id,
  'tipo': tipo,
  'mensaje': mensaje,
  'leida': leida,
  'created_at': DateTime.now().subtract(antes).toUtc().toIso8601String(),
};

/// Servidor falso de alertas: marcar cambia el estado de verdad. Con
/// [marcarFalla], los PATCH no andan (sin conexión).
({AlertasService servicio, List<http.Request> pedidos}) _servidor(
  List<Map<String, dynamic>> alertas, {
  bool marcarFalla = false,
}) {
  final pedidos = <http.Request>[];
  final cliente = MockClient((pedido) async {
    pedidos.add(pedido);
    final ruta = pedido.url.path;
    if (pedido.method == 'PATCH') {
      if (marcarFalla) throw http.ClientException('Connection refused');
      if (ruta.endsWith('/alertas/leidas')) {
        var marcadas = 0;
        for (final a in alertas) {
          if (a['leida'] != true) {
            a['leida'] = true;
            marcadas++;
          }
        }
        return json({'marcadas': marcadas});
      }
      final una = RegExp(r'/alertas/(\d+)/leida$').firstMatch(ruta);
      if (una != null) {
        final a = alertas.firstWhere(
          (a) => a['id'] == int.parse(una.group(1)!),
        );
        a['leida'] = true;
        return json({'data': a});
      }
    }
    if (ruta.endsWith('/alertas')) return json({'data': alertas});
    return json({'message': 'No encontrado'}, 404);
  });
  return (
    servicio: AlertasService(
      api: ApiClient(
        cliente: cliente,
        tokens: TokensEnMemoria('1|abc'),
        baseUrl: 'http://api.test/api',
      ),
    ),
    pedidos: pedidos,
  );
}

Widget _pantalla(AlertasService servicio) =>
    app(AlertasScreen(servicio: servicio));

/// El fondo de la tarjeta de una notificación (celeste = sin leer).
Color? _fondo(WidgetTester tester, String mensaje) => tester
    .widget<Card>(
      find.ancestor(of: find.text(mensaje), matching: find.byType(Card)),
    )
    .color;

const _celeste = Color(0xFFF0F9FF);

void main() {
  testWidgets('en orden, con hace cuánto y las no leídas resaltadas', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([
      _alerta(2, 'Ana te pidió 3 kg de tomate.'),
      _alerta(
        1,
        'Te dejaron una reseña.',
        leida: true,
        tipo: 'nueva_resena',
        antes: const Duration(days: 3),
      ),
    ]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.text('Tenés 1 sin leer.'), findsOneWidget);
    expect(find.text('hace 2 horas'), findsOneWidget);
    expect(find.text('hace 3 días'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Ana te pidió 3 kg de tomate.')).dy,
      lessThan(tester.getTopLeft(find.text('Te dejaron una reseña.')).dy),
    );
    expect(_fondo(tester, 'Ana te pidió 3 kg de tomate.'), _celeste);
    expect(_fondo(tester, 'Te dejaron una reseña.'), Colors.white);
    expect(find.bySemanticsLabel(RegExp('Sin leer')), findsOneWidget);
  });

  testWidgets('tocar una no leída la marca como leída', (tester) async {
    comoCelular(tester);
    final s = _servidor([
      _alerta(2, 'Ana te pidió 3 kg de tomate.', tipo: 'otra_cosa'),
      _alerta(1, 'Te dejaron una reseña.', tipo: 'nueva_resena'),
    ]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ana te pidió 3 kg de tomate.'));
    await tester.pumpAndSettle();

    expect(s.pedidos.last.method, 'PATCH');
    expect(s.pedidos.last.url.path, endsWith('/alertas/2/leida'));
    expect(_fondo(tester, 'Ana te pidió 3 kg de tomate.'), Colors.white);
    expect(find.text('Tenés 1 sin leer.'), findsOneWidget);

    // Una ya leída no manda nada.
    final antes = s.pedidos.length;
    await tester.tap(find.text('Ana te pidió 3 kg de tomate.'));
    await tester.pumpAndSettle();
    expect(s.pedidos.length, antes);
  });

  testWidgets('si no se puede marcar, vuelve a quedar sin leer y avisa', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([
      _alerta(1, 'Ana te pidió 3 kg de tomate.', tipo: 'otra_cosa'),
    ], marcarFalla: true);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ana te pidió 3 kg de tomate.'));
    await tester.pumpAndSettle();

    expect(_fondo(tester, 'Ana te pidió 3 kg de tomate.'), _celeste);
    expect(
      find.text('No pudimos marcarla como leída. Probá de nuevo.'),
      findsOneWidget,
    );
  });

  testWidgets('"Marcar todas como leídas" las marca y deja al día', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([
      _alerta(3, 'Ana te pidió 3 kg de tomate.'),
      _alerta(2, 'Aceptaron tu solicitud.', tipo: 'solicitud_compra_aceptada'),
      _alerta(1, 'Te dejaron una reseña.', leida: true),
    ]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(find.text('Tenés 2 sin leer.'), findsOneWidget);
    await tester.tap(find.text('Marcar todas como leídas'));
    await tester.pumpAndSettle();

    expect(s.pedidos.last.url.path, endsWith('/alertas/leidas'));
    expect(find.text('Estás al día.'), findsOneWidget);
    expect(find.text('Marcar todas como leídas'), findsNothing);
    expect(find.text('Marcamos 2 notificaciones como leídas.'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Sin leer')), findsNothing);
  });

  testWidgets('si "marcar todas" falla, quedan como estaban', (tester) async {
    comoCelular(tester);
    final s = _servidor([
      _alerta(2, 'Ana te pidió 3 kg de tomate.'),
      _alerta(1, 'Te dejaron una reseña.'),
    ], marcarFalla: true);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Marcar todas como leídas'));
    await tester.pumpAndSettle();

    expect(find.text('Tenés 2 sin leer.'), findsOneWidget);
    expect(
      find.text('No pudimos marcar las notificaciones. Probá de nuevo.'),
      findsOneWidget,
    );
  });

  testWidgets('todas leídas: al día y sin el botón', (tester) async {
    comoCelular(tester);
    final s = _servidor([_alerta(1, 'Te dejaron una reseña.', leida: true)]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(find.text('Estás al día.'), findsOneWidget);
    expect(find.text('Marcar todas como leídas'), findsNothing);
  });

  testWidgets('sin notificaciones lo dice', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(_pantalla(_servidor([]).servicio));
    await tester.pumpAndSettle();

    expect(find.text('No tenés notificaciones.'), findsOneWidget);
  });

  group('a dónde lleva cada una (KAN-345)', () {
    // Las pantallas que se abren leen el token guardado del celular.
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    Future<void> tocar(
      WidgetTester tester,
      String tipo, {
      int? publicacionId,
    }) async {
      comoCelular(tester);
      final s = _servidor([
        {
          ..._alerta(1, 'Pasó algo.', tipo: tipo),
          'publicacion_id': publicacionId,
        },
      ]);
      await tester.pumpWidget(_pantalla(s.servicio));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pasó algo.'));
      await tester.pumpAndSettle();
      expect(s.pedidos.last.url.path, endsWith('/alertas/1/leida'));
    }

    for (final (tipo, pantalla) in [
      ('nueva_solicitud_compra', SolicitudesRecibidasScreen),
      ('solicitud_compra_cancelada', SolicitudesRecibidasScreen),
      ('solicitud_compra_aceptada', MisSolicitudesScreen),
      ('solicitud_compra_rechazada', MisSolicitudesScreen),
      ('nueva_resena', PublicacionDetailScreen),
      ('denuncia_resuelta', PublicacionDetailScreen),
    ]) {
      testWidgets('$tipo abre $pantalla', (tester) async {
        await tocar(tester, tipo, publicacionId: 5);
        expect(find.byType(pantalla), findsOneWidget);
      });
    }

    testWidgets('sin publicación, solo se marca', (tester) async {
      await tocar(tester, 'nueva_resena');
      expect(find.byType(AlertasScreen), findsOneWidget);
      expect(find.text('Estás al día.'), findsOneWidget);
    });
  });
}
