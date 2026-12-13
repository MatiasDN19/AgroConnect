import '../models/usuario.dart';
import 'api_client.dart';

/// Los datos de la cuenta que se cambian desde "Mi perfil".
class PerfilService {
  PerfilService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// El teléfono de contacto (KAN-88). Vacío = sin teléfono.
  Future<Usuario> cambiarTelefono(Usuario usuario, String telefono) =>
      _actualizar(usuario, {
        'telefono': telefono.trim().isEmpty ? null : telefono.trim(),
      });

  /// Si recibe los avisos también por mail (KAN-143).
  Future<Usuario> avisarPorMail(Usuario usuario, bool avisar) =>
      _actualizar(usuario, {'notificar_por_mail': avisar});

  /// Manda el número de socio para que un administrador lo valide (KAN-136).
  /// Ojo: la API reinicia la validación cada vez, aunque sea el mismo número.
  Future<Usuario> solicitarSocio(String numero) async {
    final respuesta = await _api.patch(
      '/perfil/socio',
      datos: {'numero_socio': numero.trim()},
    ) as Map<String, dynamic>;
    return Usuario.fromJson(respuesta['data'] as Map<String, dynamic>);
  }

  /// La API exige nombre y email en cada cambio: van los que ya tiene. Lo que
  /// no se manda (la ubicación, por ejemplo) queda como estaba.
  Future<Usuario> _actualizar(
    Usuario usuario,
    Map<String, Object?> cambios,
  ) async {
    final respuesta = await _api.patch(
      '/perfil',
      datos: {'name': usuario.nombre, 'email': usuario.email, ...cambios},
    ) as Map<String, dynamic>;
    return Usuario.fromJson(respuesta['data'] as Map<String, dynamic>);
  }
}
