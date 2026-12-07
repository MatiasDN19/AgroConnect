/// Una notificación de la campanita (AlertaResource en Laravel): nueva
/// solicitud de compra, solicitud aceptada o rechazada, nueva reseña,
/// denuncia resuelta...
class Alerta {
  const Alerta({
    required this.id,
    required this.tipo,
    required this.mensaje,
    required this.leida,
    required this.fecha,
    this.publicacionId,
  });

  factory Alerta.fromJson(Map<String, dynamic> json) => Alerta(
    id: json['id'] as int,
    tipo: json['tipo'] as String? ?? '',
    mensaje: json['mensaje'] as String? ?? '',
    leida: json['leida'] == true,
    fecha: DateTime.parse(json['created_at'] as String).toLocal(),
    publicacionId: (json['publicacion_id'] as num?)?.toInt(),
  );

  final int id;

  /// Qué pasó: `nueva_solicitud_compra`, `solicitud_compra_aceptada`,
  /// `nueva_resena`, `denuncia_resuelta`...
  final String tipo;
  final String mensaje;
  final bool leida;
  final DateTime fecha;

  /// La publicación de la que habla (null en las viejas o si se borró).
  final int? publicacionId;

  /// La misma alerta, leída o no (para marcarla en pantalla al instante).
  Alerta conLeida(bool leida) => Alerta(
    id: id,
    tipo: tipo,
    mensaje: mensaje,
    leida: leida,
    fecha: fecha,
    publicacionId: publicacionId,
  );
}
