import 'package:agroconnect/widgets/campanita.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_de_prueba.dart';

Widget _campanita(int noLeidas, {VoidCallback? alTocar}) => app(
  Scaffold(
    body: Center(
      child: Campanita(noLeidas: noLeidas, alTocar: alTocar ?? () {}),
    ),
  ),
);

void main() {
  testWidgets('sin no leídas: sin globito', (tester) async {
    await tester.pumpWidget(_campanita(0));
    final globito = tester.widget<Badge>(find.byType(Badge));
    expect(globito.isLabelVisible, isFalse);
    expect(find.byTooltip('Notificaciones'), findsOneWidget);
  });

  testWidgets('con no leídas: el número y lo dice para el lector', (
    tester,
  ) async {
    await tester.pumpWidget(_campanita(3));
    expect(find.text('3'), findsOneWidget);
    expect(find.byTooltip('Notificaciones: 3 sin leer'), findsOneWidget);
  });

  testWidgets('de 10 para arriba dice "9+"', (tester) async {
    await tester.pumpWidget(_campanita(12));
    expect(find.text('9+'), findsOneWidget);
    expect(find.byTooltip('Notificaciones: 12 sin leer'), findsOneWidget);
  });

  testWidgets('al tocarla avisa', (tester) async {
    var tocada = false;
    await tester.pumpWidget(_campanita(1, alTocar: () => tocada = true));
    await tester.tap(find.byType(Campanita));
    expect(tocada, isTrue);
  });
}
