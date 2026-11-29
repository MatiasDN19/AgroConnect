import 'package:agroconnect/screens/favoritos/favoritos_screen.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_detail_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:agroconnect/widgets/publicacion_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

Map<String, dynamic> _pub(int id, {String estado = 'activa'}) => {
  'id': id,
  'titulo': 'Producto $id',
  'descripcion': '',
  'precio': '1500.00',
  'unidad': 'kg',
  'stock': 10,
  'estado': estado,
  'es_favorito': true,
  'usuario': {'id': 9, 'name': 'Don Ramón', 'socio_validado': false},
  'categoria': {'id': 1, 'nombre': 'Verduras'},
  'fotos': [],
};

/// Servidor falso de favoritos como la API: de la publicación más nueva a la
/// más vieja, de a 12. Guardar y sacar cambian la lista de verdad, así se
/// puede probar que la paginación no se saltea ninguna. [sacarFalla] hace
/// que el DELETE no ande.
({PublicacionesService servicio, List<http.Request> pedidos, Set<int> ids})
_servidor(
  Iterable<int> ids, {
  Map<int, String> estados = const {},
  bool sacarFalla = false,
}) {
  final guardadas = {...ids};
  final pedidos = <http.Request>[];
  final cliente = MockClient((pedido) async {
    pedidos.add(pedido);
    final ruta = pedido.url.path;
    final favorito = RegExp(r'/publicaciones/(\d+)/favorito$').firstMatch(ruta);
    if (favorito != null) {
      final id = int.parse(favorito.group(1)!);
      if (pedido.method == 'DELETE') {
        if (sacarFalla) throw http.ClientException('Connection refused');
        guardadas.remove(id);
      } else {
        guardadas.add(id);
      }
      return json({'es_favorito': pedido.method != 'DELETE'});
    }
    if (ruta.endsWith('/favoritos')) {
      final orden = guardadas.toList()..sort((a, b) => b - a);
      final pagina = int.parse(pedido.url.queryParameters['page'] ?? '1');
      final desde = (pagina - 1) * 12;
      return json({
        'data': [
          for (final id in orden.skip(desde).take(12))
            _pub(id, estado: estados[id] ?? 'activa'),
        ],
        'meta': {
          'current_page': pagina,
          'last_page': (orden.length / 12).ceil().clamp(1, 999),
          'per_page': 12,
          'total': orden.length,
        },
      });
    }
    final detalle = RegExp(r'/publicaciones/(\d+)$').firstMatch(ruta);
    if (detalle != null) {
      final id = int.parse(detalle.group(1)!);
      return json({
        'data': {
          ..._pub(id),
          'es_favorito': guardadas.contains(id),
          'resenas': [],
        },
      });
    }
    if (ruta.endsWith('/resenas')) return json({'data': []});
    return json({'message': 'No encontrado'}, 404);
  });
  return (
    servicio: PublicacionesService(
      api: ApiClient(
        cliente: cliente,
        tokens: TokensEnMemoria('1|abc'),
        baseUrl: 'http://api.test/api',
      ),
    ),
    pedidos: pedidos,
    ids: guardadas,
  );
}

Widget _pantalla(PublicacionesService servicio) =>
    app(FavoritosScreen(servicio: servicio, usuario: usuarioDePrueba(4)));

void main() {
  testWidgets('muestra cuántas hay y marca las que ya no están disponibles', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([3, 2, 1], estados: {2: 'vendida', 1: 'pausada'});
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    expect(find.text('3 publicaciones guardadas'), findsOneWidget);
    expect(find.byType(PublicacionCard), findsNWidgets(3));
    expect(find.text('Vendida'), findsOneWidget);
    expect(find.text('Pausada'), findsOneWidget);
    expect(find.byTooltip('Sacar de favoritos'), findsNWidgets(3));
  });

  testWidgets('sin favoritos lo dice y lleva al inicio', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(_pantalla(_servidor([]).servicio));
    await tester.pumpAndSettle();

    expect(find.text('Todavía no guardaste publicaciones.'), findsOneWidget);
    expect(find.text('Ir al inicio'), findsOneWidget);
    expect(find.textContaining('guardada'), findsNothing);
  });

  testWidgets('sacar una la quita de la lista y "Deshacer" la vuelve a poner', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([3, 2, 1]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Sacar de favoritos').at(1)); // Producto 2
    await tester.pumpAndSettle();

    expect(find.text('Producto 2'), findsNothing);
    expect(find.text('2 publicaciones guardadas'), findsOneWidget);
    expect(s.pedidos.last.method, 'DELETE');
    expect(s.ids, {3, 1});
    expect(find.text('Sacaste "Producto 2" de tus favoritos.'), findsOneWidget);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();

    expect(s.pedidos.last.method, 'POST');
    expect(s.ids, {3, 2, 1});
    expect(find.text('3 publicaciones guardadas'), findsOneWidget);
    // Vuelve a su lugar, en el medio.
    final titulos = tester
        .widgetList<PublicacionCard>(find.byType(PublicacionCard))
        .map((c) => c.publicacion.titulo);
    expect(titulos, ['Producto 3', 'Producto 2', 'Producto 1']);
  });

  testWidgets('si no se puede sacar, vuelve a su lugar y avisa', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([2, 1], sacarFalla: true);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Sacar de favoritos').first);
    await tester.pumpAndSettle();

    expect(find.text('Producto 2'), findsOneWidget);
    expect(find.text('2 publicaciones guardadas'), findsOneWidget);
    expect(
      find.text('No pudimos conectarnos. Revisá tu conexión y probá de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('Deshacer'), findsNothing);
  });

  testWidgets(
    'después de sacar una, la página siguiente no se saltea ninguna',
    (tester) async {
      comoCelular(tester);
      // 14 favoritos: la primera página trae del 14 al 3.
      final s = _servidor([for (var i = 1; i <= 14; i++) i]);
      await tester.pumpWidget(_pantalla(s.servicio));
      await tester.pump();
      await tester.pump();
      // Antes de bajar, saca la primera: el 2 pasa a estar en la página 1
      // del servidor.
      await tester.tap(find.byTooltip('Sacar de favoritos').first);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Producto 1'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final titulos = tester
          .widgetList<PublicacionCard>(
            find.byType(PublicacionCard, skipOffstage: false),
          )
          .map((c) => c.publicacion.id)
          .toSet();
      expect(titulos, containsAll([2, 1]));
      expect(
        find.text('13 publicaciones guardadas', skipOffstage: false),
        findsOneWidget,
      );
    },
  );

  testWidgets('si la saca desde el detalle, al volver ya no está', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor([2, 1]);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Producto 2'));
    await tester.pumpAndSettle();
    expect(find.byType(PublicacionDetailScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Sacar de favoritos'));
    await tester.pumpAndSettle();
    expect(find.text('La sacaste de Mis favoritos.'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();

    expect(find.byType(FavoritosScreen), findsOneWidget);
    expect(find.text('Producto 2'), findsNothing);
    expect(find.text('1 publicación guardada'), findsOneWidget);
  });
}
