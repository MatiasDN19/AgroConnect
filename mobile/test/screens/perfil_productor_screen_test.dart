import 'package:agroconnect/screens/productores/perfil_productor_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:agroconnect/widgets/publicacion_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

/// `GET /productores/9` con [total] publicaciones, de a 12 como la API.
({PublicacionesService servicio, List<http.Request> pedidos}) _servidor(
  int total, {
  num? promedio = 4.5,
}) {
  final pedidos = <http.Request>[];
  final cliente = MockClient((pedido) async {
    pedidos.add(pedido);
    if (!pedido.url.path.endsWith('/productores/9')) {
      return json({'message': 'No encontrado'}, 404);
    }
    final pagina = int.parse(pedido.url.queryParameters['page'] ?? '1');
    return json({
      'data': [
        for (var i = (pagina - 1) * 12; i < total && i < pagina * 12; i++)
          {
            'id': i + 1,
            'titulo': 'Producto ${i + 1}',
            'precio': '1500.00',
            'unidad': 'kg',
            'stock': 5,
            'usuario': {'id': 9, 'name': 'Don Ramón', 'socio_validado': true},
            'categoria': {'id': 1, 'nombre': 'Verduras'},
            'fotos': [],
          },
      ],
      'meta': {
        'current_page': pagina,
        'last_page': total == 0 ? 1 : (total / 12).ceil(),
        'per_page': 12,
        'total': total,
      },
      'productor': {
        'id': 9,
        'name': 'Don Ramón',
        'socio_validado': true,
        'localidad': 'Laguna Naineck',
        'created_at': '2026-11-10T12:00:00.000000Z',
      },
      'promedio_resenas': promedio,
      'cantidad_resenas': promedio == null ? 0 : 2,
    });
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
  );
}

Widget _pantalla(PublicacionesService servicio, {int id = 9}) => app(
  PerfilProductorScreen(
    id: id,
    servicio: servicio,
    usuario: usuarioDePrueba(4),
  ),
);

void main() {
  testWidgets('muestra quién es, sus reseñas y sus publicaciones', (
    tester,
  ) async {
    comoCelular(tester);
    await tester.pumpWidget(_pantalla(_servidor(2).servicio));
    await tester.pumpAndSettle();

    expect(find.text('Don Ramón'), findsWidgets);
    expect(find.text('Socio del Consorcio'), findsOneWidget);
    expect(find.text('Laguna Naineck'), findsOneWidget);
    expect(find.text('En AgroConnect desde noviembre de 2026'), findsOneWidget);
    expect(find.text('4,5 · 2 reseñas en sus publicaciones'), findsOneWidget);
    expect(find.text('Publicaciones activas (2)'), findsOneWidget);
    expect(find.byType(PublicacionCard), findsNWidgets(2));
  });

  testWidgets('sin publicaciones ni reseñas lo dice', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(_pantalla(_servidor(0, promedio: null).servicio));
    await tester.pumpAndSettle();

    expect(find.text('Sin reseñas todavía'), findsOneWidget);
    expect(find.textContaining('no tiene publicaciones'), findsOneWidget);
  });

  testWidgets('al bajar pide la página siguiente', (tester) async {
    comoCelular(tester);
    final s = _servidor(15);
    await tester.pumpWidget(_pantalla(s.servicio));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Producto 15'), 400);
    expect(s.pedidos.map((p) => p.url.queryParameters['page']), ['1', '2']);
  });

  testWidgets('si ya no está, lo dice', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(_pantalla(_servidor(0).servicio, id: 77));
    await tester.pumpAndSettle();

    expect(
      find.text('Este productor ya no está en AgroConnect.'),
      findsOneWidget,
    );
  });
}
