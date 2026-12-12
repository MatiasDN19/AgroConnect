import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/env.dart';
import 'api_exception.dart';
import 'token_storage.dart';

/// Cliente base para hablar con la API de Laravel (`routes/api.php`).
///
/// Todos los servicios de la app (publicaciones, alertas, perfil...) lo usan
/// en lugar de llamar a `http` directo. Así, en un solo lugar:
/// - se arma la URL completa a partir de [Env.apiUrl];
/// - se mandan `Accept: application/json` (para que Laravel conteste JSON y
///   no redirecciones) y el token de Sanctum si hay sesión;
/// - los errores se convierten en [ApiException] con un mensaje claro.
class ApiClient {
  ApiClient({
    http.Client? cliente,
    TokenStorage? tokens,
    String? baseUrl,
    this.avisaSesionPerdida = true,
  }) : _http = cliente ?? http.Client(),
       _tokens = tokens ?? TokenStorage(),
       _baseUrl = baseUrl ?? Env.apiUrl;

  static const _espera = Duration(seconds: 15);

  /// Subir fotos con poca señal tarda bastante más que un pedido común.
  static const _esperaArchivos = Duration(seconds: 90);

  /// Qué hacer cuando el servidor dice que la sesión ya no sirve: venció, o
  /// inhabilitaron la cuenta (KAN-329). Se define una vez, en main.dart, y
  /// vale para toda la app: ninguna pantalla se queda mostrando un error sin
  /// salida. Además se tira la excepción de siempre.
  static void Function(String mensaje)? alPerderSesion;

  /// En false, quien lo usa decide qué hacer (ej. al abrir la app).
  final bool avisaSesionPerdida;

  final http.Client _http;
  final TokenStorage _tokens;
  final String _baseUrl;

  TokenStorage get tokens => _tokens;

  Future<dynamic> get(String ruta, {Map<String, String>? query}) =>
      _enviar('GET', ruta, query: query);

  Future<dynamic> post(String ruta, {Object? datos}) =>
      _enviar('POST', ruta, datos: datos);

  Future<dynamic> put(String ruta, {Object? datos}) =>
      _enviar('PUT', ruta, datos: datos);

  Future<dynamic> patch(String ruta, {Object? datos}) =>
      _enviar('PATCH', ruta, datos: datos);

  /// [datos] es opcional: la mayoría de los DELETE no llevan cuerpo, pero
  /// eliminar la cuenta manda la contraseña para confirmar.
  Future<dynamic> delete(String ruta, {Object? datos}) =>
      _enviar('DELETE', ruta, datos: datos);

  /// Un formulario con archivos (multipart/form-data), para subir fotos
  /// (KAN-206). Con [metodo] 'PUT' igual viaja como POST: PHP no lee bien los
  /// archivos de un PUT, así que Laravel lo toma como tal por `_method`.
  Future<dynamic> formulario(
    String ruta, {
    String metodo = 'POST',
    required Map<String, String> campos,
    List<http.MultipartFile> archivos = const [],
  }) async {
    final pedido = http.MultipartRequest('POST', Uri.parse('$_baseUrl$ruta'))
      ..fields.addAll({...campos, if (metodo != 'POST') '_method': metodo})
      ..files.addAll(archivos);
    return _mandar(pedido, _esperaArchivos);
  }

  Future<dynamic> _enviar(
    String metodo,
    String ruta, {
    Map<String, String>? query,
    Object? datos,
  }) async {
    var uri = Uri.parse('$_baseUrl$ruta');
    if (query != null) uri = uri.replace(queryParameters: query);

    final pedido = http.Request(metodo, uri);
    if (datos != null) {
      pedido.headers['Content-Type'] = 'application/json';
      pedido.body = jsonEncode(datos);
    }
    return _mandar(pedido, _espera);
  }

  /// Agrega lo que llevan todos los pedidos, lo manda y lee la respuesta.
  Future<dynamic> _mandar(http.BaseRequest pedido, Duration espera) async {
    final token = await _tokens.leer();
    pedido.headers.addAll({
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    });

    final http.Response respuesta;
    try {
      final enviado = await _http.send(pedido).timeout(espera);
      respuesta = await http.Response.fromStream(enviado).timeout(espera);
    } on TimeoutException {
      throw const SinConexion();
    } on http.ClientException {
      // Sin internet, servidor apagado, dirección equivocada...
      throw const SinConexion();
    }

    final cuerpo = _decodificar(respuesta.body);
    if (respuesta.statusCode >= 200 && respuesta.statusCode < 300) {
      return cuerpo;
    }
    throw await _error(respuesta.statusCode, cuerpo);
  }

  dynamic _decodificar(String texto) {
    if (texto.isEmpty) return null;
    try {
      return jsonDecode(texto);
    } on FormatException {
      return null; // Ej. una página HTML de error del servidor.
    }
  }

  /// El token ya no sirve: se borra para no seguir mandándolo.
  Future<ApiException> _perderSesion(ApiException motivo) async {
    // Sin token, o no había sesión o ya se avisó (varios pedidos a la vez).
    final habiaSesion = await _tokens.leer() != null;
    await _tokens.borrar();
    if (habiaSesion && avisaSesionPerdida) {
      alPerderSesion?.call(motivo.mensaje);
    }
    return motivo;
  }

  Future<ApiException> _error(int estado, dynamic cuerpo) async {
    final datos = cuerpo is Map<String, dynamic> ? cuerpo : const {};
    final mensaje = datos['message'] is String
        ? datos['message'] as String
        : null;

    switch (estado) {
      case 401:
        return _perderSesion(const SesionVencida());
      case 403 when datos['code'] == 'cuenta_inhabilitada':
        return _perderSesion(
          CuentaInhabilitada(mensaje ?? 'Tu cuenta fue inhabilitada.'),
        );
      case 403:
        return SinPermiso(mensaje ?? 'No tenés permiso para hacer esto.');
      case 409 when datos['code'] == 'email_no_verificado':
        return const EmailSinVerificar();
      case 404:
        return NoEncontrado(mensaje ?? 'No encontramos lo que buscabas.');
      case 422:
        final errores = <String, List<String>>{};
        if (datos['errors'] case final Map<String, dynamic> porCampo) {
          porCampo.forEach((campo, lista) {
            if (lista is List) errores[campo] = lista.cast<String>();
          });
        }
        return ErrorValidacion(mensaje ?? 'Revisá los datos.', errores);
      case 429:
        return const DemasiadosIntentos();
      default:
        return ErrorServidor(estado);
    }
  }
}
