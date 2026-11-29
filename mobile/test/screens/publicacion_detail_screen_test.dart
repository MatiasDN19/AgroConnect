import 'dart:async';

import 'package:agroconnect/models/publicacion.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_detail_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

Map<String, dynamic> _detalle({
  String estado = 'activa',
  List<String> fotos = const [],
  String? telefono = '+543704202022',
  String descripcion = 'Caja de 12 yogures de la cooperativa.',
  bool? esFavorito,
}) => {
  'id': 4,
  'titulo': 'Caja de yogur',
  'descripcion': descripcion,
  'precio': '5000.00',
  'unidad': 'caja',
  'stock': 24,
  'estado': estado,
  'puntuacion_promedio': 4,
  'es_favorito': ?esFavorito,
  'usuario': {
    'id': 3,
    'name': 'Matías Núñez',
    'email': 'privado@ejemplo.com',
    'telefono': telefono,
    'lat': '-26.19',
    'lng': '-58.21',
    'socio_validado': true,
  },
  'categoria': {'id': 3, 'nombre': 'Lácteos'},
  'fotos': [
    for (final (i, f) in fotos.indexed) {'id': i, 'ruta': f},
  ],
  'resenas': [
    {'id': 1, 'puntuacion': 4, 'comentario': 'Muy buenos'},
  ],
};

/// Dos reseñas de ejemplo, de la más nueva a la más vieja (como la API).
final _resenasDeEjemplo = [
  {
    'id': 2,
    'puntuacion': 5,
    'comentario': 'Llegaron frescos y bien envueltos.',
    'compra_verificada': true,
    'usuario': {'id': 8, 'name': 'Ana Ruiz'},
    'created_at': '2026-11-20T15:30:00.000000Z',
  },
  {
    'id': 1,
    'puntuacion': 3,
    'comentario': null,
    'compra_verificada': false,
    'usuario': {'id': 9, 'name': 'Luis Díaz'},
    'created_at': '2026-11-12T12:00:00.000000Z',
  },
];

/// Servicio con un servidor falso: [responder] contesta el detalle y
/// [resenas] las reseñas (por defecto, las de ejemplo).
PublicacionesService _servicio(
  Future<http.Response> Function(http.Request) responder, {
  Future<http.Response> Function(http.Request)? resenas,
}) => PublicacionesService(
  api: ApiClient(
    cliente: MockClient(
      (pedido) => pedido.url.path.endsWith('/resenas')
          ? (resenas ?? (_) async => json({'data': _resenasDeEjemplo}))(pedido)
          : responder(pedido),
    ),
    tokens: TokensEnMemoria('1|abc'),
    baseUrl: 'http://api.test/api',
  ),
);

Widget _pantalla(
  PublicacionesService servicio, {
  Publicacion? inicial,
  int? usuarioId,
}) => app(
  PublicacionDetailScreen(
    id: 4,
    inicial: inicial,
    servicio: servicio,
    usuarioId: usuarioId,
  ),
);

/// Abre el detalle de una publicación cuyo productor tiene [telefono] y baja
/// hasta la tarjeta del productor.
Future<void> _abrirConTelefono(
  WidgetTester tester,
  String? telefono, {
  int? usuarioId,
}) async {
  comoCelular(tester);
  await tester.pumpWidget(
    _pantalla(
      _servicio((_) async => json({'data': _detalle(telefono: telefono)})),
      usuarioId: usuarioId,
    ),
  );
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Matías Núñez'), 200);
}

