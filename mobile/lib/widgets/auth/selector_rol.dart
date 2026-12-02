import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/usuario.dart';
import '../../theme/app_theme.dart';

/// Elegir si la cuenta es de productor o de comprador al registrarse
/// (KAN-85). Mismas opciones y textos que el registro de la web.
class SelectorRol extends StatelessWidget {
  const SelectorRol({
    super.key,
    required this.valor,
    required this.alElegir,
    this.error,
  });

  final String? valor;
  final ValueChanged<String> alElegir;
  final String? error;

  static const _opciones = [
    (
      valor: Roles.productor,
      titulo: 'Productor',
      descripcion: 'Publico lo que produzco y recibo pedidos.',
      icono: LucideIcons.sprout,
    ),
    (
      valor: Roles.comprador,
      titulo: 'Comprador',
      descripcion: 'Busco productos y contacto a productores.',
      icono: LucideIcons.shoppingBasket,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quiero registrarme como',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.tinta,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (i, o) in _opciones.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _Opcion(
                  titulo: o.titulo,
                  descripcion: o.descripcion,
                  icono: o.icono,
                  elegida: valor == o.valor,
                  conError: error != null,
                  alTocar: () => alElegir(o.valor),
                ),
              ),
            ],
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error!,
            style: const TextStyle(fontSize: 12, color: AppColors.error),
          ),
        ],
      ],
    );
  }
}

class _Opcion extends StatelessWidget {
  const _Opcion({
    required this.titulo,
    required this.descripcion,
    required this.icono,
    required this.elegida,
    required this.conError,
    required this.alTocar,
  });

  final String titulo;
  final String descripcion;
  final IconData icono;
  final bool elegida;
  final bool conError;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final borde = elegida
        ? AppColors.azulProfundo
        : (conError ? AppColors.error : AppColors.borde);

    // Se anuncia como un botón de opción ("seleccionado / no seleccionado").
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: elegida,
      button: true,
      label: '$titulo. $descripcion',
      excludeSemantics: true,
      child: Material(
        color: elegida ? const Color(0xFFF0F9FF) : Colors.white, // sky-50
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borde, width: elegida ? 2 : 1),
        ),
        child: InkWell(
          onTap: alTocar,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      icono,
                      color: elegida
                          ? AppColors.azulProfundo
                          : AppColors.texto2,
                    ),
                    const Spacer(),
                    AnimatedOpacity(
                      opacity: elegida ? 1 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: const Icon(
                        LucideIcons.circleCheck,
                        size: 18,
                        color: AppColors.azulProfundo,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.tinta,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  descripcion,
                  style: const TextStyle(fontSize: 12, color: AppColors.texto2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
