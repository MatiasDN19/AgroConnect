// Formatos en castellano rioplatense, iguales a los de la web
// (resources/js/utils/formato.ts, fecha.ts y distancia.ts).

/// 5000 -> "$ 5.000,00" (como Intl.NumberFormat('es-AR') en la web).
String formatearPrecio(double precio) {
  final centavos = (precio * 100).round();
  final decimales = (centavos.abs() % 100).toString().padLeft(2, '0');
  return '${centavos < 0 ? '-' : ''}\$ '
      '${_conPuntos((centavos ~/ 100).abs())},$decimales';
}

/// 800 -> "800", 50000 -> "50.000", 2.5 -> "2,5" (como toLocaleString
/// ('es-AR') en la web).
String formatearCantidad(double cantidad) {
  final enteros = _conPuntos(cantidad.truncate().abs());
  final signo = cantidad < 0 ? '-' : '';
  if (cantidad == cantidad.roundToDouble()) return '$signo$enteros';
  final decimal = cantidad.abs().toStringAsFixed(1).split('.').last;
  return '$signo$enteros,$decimal';
}

/// 1234567 -> "1.234.567".
String _conPuntos(int numero) {
  final digitos = numero.toString();
  final texto = StringBuffer();
  for (var i = 0; i < digitos.length; i++) {
    if (i > 0 && (digitos.length - i) % 3 == 0) texto.write('.');
    texto.write(digitos[i]);
  }
  return texto.toString();
}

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

/// "noviembre de 2026", para "En AgroConnect desde …".
String formatearMes(DateTime fecha) =>
    '${_meses[fecha.month - 1]} de ${fecha.year}';

/// Hace cuánto pasó, como `haceCuanto` de la web (resources/js/utils/
/// fecha.ts, con Intl.RelativeTimeFormat 'es-AR'): "recién", "hace 5
/// minutos", "hace 1 hora", "ayer", "hace 3 días", "hace 2 semanas", "el mes
/// pasado".
String haceCuanto(DateTime fecha, [DateTime? ahora]) {
  var valor = (ahora ?? DateTime.now()).difference(fecha).inSeconds.toDouble();
  if (valor < 45) return 'recién';

  const pasos = [
    ('segundo', 'segundos', 60.0),
    ('minuto', 'minutos', 60.0),
    ('hora', 'horas', 24.0),
    ('día', 'días', 7.0),
    ('semana', 'semanas', 4.35),
    ('mes', 'meses', 12.0),
  ];
  for (final (uno, varios, tope) in pasos) {
    if (valor < tope) return _hace(valor.round(), uno, varios);
    valor /= tope;
  }
  return _hace(valor.round(), 'año', 'años');
}

String _hace(int n, String uno, String varios) => switch ((n, uno)) {
  (1, 'día') => 'ayer',
  (2, 'día') => 'anteayer',
  (1, 'semana') => 'la semana pasada',
  (1, 'mes') => 'el mes pasado',
  (1, 'año') => 'el año pasado',
  _ => 'hace $n ${n == 1 ? uno : varios}',
};

/// 4.0 -> "4,0".
String formatearPuntuacion(double puntuacion) =>
    puntuacion.toStringAsFixed(1).replaceAll('.', ',');

/// Lo que se escribe en el campo de precio, como se escribe acá: "1500",
/// "1.500", "1500,50", "1.500,50" o "1500.50". null si no es un número.
double? leerPrecio(String texto) {
  final t = texto.trim();
  // Con coma, los puntos son de miles; sin coma, solo si separan de a tres.
  final conMiles =
      t.contains(',') || RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t);
  final numero = conMiles ? t.replaceAll('.', '').replaceAll(',', '.') : t;
  return RegExp(r'^\d+(\.\d*)?$').hasMatch(numero)
      ? double.parse(numero)
      : null;
}

/// 1500.0 -> "1500", 1500.5 -> "1500,50": para editarlo.
String precioParaEditar(double precio) => precio == precio.roundToDouble()
    ? '${precio.round()}'
    : precio.toStringAsFixed(2).replaceAll('.', ',');
