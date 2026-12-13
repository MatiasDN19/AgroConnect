import 'dart:convert';

import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/screens/publicaciones/mis_publicaciones_screen.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_form_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

/// La lista, y no las pestañas (que también se deslizan).
final _lista = find
    .descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    )
    .first;

typedef _Fila = ({String titulo, String estado, int stock});

/// Servidor falso de "mis publicaciones": filtra y pagina como la API, sin
/// mandar `usuario`, y el PATCH cambia el estado de verdad.
({PublicacionesService servicio, List<http.Request> pedidos}) _servidor(
  Map<int, _Fila> filas, {
  int pendientes = 0,
  bool falla = false,
  bool sinVerificar = false,
}) {
  final pedidos = <http.Request>[];
  Map<String, dynamic> publicacion(int id) {
    final f = filas[id]!;
    return {
      'id': id,
      'usuario_id': 2,
      'titulo': f.titulo,
      'descripcion': '',
      'precio': '1500.00',
      'unidad': 'kg',
      'stock': f.stock,
      'estado': f.estado,
      if (f.estado == 'bloqueada') 'motivo_bloqueo': 'Datos falsos.',
      'categoria': {'id': 1, 'nombre': 'Verduras'},
      'fotos': [],
    };
  }

  int cuantas(String estado) =>
      filas.values.where((f) => f.estado == estado).length;

  final api = ApiClient(
    cliente: MockClient((pedido) async {
      pedidos.add(pedido);
      final ruta = pedido.url.path;
      if (ruta.endsWith('/mis-publicaciones')) {
        if (falla) throw http.ClientException('Connection refused');
        final estado = pedido.url.queryParameters['estado'];
        final pagina = int.parse(pedido.url.queryParameters['page']!);
        final ids = [
          for (final MapEntry(:key, :value) in filas.entries)
            if (estado == null || value.estado == estado) key,
        ];
        return json({
          'data': [
            for (final id in ids.skip((pagina - 1) * 12).take(12))
              publicacion(id),
          ],
          'meta': {
            'current_page': pagina,
            'last_page': ids.isEmpty ? 1 : (ids.length - 1) ~/ 12 + 1,
            'total': ids.length,
          },
          'resumen': {
            'activas': cuantas('activa'),
            'pausadas': cuantas('pausada'),
            'vendidas': cuantas('vendida'),
            'bloqueadas': cuantas('bloqueada'),
            'solicitudes_pendientes': pendientes,
          },
        });
      }
      final cambio = RegExp(r'/publicaciones/(\d+)/estado$').firstMatch(ruta);
      if (cambio != null) {
        if (sinVerificar) return json({'code': 'email_no_verificado'}, 409);
        final id = int.parse(cambio.group(1)!);
        final estado = (jsonDecode(pedido.body) as Map)['estado'] as String;
        final f = filas[id]!;
        filas[id] = (titulo: f.titulo, estado: estado, stock: f.stock);
        return json({'data': publicacion(id)});
      }
      if (ruta.endsWith('/categorias')) return json({'data': []});
      return json({'message': 'No encontrado'}, 404);
    }),
    tokens: TokensEnMemoria('1|abc'),
    baseUrl: 'http://api.test/api',
  );
  return (servicio: PublicacionesService(api: api), pedidos: pedidos);
}

_Fila _fila(String titulo, {String estado = 'activa', int stock = 10}) =>
    (titulo: titulo, estado: estado, stock: stock);

