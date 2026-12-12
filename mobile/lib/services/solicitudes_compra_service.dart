import '../models/solicitud_compra.dart';
import 'api_client.dart';

/// Solicitudes de compra directa: mandar una (KAN-120) y, para el
/// productor, ver las recibidas y responderlas (KAN-155), y ver las que
/// uno mandó (KAN-328) y cancelarlas (KAN-333).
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

  /// Las solicitudes que recibió el productor en sus publicaciones, de la
  /// más nueva a la más vieja. El filtro por [estado] lo hace la API, así
  /// cada pestaña pide solo las suyas, de a páginas.
  Future<PaginaSolicitudes> recibidas({
    required String estado,
    int pagina = 1,
  }) async {
    final respuesta = await _api.get(
      '/solicitudes-compra/recibidas',
      query: {'estado': estado, 'page': '$pagina'},
    ) as Map<String, dynamic>;
    return PaginaSolicitudes.fromJson(respuesta);
  }

  /// Las solicitudes que mandó el usuario (KAN-328), de la más nueva a la
  /// más vieja y de todos los estados, de a páginas.
  Future<PaginaSolicitudes> enviadas({int pagina = 1}) async {
    final respuesta = await _api.get(
      '/solicitudes-compra/enviadas',
      query: {'page': '$pagina'},
    ) as Map<String, dynamic>;
    return PaginaSolicitudes.fromJson(respuesta);
  }

  /// Cuántas tiene por responder el productor, para el globito del menú
  /// (KAN-334).
  Future<int> cantidadPendientes() async {
    final respuesta = await _api.get(
      '/solicitudes-compra/pendientes/cantidad',
    ) as Map<String, dynamic>;
    return (respuesta['pendientes'] as num?)?.toInt() ?? 0;
  }

  /// Acepta o rechaza ([estado] es [SolicitudCompra.aceptada] o
  /// [SolicitudCompra.rechazada]) una solicitud pendiente. Al aceptar, la API
  /// descuenta la cantidad del stock y devuelve el contacto del comprador.
  /// Errores: ErrorValidacion en `estado` si ya no estaba pendiente o si no
  /// alcanza el stock ("No hay stock suficiente: quedan 2.").
  Future<SolicitudCompra> responder(int id, String estado) async {
    final respuesta = await _api.patch(
      '/solicitudes-compra/$id',
      datos: {'estado': estado},
    ) as Map<String, dynamic>;
    return SolicitudCompra.fromJson(respuesta['data'] as Map<String, dynamic>);
  }

  /// Cancela una solicitud que mandó el usuario y sigue pendiente (KAN-333).
  /// La API le avisa al productor. Error: ErrorValidacion en `estado` si ya
  /// no estaba pendiente (el productor la respondió mientras tanto).
  Future<void> cancelar(int id) =>
      _api.patch('/solicitudes-compra/$id/cancelar');
}

/// Una página de solicitudes y cuántas hay en total con ese filtro.
class PaginaSolicitudes {
  const PaginaSolicitudes({
    required this.solicitudes,
    required this.total,
    required this.porPagina,
  });

  factory PaginaSolicitudes.fromJson(Map<String, dynamic> json) {
    final solicitudes = [
      for (final s in json['data'] as List)
        SolicitudCompra.fromJson(s as Map<String, dynamic>),
    ];
    final meta = json['meta'];
    final datos = meta is Map<String, dynamic> ? meta : const {};
    return PaginaSolicitudes(
      solicitudes: solicitudes,
      total: (datos['total'] as num?)?.toInt() ?? solicitudes.length,
      porPagina: (datos['per_page'] as num?)?.toInt() ?? 15,
    );
  }

  final List<SolicitudCompra> solicitudes;
  final int total;
  final int porPagina;
}
