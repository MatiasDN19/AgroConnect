import '../config/env.dart';
import 'categoria.dart';

/// Una publicación como la devuelve `GET /api/publicaciones`
/// (PublicacionResource en Laravel).
class Publicacion {
  const Publicacion({
    required this.id,
    required this.titulo,
    required this.descripcion,
    required this.precio,
    required this.unidad,
    required this.stock,
    required this.productor,
    this.categoria,
    this.portadaUrl,
    this.puntuacionPromedio,
    this.distanciaKm,
  });

  factory Publicacion.fromJson(Map<String, dynamic> json) {
    final fotos = json['fotos'];
    final portada = fotos is List && fotos.isNotEmpty
        ? fotos.first as Map<String, dynamic>
        : null;
    final categoria = json['categoria'];

    return Publicacion(
      id: json['id'] as int,
      titulo: json['titulo'] as String,
      descripcion: (json['descripcion'] as String?) ?? '',
      precio: _numero(json['precio']) ?? 0,
      unidad: (json['unidad'] as String?) ?? '',
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      productor: Productor.fromJson(json['usuario'] as Map<String, dynamic>),
      categoria: categoria is Map<String, dynamic>
          ? Categoria.fromJson(categoria)
          : null,
      portadaUrl: portada == null ? null : urlDeFoto(portada['ruta'] as String),
      puntuacionPromedio: _numero(json['puntuacion_promedio']),
      distanciaKm: _numero(json['distancia']),
    );
  }

  final int id;
  final String titulo;
  final String descripcion;
  final double precio;
  final String unidad;
  final int stock;
  final Productor productor;
  final Categoria? categoria;
  final String? portadaUrl;
  final double? puntuacionPromedio;
  final double? distanciaKm;
}

/// El productor dentro de una publicación (solo lo público).
class Productor {
  const Productor({
    required this.id,
    required this.nombre,
    required this.esSocio,
  });

  factory Productor.fromJson(Map<String, dynamic> json) => Productor(
    id: json['id'] as int,
    nombre: json['name'] as String,
    esSocio: json['socio_validado'] == true,
  );

  final int id;
  final String nombre;
  final bool esSocio;
}

/// Lo que pide el Plan Nutrir este mes (`GET /api/plan-nutrir/demanda`).
class DemandaPlanNutrir {
  const DemandaPlanNutrir({
    required this.producto,
    required this.cantidad,
    required this.unidad,
    this.categoria,
  });

  factory DemandaPlanNutrir.fromJson(Map<String, dynamic> json) {
    final categoria = json['categoria'];
    return DemandaPlanNutrir(
      producto: json['producto'] as String,
      cantidad: _numero(json['cantidad']) ?? 0,
      unidad: (json['unidad'] as String?) ?? '',
      categoria: categoria is Map<String, dynamic>
          ? Categoria.fromJson(categoria)
          : null,
    );
  }

  final String producto;
  final double cantidad;
  final String unidad;
  final Categoria? categoria;
}

/// La URL de una foto armada con la dirección de la app. La que manda el
/// servidor usa su propio APP_URL (ej. http://localhost/...), que desde el
/// celular no apunta a la PC.
String urlDeFoto(String ruta) => '${Env.webUrl}/storage/$ruta';

/// Laravel manda los decimales como texto ("5000.00") y los enteros como
/// número: los dos se leen igual.
double? _numero(Object? valor) => switch (valor) {
  num n => n.toDouble(),
  String s => double.tryParse(s),
  _ => null,
};
