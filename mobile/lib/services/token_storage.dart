import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda el token de Sanctum que devuelve `POST /api/login`.
///
/// Usa el almacenamiento seguro del sistema (Keystore en Android, Keychain en
/// iOS): el token queda cifrado. En preferencias comunes quedaría en texto
/// plano y cualquiera con acceso al celu o a un backup podría usar la sesión.
class TokenStorage {
  TokenStorage([FlutterSecureStorage? almacenamiento])
    : _almacenamiento = almacenamiento ?? const FlutterSecureStorage();

  static const _clave = 'token_api';

  final FlutterSecureStorage _almacenamiento;

  Future<String?> leer() => _almacenamiento.read(key: _clave);

  Future<void> guardar(String token) =>
      _almacenamiento.write(key: _clave, value: token);

  Future<void> borrar() => _almacenamiento.delete(key: _clave);
}
