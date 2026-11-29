/// Una reseña como la devuelve `GET /api/publicaciones/{id}/resenas`
/// (ResenaResource en Laravel).
class Resena {
  const Resena({
    required this.id,
    this.autorId,
    required this.puntuacion,
    required this.autor,
    required this.fecha,
    this.comentario,
    this.compraVerificada = false,
  });

  factory Resena.fromJson(Map<String, dynamic> json) {
    final usuario = json['usuario'];
    final comentario = (json['comentario'] as String?)?.trim();
    return Resena(
      id: json['id'] as int,
      autorId:
          (usuario is Map ? usuario['id'] as int? : null) ??
          json['usuario_id'] as int?,
      puntuacion: (json['puntuacion'] as num).toInt(),
      autor: usuario is Map ? (usuario['name'] as String? ?? '') : '',
      fecha: DateTime.parse(json['created_at'] as String).toLocal(),
      comentario: comentario == null || comentario.isEmpty ? null : comentario,
      compraVerificada: json['compra_verificada'] == true,
    );
  }

  final int id;

  /// Quién la dejó, para saber si quien mira ya reseñó (KAN-122).
  final int? autorId;

  /// De 1 a 5.
  final int puntuacion;
  final String autor;
  final DateTime fecha;
  final String? comentario;

  /// Si quien la dejó le compró al productor (KAN-304). La insignia en la app
  /// es KAN-332.
  final bool compraVerificada;
}
