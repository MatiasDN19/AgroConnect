/// Las referencias para ponerle precio a un producto (KAN-137):
/// `GET /api/categorias/{id}/precio-sugerido`.
class PreciosSugeridos {
  const PreciosSugeridos({this.mercado, this.referencias = const []});

  factory PreciosSugeridos.fromJson(Map<String, dynamic> json) {
    final mediana = json['precio_mediana'];
    final referencias = json['referencias'];
    return PreciosSugeridos(
      // Con pocas publicaciones parecidas, el servidor lo manda vacío.
      mercado: mediana is num
          ? (
              mediana: mediana.toDouble(),
              minimo: (json['precio_minimo'] as num?)?.toDouble() ?? 0,
              maximo: (json['precio_maximo'] as num?)?.toDouble() ?? 0,
              cantidad: (json['cantidad'] as num?)?.toInt() ?? 0,
            )
          : null,
      referencias: [
        if (referencias is List)
          for (final r in referencias)
            ReferenciaPrecio.fromJson(r as Map<String, dynamic>),
      ],
    );
  }

  /// Entre cuánto y cuánto se publica en AgroConnect.
  final ({double mediana, double minimo, double maximo, int cantidad})? mercado;

  /// Las que define cada mes la mesa administrativa del Consorcio.
  final List<ReferenciaPrecio> referencias;

  /// La del producto que se nombra en el título.
  ReferenciaPrecio? get delProducto =>
      referencias.where((r) => r.coincide).firstOrNull;

  bool get hayAlgo => mercado != null || referencias.isNotEmpty;
}

class ReferenciaPrecio {
  const ReferenciaPrecio({
    required this.producto,
    required this.unidad,
    required this.precio,
    this.coincide = false,
  });

  factory ReferenciaPrecio.fromJson(Map<String, dynamic> json) =>
      ReferenciaPrecio(
        producto: json['producto'] as String,
        unidad: (json['unidad'] as String?) ?? '',
        precio: (json['precio'] as num).toDouble(),
        coincide: json['coincide'] == true,
      );

  final String producto;
  final String unidad;
  final double precio;
  final bool coincide;
}
