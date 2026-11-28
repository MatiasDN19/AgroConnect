import 'package:material_ui/material_ui.dart';

import '../models/resena.dart';
import '../services/api_exception.dart';
import '../services/publicaciones_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import 'auth/partes_auth.dart';
import 'estrellas.dart';

/// Reseñas de una publicación en su detalle (KAN-127), como en la web: el
/// promedio arriba y cada reseña con sus estrellas, quién la dejó, la fecha y
/// el comentario. Se cargan aparte del detalle: si fallan, solo esta sección
/// avisa y deja reintentar.
///
/// Se suman en sus tarjetas: la insignia "Compra verificada" (KAN-332) y el
/// formulario para dejar una reseña (KAN-122).
class SeccionResenas extends StatefulWidget {
  const SeccionResenas({
    super.key,
    required this.publicacionId,
    required this.servicio,
  });

  final int publicacionId;
  final PublicacionesService servicio;

  @override
  State<SeccionResenas> createState() => _SeccionResenasState();
}

class _SeccionResenasState extends State<SeccionResenas> {
  List<Resena>? _resenas;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _resenas = null;
      _error = null;
    });
    try {
      final resenas = await widget.servicio.resenas(widget.publicacionId);
      if (mounted) setState(() => _resenas = resenas);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resenas = _resenas;
    final textos = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Reseñas', style: textos.titleMedium),
            if (resenas != null && resenas.isNotEmpty)
              _Promedio(resenas: resenas),
          ],
        ),
        const SizedBox(height: 8),
        if (_error != null) ...[
          AvisoError(_error!),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _cargar,
              child: const Text('Reintentar'),
            ),
          ),
        ] else if (resenas == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (resenas.isEmpty)
          const Text(
            'Todavía no hay reseñas para esta publicación.',
            style: TextStyle(color: AppColors.texto2),
          )
        else
          Card(
            // stretch: cada reseña ocupa todo el ancho. Sin esto, una reseña
            // con poco texto queda centrada (lo que hace Column por defecto).
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, r) in resenas.indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 14, endIndent: 14),
                  _ItemResena(resena: r),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _Promedio extends StatelessWidget {
  const _Promedio({required this.resenas});

  final List<Resena> resenas;

  @override
  Widget build(BuildContext context) {
    final promedio =
        resenas.map((r) => r.puntuacion).reduce((a, b) => a + b) /
        resenas.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Estrellas(valor: promedio),
        const SizedBox(width: 6),
        Text(
          '${formatearPuntuacion(promedio)} de 5 (${resenas.length})',
          style: const TextStyle(color: AppColors.texto2),
        ),
      ],
    );
  }
}

class _ItemResena extends StatelessWidget {
  const _ItemResena({required this.resena});

  final Resena resena;

  @override
  Widget build(BuildContext context) {
    final r = resena;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Estrellas(valor: r.puntuacion.toDouble(), tamano: 16),
              Text(
                r.autor,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.tinta,
                ),
              ),
              Text(
                formatearFecha(r.fecha),
                style: const TextStyle(fontSize: 12, color: AppColors.texto2),
              ),
            ],
          ),
          if (r.comentario != null) ...[
            const SizedBox(height: 6),
            Text(r.comentario!, style: const TextStyle(height: 1.45)),
          ],
        ],
      ),
    );
  }
}
