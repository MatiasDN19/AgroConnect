import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../utils/categorias.dart';

/// Círculo de una categoría (como CategoriasDestacadas de la web): ícono con
/// el fondo de su categoría, el nombre y la cantidad de publicaciones abajo.
/// La elegida lleva un anillo.
class CategoriaChip extends StatelessWidget {
  const CategoriaChip({
    super.key,
    required this.nombre,
    required this.elegida,
    required this.alTocar,
    this.todas = false,
    this.cantidad,
  });

  /// Alto de la fila de círculos: el círculo más el nombre (hasta 2 líneas) y
  /// la cantidad, que crecen si la persona agrandó la letra del celular.
  static double alto(BuildContext context) =>
      70 + MediaQuery.textScalerOf(context).scale(54);

  final String nombre;
  final bool elegida;
  final VoidCallback alTocar;

  /// El círculo "Todas" (sin filtro), en los azules de la marca.
  final bool todas;

  /// Publicaciones activas de la categoría (si la API las contó).
  final int? cantidad;

  String? get _textoCantidad => switch (cantidad) {
    null => null,
    1 => '1 producto',
    final n => '$n productos',
  };

  @override
  Widget build(BuildContext context) {
    final estilo = estiloCategoria(nombre);
    final degrade = todas
        ? const LinearGradient(colors: [Color(0xFFF0F9FF), Color(0xFFDBEAFE)])
        : estilo.degrade;
    final colorIcono = todas ? AppColors.azul : estilo.color;

    return Semantics(
      button: true,
      selected: elegida,
      label: [
        todas ? 'Todas las categorías' : nombre,
        ?_textoCantidad,
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: alTocar,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 76,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 60,
                  height: 60,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: elegida
                          ? AppColors.azulProfundo
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: degrade,
                    ),
                    child: Icon(
                      todas ? LucideIcons.layoutGrid : estilo.icono,
                      color: colorIcono,
                      size: 26,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  nombre,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: elegida ? FontWeight.w700 : FontWeight.w500,
                    color: elegida ? AppColors.azulProfundo : AppColors.tinta,
                  ),
                ),
                if (_textoCantidad != null)
                  Text(
                    _textoCantidad!,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.texto2,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
