import 'dart:convert';

import 'package:agroconnect/models/categoria.dart';
import 'package:agroconnect/models/publicacion.dart';
import 'package:agroconnect/models/usuario.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_form_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:agroconnect/services/selector_fotos.dart';
import 'package:agroconnect/widgets/publicar/campo_fotos.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

/// Una imagen válida de 1×1.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
  'hgGAWjR9awAAAABJRU5ErkJggg==',
);

FotoNueva _foto(String nombre) => FotoNueva(nombre: nombre, bytes: _png);

/// En los tests no hay galería ni cámara: devuelve lo que se le diga.
class _SelectorFalso extends SelectorFotos {
  _SelectorFalso({this.deGaleria = const [], this.fallaCamara = false});

  final List<FotoNueva> deGaleria;
  final bool fallaCamara;
  int? maximoPedido;

  @override
  Future<List<FotoNueva>> galeria({required int maximo}) async {
    maximoPedido = maximo;
    return deGaleria;
  }

  @override
  Future<FotoNueva?> camara() async {
    if (fallaCamara) throw PlatformException(code: 'no_available_camera');
    return _foto('camara.jpg');
  }
}

Map<String, dynamic> _publicacion({int stock = 30}) => {
  'id': 9,
  'titulo': 'Zapallo criollo',
  'descripcion': 'De la chacra.',
  'precio': '650.50',
  'unidad': 'kg',
  'stock': stock,
  'estado': 'activa',
  'usuario': {'id': 2, 'name': 'Juana', 'socio_validado': false},
  'categoria': {'id': 1, 'nombre': 'Verduras'},
  'fotos': [
    {'id': 31, 'ruta': 'publicaciones/9/a.webp', 'url': 'x', 'orden': 0},
    {'id': 32, 'ruta': 'publicaciones/9/b.webp', 'url': 'x', 'orden': 1},
  ],
};

typedef _Servidor = ({
  PublicacionesService servicio,
  List<http.Request> pedidos,
});

/// [alGuardar] responde el POST; si no, guarda bien. [precios] es lo que
/// devuelve precio-sugerido.
_Servidor _servidor({
  http.Response Function()? alGuardar,
  Map<String, dynamic>? precios,
}) {
  final pedidos = <http.Request>[];
  final api = ApiClient(
    cliente: MockClient((pedido) async {
      pedidos.add(pedido);
      final ruta = pedido.url.path;
      if (ruta.endsWith('/precio-sugerido')) {
        return precios == null ? json({}, 500) : json(precios);
      }
      if (ruta.endsWith('/categorias')) {
        return json({
          'data': [
            {'id': 1, 'nombre': 'Verduras'},
            {'id': 2, 'nombre': 'Frutas'},
          ],
        });
      }
      if (pedido.method == 'GET') return json({'data': _publicacion()});
      return alGuardar?.call() ?? json({'data': _publicacion()}, 201);
    }),
    tokens: TokensEnMemoria('1|abc'),
    baseUrl: 'http://api.test/api',
  );
  return (servicio: PublicacionesService(api: api), pedidos: pedidos);
}

