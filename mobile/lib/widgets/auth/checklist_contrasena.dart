import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../utils/validaciones.dart';

/// Reglas de la contraseña que se van tildando y un medidor de 4 barras
/// (equivale a ReglasContrasena.tsx de la web).
class ChecklistContrasena extends StatelessWidget {
  const ChecklistContrasena({super.key, required this.contrasena});

  final String contrasena;

  // Rojo, ámbar, celeste, verde: los mismos tonos que la web.
  static const _colores = [
    Color(0xFFEF4444),
    Color(0xFFF59E0B),
    Color(0xFF0EA5E9),
    AppColors.exito,
  ];
  static const _coloresTexto = [
    Color(0xFFB91C1C),
    Color(0xFFB45309),
    Color(0xFF0369A1),
    Color(0xFF15803D),
  ];

  @override
  Widget build(BuildContext context) {
    final reglas = ReglasContrasena(contrasena);
    final nivel = fortaleza(contrasena);
    final items = [
      (reglas.largo, '8 caracteres o más'),
      (reglas.letra, 'Una letra'),
      (reglas.numero, 'Un número'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            for (final (cumple, texto) in items)
              Semantics(
                label: '$texto ${cumple ? '(cumplido)' : '(falta)'}',
                excludeSemantics: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      cumple
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 16,
                      color: cumple
                          ? const Color(0xFF15803D)
                          : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      texto,
                      style: TextStyle(
                        fontSize: 13,
                        color: cumple
                            ? const Color(0xFF15803D)
                            : AppColors.texto2,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (contrasena.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 5,
                    decoration: BoxDecoration(
                      color: i <= nivel
                          ? _colores[nivel]
                          : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(
              'Seguridad: ${nivelesFortaleza[nivel]}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _coloresTexto[nivel],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
