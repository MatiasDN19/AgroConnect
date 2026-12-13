import 'package:agroconnect/screens/solicitudes/solicitudes_recibidas_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/solicitudes_compra_service.dart';
import 'package:agroconnect/widgets/hoja_responder_solicitud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

/// Una solicitud como la manda SolicitudCompraResource: el teléfono y el
/// email del comprador, solo si está aceptada.
Map<String, dynamic> _solicitud(
  int id, {
  String estado = 'pendiente',
  String? mensaje = 'Lo paso a buscar el sábado.',
}) => {
  'id': id,
  'publicacion_id': 50 + id,
  'usuario_id': 7,
  'cantidad': 3,
  'mensaje': mensaje,
  'estado': estado,
  'created_at': '2026-12-01T13:00:00.000000Z',
  'updated_at': '2026-12-02T13:00:00.000000Z',
  'publicacion': {
    'id': 50 + id,
    'titulo': 'Tomate perita $id',
    'precio': '1500.00',
    'unidad': 'kg',
  },
  'comprador': {
    'id': 7,
    'name': 'Ana López',
    if (estado == 'aceptada') ...{
      'email': 'ana@ejemplo.com',
      'telefono': '0370 15-420-2022',
    },
  },
};

/// Servidor falso de solicitudes recibidas: filtra por `estado` como la API
/// y el PATCH les cambia el estado de verdad. Con [sinStock], aceptar falla
/// como cuando no alcanza el stock.
({SolicitudesCompraService servicio, List<http.Request> pedidos}) _servidor(
  Map<int, String> estados, {
  bool sinStock = false,
}) {
  final pedidos = <http.Request>[];
  final cliente = MockClient((pedido) async {
    pedidos.add(pedido);
    final ruta = pedido.url.path;
    if (ruta.endsWith('/solicitudes-compra/recibidas')) {
      final estado = pedido.url.queryParameters['estado'];
      final ids = estados.keys.where((id) => estados[id] == estado).toList()
        ..sort((a, b) => b - a);
      return json({
        'data': [for (final id in ids) _solicitud(id, estado: estado!)],
        'meta': {'per_page': 15, 'total': ids.length},
      });
    }
    final responder = RegExp(r'/solicitudes-compra/(\d+)$').firstMatch(ruta);
    if (responder != null && pedido.method == 'PATCH') {
      final id = int.parse(responder.group(1)!);
      final nuevo = pedido.body.contains('aceptada') ? 'aceptada' : 'rechazada';
      if (sinStock && nuevo == 'aceptada') {
        return json({
          'message': 'No hay stock suficiente: quedan 2.',
          'errors': {
            'estado': ['No hay stock suficiente: quedan 2.'],
          },
        }, 422);
      }
      estados[id] = nuevo;
      return json({'data': _solicitud(id, estado: nuevo)});
    }
    return json({'message': 'No encontrado'}, 404);
  });
  return (
    servicio: SolicitudesCompraService(
      api: ApiClient(
        cliente: cliente,
        tokens: TokensEnMemoria('1|abc'),
        baseUrl: 'http://api.test/api',
      ),
    ),
    pedidos: pedidos,
  );
}

Widget _pantalla(SolicitudesCompraService servicio) =>
    app(SolicitudesRecibidasScreen(servicio: servicio));

void main() {
  testWidgets('las pendientes muestran quién pide, cuánto y su mensaje', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor({1: 'pendiente', 2: 'aceptada'});
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(s.pedidos.single.url.queryParameters['estado'], 'pendiente');
    expect(find.text('Tomate perita 1'), findsOneWidget);
    expect(find.text('Tomate perita 2'), findsNothing);
    expect(find.textContaining('Ana López'), findsOneWidget);
    expect(find.textContaining('3 kg'), findsOneWidget);
    expect(find.textContaining('4.500,00'), findsOneWidget);
    expect(find.text('Lo paso a buscar el sábado.'), findsOneWidget);
    expect(find.text('Aceptar'), findsOneWidget);
    expect(find.text('Rechazar'), findsOneWidget);
  });

  testWidgets('aceptar confirma, la saca de pendientes y da el contacto', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor({1: 'pendiente'});
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Aceptar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.byType(HojaResponderSolicitud), findsOneWidget);
    expect(find.text('¿Aceptar la solicitud de compra?'), findsOneWidget);
    expect(find.textContaining('del stock de la publicación'), findsOneWidget);

    await tester.tap(find.text('Sí, aceptar'));
    await tester.pumpAndSettle();

    expect(s.pedidos.last.method, 'PATCH');
    expect(s.pedidos.last.body, contains('"estado":"aceptada"'));
    expect(find.text('No tenés solicitudes pendientes.'), findsOneWidget);
    expect(find.textContaining('Aceptaste la solicitud'), findsOneWidget);

    await tester.tap(find.text('Aceptadas'));
    await tester.pumpAndSettle();
    expect(s.pedidos.last.url.queryParameters['estado'], 'aceptada');
    expect(
      find.text('Contacto para coordinar la entrega y el pago'),
      findsOneWidget,
    );
    expect(find.text('0370 15-420-2022'), findsOneWidget);
    expect(find.text('ana@ejemplo.com'), findsOneWidget);
    expect(find.text('Escribirle por WhatsApp'), findsOneWidget);
  });

  testWidgets('rechazar la pasa a "Rechazadas"', (tester) async {
    comoCelular(tester);
    final s = _servidor({1: 'pendiente'});
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Rechazar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rechazar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Rechazar la solicitud de compra?'), findsOneWidget);
    expect(find.textContaining('del stock'), findsNothing);
    await tester.tap(find.text('Sí, rechazar'));
    await tester.pumpAndSettle();

    expect(find.text('Rechazaste la solicitud.'), findsOneWidget);
    await tester.ensureVisible(find.text('Rechazadas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rechazadas'));
    await tester.pumpAndSettle();
    expect(find.text('Tomate perita 1'), findsOneWidget);
    expect(
      find.text('La rechazaste el 2 de diciembre de 2026.'),
      findsOneWidget,
    );
    expect(find.text('Aceptar'), findsNothing);
  });

  testWidgets('si no alcanza el stock lo avisa y no deja reintentar', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor({1: 'pendiente'}, sinStock: true);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Aceptar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, aceptar'));
    await tester.pumpAndSettle();

    expect(find.text('No hay stock suficiente: quedan 2.'), findsOneWidget);
    final boton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Sí, aceptar'),
    );
    expect(boton.onPressed, isNull);

    // Al cerrar, la lista se vuelve a pedir por si cambió algo.
    final antes = s.pedidos.length;
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(s.pedidos.length, antes + 1);
    expect(find.text('Tomate perita 1'), findsOneWidget);
  });

  testWidgets('sin solicitudes lo dice en cada pestaña', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(_pantalla(_servidor({}).servicio));
    await tester.pumpAndSettle();

    expect(find.text('No tenés solicitudes pendientes.'), findsOneWidget);
    await tester.tap(find.text('Aceptadas'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no aceptaste solicitudes.'), findsOneWidget);
  });

  testWidgets('las que canceló el comprador tienen su pestaña', (tester) async {
    comoCelular(tester);
    final s = _servidor({1: 'cancelada'});
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Canceladas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canceladas'));
    await tester.pumpAndSettle();
    expect(s.pedidos.last.url.queryParameters['estado'], 'cancelada');
    expect(
      find.text('El comprador la canceló el 2 de diciembre de 2026.'),
      findsOneWidget,
    );
    expect(find.text('Aceptar'), findsNothing);
  });
}
