import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/usuario.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import 'eliminar_cuenta_screen.dart';

/// "Mi perfil" (KAN-366). Por ahora muestra los datos de la cuenta, cerrar
/// sesión y, al final y aparte, eliminar la cuenta (lo pide Google Play).
///
/// Las otras tarjetas del perfil suman acá su sección: teléfono (KAN-88),
/// ubicación (KAN-125), número de socio (KAN-136), mails (KAN-143) e
/// insignia de socio (KAN-176).
class PerfilScreen extends StatelessWidget {
  const PerfilScreen({
    super.key,
    required this.usuario,
    required this.alCerrarSesion,
    required this.alEliminarCuenta,
    this.auth,
  });

  final Usuario usuario;
  final AuthService? auth;

  /// Cierra la sesión y vuelve al login (lo mismo que el menú del inicio).
  final VoidCallback alCerrarSesion;

  /// Después de eliminar la cuenta: la sesión ya no existe, hay que salir.
  final VoidCallback alEliminarCuenta;

  Future<void> _eliminar(BuildContext context) async {
    final eliminada = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EliminarCuentaScreen(auth: auth)),
    );
    if (eliminada == true) alEliminarCuenta();
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Mi perfil')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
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
                      _EtiquetaRol(rol: usuario.rol),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: alCerrarSesion,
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
                  onPressed: () => _eliminar(context),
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
    );
  }
}

/// "Matías Núñez" -> "MN", como el círculo del menú del inicio.
String iniciales(String nombre) {
  final partes = nombre.trim().split(RegExp(r'\s+'));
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
