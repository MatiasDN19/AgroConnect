import '../models/categoria.dart';
import '../models/publicacion.dart';
import 'api_client.dart';

/// Lo que necesita el inicio del marketplace (KAN-233).
class PublicacionesService {
  PublicacionesService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// Publicaciones activas (los socios primero, después las más recientes).
  ///
  /// La API todavía no pagina ni busca (KAN-309): trae todas las activas y
  /// la búsqueda se hace en el celular con [filtrar]. Cuando entre KAN-309,
  /// acá se suman `q` y `page` y la pantalla casi no cambia.
  Future<List<Publicacion>> listar({int? categoriaId}) async {
    final respuesta = await _api.get(
      '/publicaciones',
      query: {if (categoriaId != null) 'categoria_id': '$categoriaId'},
    ) as Map<String, dynamic>;
    return _lista(respuesta['data']);
  }

  /// El detalle: todas las fotos, la descripción completa y las reseñas.
  /// Si la publicación ya no existe (o está bloqueada), tira NoEncontrado.
  Future<Publicacion> detalle(int id) async {
    final respuesta =
        await _api.get('/publicaciones/$id') as Map<String, dynamic>;
    return Publicacion.fromJson(respuesta['data'] as Map<String, dynamic>);
  }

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

/// Búsqueda en el celular sobre lo ya cargado, mientras la API no busque
/// (KAN-309): título, descripción, categoría o productor, sin importar
/// mayúsculas ni tildes.
List<Publicacion> filtrar(List<Publicacion> publicaciones, String busqueda) {
  final palabras = sinTildes(busqueda)
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (palabras.isEmpty) return publicaciones;

  return publicaciones.where((p) {
    final texto = sinTildes(
      '${p.titulo} ${p.descripcion} ${p.categoria?.nombre ?? ''} '
      '${p.productor.nombre}',
    );
    return palabras.every(texto.contains);
  }).toList();
}

String sinTildes(String texto) {
  const con = 'áéíóúüñ';
  const sin = 'aeiouun';
  final minusculas = texto.toLowerCase();
  final buffer = StringBuffer();
  for (final letra in minusculas.split('')) {
    final i = con.indexOf(letra);
    buffer.write(i == -1 ? letra : sin[i]);
  }
  return buffer.toString();
}
