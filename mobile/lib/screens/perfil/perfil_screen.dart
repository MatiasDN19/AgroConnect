import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/usuario.dart';
import '../../services/auth_service.dart';
import '../../services/perfil_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/publicacion_card.dart' show InsigniaSocio;
import 'eliminar_cuenta_screen.dart';
import 'secciones_perfil.dart';

/// "Mi perfil" (KAN-366): los datos de la cuenta, el teléfono de contacto
/// (KAN-88), el número de socio (KAN-136), los avisos por mail (KAN-143),
/// cerrar sesión y, al final y aparte, eliminar la cuenta (lo pide Google
/// Play). La ubicación se suma en KAN-125; mientras, se carga desde la web.
class PerfilScreen extends StatefulWidget {
  const PerfilScreen({
    super.key,
    required this.usuario,
    required this.alCerrarSesion,
    required this.alEliminarCuenta,
    this.alCambiar,
    this.auth,
    this.servicio,
  });

  final Usuario usuario;
  final AuthService? auth;
  final PerfilService? servicio;

  /// Cuando se guardó un cambio, con el usuario como quedó en el servidor.
  final ValueChanged<Usuario>? alCambiar;

  /// Cierra la sesión y vuelve al login (lo mismo que el menú del inicio).
  final VoidCallback alCerrarSesion;

  /// Después de eliminar la cuenta: la sesión ya no existe, hay que salir.
  final VoidCallback alEliminarCuenta;

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  late final PerfilService _servicio = widget.servicio ?? PerfilService();
  late Usuario _usuario = widget.usuario;

  void _guardado(Usuario usuario) {
    setState(() => _usuario = usuario);
    widget.alCambiar?.call(usuario);
  }

  Future<void> _eliminar() async {
    final eliminada = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EliminarCuentaScreen(auth: widget.auth),
      ),
    );
    if (eliminada == true) widget.alEliminarCuenta();
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final usuario = _usuario;

    return Scaffold(
      appBar: AppBar(title: const Text('Mi perfil')),
      // Column y no ListView: una lista descarta lo que queda fuera de la
      // vista, y con eso un teléfono a medio escribir.
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Tarjeta(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.azulProfundo,
                    child: Text(
                      iniciales(usuario.nombre),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(usuario.nombre, style: textos.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          usuario.email,
                          style: const TextStyle(color: AppColors.texto2),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _EtiquetaRol(rol: usuario.rol),
                            if (usuario.socioValidado)
                              const InsigniaSocio(completa: true),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _Tarjeta(
              child: SeccionTelefono(
                usuario: usuario,
                servicio: _servicio,
                alGuardar: _guardado,
              ),
            ),
            // Socios son los productores, como en la web.
            if (usuario.esProductor) ...[
              const SizedBox(height: 16),
              _Tarjeta(
                child: SeccionSocio(
                  usuario: usuario,
                  servicio: _servicio,
                  alGuardar: _guardado,
                ),
              ),
            ],
            const SizedBox(height: 16),
            _Tarjeta(
              child: SeccionAvisosPorMail(
                usuario: usuario,
                servicio: _servicio,
                alGuardar: _guardado,
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: widget.alCerrarSesion,
              icon: const Icon(LucideIcons.logOut, size: 18),
              label: const Text('Cerrar sesión'),
            ),
            const SizedBox(height: 32),
            // Aparte y al final, para no tocarlo sin querer.
            _Tarjeta(
              borde: const Color(0xFFFECACA), // red-200
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Eliminar cuenta',
                    style: textos.titleMedium?.copyWith(color: AppColors.error),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Se borran tu cuenta y todo lo que cargaste. No se puede '
                    'deshacer.',
                    style: TextStyle(color: AppColors.texto2, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _eliminar,
                    icon: const Icon(LucideIcons.trash2, size: 18),
                    label: const Text('Eliminar mi cuenta'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Matías Núñez" -> "MN", como el círculo del menú del inicio.
String iniciales(String nombre) {
  // Solo letras: en Carlos "Cacho" Fernández, el apodo no deja una comilla.
  final letras = nombre.replaceAll(RegExp(r'[^\p{L}\s]', unicode: true), '');
  final partes = letras.trim().split(RegExp(r'\s+'));
  return partes.take(2).map((p) => p.isEmpty ? '' : p[0]).join().toUpperCase();
}

class _EtiquetaRol extends StatelessWidget {
  const _EtiquetaRol({required this.rol});

  final String rol;

  @override
  Widget build(BuildContext context) {
    final texto = switch (rol) {
      Roles.productor => 'Productor',
      Roles.comprador => 'Comprador',
      Roles.admin => 'Administrador',
      _ => rol,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF), // sky-50
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.azulProfundo,
        ),
      ),
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.child, this.borde});

  final Widget child;
  final Color? borde;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borde ?? const Color(0xFFE2E8F0)),
      ),
      child: child,
    );
  }
}
