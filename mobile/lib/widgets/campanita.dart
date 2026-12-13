import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// La campanita de la barra del inicio (KAN-138), como la de la web: con
/// un globito rojo con cuántas notificaciones no se leyeron. Sin no leídas
/// no hay globito; de 10 para arriba dice "9+" para que entre.
class Campanita extends StatelessWidget {
  const Campanita({super.key, required this.noLeidas, required this.alTocar});

  final int noLeidas;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final texto = noLeidas > 9 ? '9+' : '$noLeidas';
    // Para el lector de pantalla: el número del globito solo no se entiende.
    final descripcion = switch (noLeidas) {
      0 => 'Notificaciones',
      1 => 'Notificaciones: 1 sin leer',
      _ => 'Notificaciones: $noLeidas sin leer',
    };

    return IconButton(
      tooltip: descripcion,
      onPressed: alTocar,
      icon: Badge(
        isLabelVisible: noLeidas > 0,
        backgroundColor: AppColors.error,
        textColor: Colors.white,
        label: Text(texto),
        child: const Icon(LucideIcons.bell, color: AppColors.tinta),
      ),
    );
  }
}
