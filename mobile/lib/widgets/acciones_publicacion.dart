import 'package:material_ui/material_ui.dart';

import '../models/publicacion.dart';
import '../theme/app_theme.dart';

/// Lo que puede hacer el dueño con su publicación según el estado, igual en
/// "Mis publicaciones" (KAN-326) y en el detalle (KAN-107):
/// - activa: pausar, marcar como vendida;
/// - pausada: reactivar (si tiene stock), marcar como vendida;
/// - vendida: reactivar (si tiene stock);
/// - bloqueada: nada, la API no deja tocarla.
class AccionesPublicacion extends StatelessWidget {
  const AccionesPublicacion({
    super.key,
    required this.publicacion,
    required this.alEditar,
    required this.alCambiarEstado,
    this.ocupada = false,
  });

  final Publicacion publicacion;
  final VoidCallback alEditar;
  final ValueChanged<String> alCambiarEstado;

  /// Mientras se guarda un cambio, no se puede tocar otro.
  final bool ocupada;

  @override
  Widget build(BuildContext context) {
    final p = publicacion;
    if (p.estaBloqueada) return const SizedBox.shrink();
    final pausada = p.estado == Publicacion.estadoPausada;
    final vendida = p.estado == Publicacion.estadoVendida;

    return Wrap(
      spacing: 8,
      children: [
        _Accion(
          // Al reponer, el servidor la reactiva solo (KAN-180).
          texto: p.pausadaSinStock ? 'Reponer stock' : 'Editar',
          alTocar: ocupada ? null : alEditar,
        ),
        if (p.estaActiva)
          _Accion(
            texto: 'Pausar',
            alTocar: ocupada
                ? null
                : () => alCambiarEstado(Publicacion.estadoPausada),
          ),
        if ((pausada || vendida) && p.stock > 0)
          _Accion(
            texto: 'Reactivar',
            alTocar: ocupada
                ? null
                : () => alCambiarEstado(Publicacion.estadoActiva),
          ),
        if (p.estaActiva || pausada)
          _Accion(
            texto: 'Marcar como vendida',
            alTocar: ocupada
                ? null
                : () => alCambiarEstado(Publicacion.estadoVendida),
          ),
      ],
    );
  }
}

class _Accion extends StatelessWidget {
  const _Accion({required this.texto, required this.alTocar});

  final String texto;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: alTocar,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.tinta,
        side: const BorderSide(color: AppColors.borde),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: AppFonts.texto,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(texto),
    );
  }
}
