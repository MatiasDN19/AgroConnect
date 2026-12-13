/// Errores de la API convertidos a algo que las pantallas puedan mostrar.
///
/// Es `sealed`: Dart conoce todos los tipos posibles, así que un `switch`
/// sobre una ApiException avisa si falta contemplar alguno. Las que cierran la
/// sesión (SesionVencida, CuentaInhabilitada) llevan al login desde cualquier
/// pantalla: ver ApiClient.alPerderSesion.
sealed class ApiException implements Exception {
  const ApiException(this.mensaje);

  /// Texto en castellano, listo para mostrarle al usuario.
  final String mensaje;

  @override
  String toString() => mensaje;
}

/// Sin internet, el servidor no responde o tardó demasiado.
class SinConexion extends ApiException {
  const SinConexion()
    : super('No pudimos conectarnos. Revisá tu conexión y probá de nuevo.');
}

/// 401: el token no existe o venció. Hay que volver a ingresar.
class SesionVencida extends ApiException {
  const SesionVencida() : super('Tu sesión venció. Ingresá de nuevo.');
}

/// 403 con `code: cuenta_inhabilitada` (middleware AsegurarCuentaHabilitada).
class CuentaInhabilitada extends ApiException {
  const CuentaInhabilitada(super.mensaje);
}

/// 403: autenticado, pero sin permiso para esto.
class SinPermiso extends ApiException {
  const SinPermiso(super.mensaje);
}

/// 409 con `code: email_no_verificado`: la acción pide el email verificado
/// (middleware `verified`, ej. dejar una reseña o solicitar una compra).
class EmailSinVerificar extends ApiException {
  const EmailSinVerificar()
    : super('Para hacer esto tenés que verificar tu email.');
}

/// 404: lo pedido no existe o ya no está disponible.
class NoEncontrado extends ApiException {
  const NoEncontrado(super.mensaje);
}

/// 422: datos inválidos. `errores` trae los mensajes por campo, como los
/// `errors` de Inertia en la web: {'email': ['El email es obligatorio.']}.
class ErrorValidacion extends ApiException {
  const ErrorValidacion(super.mensaje, this.errores);

  final Map<String, List<String>> errores;

  /// El primer mensaje de un campo, o null si ese campo está bien.
  String? de(String campo) => errores[campo]?.firstOrNull;
}

/// 429: demasiados intentos seguidos (throttle de Laravel).
class DemasiadosIntentos extends ApiException {
  const DemasiadosIntentos()
    : super('Hiciste muchos intentos seguidos. Esperá un momento.');
}

/// 500 y cualquier otro error inesperado del servidor.
class ErrorServidor extends ApiException {
  const ErrorServidor(this.estado)
    : super('Algo salió mal de nuestro lado. Probá de nuevo más tarde.');

  final int estado;
}
