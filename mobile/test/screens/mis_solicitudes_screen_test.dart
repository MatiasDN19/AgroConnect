import 'package:agroconnect/screens/publicaciones/publicacion_detail_screen.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:agroconnect/screens/solicitudes/mis_solicitudes_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/solicitudes_compra_service.dart';
import 'package:agroconnect/widgets/publicacion_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

/// Una solicitud enviada como la manda SolicitudCompraResource: el teléfono
/// del productor, solo si la aceptó.
Map<String, dynamic> _enviada(
  int id, {
  String estado = 'pendiente',
  String? mensaje,
  bool socio = false,
  bool sinPublicacion = false,
}) => {
  'id': id,
  'publicacion_id': 50 + id,
  'usuario_id': 4,
  'cantidad': 2,
  'mensaje': mensaje,
  'estado': estado,
  'created_at': '2026-12-01T13:00:00.000000Z',
  'updated_at': '2026-12-02T13:00:00.000000Z',
  'publicacion': sinPublicacion
      ? null
      : {
          'id': 50 + id,
          'titulo': 'Miel pura $id',
          'precio': '4000.00',
          'unidad': 'frasco',
          'portada': 'http://localhost/storage/publicaciones/x.jpg',
          'fotos': [],
        },
  if (!sinPublicacion)
    'productor': {
      'id': 9,
      'name': 'Don Ramón',
      'socio_validado': socio,
      if (estado == 'aceptada') 'telefono': '0370 15-420-2022',
    },
};

/// Servidor falso de enviadas: de a 15, como la API. El detalle de la
/// publicación responde lo mínimo para poder abrirlo. Cancelar le cambia el
/// estado de verdad; las de [yaRespondidas] el productor las aceptó mientras
/// tanto: la API no deja cancelarlas (422) y al recargar vienen aceptadas.
({
  SolicitudesCompraService servicio,
  PublicacionesService publicaciones,
  List<http.Request> pedidos,
})
_servidor(
  List<Map<String, dynamic>> enviadas, {
  Set<int> yaRespondidas = const {},
}) {
  final pedidos = <http.Request>[];
  final cliente = MockClient((pedido) async {
    pedidos.add(pedido);
    final ruta = pedido.url.path;
    final cancelar = RegExp(r'/solicitudes-compra/(\d+)/cancelar$')
        .firstMatch(ruta);
    if (cancelar != null && pedido.method == 'PATCH') {
      final id = int.parse(cancelar.group(1)!);
      final i = enviadas.indexWhere((e) => e['id'] == id);
      if (yaRespondidas.contains(id)) {
        enviadas[i] = _enviada(id, estado: 'aceptada');
        const motivo =
            'Solo se pueden cancelar solicitudes en estado pendiente.';
        return json({
          'message': motivo,
          'errors': {
            'estado': [motivo],
          },
        }, 422);
      }
      enviadas[i] = {...enviadas[i], 'estado': 'cancelada'};
      return json({
        'data': {
          'id': id,
          'estado': 'cancelada',
          'created_at': '2026-12-01T13:00:00.000000Z',
        },
      });
    }
    if (ruta.endsWith('/solicitudes-compra/enviadas')) {
      final pagina = int.parse(pedido.url.queryParameters['page'] ?? '1');
      return json({
        'data': enviadas.skip((pagina - 1) * 15).take(15).toList(),
        'meta': {'per_page': 15, 'total': enviadas.length},
      });
    }
    final detalle = RegExp(r'/publicaciones/(\d+)$').firstMatch(ruta);
    if (detalle != null) {
      final id = int.parse(detalle.group(1)!);
      return json({
        'data': {
          'id': id,
          'titulo': 'Miel pura ${id - 50}',
          'descripcion': '',
          'precio': '4000.00',
          'unidad': 'frasco',
          'stock': 10,
          'estado': 'activa',
          'usuario': {'id': 9, 'name': 'Don Ramón', 'socio_validado': false},
          'categoria': {'id': 1, 'nombre': 'Almacén'},
          'fotos': [],
          'resenas': [],
        },
      });
    }
    if (ruta.endsWith('/resenas')) return json({'data': []});
    return json({'message': 'No encontrado'}, 404);
  });
  final api = ApiClient(
    cliente: cliente,
    tokens: TokensEnMemoria('1|abc'),
    baseUrl: 'http://api.test/api',
  );
  return (
    servicio: SolicitudesCompraService(api: api),
    publicaciones: PublicacionesService(api: api),
    pedidos: pedidos,
  );
}

Widget _pantalla(
  SolicitudesCompraService servicio, [
  PublicacionesService? publicaciones,
]) => app(
  MisSolicitudesScreen(
    servicio: servicio,
    publicaciones: publicaciones,
    usuario: usuarioDePrueba(4),
  ),
);

