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
}) => {
  'id': 4,
  'titulo': 'Caja de yogur',
  'descripcion': descripcion,
  'precio': '5000.00',
  'unidad': 'caja',
  'stock': 24,
  'estado': estado,
  'puntuacion_promedio': 4,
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

PublicacionesService _servicio(
  Future<http.Response> Function(http.Request) responder,
) => PublicacionesService(
  api: ApiClient(
    cliente: MockClient(responder),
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
}
