import 'package:agroconnect/screens/alertas/alertas_screen.dart';
import 'package:agroconnect/services/alertas_service.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import '../support/app_de_prueba.dart';
import '../support/tokens_en_memoria.dart';

AlertasService _servicio(List<Map<String, dynamic>> alertas) => AlertasService(
  api: ApiClient(
    cliente: MockClient((pedido) async => json({'data': alertas})),
    tokens: TokensEnMemoria('1|abc'),
    baseUrl: 'http://api.test/api',
  ),
);

void main() {
  testWidgets('muestra cada notificación con su fecha, en orden', (
    tester,
  ) async {
    comoCelular(tester);
    await tester.pumpWidget(
      app(
        AlertasScreen(
          servicio: _servicio([
            {
              'id': 2,
              'tipo': 'nueva_solicitud_compra',
              'mensaje': 'Ana te pidió 3 kg de tomate.',
              'leida': false,
              'created_at': '2026-12-05T13:00:00.000000Z',
            },
            {
              'id': 1,
              'tipo': 'nueva_resena',
              'mensaje': 'Te dejaron una reseña.',
              'leida': true,
              'created_at': '2026-12-01T13:00:00.000000Z',
            },
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.text('Ana te pidió 3 kg de tomate.'), findsOneWidget);
    expect(find.text('5 de diciembre de 2026'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Ana te pidió 3 kg de tomate.')).dy,
      lessThan(tester.getTopLeft(find.text('Te dejaron una reseña.')).dy),
    );
  });

  testWidgets('sin notificaciones lo dice', (tester) async {
    comoCelular(tester);
    await tester.pumpWidget(app(AlertasScreen(servicio: _servicio([]))));
    await tester.pumpAndSettle();

    expect(find.text('No tenés notificaciones.'), findsOneWidget);
  });
}
