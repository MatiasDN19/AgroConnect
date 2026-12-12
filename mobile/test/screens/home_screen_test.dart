import 'package:agroconnect/screens/auth/verificar_email_screen.dart';

import 'dart:convert';

import 'package:agroconnect/screens/perfil/eliminar_cuenta_screen.dart';
import 'package:agroconnect/screens/perfil/perfil_screen.dart';
import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/screens/alertas/alertas_screen.dart';
import 'package:agroconnect/screens/auth/login_screen.dart';
import 'package:agroconnect/screens/favoritos/favoritos_screen.dart';
import 'package:agroconnect/screens/marketplace/home_screen.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_detail_screen.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_form_screen.dart';
import 'package:agroconnect/services/alertas_service.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/auth_service.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:agroconnect/services/solicitudes_compra_service.dart';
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

/// Servidor falso con lo que pide el inicio. El listado pagina de a
/// [porPagina] y busca con `q` como la API (KAN-309); [extras] suma
/// publicaciones para tener varias páginas. [demoraPorBusqueda] hace que la
/// respuesta de una búsqueda tarde (para probar respuestas desordenadas).
({ApiClient api, List<http.Request> pedidos}) _servidor({
  bool sugeridasFallan = false,
  bool listadoFalla = false,
  int extras = 0,
  int porPagina = 12,
  Map<String, Duration> demoraPorBusqueda = const {},
  List<Map<String, dynamic>>? alertas,
  int pendientes = 0,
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
      final params = pedido.url.queryParameters;
      final q = (params['q'] ?? '').toLowerCase();
      final demora = demoraPorBusqueda[q];
      if (demora != null) await Future<void>.delayed(demora);

      final todas = [
        _pub(1, 'Zapallo criollo', 1),
        _pub(2, 'Tomate perita', 1),
        _pub(3, 'Naranja de jugo', 2),
        for (var i = 0; i < extras; i++) _pub(100 + i, 'Producto ${i + 1}', 1),
      ];
      int categoriaDe(Map<String, dynamic> p) =>
          (p['categoria'] as Map)['id'] as int;
      final filtradas = todas.where((p) {
        final enCategoria =
            params['categoria_id'] == null ||
            '${categoriaDe(p)}' == params['categoria_id'];
        final coincide = (p['titulo'] as String).toLowerCase().contains(q);
        return enCategoria && coincide;
      }).toList();

      final pagina = int.parse(params['page'] ?? '1');
      final ultima = filtradas.isEmpty
          ? 1
          : ((filtradas.length - 1) ~/ porPagina) + 1;
      return json({
        'data': filtradas
            .skip((pagina - 1) * porPagina)
            .take(porPagina)
            .toList(),
        'meta': {
          'current_page': pagina,
          'last_page': ultima,
          'per_page': porPagina,
          'total': filtradas.length,
        },
        'categorias': [
          {
            'id': 1,
            'nombre': 'Verduras',
            'publicaciones_count': todas
                .where((p) => categoriaDe(p) == 1)
                .length,
          },
          {
            'id': 2,
            'nombre': 'Frutas',
            'publicaciones_count': todas
                .where((p) => categoriaDe(p) == 2)
                .length,
          },
        ],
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
    if (pedido.method == 'DELETE' && ruta.endsWith('/user')) {
      return json({
        'message':
            'Tu cuenta y todos tus datos fueron eliminados correctamente.',
      });
    }
    // Las notificaciones de la campanita (KAN-138). Marcar una como leída
    // la cambia en la lista, así se ve el globito bajar al volver.
    final leida = RegExp(r'/alertas/(\d+)/leida$').firstMatch(ruta);
    if (leida != null && alertas != null) {
      final id = int.parse(leida.group(1)!);
      for (final a in alertas) {
        if (a['id'] == id) a['leida'] = true;
      }
      return json({'data': alertas.firstWhere((a) => a['id'] == id)});
    }
    if (ruta.endsWith('/solicitudes-compra/pendientes/cantidad')) {
      return json({'pendientes': pendientes});
    }
    if (ruta.endsWith('/alertas') && alertas != null) {
      return json({'data': alertas});
    }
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
    alertas: AlertasService(api: api),
    solicitudes: SolicitudesCompraService(api: api),
  ),
);

Map<String, dynamic> _alerta(int id, {bool leida = false}) => {
  'id': id,
  'usuario_id': 4,
  'publicacion_id': null,
  'tipo': 'nueva_resena',
  'mensaje': 'Alerta $id',
  'leida': leida,
  'created_at': '2026-12-0${id}T13:00:00.000000Z',
  'updated_at': '2026-12-0${id}T13:00:00.000000Z',
};

/// La lista principal del inicio (también hay filas que se deslizan de costado).
final _principal = find.byType(Scrollable).first;

/// Deja pasar la espera de la búsqueda (400 ms) y que termine de cargar.
Future<void> esperarBusqueda(WidgetTester tester) async {
  await tester.pump(esperaBusqueda);
  await tester.pumpAndSettle();
}

/// Cantidad de pedidos al listado (sin contar sugeridos ni el detalle).
int pedidosAlListado(List<http.Request> pedidos) =>
    pedidos.where((p) => p.url.path.endsWith('/publicaciones')).length;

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

    await tester.scrollUntilVisible(
      find.text('Sugeridos para vos'),
      100,
      scrollable: _principal,
    );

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

  testWidgets('el productor publica desde el banner (KAN-97)', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(_inicio(_productor, _servidor().api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva publicación'));
    await tester.pumpAndSettle();
    expect(find.byType(PublicacionFormScreen), findsOneWidget);
    expect(find.text('Cebolla'), findsNothing);
  });

  testWidgets('publicar lo que pide el Plan Nutrir lo lleva completado', (
    tester,
  ) async {
    comoCelular(tester);
    await tester.pumpWidget(_inicio(_productor, _servidor().api));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Publicar Cebolla'));
    await tester.pumpAndSettle();
    await tester.pump(esperaPrecios);
    await tester.pumpAndSettle();
    expect(find.byType(PublicacionFormScreen), findsOneWidget);
    expect(find.text('Cebolla'), findsOneWidget);
  });

  testWidgets('"Mis publicaciones" está en el menú, solo del productor', (
    tester,
  ) async {
    comoCelular(tester);
    for (final (usuario, cantidad) in [(_productor, 1), (_comprador, 0)]) {
      await tester.pumpWidget(_inicio(usuario, _servidor().api));
      await tester.pumpAndSettle();
      expect(find.text('Nueva publicación'), findsNWidgets(cantidad));
      await tester.tap(find.byTooltip('Tu cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Mis publicaciones'), findsNWidgets(cantidad));
      // Se desarma, para arrancar de cero con el otro.
      await tester.pumpWidget(const SizedBox());
    }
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

    await tester.tap(find.bySemanticsLabel(RegExp('^Frutas')));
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
    await esperarBusqueda(tester);
    await tester.scrollUntilVisible(
      find.text('Tomate perita'),
      300,
      scrollable: _principal,
    );
    expect(find.text('Zapallo criollo'), findsNothing);
    // Buscando, no se muestran los sugeridos.
    expect(find.text('Sugeridos para vos'), findsNothing);

    await tester.enterText(find.byType(TextField), 'palta');
    await esperarBusqueda(tester);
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

  testWidgets('"Mis favoritos" se abre desde el menú de la cuenta', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tu cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mis favoritos'));
    await tester.pumpAndSettle();

    expect(find.byType(FavoritosScreen), findsOneWidget);
    expect(s.pedidos.last.url.path, endsWith('/favoritos'));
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
    expect(
      s.pedidos.map((p) => p.url.path),
      contains(endsWith('/publicaciones/1')),
    );
  });

  testWidgets('el total y la cantidad por categoría vienen de la API', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor(extras: 20);
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Verduras, 22 productos'), findsOneWidget);
    expect(find.bySemanticsLabel('Frutas, 1 producto'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('23 publicaciones'),
      300,
      scrollable: _principal,
    );
  });

  testWidgets('al bajar carga la página siguiente y avisa al final', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor(extras: 20); // 23 publicaciones: 2 páginas de 12
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();
    expect(
      s.pedidos.where((p) => p.url.queryParameters['page'] == '2'),
      isEmpty,
    );

    await tester.scrollUntilVisible(
      find.text('Estas son todas las publicaciones.'),
      500,
      scrollable: _principal,
    );

    expect(
      s.pedidos.where((p) => p.url.queryParameters['page'] == '2').length,
      1,
    );
    // La última de la página 2 está, y no se pidió una página 3.
    expect(find.text('Producto 20'), findsOneWidget);
    expect(
      s.pedidos.where((p) => p.url.queryParameters['page'] == '3'),
      isEmpty,
    );
  });

  testWidgets('busca en el servidor una sola vez, al dejar de escribir', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor();
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();
    final antes = pedidosAlListado(s.pedidos);

    // Escribe de a poco, sin pausas de 400 ms entre letra y letra.
    for (final texto in ['t', 'to', 'tom', 'toma', 'tomate']) {
      await tester.enterText(find.byType(TextField), texto);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await esperarBusqueda(tester);

    expect(pedidosAlListado(s.pedidos), antes + 1);
    expect(s.pedidos.last.url.queryParameters['q'], 'tomate');
  });

  testWidgets('si una búsqueda vieja responde tarde, no pisa a la nueva', (
    tester,
  ) async {
    comoCelular(tester);
    final s = _servidor(
      demoraPorBusqueda: {'naranja': const Duration(seconds: 2)},
    );
    await tester.pumpWidget(_inicio(_comprador, s.api));
    await tester.pumpAndSettle();

    // "naranja" tarda en responder; mientras tanto se busca "tomate".
    await tester.enterText(find.byType(TextField), 'naranja');
    await tester.pump(esperaBusqueda);
    await tester.enterText(find.byType(TextField), 'tomate');
    await tester.pump(esperaBusqueda);
    await tester.pump();

    // Llega tarde la respuesta de "naranja": se descarta.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Tomate perita'),
      300,
      scrollable: _principal,
    );
    expect(find.text('Naranja de jugo'), findsNothing);
  });

  testWidgets(
    '"Mi perfil" → eliminar la cuenta: la borra, avisa y vuelve al login',
    (tester) async {
      comoCelular(tester);
      final s = _servidor();
      await tester.pumpWidget(_inicio(_comprador, s.api));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Tu cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mi perfil'));
      await tester.pumpAndSettle();
      expect(find.byType(PerfilScreen), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Eliminar mi cuenta'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Eliminar mi cuenta'));
      await tester.pumpAndSettle();
      expect(find.byType(EliminarCuentaScreen), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Eliminar mi cuenta definitivamente'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.enterText(find.byType(TextField).last, 'secreta123');
      await tester.tap(find.text('Eliminar mi cuenta definitivamente'));
      await tester.pumpAndSettle();

      final borrar = s.pedidos.lastWhere((p) => p.method == 'DELETE');
      expect(borrar.url.path, endsWith('/user'));
      expect(jsonDecode(borrar.body), {'password': 'secreta123'});
      expect(await s.api.tokens.leer(), isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text('Tu cuenta y tus datos fueron eliminados.'),
        findsOneWidget,
      );
    },
  );

  group('campanita (KAN-138)', () {
    testWidgets('el globito cuenta solo las no leídas', (tester) async {
      comoCelular(tester);
      final s = _servidor(
        alertas: [_alerta(3), _alerta(2), _alerta(1, leida: true)],
      );
      await tester.pumpWidget(_inicio(usuarioDePrueba(4)!, s.api));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Notificaciones: 2 sin leer'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('sin no leídas no hay globito', (tester) async {
      comoCelular(tester);
      final s = _servidor(alertas: [_alerta(1, leida: true)]);
      await tester.pumpWidget(_inicio(usuarioDePrueba(4)!, s.api));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Notificaciones'), findsOneWidget);
    });

    testWidgets('si /alertas falla, el inicio carga igual sin globito', (
      tester,
    ) async {
      comoCelular(tester);
      final s = _servidor(); // sin alertas: /alertas da 404
      await tester.pumpWidget(_inicio(usuarioDePrueba(4)!, s.api));
      await tester.pumpAndSettle();

      expect(s.pedidos.any((p) => p.url.path.endsWith('/alertas')), isTrue);
      expect(find.byTooltip('Notificaciones'), findsOneWidget);
      // El 404 de /alertas no se muestra como error del inicio.
      expect(find.text('No encontramos lo que buscabas.'), findsNothing);
    });

    testWidgets('al tocarla abre las notificaciones y al volver recuenta', (
      tester,
    ) async {
      comoCelular(tester);
      final alertas = [_alerta(2), _alerta(1)];
      final s = _servidor(alertas: alertas);
      await tester.pumpWidget(_inicio(usuarioDePrueba(4)!, s.api));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notificaciones: 2 sin leer'), findsOneWidget);

      await tester.tap(find.byTooltip('Notificaciones: 2 sin leer'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertasScreen), findsOneWidget);
      expect(find.text('Alerta 2'), findsOneWidget);

      // Mientras estaba en la pantalla, se leyó una (por ejemplo, en la web).
      alertas[0]['leida'] = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notificaciones: 1 sin leer'), findsOneWidget);
    });

    testWidgets('al volver la app a primer plano recuenta', (tester) async {
      comoCelular(tester);
      final alertas = [_alerta(1, leida: true)];
      final s = _servidor(alertas: alertas);
      await tester.pumpWidget(_inicio(usuarioDePrueba(4)!, s.api));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notificaciones'), findsOneWidget);

      alertas.insert(0, _alerta(2));
      // Se va a segundo plano y vuelve, pasando por cada estado como el celu.
      for (final estado in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(estado);
      }
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notificaciones: 1 sin leer'), findsOneWidget);
    });
  });

  group('menú, cercanía y aviso de email', () {
    testWidgets('el productor ve cuántas solicitudes tiene (KAN-334)', (
      tester,
    ) async {
      comoCelular(tester);
      await tester.pumpWidget(
        _inicio(_productor, _servidor(pendientes: 12).api),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tu cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('9+'), findsOneWidget);
    });

    testWidgets('el comprador no pide ese número', (tester) async {
      comoCelular(tester);
      final s = _servidor(pendientes: 3);
      await tester.pumpWidget(_inicio(_comprador, s.api));
      await tester.pumpAndSettle();
      expect(
        s.pedidos.where((p) => p.url.path.contains('pendientes')),
        isEmpty,
      );
    });

    testWidgets('más cercanas manda la ubicación redondeada (KAN-175)', (
      tester,
    ) async {
      comoCelular(tester);
      final s = _servidor();
      await tester.pumpWidget(
        _inicio(
          const Usuario(
            id: 4,
            nombre: 'Carlos Gómez',
            email: 'carlos@ejemplo.com',
            rol: Roles.comprador,
            ubicacion: (lat: -25.17654, lng: -58.11987),
          ),
          s.api,
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Más cercanas'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Más cercanas'));
      await tester.pumpAndSettle();

      final ultimo = s.pedidos.lastWhere(
        (p) => p.url.path.endsWith('/publicaciones'),
      );
      expect(ultimo.url.queryParameters['lat'], '-25.18');
      expect(ultimo.url.queryParameters['lng'], '-58.12');
    });

    testWidgets('sin ubicación no se ofrece ordenar por cercanía', (
      tester,
    ) async {
      comoCelular(tester);
      await tester.pumpWidget(_inicio(_comprador, _servidor().api));
      await tester.pumpAndSettle();
      expect(find.text('Más cercanas', skipOffstage: false), findsNothing);
    });

    testWidgets('sin verificar el email, el aviso lleva a hacerlo (KAN-330)', (
      tester,
    ) async {
      comoCelular(tester);
      await tester.pumpWidget(
        _inicio(usuarioDePrueba(4, emailVerificado: false)!, _servidor().api),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Verificá tu email'));
      await tester.pumpAndSettle();
      expect(find.byType(VerificarEmailScreen), findsOneWidget);
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });
}
