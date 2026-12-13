/// Roles que se pueden elegir al registrarse (los mismos que User::ROL_* en
/// Laravel). El de administrador no se elige: lo asigna otro admin.
class Roles {
  Roles._();

  static const productor = 'productor';
  static const comprador = 'comprador';
  static const admin = 'admin';
}

/// El usuario como lo devuelven `POST /api/login`, `/api/register` y
/// `GET /api/user`.
class Usuario {
  const Usuario({
    required this.id,
    required this.nombre,
    required this.email,
    required this.rol,
    this.telefono,
    this.emailVerificado = true,
    this.ubicacion,
    this.avisosPorMail = true,
    this.numeroSocio,
    this.socioValidado = false,
  });

  factory Usuario.fromJson(Map<String, dynamic> json) => Usuario(
    id: json['id'] as int,
    nombre: json['name'] as String,
    email: json['email'] as String,
    rol: json['rol'] as String,
    telefono: json['telefono'] as String?,
    // Si la respuesta no lo trae, no se sabe: se lo da por verificado y, si
    // no lo está, la API lo avisa igual (409) al intentar la acción.
    emailVerificado:
        !json.containsKey('email_verified_at') ||
        json['email_verified_at'] != null,
    ubicacion: switch ((json['lat'], json['lng'])) {
      (final num lat, final num lng) => (
        lat: lat.toDouble(),
        lng: lng.toDouble(),
      ),
      _ => null,
    },
    avisosPorMail: json['notificar_por_mail'] != false,
    numeroSocio: json['numero_socio'] as String?,
    socioValidado: json['socio_validado'] == true,
  );

  final int id;
  final String nombre;
  final String email;
  final String rol;
  final String? telefono;

  /// Si ya tocó el link del mail de verificación. Sin verificar, la API no
  /// deja reseñar, solicitar compras ni denunciar.
  final bool emailVerificado;

  /// La que cargó en su perfil (por ahora, desde la web). Solo la ve él.
  final ({double lat, double lng})? ubicacion;

  /// Si recibe los avisos también por mail (KAN-143).
  final bool avisosPorMail;

  /// Socio del Consorcio (KAN-136): sin número no lo pidió; con número y sin
  /// validar, espera a un administrador.
  final String? numeroSocio;
  final bool socioValidado;

  bool get esProductor => rol == Roles.productor;
  bool get esComprador => rol == Roles.comprador;
  bool get esAdmin => rol == Roles.admin;
}
