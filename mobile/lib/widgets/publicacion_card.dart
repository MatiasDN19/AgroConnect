import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/publicacion.dart';
import '../theme/app_theme.dart';
import '../utils/categorias.dart';
import '../utils/formato.dart';

/// Tarjeta de una publicación en el catálogo (como PublicacionCard de la
/// web): portada 4:3 (o el ícono de su categoría si no tiene fotos),
/// insignia de socio, título, precio, productor y reseñas.
class PublicacionCard extends StatelessWidget {
  const PublicacionCard({super.key, required this.publicacion, this.alTocar});

  final Publicacion publicacion;

  /// Abre el detalle de la publicación (KAN-118).
  final VoidCallback? alTocar;

  /// Alto de la tarjeta para un ancho dado, para las grillas y filas (que
  /// necesitan saberlo de antemano): la foto 4:3 más el texto en el peor
  /// caso (título de 2 líneas, precio, productor y estrellas). El texto crece
  /// si la persona agrandó la letra del celular.
  static double alto(BuildContext context, double ancho) =>
      ancho * 3 / 4 + 22 + MediaQuery.textScalerOf(context).scale(134);

  @override
  Widget build(BuildContext context) {
    final p = publicacion;
    final textos = Theme.of(context).textTheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Portada(publicacion: p),
                  if (p.productor.esSocio)
                    const Positioned(top: 8, left: 8, child: InsigniaSocio()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.titulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textos.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: formatearPrecio(p.precio),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.azulProfundo,
                          ),
                        ),
                        if (p.unidad.isNotEmpty)
                          TextSpan(
                            text: ' / ${p.unidad}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.texto2,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    p.productor.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textos.bodySmall,
                  ),
                  if (p.puntuacionPromedio != null || p.distanciaKm != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: _Detalles(publicacion: p),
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

class _Portada extends StatelessWidget {
  const _Portada({required this.publicacion});

  final Publicacion publicacion;

  @override
  Widget build(BuildContext context) {
    final url = publicacion.portadaUrl;
    final sinFoto = _SinFoto(categoria: publicacion.categoria?.nombre);
    if (url == null) return sinFoto;

    return Image.network(
      url,
      fit: BoxFit.cover,
      semanticLabel: publicacion.titulo,
      // Mientras baja, el mismo fondo de la categoría (sin saltos).
      loadingBuilder: (context, hijo, progreso) =>
          progreso == null ? hijo : sinFoto,
      errorBuilder: (_, _, _) => sinFoto,
    );
  }
}

class _SinFoto extends StatelessWidget {
  const _SinFoto({this.categoria});

  final String? categoria;

  @override
  Widget build(BuildContext context) {
    final estilo = estiloCategoria(categoria);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: estilo.degrade),
      child: Center(
        child: Icon(
          estilo.icono,
          size: 40,
          color: estilo.color.withValues(alpha: 0.55),
          semanticLabel: 'Sin fotos',
        ),
      ),
    );
  }
}

/// "Socio" del Consorcio (KAN-176). Con [completa], el texto entero: en los
/// perfiles, donde hay lugar.
class InsigniaSocio extends StatelessWidget {
  const InsigniaSocio({super.key, this.completa = false});

  final bool completa;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7), // amber-100
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFCD34D)), // amber-300
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.badgeCheck,
            size: 13,
            color: Color(0xFFB45309), // amber-700
          ),
          const SizedBox(width: 3),
          // Flexible: con la letra agrandada se corta en vez de desbordarse.
          Flexible(
            child: Text(
              completa ? 'Socio del Consorcio' : 'Socio',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF92400E), // amber-800
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Detalles extends StatelessWidget {
  const _Detalles({required this.publicacion});

  final Publicacion publicacion;

  @override
  Widget build(BuildContext context) {
    final promedio = publicacion.puntuacionPromedio;
    final distancia = publicacion.distanciaKm;
    const estilo = TextStyle(fontSize: 12, color: AppColors.texto2);

    return Wrap(
      spacing: 10,
      children: [
        if (promedio != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.star_rounded,
                size: 15,
                color: Color(0xFFF59E0B), // amber-500
              ),
              const SizedBox(width: 2),
              Text(
                promedio.toStringAsFixed(1).replaceAll('.', ','),
                style: estilo,
                semanticsLabel:
                    'Puntuación ${promedio.toStringAsFixed(1)} de 5',
              ),
            ],
          ),
        if (distancia != null) Text(textoDistancia(distancia), style: estilo),
      ],
    );
  }
}
