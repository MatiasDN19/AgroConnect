import 'package:agroconnect/screens/productores/perfil_productor_screen.dart';

import 'dart:async';
import 'dart:convert' show jsonDecode;

import 'package:agroconnect/models/publicacion.dart';
import 'package:agroconnect/screens/publicaciones/publicacion_detail_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:agroconnect/widgets/barra_compra.dart';
import 'package:agroconnect/widgets/hoja_denuncia.dart';
import 'package:agroconnect/widgets/hoja_solicitud_compra.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:agroconnect/services/auth_service.dart';
import 'package:agroconnect/services/solicitudes_compra_service.dart';
import 'package:agroconnect/models/usuario.dart';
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
  Map<String, dynamic>? miSolicitud,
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
  'mi_solicitud': ?miSolicitud,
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
  String rol = Roles.comprador,
}) => app(
  PublicacionDetailScreen(
    id: 4,
    inicial: inicial,
    servicio: servicio,
    usuario: usuarioDePrueba(usuarioId, rol: rol),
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
    // El precio va en el detalle y en la barra de compra de abajo.
    expect(
      find.textContaining(r'$ 5.000,00', findRichText: true),
      findsNWidgets(2),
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

    await tester.ensureVisible(find.text('Reintentar'));
    await tester.pumpAndSettle();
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
            usuario: usuarioDePrueba(usuarioId),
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

  group('dejar una reseña (KAN-122)', () {
    /// Abre el detalle con un servidor que guarda reseñas de verdad (las
    /// suma a la lista). [alPublicar] reemplaza la respuesta del POST (para
    /// probar errores) y [alPedirUsuario] la de `GET /user`.
    Future<List<http.Request>> abrir(
      WidgetTester tester, {
      int? usuarioId = 5,
      bool emailVerificado = true,
      http.Response Function()? alPublicar,
      http.Response Function()? alPedirUsuario,
    }) async {
      comoCelular(tester);
      final pedidos = <http.Request>[];
      final resenas = [..._resenasDeEjemplo];
      Future<http.Response> responder(http.Request pedido) async {
        pedidos.add(pedido);
        final ruta = pedido.url.path;
        if (ruta.endsWith('/resenas') && pedido.method == 'POST') {
          if (alPublicar != null) return alPublicar();
          final cuerpo = jsonDecode(pedido.body) as Map<String, dynamic>;
          final nueva = {
            'id': 9,
            'usuario_id': usuarioId,
            'puntuacion': cuerpo['puntuacion'],
            'comentario': cuerpo['comentario'],
            'compra_verificada': false,
            'usuario': {'id': usuarioId, 'name': 'Carlos Gómez'},
            'created_at': '2026-11-28T15:00:00.000000Z',
          };
          resenas.insert(0, nueva);
          return json({'data': nueva}, 201);
        }
        if (ruta.endsWith('/resenas')) return json({'data': resenas});
        if (ruta.endsWith('/email/reenviar-verificacion')) {
          return json({
            'message': 'Se envió un nuevo enlace de verificación a tu correo.',
          });
        }
        if (ruta.endsWith('/user')) {
          return alPedirUsuario?.call() ??
              json({
                'id': usuarioId,
                'name': 'Carlos Gómez',
                'email': 'carlos@ejemplo.com',
                'rol': 'comprador',
                'email_verified_at': null,
              });
        }
        return json({'data': _detalle()});
      }

      final api = ApiClient(
        cliente: MockClient(responder),
        tokens: TokensEnMemoria('1|abc'),
        baseUrl: 'http://api.test/api',
      );
      await tester.pumpWidget(
        app(
          PublicacionDetailScreen(
            id: 4,
            usuario: usuarioDePrueba(
              usuarioId,
              emailVerificado: emailVerificado,
            ),
            servicio: PublicacionesService(api: api),
            auth: AuthService(api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Luis Díaz'), 200);
      await tester.pumpAndSettle();
      return pedidos;
    }

    Future<void> abrirHoja(WidgetTester tester) async {
      await tester.scrollUntilVisible(find.text('Dejar una reseña'), 200);
      await tester.tap(find.text('Dejar una reseña'));
      await tester.pumpAndSettle();
    }

    testWidgets('elige estrellas, comenta y la reseña aparece arriba', (
      tester,
    ) async {
      final pedidos = await abrir(tester);
      await abrirHoja(tester);

      expect(find.text('Dejá tu reseña'), findsOneWidget);
      // Sin estrellas no se manda.
      await tester.tap(find.text('Publicar reseña'));
      await tester.pumpAndSettle();
      expect(find.text('Elegí de 1 a 5 estrellas.'), findsOneWidget);
      expect(pedidos.where((p) => p.method == 'POST'), isEmpty);

      await tester.tap(find.byTooltip('4 estrellas (Muy bueno)'));
      await tester.pump();
      expect(find.text('Muy bueno'), findsOneWidget);
      expect(find.text('Elegí de 1 a 5 estrellas.'), findsNothing);
      await tester.enterText(find.byType(TextField), '  Muy ricos.  ');
      await tester.tap(find.text('Publicar reseña'));
      await tester.pumpAndSettle();

      final envio = pedidos.lastWhere((p) => p.method == 'POST');
      expect(envio.url.path, endsWith('/publicaciones/4/resenas'));
      expect(jsonDecode(envio.body), {
        'puntuacion': 4,
        'comentario': 'Muy ricos.',
      });
      expect(find.text('Dejá tu reseña'), findsNothing); // se cerró la hoja
      expect(find.text('¡Gracias! Publicamos tu reseña.'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Muy ricos.'), 200);
      expect(find.text('Carlos Gómez'), findsOneWidget);
      expect(find.text('Dejar una reseña'), findsNothing);
      expect(
        find.textContaining('Ya dejaste tu reseña en esta publicación.'),
        findsOneWidget,
      );
    });

    testWidgets('el botón de publicar no queda debajo de la barra del celu', (
      tester,
    ) async {
      // Barra de navegación de 48 de alto (144 px a 3x), como la del Samsung.
      tester.view.padding = const FakeViewPadding(bottom: 144);
      addTearDown(tester.view.resetPadding);
      await abrir(tester);
      await abrirHoja(tester);

      final boton = tester.getRect(find.text('Publicar reseña'));
      final alto =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(boton.bottom, lessThanOrEqualTo(alto - 48));
    });

    testWidgets('sin comentario no lo manda', (tester) async {
      final pedidos = await abrir(tester);
      await abrirHoja(tester);

      await tester.tap(find.byTooltip('5 estrellas (Excelente)'));
      await tester.tap(find.text('Publicar reseña'));
      await tester.pumpAndSettle();

      final envio = pedidos.lastWhere((p) => p.method == 'POST');
      expect(jsonDecode(envio.body), {'puntuacion': 5});
    });

    testWidgets('si ya la reseñó, en vez del botón le agradece', (
      tester,
    ) async {
      await abrir(tester, usuarioId: 8); // Ana Ruiz, la de 5 estrellas
      expect(find.text('Dejar una reseña'), findsNothing);
      expect(
        find.textContaining('Ya dejaste tu reseña en esta publicación.'),
        findsOneWidget,
      );
    });

    testWidgets('el dueño no ve el botón ni el agradecimiento', (tester) async {
      await abrir(tester, usuarioId: 3);
      expect(find.text('Dejar una reseña'), findsNothing);
      expect(find.textContaining('Ya dejaste tu reseña'), findsNothing);
    });

    testWidgets('el error de la API ("ya la reseñaste") queda en la hoja', (
      tester,
    ) async {
      await abrir(
        tester,
        alPublicar: () => json({
          'message': 'Ya dejaste una reseña en esta publicación.',
          'errors': {
            'publicacion': ['Ya dejaste una reseña en esta publicación.'],
          },
        }, 422),
      );
      await abrirHoja(tester);
      await tester.tap(find.byTooltip('3 estrellas (Bueno)'));
      await tester.tap(find.text('Publicar reseña'));
      await tester.pumpAndSettle();

      expect(find.text('Dejá tu reseña'), findsOneWidget); // sigue abierta
      expect(
        find.text('Ya dejaste una reseña en esta publicación.'),
        findsOneWidget,
      );
    });

    testWidgets('sin el email verificado avisa y deja reenviar el mail', (
      tester,
    ) async {
      final pedidos = await abrir(tester, emailVerificado: false);
      await tester.scrollUntilVisible(find.text('Reenviar el email'), 200);

      expect(find.text('Dejar una reseña'), findsNothing);
      expect(
        find.textContaining('tenés que verificar tu email'),
        findsOneWidget,
      );

      await tester.tap(find.text('Reenviar el email'));
      await tester.pumpAndSettle();
      expect(pedidos.last.url.path, endsWith('/email/reenviar-verificacion'));
      expect(
        find.text('Se envió un nuevo enlace de verificación a tu correo.'),
        findsOneWidget,
      );

      // Todavía no tocó el link: sigue el aviso. (Primero se va el mensaje
      // de abajo, que tapa el botón.)
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya lo verifiqué'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Todavía no figura verificado'),
        findsOneWidget,
      );
      expect(find.text('Dejar una reseña'), findsNothing);
    });

    testWidgets('"Ya lo verifiqué" con el email verificado muestra el botón', (
      tester,
    ) async {
      await abrir(
        tester,
        emailVerificado: false,
        alPedirUsuario: () => json({
          'id': 5,
          'name': 'Carlos Gómez',
          'email': 'carlos@ejemplo.com',
          'rol': 'comprador',
          'email_verified_at': '2026-11-28T15:00:00.000000Z',
        }),
      );
      await tester.scrollUntilVisible(find.text('Ya lo verifiqué'), 200);
      await tester.tap(find.text('Ya lo verifiqué'));
      await tester.pumpAndSettle();

      expect(find.text('¡Listo! Ya podés dejar tu reseña.'), findsOneWidget);
      expect(find.text('Dejar una reseña'), findsOneWidget);
    });

    testWidgets('si la API pide verificar (409), cierra la hoja y avisa', (
      tester,
    ) async {
      await abrir(
        tester,
        alPublicar: () => json({
          'message': 'Tu correo electrónico no está verificado.',
          'code': 'email_no_verificado',
        }, 409),
      );
      await abrirHoja(tester);
      await tester.tap(find.byTooltip('2 estrellas (Regular)'));
      await tester.tap(find.text('Publicar reseña'));
      await tester.pumpAndSettle();

      expect(find.text('Dejá tu reseña'), findsNothing);
      expect(find.text('Reenviar el email'), findsOneWidget);
    });
  });

  group('solicitar compra (KAN-120)', () {
    /// Abre el detalle (stock 24, \$ 5.000 la caja) con un servidor que
    /// recibe solicitudes. [alSolicitar] reemplaza la respuesta del POST.
    Future<List<http.Request>> abrir(
      WidgetTester tester, {
      int? usuarioId = 5,
      String rol = Roles.comprador,
      bool emailVerificado = true,
      String estado = 'activa',
      Map<String, dynamic>? miSolicitud,
      http.Response Function()? alSolicitar,
    }) async {
      comoCelular(tester);
      final pedidos = <http.Request>[];
      Future<http.Response> responder(http.Request pedido) async {
        pedidos.add(pedido);
        final ruta = pedido.url.path;
        if (ruta.endsWith('/solicitudes-compra')) {
          if (alSolicitar != null) return alSolicitar();
          final cuerpo = jsonDecode(pedido.body) as Map<String, dynamic>;
          return json({
            'data': {
              'id': 30,
              'publicacion_id': 4,
              'usuario_id': usuarioId,
              'cantidad': cuerpo['cantidad'],
              'mensaje': cuerpo['mensaje'],
              'estado': 'pendiente',
              'created_at': '2026-11-28T15:00:00.000000Z',
            },
          }, 201);
        }
        if (ruta.endsWith('/resenas')) return json({'data': []});
        return json({
          'data': _detalle(estado: estado, miSolicitud: miSolicitud),
        });
      }

      final api = ApiClient(
        cliente: MockClient(responder),
        tokens: TokensEnMemoria('1|abc'),
        baseUrl: 'http://api.test/api',
      );
      await tester.pumpWidget(
        app(
          PublicacionDetailScreen(
            id: 4,
            usuario: usuarioDePrueba(
              usuarioId,
              rol: rol,
              emailVerificado: emailVerificado,
            ),
            servicio: PublicacionesService(api: api),
            solicitudes: SolicitudesCompraService(api: api),
            auth: AuthService(api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return pedidos;
    }

    Future<void> abrirHoja(WidgetTester tester) async {
      await tester.tap(find.text('Solicitar compra'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'elige cantidad, ve el subtotal y queda "esperando respuesta"',
      (tester) async {
        final pedidos = await abrir(tester);
        await abrirHoja(tester);

        expect(find.text('Disponibles: 24 caja'), findsOneWidget);
        // El subtotal de la hoja (la barra de atrás también muestra el precio).
        Finder enHoja(String texto) => find.descendant(
          of: find.byType(HojaSolicitudCompra),
          matching: find.text(texto),
        );
        expect(enHoja(r'$ 5.000,00'), findsOneWidget); // subtotal de 1
        await tester.tap(find.byTooltip('Uno más'));
        await tester.pump();
        expect(enHoja(r'$ 10.000,00'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Mensaje (opcional)'),
          'Paso el sábado.',
        );
        await tester.tap(find.text('Enviar solicitud'));
        await tester.pumpAndSettle();

        final envio = pedidos.lastWhere((p) => p.method == 'POST');
        expect(envio.url.path, endsWith('/publicaciones/4/solicitudes-compra'));
        expect(jsonDecode(envio.body), {
          'cantidad': 2,
          'mensaje': 'Paso el sábado.',
        });
        expect(find.text('Enviar solicitud'), findsNothing); // se cerró
        expect(
          find.text('Le mandamos tu solicitud al productor.'),
          findsOneWidget,
        );
        expect(
          find.text('Solicitud enviada: esperando respuesta'),
          findsOneWidget,
        );
        // Con una pendiente no se puede pedir otra.
        expect(find.text('Solicitar compra'), findsNothing);
        expect(find.text('Pedir otra vez'), findsNothing);
      },
    );

    testWidgets('más que el stock: avisa sin mandar nada', (tester) async {
      final pedidos = await abrir(tester);
      await abrirHoja(tester);

      await tester.enterText(find.widgetWithText(TextField, '1'), '30');
      await tester.pump();
      expect(find.byTooltip('Uno más'), findsOneWidget);
      await tester.tap(find.text('Enviar solicitud'));
      await tester.pumpAndSettle();

      expect(find.text('Elegí una cantidad entre 1 y 24.'), findsOneWidget);
      expect(pedidos.where((p) => p.method == 'POST'), isEmpty);
    });

    testWidgets(
      'el error de la API ("ya tenés una pendiente") queda en la hoja',
      (tester) async {
        await abrir(
          tester,
          alSolicitar: () => json({
            'message': 'Ya tenés una solicitud pendiente.',
            'errors': {
              'publicacion': ['Ya tenés una solicitud pendiente.'],
            },
          }, 422),
        );
        await abrirHoja(tester);
        await tester.tap(find.text('Enviar solicitud'));
        await tester.pumpAndSettle();

        expect(find.text('Enviar solicitud'), findsOneWidget); // sigue abierta
        expect(find.text('Ya tenés una solicitud pendiente.'), findsOneWidget);
      },
    );

    testWidgets('el dueño no ve la barra', (tester) async {
      await abrir(tester, usuarioId: 3); // el productor
      expect(find.byType(BarraCompra), findsNothing);
    });

    testWidgets('el admin tampoco (modera, no compra)', (tester) async {
      await abrir(tester, rol: Roles.admin);
      expect(find.byType(BarraCompra), findsNothing);
    });

    testWidgets('si la rechazaron, lo dice y deja pedir otra vez', (
      tester,
    ) async {
      await abrir(
        tester,
        miSolicitud: {
          'estado': 'rechazada',
          'created_at': '2026-11-20T15:00:00.000000Z',
        },
      );
      expect(find.text('El productor rechazó tu solicitud'), findsOneWidget);
      expect(
        find.text('La enviaste el 20 de noviembre de 2026.'),
        findsOneWidget,
      );
      expect(find.text('Pedir otra vez'), findsOneWidget);
    });

    testWidgets('pausada y sin solicitud: no hay barra', (tester) async {
      await abrir(tester, estado: 'pausada');
      expect(find.byType(BarraCompra), findsNothing);
    });

    testWidgets('pausada con una solicitud: se ve en qué quedó, sin pedir', (
      tester,
    ) async {
      await abrir(
        tester,
        estado: 'pausada',
        miSolicitud: {
          'estado': 'aceptada',
          'created_at': '2026-11-20T15:00:00.000000Z',
        },
      );
      expect(find.text('¡El productor aceptó tu solicitud!'), findsOneWidget);
      expect(find.text('Pedir otra vez'), findsNothing);
    });

    testWidgets('sin el email verificado, avisa en vez de abrir la hoja', (
      tester,
    ) async {
      await abrir(tester, emailVerificado: false);
      await abrirHoja(tester);

      expect(find.text('Enviar solicitud'), findsNothing);
      expect(
        find.textContaining('Para solicitar una compra tenés que verificar'),
        findsOneWidget,
      );
    });

    testWidgets('si la API pide verificar (409), cierra la hoja y avisa', (
      tester,
    ) async {
      await abrir(
        tester,
        alSolicitar: () => json({
          'message': 'Tu correo electrónico no está verificado.',
          'code': 'email_no_verificado',
        }, 409),
      );
      await abrirHoja(tester);
      await tester.tap(find.text('Enviar solicitud'));
      await tester.pumpAndSettle();

      expect(find.text('Enviar solicitud'), findsNothing);
      expect(
        find.textContaining('Para solicitar una compra tenés que verificar'),
        findsOneWidget,
      );
    });
  });

  group('denunciar (KAN-133)', () {
    /// Abre el detalle con un servidor que recibe denuncias. [alDenunciar]
    /// reemplaza la respuesta del POST.
    Future<List<http.Request>> abrir(
      WidgetTester tester, {
      int? usuarioId = 5,
      String rol = Roles.comprador,
      bool emailVerificado = true,
      http.Response Function()? alDenunciar,
    }) async {
      comoCelular(tester);
      final pedidos = <http.Request>[];
      Future<http.Response> responder(http.Request pedido) async {
        pedidos.add(pedido);
        final ruta = pedido.url.path;
        if (ruta.endsWith('/denuncias')) {
          if (alDenunciar != null) return alDenunciar();
          final cuerpo = jsonDecode(pedido.body) as Map<String, dynamic>;
          return json({
            'data': {
              'id': 3,
              'usuario_id': usuarioId,
              'publicacion_id': 4,
              'motivo': cuerpo['motivo'],
              'descripcion': cuerpo['descripcion'],
              'estado': 'pendiente',
            },
          }, 201);
        }
        if (ruta.endsWith('/resenas')) return json({'data': []});
        return json({'data': _detalle()});
      }

      final api = ApiClient(
        cliente: MockClient(responder),
        tokens: TokensEnMemoria('1|abc'),
        baseUrl: 'http://api.test/api',
      );
      await tester.pumpWidget(
        app(
          PublicacionDetailScreen(
            id: 4,
            usuario: usuarioDePrueba(
              usuarioId,
              rol: rol,
              emailVerificado: emailVerificado,
            ),
            servicio: PublicacionesService(api: api),
            auth: AuthService(api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return pedidos;
    }

    Future<void> abrirHoja(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Denunciar publicación'));
      await tester.pumpAndSettle();
    }

    Future<void> enviar(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Enviar denuncia'));
      await tester.tap(find.text('Enviar denuncia'));
      await tester.pumpAndSettle();
    }

    testWidgets('elige un motivo, la manda y queda "ya la denunciaste"', (
      tester,
    ) async {
      final pedidos = await abrir(tester);
      await abrirHoja(tester);

      expect(find.byType(HojaDenuncia), findsOneWidget);
      for (final motivo in motivosDenuncia) {
        expect(find.text(motivo), findsOneWidget);
      }
      await tester.tap(find.text('Precio abusivo'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Detalles (opcional)'),
        'Lo cobra el doble.',
      );
      await enviar(tester);

      final envio = pedidos.lastWhere((p) => p.method == 'POST');
      expect(envio.url.path, endsWith('/publicaciones/4/denuncias'));
      expect(jsonDecode(envio.body), {
        'motivo': 'Precio abusivo',
        'descripcion': 'Lo cobra el doble.',
      });
      expect(find.byType(HojaDenuncia), findsNothing); // se cerró
      expect(
        find.text('Gracias. Un administrador va a revisar tu denuncia.'),
        findsOneWidget,
      );

      // En el menú ya no se puede volver a denunciar.
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Ya la denunciaste'), findsOneWidget);
      expect(find.text('Denunciar publicación'), findsNothing);
    });

    testWidgets('sin motivo no la manda', (tester) async {
      final pedidos = await abrir(tester);
      await abrirHoja(tester);
      await enviar(tester);

      expect(find.text('Elegí un motivo.'), findsOneWidget);
      expect(pedidos.where((p) => p.method == 'POST'), isEmpty);
    });

    testWidgets('con "Otro" hay que contar qué pasa', (tester) async {
      final pedidos = await abrir(tester);
      await abrirHoja(tester);
      await tester.tap(find.text('Otro'));
      await tester.pump();

      expect(find.text('Contanos qué pasa'), findsOneWidget);
      await enviar(tester);
      expect(
        find.text('Contanos qué pasa con esta publicación.'),
        findsOneWidget,
      );
      expect(pedidos.where((p) => p.method == 'POST'), isEmpty);
    });

    testWidgets('el error de la API ("ya la denunciaste") queda en la hoja', (
      tester,
    ) async {
      await abrir(
        tester,
        alDenunciar: () => json({
          'message': 'Ya denunciaste esta publicación.',
          'errors': {
            'publicacion': ['Ya denunciaste esta publicación.'],
          },
        }, 422),
      );
      await abrirHoja(tester);
      await tester.tap(find.text('Posible estafa'));
      await tester.pump();
      await enviar(tester);

      expect(find.byType(HojaDenuncia), findsOneWidget); // sigue abierta
      expect(find.text('Ya denunciaste esta publicación.'), findsOneWidget);
    });

    testWidgets('el dueño no ve el menú', (tester) async {
      await abrir(tester, usuarioId: 3); // el productor
      expect(find.byTooltip('Más opciones'), findsNothing);
    });

    testWidgets('el admin tampoco (modera desde su panel)', (tester) async {
      await abrir(tester, rol: Roles.admin);
      expect(find.byTooltip('Más opciones'), findsNothing);
    });

    testWidgets('sin el email verificado, avisa en vez de abrir la hoja', (
      tester,
    ) async {
      await abrir(tester, emailVerificado: false);
      await abrirHoja(tester);

      expect(find.byType(HojaDenuncia), findsNothing);
      expect(
        find.textContaining(
          'Para denunciar una publicación tenés que verificar',
        ),
        findsOneWidget,
      );
    });

    testWidgets('si la API pide verificar (409), cierra la hoja y avisa', (
      tester,
    ) async {
      await abrir(
        tester,
        alDenunciar: () => json({
          'message': 'Tu correo electrónico no está verificado.',
          'code': 'email_no_verificado',
        }, 409),
      );
      await abrirHoja(tester);
      await tester.tap(find.text('Posible estafa'));
      await tester.pump();
      await enviar(tester);

      expect(find.byType(HojaDenuncia), findsNothing);
      expect(
        find.textContaining(
          'Para denunciar una publicación tenés que verificar',
        ),
        findsOneWidget,
      );
    });
  });

  group('lo que se sumó del productor y las reseñas', () {
    Future<void> abrir(
      WidgetTester tester,
      Map<String, dynamic> cambios, {
      int usuarioId = 7,
      String rol = Roles.comprador,
    }) async {
      comoCelular(tester);
      final base = _detalle();
      await tester.pumpWidget(
        _pantalla(
          _servicio(
            (pedido) async => pedido.url.path.contains('/productores/')
                ? json({'message': 'No encontrado'}, 404)
                : json({
                    'data': {
                      ...base,
                      ...cambios,
                      'usuario': {
                        ...base['usuario'] as Map<String, dynamic>,
                        'localidad': cambios['localidad'],
                      },
                    },
                  }),
          ),
          usuarioId: usuarioId,
          rol: rol,
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (localidad, km, texto) in [
      ('Laguna Naineck', 12.3, 'Laguna Naineck · a 12 km'),
      ('Laguna Naineck', null, 'Laguna Naineck'),
      (null, 0.4, 'A menos de 1 km'),
    ]) {
      testWidgets('ubicación (KAN-335): "$texto"', (tester) async {
        await abrir(tester, {'localidad': localidad, 'distancia_km': km});
        expect(find.text(texto, skipOffstage: false), findsOneWidget);
      });
    }

    testWidgets('lleva al perfil del productor (KAN-327)', (tester) async {
      await abrir(tester, {});
      final link = find.text('Ver perfil y otras publicaciones');
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(PerfilProductorScreen), findsOneWidget);
    });

    testWidgets('"Compra verificada" solo en quien compró (KAN-332)', (
      tester,
    ) async {
      await abrir(tester, {});
      await tester.scrollUntilVisible(
        find.text('Luis Díaz'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Compra verificada', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('pausada sin stock: lo explica (KAN-234)', (tester) async {
      await abrir(tester, {'estado': 'pausada', 'stock': 0});
      expect(
        find.text(
          'Esta publicación se pausó automáticamente por falta de stock.',
        ),
        findsOneWidget,
      );
    });

    for (final (quien, usuarioId, rol, cantidad) in [
      ('el dueño', 3, Roles.productor, 1),
      ('un admin', 1, Roles.admin, 1),
      ('otro', 7, Roles.comprador, 0),
    ]) {
      testWidgets('$quien ${cantidad == 1 ? 'puede' : 'no puede'} editarla y '
          'cambiarle el estado (KAN-107)', (tester) async {
        await abrir(tester, {}, usuarioId: usuarioId, rol: rol);
        for (final accion in ['Editar', 'Pausar', 'Marcar como vendida']) {
          expect(find.text(accion), findsNWidgets(cantidad));
        }
      });
    }

    testWidgets('bloqueada: el dueño ve el motivo y no la puede tocar', (
      tester,
    ) async {
      await abrir(tester, {
        'estado': 'bloqueada',
        'motivo_bloqueo': 'Datos falsos.',
      }, usuarioId: 3);
      expect(
        find.text('La bloqueó un administrador. Motivo: Datos falsos.'),
        findsOneWidget,
      );
      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('recuerda que ya la había denunciado', (tester) async {
      await abrir(tester, {
        'mi_denuncia': {
          'estado': 'pendiente',
          'created_at': '2026-12-01T12:00:00.000000Z',
        },
      });
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Ya la denunciaste'), findsOneWidget);
    });
  });
}
