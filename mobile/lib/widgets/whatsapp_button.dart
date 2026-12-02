import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/whatsapp.dart';

/// Botón que abre WhatsApp con un mensaje precargado (KAN-182), como el de la
/// web. Se usa en el detalle de la publicación y en el perfil del productor.
/// Si el teléfono no se puede pasar a un número de WhatsApp, no se muestra.
class WhatsappButton extends StatelessWidget {
  const WhatsappButton({
    super.key,
    required this.telefono,
    required this.mensaje,
    this.texto = 'Escribir por WhatsApp',
  });

  final String? telefono;
  final String mensaje;
  final String texto;

  /// El verde de WhatsApp que usa la web: con texto blanco se lee bien (el
  /// verde claro típico, #25D366, no llega al contraste mínimo).
  static const verde = Color(0xFF128C7E);

  Future<void> _abrir(BuildContext context, Uri link) async {
    var abrio = false;
    try {
      // Fuera de la app: abre WhatsApp (o el navegador si no está instalado).
      abrio = await launchUrl(link, mode: LaunchMode.externalApplication);
    } catch (_) {
      abrio = false;
    }
    if (!abrio && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pudimos abrir WhatsApp.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = linkWhatsapp(telefono, mensaje);
    if (link == null) return const SizedBox.shrink();

    return FilledButton.icon(
      onPressed: () => _abrir(context, link),
      icon: const Icon(LucideIcons.messageCircle, size: 20),
      label: Text(texto),
      style: FilledButton.styleFrom(
        backgroundColor: verde,
        foregroundColor: Colors.white,
      ),
    );
  }
}