void main() {
  testWidgets('muestra cada una con su estado, productor y mensaje', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([
      _enviada(3, mensaje: 'Paso el viernes.', socio: true),
      _enviada(2, estado: 'rechazada'),
      _enviada(1, estado: 'cancelada'),
    ]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(find.text('Miel pura 3'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text('Rechazada'), findsOneWidget);
    expect(find.text('Cancelada'), findsOneWidget);
    expect(find.textContaining('Don Ramón'), findsNWidgets(3));
    expect(find.byType(InsigniaSocio), findsOneWidget);
    expect(find.textContaining('2 frasco'), findsNWidgets(3));
    expect(find.textContaining('Paso el viernes.'), findsOneWidget);
    // Sin aceptar, no hay contacto.
    expect(find.text('Escribir por WhatsApp'), findsNothing);
  });

  testWidgets('aceptada: aparece el WhatsApp del productor', (tester) async {
    comoCelular(tester);
    final s = _servidor([_enviada(1, estado: 'aceptada')]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(find.text('Aceptada'), findsOneWidget);
    expect(find.text('Escribir por WhatsApp'), findsOneWidget);
  });

  testWidgets('si se borró la publicación, lo dice y no se puede abrir', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([_enviada(1, sinPublicacion: true)]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(find.text('Publicación no disponible'), findsOneWidget);
    await tester.tap(find.text('Publicación no disponible'));
    await tester.pumpAndSettle();
    expect(find.byType(PublicacionDetailScreen), findsNothing);
  });

  testWidgets('tocar una abre la publicación', (tester) async {
    comoCelular(tester);
    final s = _servidor([_enviada(1)]);
    await tester.pumpWidget(_pantalla(s.servicio, s.publicaciones));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Miel pura 1'));
    await tester.pumpAndSettle();
    expect(s.pedidos.last.url.path, contains('/publicaciones/51'));
    final detalle = tester.widget<PublicacionDetailScreen>(
      find.byType(PublicacionDetailScreen),
    );
    expect(detalle.id, 51);
  });

  testWidgets('al bajar pide la página siguiente', (tester) async {
    comoCelular(tester);
    final s = _servidor([for (var i = 20; i >= 1; i--) _enviada(i)]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Miel pura 1'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      s.pedidos.map((p) => p.url.queryParameters['page']),
      containsAllInOrder(['1', '2']),
    );
  });

  testWidgets('sin solicitudes lo dice', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(_pantalla(_servidor([]).servicio));
    await tester.pumpAndSettle();

    expect(find.text('No enviaste ninguna solicitud todavía.'), findsOneWidget);
    expect(find.text('Ver publicaciones'), findsOneWidget);
  });

  group('cancelar (KAN-333)', () {
    testWidgets('solo las pendientes tienen el botón', (tester) async {
      comoCelular(tester);
      final s = _servidor([
        _enviada(3),
        _enviada(2, estado: 'aceptada'),
        _enviada(1, estado: 'rechazada'),
      ]);
      await tester.pumpWidget(_pantalla(s.servicio));
      await tester.pumpAndSettle();

      expect(find.text('Cancelar solicitud'), findsOneWidget);
    });

    testWidgets('confirma, la cancela y la tarjeta queda "Cancelada"', (
      tester,
    ) async {
      comoCelular(tester);
      final s = _servidor([_enviada(1, socio: true)]);
      await tester.pumpWidget(_pantalla(s.servicio));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar solicitud'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cancelar la solicitud?'), findsOneWidget);
      await tester.tap(find.text('Sí, cancelar'));
      await tester.pumpAndSettle();

      expect(s.pedidos.last.method, 'PATCH');
      expect(
        s.pedidos.last.url.path,
        endsWith('/solicitudes-compra/1/cancelar'),
      );
      expect(find.text('Cancelada'), findsOneWidget);
      expect(find.text('Pendiente'), findsNothing);
      expect(find.text('Cancelar solicitud'), findsNothing);
      expect(find.text('Cancelaste la solicitud.'), findsOneWidget);
      // No pierde los datos que la respuesta de cancelar no trae.
      expect(find.textContaining('Don Ramón'), findsOneWidget);
      expect(find.byType(InsigniaSocio), findsOneWidget);
    });

    testWidgets('"Volver" no cancela nada', (tester) async {
      comoCelular(tester);
      final s = _servidor([_enviada(1)]);
      await tester.pumpWidget(_pantalla(s.servicio));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar solicitud'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();

      expect(s.pedidos.where((p) => p.method == 'PATCH'), isEmpty);
      expect(find.text('Pendiente'), findsOneWidget);
    });

    testWidgets(
      'si el productor ya la respondió, avisa y muestra en qué quedó',
      (tester) async {
        comoCelular(tester);
        final s = _servidor([_enviada(1)], yaRespondidas: {1});
        await tester.pumpWidget(_pantalla(s.servicio));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cancelar solicitud'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sí, cancelar'));
        await tester.pumpAndSettle();

        expect(
          find.text('Solo se pueden cancelar solicitudes en estado pendiente.'),
          findsOneWidget,
        );
        expect(find.text('Aceptada'), findsOneWidget);
        expect(find.text('Cancelar solicitud'), findsNothing);
      },
    );
  });
}
