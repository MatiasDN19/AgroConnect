import 'dart:convert';

import 'package:agroconnect/main.dart';
import 'package:agroconnect/screens/inicio_screen.dart';
import 'package:agroconnect/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tokens_en_memoria.dart';

void main() {
  Widget appCon(MockClient servidor) => AgroConnectApp(
    home: InicioScreen(
      api: ApiClient(
        cliente: servidor,
        tokens: TokensEnMemoria(),
        baseUrl: 'http://api.test/api',
      ),
    ),
  );

  testWidgets('muestra la marca y que se conectó con la API', (tester) async {
    final servidor = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'data': [
            {'id': 1, 'nombre': 'Verduras'},
            {'id': 2, 'nombre': 'Frutas'},
          ],
        }),
        200,
      ),
    );

    await tester.pumpWidget(appCon(servidor));
    expect(find.text('Conectando con el servidor…'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('AgroConnect'), findsOneWidget);
    expect(find.text('Conectado con la API'), findsOneWidget);
    expect(find.text('Hay 2 categorías cargadas.'), findsOneWidget);
  });

  testWidgets('sin conexión muestra el error y deja reintentar', (
    tester,
  ) async {
    var intentos = 0;
    final servidor = MockClient((_) async {
      intentos++;
      if (intentos == 1) throw http.ClientException('Connection refused');
      return http.Response(jsonEncode({'data': []}), 200);
    });

    await tester.pumpWidget(appCon(servidor));
    await tester.pumpAndSettle();
    expect(
      find.text('No pudimos conectarnos. Revisá tu conexión y probá de nuevo.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Conectado con la API'), findsOneWidget);
    expect(intentos, 2);
  });
}
