/// Una solicitud de compra (SolicitudCompraResource en Laravel), o la última
/// del usuario en una publicación (`mi_solicitud` del detalle, que solo trae
/// el estado y la fecha).
class SolicitudCompra {
  const SolicitudCompra({
    required this.estado,
    required this.fecha,
    this.id,
    this.cantidad,
  });

  factory SolicitudCompra.fromJson(Map<String, dynamic> json) =>
      SolicitudCompra(
        id: json['id'] as int?,
        estado: json['estado'] as String,
        fecha: DateTime.parse(json['created_at'] as String).toLocal(),
        cantidad: (json['cantidad'] as num?)?.toInt(),
      );

  static const pendiente = 'pendiente';
  static const aceptada = 'aceptada';
  static const rechazada = 'rechazada';
  static const cancelada = 'cancelada';

  final int? id;
  final String estado;
  final DateTime fecha;
  final int? cantidad;

  /// Con una pendiente se espera la respuesta: la API no deja mandar otra.
  bool get estaPendiente => estado == pendiente;
}
