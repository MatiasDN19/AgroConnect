import '../models/categoria.dart';
import '../models/perfil_productor.dart';
import '../models/publicacion.dart';
import '../models/resena.dart';
import 'api_client.dart';

/// Lo que necesita el inicio del marketplace (KAN-233).
class PublicacionesService {
  PublicacionesService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// Una página del catálogo (12 publicaciones activas, los socios primero).
  /// [busqueda] la hace el servidor, en el título y la descripción (KAN-309).
  /// Con [cerca], ordena por distancia a ese punto (KAN-175). Viaja redondeado
  /// a 2 decimales (~1 km), como en la web: alcanza para ordenar.
  Future<PaginaPublicaciones> listar({
    int pagina = 1,
    int? categoriaId,
    String busqueda = '',
    ({double lat, double lng})? cerca,
  }) async {
    final respuesta = await _api.get(
      '/publicaciones',
      query: {
        'page': '$pagina',
        if (categoriaId != null) 'categoria_id': '$categoriaId',
        if (busqueda.trim().isNotEmpty) 'q': busqueda.trim(),
        if (cerca != null) ...{
          'lat': cerca.lat.toStringAsFixed(2),
          'lng': cerca.lng.toStringAsFixed(2),
        },
      },
    ) as Map<String, dynamic>;
    return PaginaPublicaciones.fromJson(respuesta);
  }

  /// El detalle: todas las fotos, la descripción completa y las reseñas.
  /// Si la publicación ya no existe (o está bloqueada), tira NoEncontrado.
  Future<Publicacion> detalle(int id) async {
    final respuesta =
        await _api.get('/publicaciones/$id') as Map<String, dynamic>;
    return Publicacion.fromJson(respuesta['data'] as Map<String, dynamic>);
  }

  /// El perfil público de un productor con una página de sus publicaciones
  /// activas (KAN-327). Si ya no está, tira NoEncontrado.
  Future<PerfilProductor> productor(int id, {int pagina = 1}) async {
    final respuesta = await _api.get(
      '/productores/$id',
      query: {'page': '$pagina'},
    ) as Map<String, dynamic>;
    return PerfilProductor.fromJson(respuesta);
  }

  /// Las reseñas de una publicación, de la más nueva a la más vieja.
  Future<List<Resena>> resenas(int publicacionId) async {
    final respuesta = await _api.get(
      '/publicaciones/$publicacionId/resenas',
    ) as Map<String, dynamic>;
    return [
      for (final r in respuesta['data'] as List)
        Resena.fromJson(r as Map<String, dynamic>),
    ];
  }

  /// Deja una reseña (KAN-122). Si ya reseñó o es su propia publicación, la
  /// API responde ErrorValidacion con el motivo en `publicacion`; sin el
  /// email verificado, EmailSinVerificar.
  Future<Resena> crearResena(
    int publicacionId, {
    required int puntuacion,
    String comentario = '',
  }) async {
    final respuesta = await _api.post(
      '/publicaciones/$publicacionId/resenas',
      datos: {
        'puntuacion': puntuacion,
        if (comentario.trim().isNotEmpty) 'comentario': comentario.trim(),
      },
    ) as Map<String, dynamic>;
    return Resena.fromJson(respuesta['data'] as Map<String, dynamic>);
  }

  /// Denuncia la publicación (KAN-133). Si ya la denunció o es suya, la API
  /// responde ErrorValidacion con el motivo en `publicacion`; sin el email
  /// verificado, EmailSinVerificar.
  Future<void> denunciar(
    int publicacionId, {
    required String motivo,
    String descripcion = '',
  }) async {
    await _api.post(
      '/publicaciones/$publicacionId/denuncias',
      datos: {
        'motivo': motivo,
        if (descripcion.trim().isNotEmpty) 'descripcion': descripcion.trim(),
      },
    );
  }

  /// "Mis favoritos" de quien entró (KAN-191), de a 12, de la publicación más
  /// nueva a la más vieja. Vienen todas, aunque estén pausadas o vendidas.
  Future<PaginaPublicaciones> favoritos({int pagina = 1}) async {
    final respuesta = await _api.get(
      '/favoritos',
      query: {'page': '$pagina'},
    ) as Map<String, dynamic>;
    return PaginaPublicaciones.fromJson(respuesta);
  }

  /// Guarda o saca una publicación de favoritos. Las dos son idempotentes:
  /// repetirlas no rompe nada.
  Future<void> guardarFavorito(int publicacionId) =>
      _api.post('/publicaciones/$publicacionId/favorito');

  Future<void> sacarFavorito(int publicacionId) =>
      _api.delete('/publicaciones/$publicacionId/favorito');

  /// "Sugeridos para vos": según lo que le interesa a cada uno.
  Future<List<Publicacion>> sugeridas() async {
    final respuesta = await _api.get('/publicaciones/sugeridas');
    final datos = respuesta is Map<String, dynamic>
        ? respuesta['data']
        : respuesta;
    return _lista(datos);
  }

  Future<List<Categoria>> categorias() async {
    final respuesta = await _api.get('/categorias') as Map<String, dynamic>;
    return [
      for (final c in respuesta['data'] as List)
        Categoria.fromJson(c as Map<String, dynamic>),
    ];
  }

  /// Lo que pide el Plan Nutrir este mes (para los productores).
  Future<List<DemandaPlanNutrir>> demandaPlanNutrir() async {
    final respuesta =
        await _api.get('/plan-nutrir/demanda') as Map<String, dynamic>;
    return [
      for (final d in respuesta['data'] as List)
        DemandaPlanNutrir.fromJson(d as Map<String, dynamic>),
    ];
  }

  List<Publicacion> _lista(Object? datos) => [
    for (final p in datos as List)
      Publicacion.fromJson(p as Map<String, dynamic>),
  ];
}

/// Una página del listado: las publicaciones, en qué página estamos, cuántas
/// hay en total y las categorías con su cantidad.
class PaginaPublicaciones {
  const PaginaPublicaciones({
    required this.publicaciones,
    required this.pagina,
    required this.ultimaPagina,
    required this.total,
    this.porPagina = 12,
    this.categorias = const [],
  });

  factory PaginaPublicaciones.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'];
    final publicaciones = [
      for (final p in json['data'] as List)
        Publicacion.fromJson(p as Map<String, dynamic>),
    ];
    // Sin `meta` (una respuesta sin paginar), es todo en una sola página.
    final datos = meta is Map<String, dynamic> ? meta : const {};
    return PaginaPublicaciones(
      publicaciones: publicaciones,
      pagina: (datos['current_page'] as num?)?.toInt() ?? 1,
      ultimaPagina: (datos['last_page'] as num?)?.toInt() ?? 1,
      total: (datos['total'] as num?)?.toInt() ?? publicaciones.length,
      porPagina: (datos['per_page'] as num?)?.toInt() ?? 12,
      categorias: [
        if (json['categorias'] is List)
          for (final c in json['categorias'] as List)
            Categoria.fromJson(c as Map<String, dynamic>),
      ],
    );
  }

  final List<Publicacion> publicaciones;
  final int pagina;
  final int ultimaPagina;
  final int total;
  final int porPagina;
  final List<Categoria> categorias;

  bool get hayMas => pagina < ultimaPagina;
}
