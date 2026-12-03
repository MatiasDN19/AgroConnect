import '../models/usuario.dart';
import 'api_client.dart';
import 'api_exception.dart';

/// Ingresar, registrarse y cerrar sesión contra la API (KAN-128, KAN-232).
/// El token que devuelve el servidor se guarda cifrado con TokenStorage; desde
/// ahí, ApiClient lo manda solo en cada pedido.
class AuthService {
  AuthService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// Credenciales incorrectas o cuenta inhabilitada llegan como
  /// ErrorValidacion en el campo `email` (así responde Laravel).
  Future<Usuario> ingresar({
    required String email,
    required String contrasena,
  }) async {
    final respuesta = await _api.post(
      '/login',
      datos: {'email': email.trim(), 'password': contrasena},
    ) as Map<String, dynamic>;
    return _guardarSesion(respuesta);
  }

  Future<Usuario> registrarse({
    required String nombre,
    required String email,
    required String contrasena,
    required String confirmacion,
    required String rol,
  }) async {
    final respuesta = await _api.post(
      '/register',
      datos: {
        'name': nombre.trim(),
        // Laravel exige el email en minúsculas.
        'email': email.trim().toLowerCase(),
        'password': contrasena,
        'password_confirmation': confirmacion,
        'rol': rol,
      },
    ) as Map<String, dynamic>;
    return _guardarSesion(respuesta);
  }

  /// El usuario de la sesión guardada (`GET /api/user`).
  Future<Usuario> usuarioActual() async {
    final datos = await _api.get('/user') as Map<String, dynamic>;
    return Usuario.fromJson(datos);
  }

  /// Vuelve a mandar el mail con el link de verificación. Devuelve el aviso
  /// del servidor ("Se envió un nuevo enlace…"). Se puede pedir una vez por
  /// minuto: si no, DemasiadosIntentos.
  Future<String> reenviarVerificacion() async {
    final respuesta = await _api.post('/email/reenviar-verificacion');
    return switch (respuesta) {
      {'message': final String mensaje} => mensaje,
      _ => 'Te mandamos de nuevo el mail de verificación.',
    };
  }

  /// Revoca el token en el servidor y lo borra del celular. Si no hay
  /// conexión, igual se borra: la sesión se cierra en este celu.
  Future<void> cerrarSesion() async {
    try {
      await _api.post('/logout');
    } on ApiException {
      // Sin conexión o token ya vencido: no importa, se borra igual.
    } finally {
      await _api.tokens.borrar();
    }
  }

  /// Elimina la cuenta y todos sus datos (KAN-366, endpoint de KAN-365).
  /// Pide la contraseña actual: si es incorrecta, ErrorValidacion en
  /// `password`; si es el único admin activo, SinPermiso. Si sale bien, el
  /// servidor ya revocó el token, así que solo queda borrarlo del celular.
  Future<void> eliminarCuenta({required String contrasena}) async {
    await _api.delete('/user', datos: {'password': contrasena});
    await _api.tokens.borrar();
  }

  Future<Usuario> _guardarSesion(Map<String, dynamic> respuesta) async {
    await _api.tokens.guardar(respuesta['token'] as String);
    return Usuario.fromJson(respuesta['user'] as Map<String, dynamic>);
  }
}
