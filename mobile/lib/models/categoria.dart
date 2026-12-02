class Categoria {
  const Categoria({required this.id, required this.nombre, this.cantidad});

  factory Categoria.fromJson(Map<String, dynamic> json) => Categoria(
    id: json['id'] as int,
    nombre: json['nombre'] as String,
    cantidad: (json['publicaciones_count'] as num?)?.toInt(),
  );

  final int id;
  final String nombre;

  /// Publicaciones activas de la categoría, si la API las contó (el listado
  /// de publicaciones las trae; KAN-309).
  final int? cantidad;
}
