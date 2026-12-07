import '../models/alerta.dart';
import 'api_client.dart';

/// Las notificaciones de la campanita (KAN-138) y su historial (KAN-147).
class AlertasService {
  AlertasService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// Todas las alertas del usuario, de la más nueva a la más vieja (la API
  /// no las pagina).
  Future<List<Alerta>> listar() async {
    final respuesta = await _api.get('/alertas') as Map<String, dynamic>;
    return [
      for (final a in respuesta['data'] as List)
        Alerta.fromJson(a as Map<String, dynamic>),
    ];
  }

  /// Cuántas no leyó, para el globito de la campanita. No hay un endpoint
  /// que devuelva solo el número (la web lo recibe de Inertia en cada
  /// página): se cuentan de la lista, que para un usuario es corta.
  Future<int> cantidadNoLeidas() async =>
      (await listar()).where((a) => !a.leida).length;

  /// Marca una como leída (KAN-147).
  Future<void> marcarLeida(int id) => _api.patch('/alertas/$id/leida');

  /// Marca todas las no leídas del usuario. Devuelve cuántas marcó el
  /// servidor (pueden ser más que las que había en pantalla si llegó otra).
  Future<int> marcarTodasLeidas() async {
    final respuesta =
        await _api.patch('/alertas/leidas') as Map<String, dynamic>;
    return (respuesta['marcadas'] as num?)?.toInt() ?? 0;
  }
}
