import 'package:agroconnect/models/publicacion.dart';
import 'package:agroconnect/theme/app_theme.dart';
import 'package:agroconnect/widgets/publicacion_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // El peor caso: título largo (2 líneas), unidad larga, socio, estrellas y
  // distancia.
  final larga = Publicacion.fromJson({
    'id': 1,
    'titulo': 'Zapallo criollo de la cosecha de esta semana [prueba]',
    'descripcion': '',
    'precio': '1234567.00',
    'unidad': 'bolsa de 25 kg',
    'stock': 3,
    'puntuacion_promedio': 4.5,
    'distancia': 12.3,
    'usuario': {
      'id': 2,
      'name': 'Productor con un nombre bastante largo',
      'socio_validado': true,
    },
    'categoria': {'id': 1, 'nombre': 'Verduras'},
  });

  // Si algo se desborda, Flutter tira un error y el test falla.
  for (final escala in [1.0, 1.3, 1.6]) {
    for (final ancho in [150.0, 170.0, 200.0]) {
      testWidgets('no se desborda: letra x$escala, ancho $ancho', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.claro,
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(escala)),
              child: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: ancho,
                      height: PublicacionCard.alto(context, ancho),
                      child: PublicacionCard(publicacion: larga),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.textContaining('Zapallo criollo'), findsOneWidget);
      });
    }
  }
}
