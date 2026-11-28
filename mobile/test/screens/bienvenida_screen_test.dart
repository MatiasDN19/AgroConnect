import 'package:agroconnect/main.dart';
import 'package:agroconnect/screens/bienvenida_screen.dart';
import 'package:agroconnect/services/sesion_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Devuelve siempre el mismo destino (o falla), sin tocar la red.
class _SesionFalsa extends SesionService {
  _SesionFalsa(this._destino, {this.falla = false});

  final DestinoInicial _destino;
  final bool falla;

  @override
  Future<DestinoInicial> destinoAlAbrir() async {
    if (falla) throw Exception('algo inesperado');
    return _destino;
  }
}

/// Avanza el reloj del test de a 100 ms, dibujando un cuadro en cada paso
/// como un celular de verdad (con un salto grande la animación quedaría a
/// mitad de camino).
Future<void> avanzar(WidgetTester tester, Duration total) async {
  for (
    var t = Duration.zero;
    t < total;
    t += const Duration(milliseconds: 100)
  ) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Entrada (700 ms) + tiempo de lectura (1600 ms) + salida y fundido.
Future<void> hastaQueSalga(WidgetTester tester) async {
  await avanzar(tester, const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  Widget bienvenida(SesionService sesion) => AgroConnectApp(
    home: BienvenidaScreen(
      sesion: sesion,
      tiempoDeLectura: const Duration(milliseconds: 1600),
      pantallaPara: (destino) =>
          Scaffold(body: Text('Pantalla: ${destino.name}')),
    ),
  );

  testWidgets('muestra el nombre y el lema', (tester) async {
    await tester.pumpWidget(bienvenida(_SesionFalsa(DestinoInicial.login)));
    await avanzar(tester, const Duration(milliseconds: 1000));

    expect(find.text('AgroConnect'), findsOneWidget);
    expect(
      find.text('El campo se conecta directo con quien lo necesita'),
      findsOneWidget,
    );
    // El logo es decorativo: "AgroConnect" se anuncia una sola vez.
    expect(find.bySemanticsLabel('AgroConnect'), findsOneWidget);

    await hastaQueSalga(tester);
  });

  testWidgets('después de la entrada deja leer el lema', (tester) async {
    await tester.pumpWidget(bienvenida(_SesionFalsa(DestinoInicial.login)));
    // Entrada completa (~800 ms) y casi todo el tiempo de lectura.
    await avanzar(tester, const Duration(milliseconds: 2200));

    // Todo sigue completo y sin salir.
    expect(find.text('Pantalla: login'), findsNothing);
    final lema = tester.widget<Opacity>(
      find
          .ancestor(
            of: find.text('El campo se conecta directo con quien lo necesita'),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(lema.opacity, 1);

    await hastaQueSalga(tester);
    expect(find.text('Pantalla: login'), findsOneWidget);
  });

  testWidgets('sin sesión pasa al login', (tester) async {
    await tester.pumpWidget(bienvenida(_SesionFalsa(DestinoInicial.login)));
    await hastaQueSalga(tester);

    expect(find.text('Pantalla: login'), findsOneWidget);
    expect(find.byType(BienvenidaScreen), findsNothing);
  });

  testWidgets('con sesión pasa a la app', (tester) async {
    await tester.pumpWidget(bienvenida(_SesionFalsa(DestinoInicial.app)));
    await hastaQueSalga(tester);

    expect(find.text('Pantalla: app'), findsOneWidget);
  });

  testWidgets('ante un error inesperado no se traba: va al login', (
    tester,
  ) async {
    await tester.pumpWidget(
      bienvenida(_SesionFalsa(DestinoInicial.app, falla: true)),
    );
    await hastaQueSalga(tester);

    expect(find.text('Pantalla: login'), findsOneWidget);
  });
}
