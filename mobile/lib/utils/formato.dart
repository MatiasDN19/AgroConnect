// Formatos en castellano rioplatense, iguales a los de la web
// (resources/js/utils/formato.ts, fecha.ts y distancia.ts).

/// 5000 -> "$ 5.000,00" (como Intl.NumberFormat('es-AR') en la web).
String formatearPrecio(double precio) {
  final centavos = (precio * 100).round();
  final enteros = (centavos ~/ 100).abs().toString();
  final decimales = (centavos.abs() % 100).toString().padLeft(2, '0');

  final conPuntos = StringBuffer();
  for (var i = 0; i < enteros.length; i++) {
    if (i > 0 && (enteros.length - i) % 3 == 0) conPuntos.write('.');
    conPuntos.write(enteros[i]);
  }
  return '${centavos < 0 ? '-' : ''}\$ $conPuntos,$decimales';
}

/// 800 -> "800", 2.5 -> "2,5".
String formatearCantidad(double cantidad) =>
    cantidad == cantidad.roundToDouble()
    ? cantidad.toInt().toString()
    : cantidad.toStringAsFixed(1).replaceAll('.', ',');

/// "Buenos días" / "Buenas tardes" / "Buenas noches", según la hora.
String saludo([DateTime? ahora]) {
  final hora = (ahora ?? DateTime.now()).hour;
  if (hora < 12) return 'Buenos días';
  if (hora < 20) return 'Buenas tardes';
  return 'Buenas noches';
}

/// "a menos de 1 km", "a 2,5 km", "a 34 km".
String textoDistancia(double km) {
  if (km < 1) return 'a menos de 1 km';
  if (km < 10) return 'a ${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  return 'a ${km.round()} km';
}

const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "12 de noviembre de 2026", como la fecha de las reseñas en la web.
String formatearFecha(DateTime fecha) =>
    '${fecha.day} de ${_meses[fecha.month - 1]} de ${fecha.year}';

/// 4.0 -> "4,0".
String formatearPuntuacion(double puntuacion) =>
    puntuacion.toStringAsFixed(1).replaceAll('.', ',');
