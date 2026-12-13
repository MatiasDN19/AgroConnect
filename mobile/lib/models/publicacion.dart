import '../config/env.dart';
import 'categoria.dart';
import 'solicitud_compra.dart';

/// Una publicación como la devuelven `GET /api/publicaciones` (con solo la
/// portada) y `GET /api/publicaciones/{id}` (con todas las fotos y las
/// reseñas). Es el PublicacionResource de Laravel.
class Publicacion {
  const Publicacion({
    required this.id,
    required this.titulo,
    required this.descripcion,
    required this.precio,
    required this.unidad,
    required this.stock,
    required this.productor,
    this.estado = estadoActiva,
    this.categoria,
    this.fotos = const [],
    this.puntuacionPromedio,
    this.cantidadResenas,
    this.distanciaKm,
    this.esFavorito,
    this.miSolicitud,
    this.yaDenunciada = false,
    this.fotosGuardadas = const [],
    this.motivoBloqueo,
  });

  static const estadoActiva = 'activa';
  static const estadoPausada = 'pausada';
  static const estadoVendida = 'vendida';
  static const estadoBloqueada = 'bloqueada';

  factory Publicacion.fromJson(Map<String, dynamic> json) {
    final fotos = json['fotos'];
    final resenas = json['resenas'];
    final categoria = json['categoria'];
    final miSolicitud = json['mi_solicitud'];
    final usuario = json['usuario'];

    return Publicacion(
      id: json['id'] as int,
      titulo: json['titulo'] as String,
      descripcion: (json['descripcion'] as String?) ?? '',
      precio: _numero(json['precio']) ?? 0,
      unidad: (json['unidad'] as String?) ?? '',
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      estado: (json['estado'] as String?) ?? estadoActiva,
      // "Mis publicaciones" no lo manda: son todas de quien las pide.
      productor: usuario is Map<String, dynamic>
          ? Productor.fromJson(usuario)
          : Productor(
              id: (json['usuario_id'] as num?)?.toInt() ?? 0,
              nombre: '',
              esSocio: false,
            ),
      categoria: categoria is Map<String, dynamic>
          ? Categoria.fromJson(categoria)
          : null,
      fotos: [
        if (fotos is List)
          for (final f in fotos) urlDeFoto((f as Map)['ruta'] as String),
      ],
      puntuacionPromedio: _numero(json['puntuacion_promedio']),
      // El listado no trae las reseñas (solo el promedio); el detalle sí.
      cantidadResenas: resenas is List ? resenas.length : null,
      // El listado la manda como `distancia` y el detalle como `distancia_km`.
      distanciaKm: _numero(json['distancia'] ?? json['distancia_km']),
      esFavorito: switch (json['es_favorito']) {
        final bool b => b,
        _ => null,
      },
      miSolicitud: miSolicitud is Map<String, dynamic>
          ? SolicitudCompra.fromJson(miSolicitud)
          : null,
      yaDenunciada: json['mi_denuncia'] is Map<String, dynamic>,
      fotosGuardadas: [
        if (fotos is List)
          for (final f in fotos)
            if (f case {'id': final int id, 'ruta': final String ruta})
              (id: id, url: urlDeFoto(ruta)),
      ],
      motivoBloqueo: _texto(json['motivo_bloqueo']),
    );
  }

  final int id;
  final String titulo;
  final String descripcion;
  final double precio;
  final String unidad;
  final int stock;
  final String estado;
  final Productor productor;
  final Categoria? categoria;

  /// URLs de las fotos en orden; la primera es la portada.
  final List<String> fotos;
  final double? puntuacionPromedio;
  final int? cantidadResenas;
  final double? distanciaKm;

  /// Si quien mira la tiene en favoritos (KAN-191). Lo mandan el detalle y
  /// "Mis favoritos"; el listado no, y ahí queda null (no se sabe).
  final bool? esFavorito;

  /// La última solicitud de compra de quien mira (KAN-120). Solo en el
  /// detalle.
  final SolicitudCompra? miSolicitud;

  /// Si quien mira ya la denunció (KAN-133). Solo en el detalle.
  final bool yaDenunciada;

  /// Las mismas fotos con su id, para poder sacarlas al editar (KAN-206).
  final List<({int id, String url})> fotosGuardadas;

  /// Por qué la bloqueó un administrador. Solo se lo manda al dueño.
  final String? motivoBloqueo;

  String? get portadaUrl => fotos.firstOrNull;
  bool get estaActiva => estado == estadoActiva;

  /// Al quedarse sin stock, el backend la pausa sola (KAN-180).
  bool get pausadaSinStock => estado == estadoPausada && stock <= 0;
  bool get estaBloqueada => estado == estadoBloqueada;
}

/// El productor dentro de una publicación (solo lo público).
class Productor {
  const Productor({
    required this.id,
    required this.nombre,
    required this.esSocio,
    this.telefono,
    this.localidad,
  });

  // La API también manda el email y la ubicación exacta del productor (eso
  // lo saca KAN-346): la app no los lee a propósito, no se muestran.
  factory Productor.fromJson(Map<String, dynamic> json) => Productor(
    id: json['id'] as int,
    nombre: json['name'] as String,
    esSocio: json['socio_validado'] == true,
    telefono: _texto(json['telefono']),
    localidad: _texto(json['localidad']),
  );

  final int id;
  final String nombre;
  final bool esSocio;
  final String? telefono;

  /// Lo único de su ubicación que ven los demás.
  final String? localidad;
}

/// Un texto sin espacios de más, o null si está vacío.
String? _texto(Object? valor) => switch (valor) {
  final String t when t.trim().isNotEmpty => t.trim(),
  _ => null,
};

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
