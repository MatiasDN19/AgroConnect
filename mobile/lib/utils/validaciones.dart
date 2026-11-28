// Validaciones en vivo de los formularios de cuenta. Son las mismas reglas y
// mensajes que la web (resources/js/utils/validaciones.ts, KAN-313) y que el
// backend (Password::min(8)->letters()->numbers()). Que la contraseña no
// esté filtrada solo lo puede saber el servidor: eso llega como error.

/// Cómo se pinta un campo: verde, rojo, o neutro (null).
enum EstadoCampo { ok, error }

final _formatoEmail = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _letra = RegExp(r'\p{L}', unicode: true);
final _numero = RegExp(r'\d');

/// Formato básico: algo@algo.algo, sin espacios.
bool emailValido(String email) => _formatoEmail.hasMatch(email.trim());

bool nombreValido(String nombre) => nombre.trim().isNotEmpty;

/// Cada regla de la contraseña, para la lista que se va tildando.
class ReglasContrasena {
  ReglasContrasena(String contrasena)
    : largo = contrasena.length >= 8,
      letra = _letra.hasMatch(contrasena),
      numero = _numero.hasMatch(contrasena);

  final bool largo;
  final bool letra;
  final bool numero;

  bool get cumple => largo && letra && numero;
}

bool contrasenaValida(String contrasena) => ReglasContrasena(contrasena).cumple;

const nivelesFortaleza = ['Débil', 'Aceptable', 'Buena', 'Fuerte'];

/// 0 = débil (no cumple lo mínimo), 1 = aceptable (cumple lo mínimo), y suma
/// por combinar mayúsculas y minúsculas, usar símbolos o tener 12 o más.
int fortaleza(String contrasena) {
  if (!contrasenaValida(contrasena)) return 0;
  final extras = [
    RegExp('[a-z]').hasMatch(contrasena) &&
        RegExp('[A-Z]').hasMatch(contrasena),
    RegExp(r'[^\p{L}\d]', unicode: true).hasMatch(contrasena),
    contrasena.length >= 12,
  ].where((cumple) => cumple).length;
  return extras >= 2 ? 3 : (extras == 1 ? 2 : 1);
}

/// Mensajes de error locales, iguales en todos los formularios (y en la web).
class Mensajes {
  Mensajes._();

  static const nombre = 'Escribí tu nombre y apellido.';
  static const email =
      'Revisá el correo: tiene que ser como tucorreo@ejemplo.com.';
  static const contrasena =
      'Tiene que tener 8 caracteres o más, con al menos una letra y un número.';
  static const confirmacion = 'Las contraseñas no coinciden.';
  static const repetir = 'Repetí la contraseña.';
  static const requerido = 'Completá este campo.';
  static const rol = 'Elegí si sos productor o comprador.';
}

/// Qué estado mostrar en un campo:
/// - el error del servidor siempre manda;
/// - el verde aparece en vivo, apenas el valor es válido;
/// - el rojo recién cuando la persona salió del campo (o intentó enviar), así
///   no se marca como error algo que todavía está escribiendo.
EstadoCampo? estadoCampo({
  required String valor,
  required bool valido,
  required bool tocado,
  String? errorServidor,
}) {
  if (errorServidor != null) return EstadoCampo.error;
  if (valor.isEmpty) return tocado ? EstadoCampo.error : null;
  if (valido) return EstadoCampo.ok;
  return tocado ? EstadoCampo.error : null;
}

/// La regla de un campo: si su valor es válido y qué decir si no.
class ReglaCampo {
  const ReglaCampo({
    required this.valor,
    required this.valido,
    required this.mensaje,
  });

  final String valor;
  final bool valido;
  final String mensaje;
}

/// El estado de validación de un formulario (lo que en la web hace
/// useValidacion): qué campos se "tocaron" y los errores del servidor.
class ValidacionFormulario {
  final Set<String> _tocados = {};
  final Map<String, String> _erroresServidor = {};

  /// Al salir de un campo: desde ahí ya puede marcarse en rojo.
  void tocar(String campo) => _tocados.add(campo);

  /// Al escribir: el error del servidor de ese campo ya no aplica.
  void editar(String campo) => _erroresServidor.remove(campo);

  /// Los errores que devolvió el servidor (422), por campo.
  void erroresDelServidor(Map<String, String> errores) {
    _erroresServidor
      ..clear()
      ..addAll(errores);
  }

  EstadoCampo? estado(String campo, ReglaCampo regla) => estadoCampo(
    valor: regla.valor,
    valido: regla.valido,
    tocado: _tocados.contains(campo),
    errorServidor: _erroresServidor[campo],
  );

  String? error(String campo, ReglaCampo regla) =>
      _erroresServidor[campo] ??
      (estado(campo, regla) == EstadoCampo.error ? regla.mensaje : null);

  /// Al enviar: si algo falla, marca todo para que se vea qué falta.
  bool todoValido(Map<String, ReglaCampo> reglas) {
    if (reglas.values.every((r) => r.valido)) return true;
    _tocados.addAll(reglas.keys);
    return false;
  }
}
