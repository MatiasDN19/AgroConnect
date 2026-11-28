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
  });

  factory Usuario.fromJson(Map<String, dynamic> json) => Usuario(
    id: json['id'] as int,
    nombre: json['name'] as String,
    email: json['email'] as String,
    rol: json['rol'] as String,
    telefono: json['telefono'] as String?,
  );

  final int id;
  final String nombre;
  final String email;
  final String rol;
  final String? telefono;

  bool get esProductor => rol == Roles.productor;
  bool get esComprador => rol == Roles.comprador;
}
