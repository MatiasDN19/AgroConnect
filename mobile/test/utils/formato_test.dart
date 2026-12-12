import 'package:agroconnect/models/publicacion.dart';
import 'package:agroconnect/utils/formato.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('precio como en la web (es-AR)', () {
    expect(formatearPrecio(5000), r'$ 5.000,00');
    expect(formatearPrecio(650), r'$ 650,00');
    expect(formatearPrecio(1234567.5), r'$ 1.234.567,50');
    expect(formatearPrecio(0.99), r'$ 0,99');
  });

  test('cantidades y distancias', () {
    expect(formatearCantidad(800), '800');
    expect(formatearCantidad(2.5), '2,5');
    expect(textoDistancia(0.4), 'a menos de 1 km');
    expect(textoDistancia(2.46), 'a 2,5 km');
    expect(textoDistancia(34.2), 'a 34 km');
  });

  test('cantidades con puntos de miles, como en la web', () {
    expect(formatearCantidad(800), '800');
    expect(formatearCantidad(50000), '50.000');
    expect(formatearCantidad(1234567), '1.234.567');
    expect(formatearCantidad(2.5), '2,5');
    expect(formatearCantidad(1500.5), '1.500,5');
  });

  test('fecha y puntuación como en la web', () {
    expect(formatearFecha(DateTime(2026, 11, 12)), '12 de noviembre de 2026');
    expect(formatearFecha(DateTime(2027, 1, 5)), '5 de enero de 2027');
    expect(formatearPuntuacion(4), '4,0');
    expect(formatearPuntuacion(3.5), '3,5');
  });

  test('saludo según la hora', () {
    expect(saludo(DateTime(2026, 1, 1, 9)), 'Buenos días');
    expect(saludo(DateTime(2026, 1, 1, 15)), 'Buenas tardes');
    expect(saludo(DateTime(2026, 1, 1, 22)), 'Buenas noches');
  });

  test('publicación: precio como texto, portada y socio', () {
    final p = Publicacion.fromJson({
      'id': 9,
      'titulo': 'Zapallo criollo',
      'descripcion': null,
      'precio': '650.00',
      'unidad': 'kg',
      'stock': 30,
      'puntuacion_promedio': 4,
      'usuario': {'id': 2, 'name': 'Productor', 'socio_validado': true},
      'categoria': {'id': 1, 'nombre': 'Verduras'},
      'fotos': [
        {'id': 3, 'ruta': 'publicaciones/9/foto.webp', 'url': 'http://otro/x'},
      ],
    });

    expect(p.precio, 650);
    expect(p.puntuacionPromedio, 4);
    expect(p.productor.esSocio, isTrue);
    // Se arma con la dirección de la app, no con la que manda el servidor.
    expect(p.portadaUrl, endsWith('/storage/publicaciones/9/foto.webp'));
    expect(p.portadaUrl, isNot(contains('otro')));
  });

  test('hace cuánto, como la web', () {
    final ahora = DateTime(2026, 12, 7, 18);
    String antes(Duration d) => haceCuanto(ahora.subtract(d), ahora);
    expect(antes(const Duration(seconds: 10)), 'recién');
    expect(antes(const Duration(seconds: 50)), 'hace 50 segundos');
    expect(antes(const Duration(minutes: 1)), 'hace 1 minuto');
    expect(antes(const Duration(minutes: 5)), 'hace 5 minutos');
    expect(antes(const Duration(hours: 1)), 'hace 1 hora');
    expect(antes(const Duration(hours: 23)), 'hace 23 horas');
    expect(antes(const Duration(days: 1)), 'ayer');
    expect(antes(const Duration(days: 2)), 'anteayer');
    expect(antes(const Duration(days: 3)), 'hace 3 días');
    expect(antes(const Duration(days: 7)), 'la semana pasada');
    expect(antes(const Duration(days: 14)), 'hace 2 semanas');
    expect(antes(const Duration(days: 40)), 'el mes pasado');
    expect(antes(const Duration(days: 400)), 'el año pasado');
  });

  test('lee el precio como se escribe acá', () {
    for (final (texto, precio) in [
      ('1500', 1500.0),
      (' 1500 ', 1500.0),
      ('1.500', 1500.0),
      ('1.234.567', 1234567.0),
      ('1500,50', 1500.5),
      ('1.500,50', 1500.5),
      ('1500.50', 1500.5),
      ('0', 0.0),
    ]) {
      expect(leerPrecio(texto), precio, reason: texto);
    }
    for (final texto in ['', 'abc', '1,2,3', '.', '1.2.3']) {
      expect(leerPrecio(texto), isNull, reason: texto);
    }
  });

  test('el precio para editar se vuelve a leer igual', () {
    for (final precio in [0.0, 1500.0, 650.5, 99.99, 9999999.99]) {
      expect(leerPrecio(precioParaEditar(precio)), precio);
    }
    expect(precioParaEditar(1500), '1500');
    expect(precioParaEditar(650.5), '650,50');
  });
}
