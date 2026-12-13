import '../services/publicaciones_service.dart' show PaginaPublicaciones;
import 'publicacion.dart';

/// El perfil público de un productor (`GET /api/productores/{id}`): quién es,
/// el promedio de todas sus reseñas y una página de sus publicaciones
/// activas.
class PerfilProductor {
  const PerfilProductor({
    required this.productor,
    required this.publicaciones,
    required this.cantidadResenas,
    this.desde,
    this.promedio,
  });

  factory PerfilProductor.fromJson(Map<String, dynamic> json) {
    final productor = json['productor'] as Map<String, dynamic>;
    final alta = productor['created_at'];
    return PerfilProductor(
      productor: Productor.fromJson(productor),
      publicaciones: PaginaPublicaciones.fromJson(json),
      cantidadResenas: (json['cantidad_resenas'] as num?)?.toInt() ?? 0,
      desde: alta is String ? DateTime.tryParse(alta)?.toLocal() : null,
      promedio: (json['promedio_resenas'] as num?)?.toDouble(),
    );
  }

  final Productor productor;
  final PaginaPublicaciones publicaciones;
  final int cantidadResenas;

  /// Cuándo se registró.
  final DateTime? desde;

  /// null si todavía no tiene reseñas.
  final double? promedio;
}
