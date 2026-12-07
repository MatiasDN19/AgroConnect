import 'publicacion.dart' show urlDeFoto;

/// Una solicitud de compra (SolicitudCompraResource en Laravel), o la última
/// del usuario en una publicación (`mi_solicitud` del detalle, que solo trae
/// el estado y la fecha).
class SolicitudCompra {
  const SolicitudCompra({
    required this.estado,
    required this.fecha,
    this.id,
    this.cantidad,
    this.mensaje,
    this.actualizada,
    this.publicacion,
    this.comprador,
    this.productor,
  });

  factory SolicitudCompra.fromJson(Map<String, dynamic> json) {
    final publicacion = json['publicacion'];
    final comprador = json['comprador'];
    final productor = json['productor'];
    final actualizada = json['updated_at'];
    final mensaje = json['mensaje'];
    return SolicitudCompra(
      id: json['id'] as int?,
      estado: json['estado'] as String,
      fecha: DateTime.parse(json['created_at'] as String).toLocal(),
      cantidad: (json['cantidad'] as num?)?.toInt(),
      mensaje: mensaje is String && mensaje.trim().isNotEmpty ? mensaje : null,
      actualizada: actualizada is String
          ? DateTime.parse(actualizada).toLocal()
          : null,
      publicacion: publicacion is Map<String, dynamic>
          ? PublicacionDeSolicitud.fromJson(publicacion)
          : null,
      comprador: comprador is Map<String, dynamic>
          ? CompradorDeSolicitud.fromJson(comprador)
          : null,
      productor: productor is Map<String, dynamic>
          ? ProductorDeSolicitud.fromJson(productor)
          : null,
    );
  }

  static const pendiente = 'pendiente';
  static const aceptada = 'aceptada';
  static const rechazada = 'rechazada';
  static const cancelada = 'cancelada';

  final int? id;
  final String estado;
  final DateTime fecha;
  final int? cantidad;

  /// Lo que escribió el comprador al pedir (null si no dejó nada).
  final String? mensaje;

  /// Cuándo cambió por última vez: para una rechazada, cuándo se rechazó.
  final DateTime? actualizada;

  /// La publicación pedida (null si se eliminó o en `mi_solicitud`).
  final PublicacionDeSolicitud? publicacion;

  /// Quién la pidió, visto por el productor en las recibidas.
  final CompradorDeSolicitud? comprador;

  /// A quién se la pidió, visto por el comprador en las enviadas.
  final ProductorDeSolicitud? productor;

  /// Con una pendiente se espera la respuesta: la API no deja mandar otra.
  bool get estaPendiente => estado == pendiente;

  /// La misma solicitud con otro [estado]. Al cancelar, la API devuelve la
  /// solicitud sin el productor ni las fotos: la tarjeta se actualiza con
  /// esto en vez de con la respuesta, así no pierde datos.
  SolicitudCompra conEstado(String estado) => SolicitudCompra(
    estado: estado,
    fecha: fecha,
    id: id,
    cantidad: cantidad,
    mensaje: mensaje,
    actualizada: DateTime.now(),
    publicacion: publicacion,
    comprador: comprador,
    productor: productor,
  );
}

/// Lo que la API manda de la publicación dentro de una solicitud: lo justo
/// para mostrarla en la tarjeta (no es una [Publicacion] completa).
class PublicacionDeSolicitud {
  const PublicacionDeSolicitud({
    required this.id,
    required this.titulo,
    required this.precio,
    required this.unidad,
    this.portadaUrl,
  });

  factory PublicacionDeSolicitud.fromJson(Map<String, dynamic> json) {
    // La portada se arma desde la `ruta` de la primera foto, como en el resto
    // de la app: la `url` que manda la API usa el APP_URL del servidor, que
    // en local es "localhost" y el celular no lo alcanza.
    final fotos = json['fotos'];
    final primera = fotos is List && fotos.isNotEmpty ? fotos.first : null;
    final ruta = primera is Map ? primera['ruta'] : null;
    return PublicacionDeSolicitud(
      id: json['id'] as int,
      titulo: json['titulo'] as String? ?? '',
      precio: _numero(json['precio']) ?? 0,
      unidad: json['unidad'] as String? ?? '',
      portadaUrl: ruta is String ? urlDeFoto(ruta) : null,
    );
  }

  final int id;
  final String titulo;
  final double precio;
  final String unidad;

  /// La primera foto (solo viene en las enviadas; null si no tiene fotos).
  final String? portadaUrl;
}

/// El comprador de una solicitud recibida. El teléfono y el email la API los
/// manda recién cuando la solicitud está aceptada (antes son null).
class CompradorDeSolicitud {
  const CompradorDeSolicitud({
    required this.id,
    required this.nombre,
    this.email,
    this.telefono,
  });

  factory CompradorDeSolicitud.fromJson(Map<String, dynamic> json) {
    final telefono = json['telefono'];
    return CompradorDeSolicitud(
      id: json['id'] as int,
      nombre: json['name'] as String? ?? '',
      email: json['email'] as String?,
      telefono: telefono is String && telefono.trim().isNotEmpty
          ? telefono
          : null,
    );
  }

  final int id;
  final String nombre;
  final String? email;
  final String? telefono;
}

/// El productor de una solicitud enviada. El teléfono la API lo manda
/// recién cuando la aceptó (antes es null).
class ProductorDeSolicitud {
  const ProductorDeSolicitud({
    required this.id,
    required this.nombre,
    this.socio = false,
    this.telefono,
  });

  factory ProductorDeSolicitud.fromJson(Map<String, dynamic> json) {
    final telefono = json['telefono'];
    return ProductorDeSolicitud(
      id: json['id'] as int,
      nombre: json['name'] as String? ?? '',
      socio: json['socio_validado'] == true,
      telefono: telefono is String && telefono.trim().isNotEmpty
          ? telefono
          : null,
    );
  }

  final int id;
  final String nombre;

  /// Socio validado del Consorcio.
  final bool socio;
  final String? telefono;
}

/// Laravel manda los decimales como texto ("5000.00") y los enteros como
/// número: los dos se leen igual.
double? _numero(Object? valor) => switch (valor) {
  num n => n.toDouble(),
  String s => double.tryParse(s),
  _ => null,
};
