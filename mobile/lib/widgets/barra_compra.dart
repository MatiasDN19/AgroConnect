import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/publicacion.dart';
import '../models/solicitud_compra.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';

/// Barra pegada abajo del detalle (KAN-120): el precio y "Solicitar compra",
/// o, si ya la pidió, en qué quedó su última solicitud (como el aviso de la
/// web). [alSolicitar] null = no se puede pedir (pendiente, pausada, sin
/// stock).
class BarraCompra extends StatelessWidget {
  const BarraCompra({
    super.key,
    required this.publicacion,
    required this.miSolicitud,
    required this.alSolicitar,
  });

  final Publicacion publicacion;
  final SolicitudCompra? miSolicitud;
  final VoidCallback? alSolicitar;

  @override
  Widget build(BuildContext context) {
    final solicitud = miSolicitud;
    final sinStock = publicacion.estaActiva && publicacion.stock <= 0;

    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: Colors.black26,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          // Sin solicitud: precio y botón en una fila. Con una: en qué quedó
          // arriba y, si se puede pedir otra vez, el botón abajo a todo el
          // ancho (el aviso es largo y con la letra agrandada no entraría
          // al lado).
          child: solicitud == null
              ? Row(
                  children: [
                    Expanded(child: _Precio(publicacion: publicacion)),
                    const SizedBox(width: 12),
                    if (alSolicitar != null)
                      FilledButton.icon(
                        onPressed: alSolicitar,
                        icon: const Icon(LucideIcons.shoppingCart, size: 18),
                        label: const Text('Solicitar compra'),
                        // El tema estira los botones a todo el ancho; en una
                        // fila eso no se puede: acá ocupa lo que necesita.
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      )
                    else if (sinStock)
                      const Text(
                        'Sin stock',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.error,
                        ),
                      ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Estado(solicitud: solicitud),
                    if (alSolicitar != null) ...[
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: alSolicitar,
                        icon: const Icon(LucideIcons.shoppingCart, size: 18),
                        label: const Text('Pedir otra vez'),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _Precio extends StatelessWidget {
  const _Precio({required this.publicacion});

  final Publicacion publicacion;

  @override
  Widget build(BuildContext context) {
    // En dos renglones fijos: si la unidad va al lado, con la letra
    // agrandada se corta en cualquier lugar.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatearPrecio(publicacion.precio),
            style: const TextStyle(
              fontFamily: AppFonts.titulos,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.azulProfundo,
            ),
          ),
        ),
        if (publicacion.unidad.isNotEmpty)
          Text(
            'por ${publicacion.unidad}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: AppColors.texto2),
          ),
      ],
    );
  }
}

/// En qué quedó la solicitud, con los textos de la web acortados para la
/// barra.
class _Estado extends StatelessWidget {
  const _Estado({required this.solicitud});

  final SolicitudCompra solicitud;

  @override
  Widget build(BuildContext context) {
    final (icono, color, titulo) = switch (solicitud.estado) {
      SolicitudCompra.pendiente => (
        LucideIcons.clock,
        const Color(0xFFD97706), // amber-600
        'Solicitud enviada: esperando respuesta',
      ),
      SolicitudCompra.aceptada => (
        LucideIcons.circleCheck,
        AppColors.exito,
        '¡El productor aceptó tu solicitud!',
      ),
      SolicitudCompra.rechazada => (
        LucideIcons.circleX,
        AppColors.texto2,
        'El productor rechazó tu solicitud',
      ),
      _ => (LucideIcons.circleX, AppColors.texto2, 'Cancelaste tu solicitud'),
    };

    return Semantics(
      container: true,
      child: Row(
        children: [
          Icon(icono, size: 22, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.tinta,
                    height: 1.25,
                  ),
                ),
                Text(
                  'La enviaste el ${formatearFecha(solicitud.fecha)}.',
                  style: const TextStyle(fontSize: 12, color: AppColors.texto2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