/// Abre el formulario desde otra pantalla, para ver con qué se cierra.
Future<List<Publicacion?>> _abrir(
  WidgetTester tester,
  _Servidor s, {
  int? id,
  SelectorFotos? selector,
  DemandaPlanNutrir? precarga,
  bool emailVerificado = true,
}) async {
  comoCelular(tester);
  final resultados = <Publicacion?>[];
  await tester.pumpWidget(
    app(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => resultados.add(
              await Navigator.of(context).push(
                MaterialPageRoute<Publicacion>(
                  builder: (_) => PublicacionFormScreen(
                    publicacionId: id,
                    precarga: precarga,
                    servicio: s.servicio,
                    selector: selector ?? _SelectorFalso(),
                    usuario: usuarioDePrueba(
                      2,
                      rol: Roles.productor,
                      emailVerificado: emailVerificado,
                    ),
                  ),
                ),
              ),
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir'));
  await _asentar(tester);
  return resultados;
}

/// Incluye la espera de las referencias de precio.
Future<void> _asentar(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(esperaPrecios);
  await tester.pumpAndSettle();
}

Finder _campo(String etiqueta) => find.descendant(
  of: find.bySemanticsLabel(RegExp('^${RegExp.escape(etiqueta)}')),
  matching: find.byType(TextField),
);

Future<void> _escribir(WidgetTester tester, String pista, String texto) async {
  final campo = find.ancestor(
    of: find.text(pista),
    matching: find.byType(TextField),
  );
  await tester.ensureVisible(campo.first);
  await tester.enterText(campo.first, texto);
  await tester.pump();
}

Future<void> _elegirCategoria(WidgetTester tester, String nombre) async {
  final campo = find.byType(DropdownButtonFormField<int>);
  await tester.ensureVisible(campo);
  await tester.tap(campo);
  await tester.pumpAndSettle();
  await tester.tap(find.text(nombre).last);
  await tester.pumpAndSettle();
}

Future<void> _tocar(WidgetTester tester, Finder que) async {
  await tester.ensureVisible(que);
  await tester.pumpAndSettle();
  await tester.tap(que);
  await _asentar(tester);
}

/// Completa todo lo obligatorio.
Future<void> _completar(WidgetTester tester) async {
  await _elegirCategoria(tester, 'Verduras');
  await _escribir(tester, 'Ej: Tomate perita de estación', 'Zapallo criollo');
  await _escribir(
    tester,
    'Contá cómo es el producto, cómo se produce, cómo se entrega…',
    'De la chacra.',
  );
  await _tocar(tester, find.widgetWithText(ChoiceChip, 'kg'));
  await _escribir(tester, 'Ej: 1500', '1.500,50');
  await _escribir(tester, 'Ej: 50', '30');
}

Finder _boton(String texto) => find.widgetWithText(FilledButton, texto);

/// El cuerpo multipart es binario (lleva las fotos): se lee byte por byte.
String _cuerpo(http.Request pedido) => latin1.decode(pedido.bodyBytes);

Matcher _lleva(String campo, String valor) =>
    contains('name="$campo"\r\n\r\n$valor\r\n');

void main() {
  group('publicar (KAN-97)', () {
    testWidgets('manda los datos y se cierra con la publicación', (
      tester,
    ) async {
      final s = _servidor();
      final resultados = await _abrir(tester, s);
      await _completar(tester);
      expect(find.text(r'Se va a ver: $ 1.500,50 por kg'), findsOneWidget);
      await _tocar(tester, _boton('Publicar'));

      expect(resultados.single?.titulo, 'Zapallo criollo');
      final pedido = s.pedidos.last;
      expect(pedido.method, 'POST');
      expect(pedido.url.path, '/api/publicaciones');
      expect(pedido.headers['Authorization'], 'Bearer 1|abc');
      expect(pedido.headers['content-type'], startsWith('multipart/form-data'));
      final cuerpo = _cuerpo(pedido);
      expect(cuerpo, _lleva('categoria_id', '1'));
      expect(cuerpo, _lleva('titulo', 'Zapallo criollo'));
      expect(cuerpo, _lleva('precio', '1500.50'));
      expect(cuerpo, _lleva('unidad', 'kg'));
      expect(cuerpo, _lleva('stock', '30'));
      expect(cuerpo, isNot(contains('_method')));
    });

    testWidgets('sin completar, avisa en cada campo y no manda nada', (
      tester,
    ) async {
      final s = _servidor();
      await _abrir(tester, s);
      await _tocar(tester, _boton('Publicar'));

      expect(find.text('Elegí una categoría.'), findsOneWidget);
      expect(
        find.text('Escribí un título, por ejemplo el producto.'),
        findsOneWidget,
      );
      expect(find.text('Contá algo del producto.'), findsOneWidget);
      expect(find.text('Elegí o escribí la unidad.'), findsOneWidget);
      expect(find.text('Poné el precio.'), findsOneWidget);
      expect(find.text('Poné cuánto tenés para vender.'), findsOneWidget);
      expect(s.pedidos.where((p) => p.method == 'POST'), isEmpty);

      // Al escribir, se va el de ese campo.
      await _escribir(tester, 'Ej: 1500', '12,5,0');
      expect(find.text('Poné el precio.'), findsNothing);
      await _tocar(tester, _boton('Publicar'));
      expect(
        find.text('No entendemos ese precio. Ej: 1500 o 1500,50.'),
        findsOneWidget,
      );
    });

    testWidgets('los errores del servidor van en su campo', (tester) async {
      final s = _servidor(
        alGuardar: () => json({
          'message': 'Revisá los datos.',
          'errors': {
            'titulo': ['El título no sirve.'],
            'fotos.0': ['Cada foto no puede superar los 1 MB.'],
          },
        }, 422),
      );
      final resultados = await _abrir(tester, s);
      await _completar(tester);
      await _tocar(tester, _boton('Publicar'));

      expect(resultados, isEmpty);
      expect(find.text('El título no sirve.'), findsOneWidget);
      expect(find.text('Cada foto no puede superar los 1 MB.'), findsOneWidget);
    });

    testWidgets('sin conexión, avisa y conserva lo cargado', (tester) async {
      final s = _servidor(
        alGuardar: () => throw http.ClientException('Connection refused'),
      );
      await _abrir(tester, s);
      await _completar(tester);
      await _tocar(tester, _boton('Publicar'));

      expect(find.textContaining('No pudimos conectarnos'), findsOneWidget);
      expect(find.text('Zapallo criollo'), findsOneWidget);
    });

    testWidgets('con el email sin verificar, lo avisa de entrada', (
      tester,
    ) async {
      await _abrir(tester, _servidor(), emailVerificado: false);
      expect(
        find.textContaining('Para publicar tenés que verificar tu email.'),
        findsOneWidget,
      );
    });

    testWidgets('desde el Plan Nutrir llega con el producto completado', (
      tester,
    ) async {
      await _abrir(
        tester,
        _servidor(),
        precarga: const DemandaPlanNutrir(
          producto: 'Cebolla',
          cantidad: 800,
          unidad: 'kg',
          categoria: Categoria(id: 2, nombre: 'Frutas'),
        ),
      );
      expect(find.text('Cebolla'), findsOneWidget);
      expect(find.text('Frutas'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'kg'))
            .selected,
        isTrue,
      );
    });

    testWidgets('con algo cargado, pregunta antes de salir', (tester) async {
      final resultados = await _abrir(tester, _servidor());
      await _escribir(tester, 'Ej: 50', '3');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      await tester.tap(find.text('Seguir acá'));
      await tester.pumpAndSettle();
      expect(find.text('Nueva publicación'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(resultados, [null]);
    });

    testWidgets('sin tocar nada, sale directo', (tester) async {
      final resultados = await _abrir(tester, _servidor());
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(resultados, [null]);
    });

    testWidgets('no se desborda con la letra agrandada', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _abrir(tester, _servidor());
      await _completar(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('editar (KAN-102)', () {
    testWidgets('arranca con lo que tiene y guarda con PUT', (tester) async {
      final s = _servidor(alGuardar: () => json({'data': _publicacion()}));
      final resultados = await _abrir(tester, s, id: 9);

      expect(find.text('Editar publicación'), findsOneWidget);
      expect(find.text('Zapallo criollo'), findsOneWidget);
      expect(find.text('650,50'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('2 de 6'), findsOneWidget);

      // Saca la primera foto y cambia el stock.
      await tester.tap(find.byTooltip('Quitar foto 1'));
      await tester.pump();
      expect(find.text('Se va a quitar'), findsOneWidget);
      expect(find.text('1 de 6'), findsOneWidget);
      await tester.ensureVisible(_campo('Stock disponible'));
      await tester.enterText(_campo('Stock disponible'), '12');
      await _tocar(tester, _boton('Guardar cambios'));

      expect(resultados.single?.id, 9);
      final pedido = s.pedidos.last;
      expect(pedido.method, 'POST');
      expect(pedido.url.path, '/api/publicaciones/9');
      final cuerpo = _cuerpo(pedido);
      expect(cuerpo, _lleva('_method', 'PUT'));
      expect(cuerpo, _lleva('fotos_eliminar[0]', '31'));
      expect(cuerpo, isNot(contains('fotos_eliminar[1]')));
      expect(cuerpo, _lleva('precio', '650.50'));
      expect(cuerpo, _lleva('stock', '12'));
    });

    testWidgets('sacar una foto se puede deshacer', (tester) async {
      await _abrir(tester, _servidor(), id: 9);
      await tester.tap(find.byTooltip('Quitar foto 1'));
      await tester.pump();
      await tester.tap(find.byTooltip('Deshacer: no quitar foto 1'));
      await tester.pump();
      expect(find.text('Se va a quitar'), findsNothing);
      expect(find.text('2 de 6'), findsOneWidget);
    });
  });

  group('fotos (KAN-206)', () {
    Future<void> agregar(WidgetTester tester, String opcion) async {
      await _tocar(tester, find.text('Agregar fotos'));
      await _tocar(tester, find.text(opcion));
    }

    testWidgets('de la galería: se ven, se ordenan y se mandan', (
      tester,
    ) async {
      final s = _servidor();
      final selector = _SelectorFalso(
        deGaleria: [_foto('uno.jpg'), _foto('dos.jpg')],
      );
      await _abrir(tester, s, selector: selector);
      await agregar(tester, 'Elegir de la galería');
      expect(selector.maximoPedido, maxFotos);
      expect(find.text('2 de 6'), findsOneWidget);
      expect(find.text('Portada'), findsOneWidget);

      // La segunda pasa a ser la portada.
      await _tocar(tester, find.bySemanticsLabel('Foto nueva 2'));
      await _tocar(tester, find.text('Usar como portada'));

      await _completar(tester);
      await _tocar(tester, _boton('Publicar'));
      final cuerpo = _cuerpo(s.pedidos.last);
      expect(cuerpo, contains('name="fotos[0]"; filename="dos.jpg"'));
      expect(cuerpo, contains('name="fotos[1]"; filename="uno.jpg"'));
    });

    testWidgets('de la cámara, y se puede quitar', (tester) async {
      await _abrir(tester, _servidor());
      await agregar(tester, 'Sacar una foto');
      expect(find.text('1 de 6'), findsOneWidget);
      await _tocar(tester, find.byTooltip('Quitar foto nueva 1'));
      expect(find.text('0 de 6'), findsOneWidget);
    });

    testWidgets('si la cámara no abre, lo dice', (tester) async {
      await _abrir(
        tester,
        _servidor(),
        selector: _SelectorFalso(fallaCamara: true),
      );
      await agregar(tester, 'Sacar una foto');
      expect(find.textContaining('No pudimos abrir la cámara'), findsOneWidget);
    });

    testWidgets('más de 6: agrega las que entran y avisa', (tester) async {
      await _abrir(
        tester,
        _servidor(),
        selector: _SelectorFalso(
          deGaleria: [for (var i = 0; i < 8; i++) _foto('$i.jpg')],
        ),
      );
      await agregar(tester, 'Elegir de la galería');
      expect(find.text('6 de 6'), findsOneWidget);
      expect(find.textContaining('Se agregaron 6 de 8'), findsOneWidget);
      expect(find.text('Agregar fotos'), findsNothing);
    });

    testWidgets('la que pesa demasiado no se agrega', (tester) async {
      await _abrir(
        tester,
        _servidor(),
        selector: _SelectorFalso(
          deGaleria: [
            FotoNueva(nombre: 'pesada.png', bytes: Uint8List(maxBytesFoto + 1)),
          ],
        ),
      );
      await agregar(tester, 'Elegir de la galería');
      expect(find.text('0 de 6'), findsOneWidget);
      expect(find.textContaining('pesa más de 2 MB'), findsOneWidget);
    });
  });

  group('referencia de precio (KAN-137)', () {
    Map<String, dynamic> precios({bool coincide = true}) => {
      'precio_mediana': 900,
      'precio_minimo': 700.5,
      'precio_maximo': 1200,
      'cantidad': 4,
      'referencias': [
        {
          'id': 1,
          'producto': 'Zapallo',
          'unidad': 'kg',
          'precio': 500.0,
          'coincide': coincide,
        },
      ],
    };

    testWidgets('la del producto, el rango y el aviso si se aleja', (
      tester,
    ) async {
      final s = _servidor(precios: precios());
      await _abrir(tester, s);
      await _completar(tester); // 1.500,50: el triple de la referencia
      await _asentar(tester);

      final pedido = s.pedidos.lastWhere(
        (p) => p.url.path.endsWith('/categorias/1/precio-sugerido'),
      );
      expect(pedido.url.queryParameters, {
        'unidad': 'kg',
        'titulo': 'Zapallo criollo',
      });
      expect(
        find.textContaining('Precio de referencia del Consorcio ·'),
        findsOneWidget,
      );
      expect(
        find.textContaining(r'$ 500,00 por kg · Zapallo', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining(r'entre $ 700,50 y $ 1.200,00 por kg'),
        findsOneWidget,
      );
      expect(find.textContaining('un 200 % por encima'), findsOneWidget);

      await tester.enterText(_campo(r'Precio ($)'), '520');
      await tester.pump();
      expect(find.textContaining('por encima'), findsNothing);
    });

    testWidgets('si no coincide ninguna, lista las de la categoría', (
      tester,
    ) async {
      await _abrir(tester, _servidor(precios: precios(coincide: false)));
      await _completar(tester);
      await _asentar(tester);
      expect(
        find.textContaining('Precios de referencia del Consorcio'),
        findsOneWidget,
      );
      expect(find.textContaining('· Verduras'), findsOneWidget);
      expect(find.textContaining('por encima'), findsNothing);
    });

    testWidgets('si falla, no se muestra y se puede publicar', (tester) async {
      final resultados = await _abrir(tester, _servidor());
      await _completar(tester);
      await _asentar(tester);
      expect(find.textContaining('referencia'), findsNothing);
      await _tocar(tester, _boton('Publicar'));
      expect(resultados.single, isNotNull);
    });
  });
}
