import 'package:agroconnect/utils/whatsapp.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('numeroWhatsapp: celulares argentinos en cualquier formato', () {
    final casos = {
      // Ya en formato internacional, con o sin el 9.
      '+54 9 3704 202022': '5493704202022',
      '+543704202022': '5493704202022',
      '00 54 9 370 420-2022': '5493704202022',
      // Con el 0 del área y el 15.
      '0370 15-420-2022': '5493704202022',
      '(0370) 15 4202022': '5493704202022',
      // Área de 2 dígitos (Buenos Aires) con el 15.
      '011 15 4123-4567': '5491141234567',
      // Solo área + número.
      '3704202022': '5493704202022',
      '370-420-2022': '5493704202022',
    };
    casos.forEach((telefono, esperado) {
      test('"$telefono" -> $esperado', () {
        expect(numeroWhatsapp(telefono), esperado);
      });
    });
  });

  group('numeroWhatsapp: si no se puede armar uno válido, null', () {
    for (final telefono in [
      null,
      '',
      '   ',
      '4251234', // fijo sin área
      '12345',
      'sin teléfono',
      '+1 415 555 0100', // de otro país
    ]) {
      test('"$telefono" -> null', () {
        expect(numeroWhatsapp(telefono), isNull);
      });
    }
  });

  test('linkWhatsapp: wa.me con el mensaje, espacios como %20', () {
    final link = linkWhatsapp(
      '0370 15-420-2022',
      '¡Hola! Vi tu publicación "Miel" en AgroConnect.',
    );

    expect(link!.host, 'wa.me');
    expect(link.path, '/5493704202022');
    expect(link.toString(), contains('%20'));
    expect(link.toString(), isNot(contains('+')));
    expect(
      link.queryParameters['text'],
      '¡Hola! Vi tu publicación "Miel" en AgroConnect.',
    );
  });

  test('linkWhatsapp: sin número válido, null', () {
    expect(linkWhatsapp('4251234', 'Hola'), isNull);
  });
}
