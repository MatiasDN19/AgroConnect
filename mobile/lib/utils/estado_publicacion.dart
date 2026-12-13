import 'package:material_ui/material_ui.dart';

import '../models/publicacion.dart';
import '../services/api_exception.dart';
import '../services/publicaciones_service.dart';
import '../theme/app_theme.dart';

/// Nombre y colores del estado de una publicación, como en la web.
({String texto, Color fondo, Color color}) chipEstado(String estado) =>
    switch (estado) {
      Publicacion.estadoActiva => (
        texto: 'Activa',
        fondo: const Color(0xFFDCFCE7), // green-100
        color: const Color(0xFF166534), // green-800
      ),
      Publicacion.estadoPausada => (
        texto: 'Pausada',
        fondo: const Color(0xFFFEF3C7), // amber-100
        color: const Color(0xFF92400E), // amber-800
      ),
      Publicacion.estadoBloqueada => (
        texto: 'Bloqueada',
        fondo: const Color(0xFFFEE2E2), // red-100
        color: const Color(0xFF991B1B), // red-800
      ),
      Publicacion.estadoVendida => (
        texto: 'Vendida',
        fondo: const Color(0xFFE2E8F0), // slate-200
        color: const Color(0xFF334155), // slate-700
      ),
      _ => (
        texto: estado,
        fondo: const Color(0xFFF1F5F9), // slate-100
        color: AppColors.texto2,
      ),
    };

/// Cambia el estado (KAN-107) y avisa cómo salió. Vender se confirma antes,
/// como en la web. Devuelve si cambió, para que la pantalla se actualice.
Future<bool> cambiarEstadoPublicacion(
  BuildContext context, {
  required Publicacion publicacion,
  required String estado,
  required PublicacionesService servicio,
}) async {
  final avisos = ScaffoldMessenger.of(context);
  if (estado == Publicacion.estadoVendida) {
    final confirmo = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: Text('¿Marcar “${publicacion.titulo}” como vendida?'),
        content: const Text(
          'Va a dejar de aparecer en el marketplace. Si te equivocaste, la '
          'podés reactivar después.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogo).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogo).pop(true),
            child: const Text('Sí, marcar como vendida'),
          ),
        ],
      ),
    );
    if (confirmo != true) return false;
  }

  String mensaje;
  var cambio = false;
  try {
    await servicio.cambiarEstado(publicacion.id, estado);
    cambio = true;
    mensaje = switch (estado) {
      Publicacion.estadoActiva => 'Tu publicación está activa otra vez.',
      Publicacion.estadoPausada =>
        'Pausaste la publicación. Nadie la ve hasta que la reactives.',
      _ => 'Marcaste la publicación como vendida.',
    };
  } on ApiException catch (e) {
    mensaje = e.mensaje;
  }
  avisos
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));
  return cambio;
}
