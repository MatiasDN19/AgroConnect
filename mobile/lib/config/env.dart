/// Configuración que cambia según dónde corre la app (desarrollo, producción).
///
/// Los valores se pasan al compilar, sin tocar el código:
///   flutter run --dart-define=API_URL=https://agroconecctapp.com.ar/api
///
/// Por defecto apunta al Laravel local. Con el celular por USB, `localhost`
/// sería el propio celular: por eso se usa `adb reverse tcp:8000 tcp:80`, que
/// hace que el puerto 8000 del celu llegue al puerto 80 de la PC (Docker).
class Env {
  Env._();

  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://localhost:8000/api',
  );

  /// La web, para los links que se abren en el navegador (ej. recuperar la
  /// contraseña). Es la URL de la API sin el "/api" del final.
  static String get webUrl => apiUrl.replaceFirst(RegExp(r'/api/?$'), '');
}