Future<void> _abrir(WidgetTester tester, PublicacionesService servicio) async {
  comoCelular(tester);
  await tester.pumpWidget(
    app(
      MisPublicacionesScreen(
        servicio: servicio,
        usuario: usuarioDePrueba(2, rol: Roles.productor),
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

void main() {
  testWidgets('muestra todas con su estado y las pestañas con la cantidad', (
    tester,
  ) async {
    final s = _servidor({
      1: _fila('Tomate'),
      2: _fila('Miel', estado: 'vendida'),
      3: _fila('Queso', estado: 'bloqueada'),
    });
    await _abrir(tester, s.servicio);

    expect(find.text('Todas (3)'), findsOneWidget);
    expect(find.text('Activas (1)'), findsOneWidget);
    expect(find.text('Pausadas (0)'), findsOneWidget);
    expect(find.text('Activa'), findsOneWidget);
    expect(find.text('Vendida'), findsOneWidget);
    expect(find.text(r'$ 1.500,00 por kg · Stock: 10'), findsWidgets);

    // La bloqueada muestra el motivo y no tiene acciones.
    await tester.scrollUntilVisible(
      find.text('La bloqueó un administrador. Motivo: Datos falsos.'),
      200,
      scrollable: _lista,
    );
    expect(find.text('Editar'), findsNWidgets(2));
  });

  testWidgets('cada pestaña pide las de su estado', (tester) async {
    final s = _servidor({
      1: _fila('Tomate'),
      2: _fila('Miel', estado: 'pausada'),
    });
    await _abrir(tester, s.servicio);
    await _tocar(tester, find.text('Pausadas (1)'));

    expect(s.pedidos.last.url.queryParameters['estado'], 'pausada');
    expect(find.text('Miel'), findsOneWidget);
    expect(find.text('Tomate'), findsNothing);
  });

  testWidgets('pausar y reactivar (KAN-107)', (tester) async {
    final s = _servidor({1: _fila('Tomate')});
    await _abrir(tester, s.servicio);
    expect(find.text('Reactivar'), findsNothing);

    await _tocar(tester, find.text('Pausar'));
    expect(find.text('Pausada'), findsOneWidget);
    expect(find.text('Pausadas (1)'), findsOneWidget);
    expect(find.textContaining('Pausaste la publicación'), findsOneWidget);

    await _tocar(tester, find.text('Reactivar'));
    expect(find.text('Activa'), findsOneWidget);
  });

  testWidgets('marcar como vendida pide confirmar', (tester) async {
    final s = _servidor({1: _fila('Tomate')});
    await _abrir(tester, s.servicio);

    await _tocar(tester, find.text('Marcar como vendida'));
    expect(find.text('¿Marcar “Tomate” como vendida?'), findsOneWidget);
    await _tocar(tester, find.text('Cancelar'));
    expect(s.pedidos.where((p) => p.method == 'PATCH'), isEmpty);

    await _tocar(tester, find.text('Marcar como vendida'));
    await _tocar(tester, find.text('Sí, marcar como vendida'));
    expect(find.text('Vendida'), findsOneWidget);
  });

  testWidgets('si no se puede cambiar, dice por qué y queda igual', (
    tester,
  ) async {
    final s = _servidor({1: _fila('Tomate')}, sinVerificar: true);
    await _abrir(tester, s.servicio);
    await _tocar(tester, find.text('Pausar'));
    expect(find.textContaining('tenés que verificar tu email'), findsOneWidget);
    expect(find.text('Activa'), findsOneWidget);
  });

  testWidgets('pausada sin stock: se repone en vez de reactivarla', (
    tester,
  ) async {
    final s = _servidor({1: _fila('Tomate', estado: 'pausada', stock: 0)});
    await _abrir(tester, s.servicio);
    expect(find.textContaining('Se pausó automáticamente'), findsOneWidget);
    expect(find.text('Reponer stock'), findsOneWidget);
    expect(find.text('Reactivar'), findsNothing);
  });

  testWidgets('avisa las solicitudes por responder', (tester) async {
    final s = _servidor({1: _fila('Tomate')}, pendientes: 2);
    await _abrir(tester, s.servicio);
    expect(
      find.text('Tenés 2 solicitudes de compra por responder.'),
      findsOneWidget,
    );
  });

  testWidgets('trae la página siguiente al bajar', (tester) async {
    final s = _servidor({
      for (var i = 1; i <= 14; i++) i: _fila('Producto $i'),
    });
    await _abrir(tester, s.servicio);
    await tester.scrollUntilVisible(
      find.text('Producto 14'),
      400,
      scrollable: _lista,
    );
    expect(s.pedidos.last.url.queryParameters['page'], '2');
  });

  testWidgets('sin ninguna, invita a publicar y abre el formulario', (
    tester,
  ) async {
    await _abrir(tester, _servidor({}).servicio);
    expect(find.text('Publicá lo que producís'), findsOneWidget);
    await _tocar(tester, find.text('Publicar'));
    expect(find.byType(PublicacionFormScreen), findsOneWidget);
  });

  testWidgets('sin conexión, avisa y deja reintentar', (tester) async {
    await _abrir(tester, _servidor({}, falla: true).servicio);
    expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
