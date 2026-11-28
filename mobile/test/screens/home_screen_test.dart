import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/screens/auth/login_screen.dart';
import 'package:agroconnect/screens/marketplace/home_screen.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_detail_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/auth_service.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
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
const _comprador = Usuario(
  id: 4,
  nombre: 'Carlos Gómez',
  email: 'carlos@ejemplo.com',
  rol: Roles.comprador,
);

Map<String, dynamic> _pub(int id, String titulo, int categoriaId) => {
  'id': id,
  'titulo': titulo,
  'descripcion': '',
  'precio': '1500.00',
  'unidad': 'kg',
  'stock': 10,
  'usuario': {'id': 9, 'name': 'Don Ramón', 'socio_validado': id == 1},
  'categoria': {
    'id': categoriaId,
    'nombre': categoriaId == 1 ? 'Verduras' : 'Frutas',
  },
  'fotos': [],
};

/// Servidor falso con lo que pide el inicio. [sugeridasFallan] simula el
/// error 500 que hoy tiene /api/publicaciones/sugeridas.
({ApiClient api, List<http.Request> pedidos}) _servidor({
  bool sugeridasFallan = false,
  bool listadoFalla = false,
}) {
  final pedidos = <http.Request>[];
  final cliente = MockClient((pedido) async {
    pedidos.add(pedido);
    final ruta = pedido.url.path;
    if (ruta.endsWith('/publicaciones/sugeridas')) {
      return sugeridasFallan
          ? json({'message': 'Server Error'}, 500)
          : json({
              'data': [_pub(7, 'Miel de monte', 2)],
            });
    }
    final detalle = RegExp(r'/publicaciones/(\d+)$').firstMatch(ruta);
    if (detalle != null) {
      return json({
        'data': {
          ..._pub(int.parse(detalle.group(1)!), 'Zapallo criollo', 1),
          'descripcion': 'Zapallos de la chacra.',
          'resenas': [],
        },
      });
    }
    if (ruta.endsWith('/publicaciones')) {
      if (listadoFalla) throw http.ClientException('Connection refused');
      final categoria = pedido.url.queryParameters['categoria_id'];
      final todas = [
        _pub(1, 'Zapallo criollo', 1),
        _pub(2, 'Tomate perita', 1),
        _pub(3, 'Naranja de jugo', 2),
      ];
      return json({
        'data': categoria == null
            ? todas
            : todas
                  .where((p) => '${(p['categoria'] as Map)['id']}' == categoria)
                  .toList(),
      });
    }
    if (ruta.endsWith('/categorias')) {
      return json({
        'data': [
          {'id': 1, 'nombre': 'Verduras'},
          {'id': 2, 'nombre': 'Frutas'},
        ],
      });
    }
    if (ruta.endsWith('/plan-nutrir/demanda')) {
      return json({
        'data': [
          {
            'producto': 'Cebolla',
            'cantidad': 800,
            'unidad': 'kg',
            'categoria': {'id': 1, 'nombre': 'Verduras'},
          },
        ],
      });
    }
    if (ruta.endsWith('/logout')) return http.Response('', 204);
    return json({'message': 'No encontrado'}, 404);
  });
  return (
    api: ApiClient(
      cliente: cliente,
      tokens: TokensEnMemoria('1|abc'),
      baseUrl: 'http://api.test/api',
    ),
    pedidos: pedidos,
  );
}

Widget _inicio(Usuario usuario, ApiClient api) => app(
  HomeScreen(
    usuario: usuario,
    auth: AuthService(api: api),
    servicio: PublicacionesService(api: api),
  ),
);

/// La lista principal del inicio (también hay filas que se deslizan de costado).
final _principal = find.byType(Scrollable).first;

void main() {
  testWidgets('saludo, categorías, Plan Nutrir y catálogo del productor', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_productor, s.api));
    await tester.pumpAndSettle();

    expect(find.textContaining(', Juana'), findsOneWidget);
    expect(
      find.textContaining('Mirá cómo van tus publicaciones'),
      findsOneWidget,
    );
    expect(find.text('Verduras'), findsWidgets);
    expect(find.text('Este mes el Plan Nutrir necesita…'), findsOneWidget);
    expect(find.text('800 kg'), findsOneWidget);
    expect(find.text('Sugeridos para vos'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Zapallo criollo'),
      300,
      scrollable: _principal,
    );
    expect(find.text('3 publicaciones'), findsOneWidget);
    expect(
      find.textContaining(r'$ 1.500,00 / kg', findRichText: true),
      findsWidgets,
    );
  });

  testWidgets('el comprador no ve el Plan Nutrir y no se lo pide a la API', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    expect(find.textContaining('Encontrá productos frescos'), findsOneWidget);
    expect(find.text('Este mes el Plan Nutrir necesita…'), findsNothing);
    expect(
      s.pedidos.where((p) => p.url.path.endsWith('/plan-nutrir/demanda')),
      isEmpty,
    );
  });

  testWidgets('si sugeridos falla (hoy da 500), la sección no aparece', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor(sugeridasFallan: true);
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    expect(find.text('Sugeridos para vos'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Zapallo criollo'),
      300,
      scrollable: _principal,
    );
  });

  testWidgets('tocar una categoría filtra el catálogo con la API', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Frutas'));
    await tester.pumpAndSettle();

    expect(s.pedidos.last.url.queryParameters['categoria_id'], '2');
    await tester.scrollUntilVisible(
      find.text('Naranja de jugo'),
      300,
      scrollable: _principal,
    );
    expect(find.text('Zapallo criollo'), findsNothing);
    expect(find.text('1 publicación'), findsOneWidget);
  });

  testWidgets('el buscador filtra lo cargado y avisa si no hay nada', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'tomate');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Tomate perita'),
      300,
      scrollable: _principal,
    );
    expect(find.text('Zapallo criollo'), findsNothing);
    // Buscando, no se muestran los sugeridos.
    expect(find.text('Sugeridos para vos'), findsNothing);

    await tester.enterText(find.byType(TextField), 'palta');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('No encontramos publicaciones con “palta”.'),
      300,
      scrollable: _principal,
    );
  });

  testWidgets('sin conexión muestra el error y deja reintentar', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor(listadoFalla: true);
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Reintentar'),
      300,
      scrollable: _principal,
    );
    expect(
      find.text('No pudimos conectarnos. Revisá tu conexión y probá de nuevo.'),
      findsOneWidget,
    );
  });

  testWidgets('cerrar sesión desde el menú de la cuenta vuelve al login', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_productor, s.api));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tu cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(s.pedidos.last.url.path, endsWith('/logout'));
  });

  testWidgets('tocar una publicación abre su detalle', (tester) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Zapallo criollo'),
      300,
      scrollable: _principal,
    );
    // Un poco más, para que la tarjeta quede entera en la pantalla.
    await tester.drag(_principal, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zapallo criollo'));
    await tester.pumpAndSettle();

    expect(find.byType(PublicacionDetailScreen), findsOneWidget);
    expect(find.text('Zapallos de la chacra.'), findsOneWidget);
    expect(s.pedidos.last.url.path, endsWith('/publicaciones/1'));
  });
}