void main() {
  testWidgets('arranca con lo de la tarjeta y después completa el resto', (
    tester,
  ) async {
    comoCelular(tester);
    final respuesta = Completer<http.Response>();
    final servicio = _servicio((_) => respuesta.future);
    final inicial = Publicacion.fromJson(_detalle()..remove('resenas'));

    await tester.pumpWidget(_pantalla(servicio, inicial: inicial));
    await tester.pump();

    // Lo de la tarjeta ya se ve; la descripción todavía no.
    expect(find.text('Caja de yogur'), findsWidgets);
    expect(find.text('Descripción'), findsNothing);

    respuesta.complete(json({'data': _detalle()}));
    await tester.pumpAndSettle();

    expect(find.text('Descripción'), findsOneWidget);
    expect(find.text('Caja de 12 yogures de la cooperativa.'), findsOneWidget);
    expect(
      find.textContaining(r'$ 5.000,00', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('24 disponibles'), findsOneWidget);
    expect(find.text('4,0 · 1 reseña'), findsOneWidget);
    expect(find.text('Lácteos'), findsOneWidget);
  });

  testWidgets('celular: botón de WhatsApp (y no el de llamar); sin email', (
    tester,
  ) async {
    await _abrirConTelefono(tester, '+543704202022');

    expect(find.text('Socio del Consorcio de Laguna Naineck'), findsOneWidget);
    expect(find.text('Escribir por WhatsApp'), findsOneWidget);
    // Un solo camino de contacto, sin repetir el número.
    expect(find.textContaining('Llamar'), findsNothing);
    // La API manda el email del productor, pero la app no lo muestra.
    expect(find.textContaining('privado@ejemplo.com'), findsNothing);
  });

  testWidgets('fijo o mal cargado: "Llamar al…" en vez de WhatsApp', (
    tester,
  ) async {
    await _abrirConTelefono(tester, '4251234');

    expect(find.text('Llamar al 4251234'), findsOneWidget);
    expect(find.text('Escribir por WhatsApp'), findsNothing);
  });

  testWidgets('sin teléfono: lo avisa, sin botones', (tester) async {
    await _abrirConTelefono(tester, '  ');

    expect(find.text('No cargó un teléfono de contacto.'), findsOneWidget);
    expect(find.textContaining('Llamar'), findsNothing);
    expect(find.text('Escribir por WhatsApp'), findsNothing);
  });

  testWidgets('el dueño ve su teléfono, sin botones de contacto', (
    tester,
  ) async {
    // El productor de la publicación es el usuario 3.
    await _abrirConTelefono(tester, '+543704202022', usuarioId: 3);

    expect(
      find.textContaining(
        'Tu teléfono de contacto: +543704202022',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.text('Escribir por WhatsApp'), findsNothing);
  });

  testWidgets('varias fotos: contador que cambia al deslizar', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(
      _pantalla(
        _servicio(
          (_) async => json({
            'data': _detalle(fotos: ['a.webp', 'b.webp', 'c.webp']),
          }),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 / 3'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('pausada: lo avisa con una etiqueta', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(
      _pantalla(
        _servicio((_) async => json({'data': _detalle(estado: 'pausada')})),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pausada'), findsOneWidget);
  });

  testWidgets('si ya no existe, lo dice', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(
      _pantalla(
        _servicio((_) async => json({'message': 'No encontrado.'}, 404)),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Esta publicación ya no está disponible.'),
      findsOneWidget,
    );
  });

  testWidgets('sin conexión: error y reintentar', (tester) async {
    comoCelular(tester);
    var intentos = 0;
    final servicio = _servicio((_) async {
      intentos++;
      if (intentos == 1) throw http.ClientException('Connection refused');
      return json({'data': _detalle()});
    });

    await tester.pumpWidget(_pantalla(servicio));
    await tester.pumpAndSettle();
    expect(
      find.text('No pudimos conectarnos. Revisá tu conexión y probá de nuevo.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Descripción'), findsOneWidget);
  });

  testWidgets('reseñas: promedio arriba y cada una con autor, fecha y texto', (
    tester,
  ) async {
    comoCelular(tester);
    await tester.pumpWidget(
      _pantalla(_servicio((_) async => json({'data': _detalle()}))),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Luis Díaz'), 200);

    // Promedio de 5 y 3 = 4,0, de 2 reseñas.
    expect(find.text('4,0 de 5 (2)'), findsOneWidget);
    expect(find.text('Ana Ruiz'), findsOneWidget);
    expect(find.text('20 de noviembre de 2026'), findsOneWidget);
    expect(find.text('Llegaron frescos y bien envueltos.'), findsOneWidget);
    expect(find.bySemanticsLabel('5,0 de 5 estrellas'), findsOneWidget);
    expect(find.bySemanticsLabel('3,0 de 5 estrellas'), findsOneWidget);

    // Las dos reseñas arrancan alineadas a la izquierda, aunque una tenga
    // poco texto.
    expect(
      tester.getTopLeft(find.text('Luis Díaz')).dx -
          tester.getTopRight(find.bySemanticsLabel('3,0 de 5 estrellas')).dx,
      lessThan(20),
    );
    expect(
      tester.getTopLeft(find.bySemanticsLabel('3,0 de 5 estrellas')).dx,
      tester.getTopLeft(find.bySemanticsLabel('5,0 de 5 estrellas')).dx,
    );
  });

  testWidgets('sin reseñas: lo dice, sin promedio', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(
      _pantalla(
        _servicio(
          (_) async => json({'data': _detalle()}),
          resenas: (_) async => json({'data': []}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Todavía no hay reseñas para esta publicación.'),
      200,
    );

    expect(find.textContaining('de 5 ('), findsNothing);
  });

  testWidgets('si fallan las reseñas, solo esa sección avisa y reintenta', (
    tester,
  ) async {
    comoCelular(tester);
    var intentos = 0;
    await tester.pumpWidget(
      _pantalla(
        _servicio(
          (_) async => json({'data': _detalle()}),
          resenas: (_) async {
            intentos++;
            if (intentos == 1) throw http.ClientException('Connection refused');
            return json({'data': _resenasDeEjemplo});
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // El resto del detalle se ve igual.
    expect(find.text('Descripción'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Reintentar'), 200);
    expect(
      find.text('No pudimos conectarnos. Revisá tu conexión y probá de nuevo.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Ana Ruiz'), 200);
    expect(intentos, 2);
  });

  group('favorito (KAN-191)', () {
    /// Detalle con un servidor que guarda y saca favoritos; si [falla], el
    /// guardar/sacar no anda.
    Future<List<http.Request>> abrir(
      WidgetTester tester, {
      bool esFavorito = false,
      bool falla = false,
      int? usuarioId,
      List<bool>? avisos,
    }) async {
      comoCelular(tester);
      final pedidos = <http.Request>[];
      await tester.pumpWidget(
        app(
          PublicacionDetailScreen(
            id: 4,
            usuarioId: usuarioId,
            alCambiarFavorito: avisos?.add,
            servicio: _servicio((pedido) async {
              pedidos.add(pedido);
              if (pedido.url.path.endsWith('/favorito')) {
                if (falla) throw http.ClientException('Connection refused');
                return json({'es_favorito': pedido.method == 'POST'});
              }
              return json({'data': _detalle(esFavorito: esFavorito)});
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return pedidos;
    }

    testWidgets('el corazón la guarda, avisa y se puede volver a sacar', (
      tester,
    ) async {
      final avisos = <bool>[];
      final pedidos = await abrir(tester, avisos: avisos);

      await tester.tap(find.byTooltip('Guardar en favoritos'));
      await tester.pumpAndSettle();
      expect(pedidos.last.method, 'POST');
      expect(pedidos.last.url.path, endsWith('/publicaciones/4/favorito'));
      expect(find.byTooltip('Sacar de favoritos'), findsOneWidget);
      expect(find.text('La guardaste en Mis favoritos.'), findsOneWidget);

      await tester.tap(find.byTooltip('Sacar de favoritos'));
      await tester.pumpAndSettle();
      expect(pedidos.last.method, 'DELETE');
      expect(find.byTooltip('Guardar en favoritos'), findsOneWidget);
      expect(avisos, [true, false]);
    });

    testWidgets('si no se puede guardar, vuelve a como estaba y avisa', (
      tester,
    ) async {
      final avisos = <bool>[];
      await abrir(tester, esFavorito: true, falla: true, avisos: avisos);

      await tester.tap(find.byTooltip('Sacar de favoritos'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Sacar de favoritos'), findsOneWidget);
      expect(
        find.text(
          'No pudimos conectarnos. Revisá tu conexión y probá de nuevo.',
        ),
        findsOneWidget,
      );
      expect(avisos, isEmpty);
    });

    testWidgets('en una publicación propia no está el corazón', (tester) async {
      await abrir(tester, usuarioId: 3);
      expect(find.byTooltip('Guardar en favoritos'), findsNothing);
    });

    testWidgets('hasta que llega el detalle no está (no se sabe si es)', (
      tester,
    ) async {
      comoCelular(tester);
      final respuesta = Completer<http.Response>();
      await tester.pumpWidget(
        _pantalla(
          _servicio((_) => respuesta.future),
          inicial: Publicacion.fromJson(_detalle()),
        ),
      );
      await tester.pump();
      expect(find.byTooltip('Guardar en favoritos'), findsNothing);

      respuesta.complete(json({'data': _detalle(esFavorito: false)}));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Guardar en favoritos'), findsOneWidget);
    });
  });
}
