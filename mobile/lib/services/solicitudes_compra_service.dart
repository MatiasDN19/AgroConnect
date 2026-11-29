import '../models/solicitud_compra.dart';
import 'api_client.dart';

/// Solicitudes de compra directa (KAN-120): por ahora, mandar una. Las
/// pantallas de enviadas y recibidas se suman en sus tarjetas.
class SolicitudesCompraService {
  SolicitudesCompraService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// Le pide al productor [cantidad] (de 1 al stock) con un [mensaje]
  /// opcional. Errores de la API:
  /// - ErrorValidacion en `publicacion` (es suya o ya tiene una pendiente)
  ///   o en `cantidad` (más que el stock);
  /// - EmailSinVerificar si no verificó su email.
  Future<SolicitudCompra> solicitar(
    int publicacionId, {
    required int cantidad,
    String mensaje = '',
  }) async {
    final respuesta = await _api.post(
      '/publicaciones/$publicacionId/solicitudes-compra',
      datos: {
        'cantidad': cantidad,
        if (mensaje.trim().isNotEmpty) 'mensaje': mensaje.trim(),
      },
    ) as Map<String, dynamic>;
    return SolicitudCompra.fromJson(respuesta['data'] as Map<String, dynamic>);
  }
}
