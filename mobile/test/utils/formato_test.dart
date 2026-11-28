import 'package:agroconnect/models/publicacion.dart';
import 'package:agroconnect/services/publicaciones_service.dart';
import 'package:agroconnect/utils/formato.dart';
import 'package:flutter_test/flutter_test.dart';

Publicacion _pub(String titulo, {String descripcion = '', String? categoria}) =>
    Publicacion.fromJson({
      'id': titulo.hashCode,
      'titulo': titulo,
      'descripcion': descripcion,
      'precio': '100.00',
      'unidad': 'kg',
      'stock': 1,
      'usuario': {'id': 1, 'name': 'Ana', 'socio_validado': false},
      if (categoria != null) 'categoria': {'id': 1, 'nombre': categoria},
    });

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

  test('búsqueda sin importar mayúsculas ni tildes, en varios campos', () {
    final lista = [
      _pub('Miel de monte', categoria: 'Miel y conservas'),
      _pub('Zapallo criollo', descripcion: 'Cosecha de la semana'),
      _pub('Lechón', categoria: 'Carnes'),
    ];

    expect(filtrar(lista, '').length, 3);
    expect(filtrar(lista, 'MIEL').single.titulo, 'Miel de monte');
    expect(filtrar(lista, 'lechon').single.titulo, 'Lechón');
    expect(filtrar(lista, 'cosecha zapallo').single.titulo, 'Zapallo criollo');
    expect(filtrar(lista, 'carnes').single.titulo, 'Lechón');
    expect(filtrar(lista, 'tomate'), isEmpty);
  });
}
