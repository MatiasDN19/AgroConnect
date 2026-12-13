import 'package:material_ui/material_ui.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/resena.dart';
import '../services/api_exception.dart';
import '../services/auth_service.dart';
import '../services/publicaciones_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import 'auth/partes_auth.dart';
import 'aviso_verificar_email.dart';
import 'estrellas.dart';
import 'hoja_resena.dart';

/// Reseñas de una publicación en su detalle (KAN-127), como en la web: el
/// promedio arriba y cada reseña con sus estrellas, quién la dejó, la fecha y
/// el comentario. Se cargan aparte del detalle: si fallan, solo esta sección
/// avisa y deja reintentar.
///
/// Abajo, para dejar una reseña (KAN-122), como la web: el dueño no ve nada,
/// quien ya reseñó ve un "gracias", y sin el email verificado se avisa antes
/// (con "Reenviar el email") en vez de dejar completar algo que la API va a
/// rechazar.
///
/// Quien compró por AgroConnect lleva la insignia "Compra verificada"
/// (KAN-332).
class SeccionResenas extends StatefulWidget {
  const SeccionResenas({
    super.key,
    required this.publicacionId,
    required this.servicio,
    this.usuarioId,
    this.esDueno = false,
    this.emailVerificado = true,
    this.alCambiarVerificacion,
    this.auth,
    this.alPublicar,
  });

  final int publicacionId;
  final PublicacionesService servicio;

  /// Quién mira, para saber si ya dejó su reseña.
  final int? usuarioId;
  final bool esDueno;

  /// Lo lleva el detalle: así, si se verifica acá, también se entera la
  /// barra de compra (y al revés).
  final bool emailVerificado;
  final ValueChanged<bool>? alCambiarVerificacion;

  /// Para reenviar el mail de verificación y ver si ya se verificó.
  final AuthService? auth;

  /// Cuando se publica una reseña (el detalle actualiza su promedio).
  final VoidCallback? alPublicar;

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

  Future<void> _abrirHoja() async {
    final resultado = await mostrarHojaResena(
      context,
      publicacionId: widget.publicacionId,
      servicio: widget.servicio,
    );
    if (!mounted || resultado == null) return;
    if (resultado.sinVerificar) {
      widget.alCambiarVerificacion?.call(false);
      return;
    }
    final resena = resultado.resena!;
    setState(() => _resenas = [resena, ...?_resenas]);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('¡Gracias! Publicamos tu reseña.')),
    );
    widget.alPublicar?.call();
  }

  /// Lo de abajo de la lista: dejar una reseña, el "gracias" o el aviso.
  Widget? _dejarResena(List<Resena> resenas) {
    if (widget.esDueno) return null;
    final yaReseno =
        widget.usuarioId != null &&
        resenas.any((r) => r.autorId == widget.usuarioId);
    if (yaReseno) {
      return const Text(
        'Ya dejaste tu reseña en esta publicación. ¡Gracias por compartir '
        'tu experiencia!',
        style: TextStyle(color: AppColors.texto2),
      );
    }
    if (!widget.emailVerificado) {
      return AvisoVerificarEmail(
        accion: 'dejar tu reseña',
        auth: widget.auth,
        alVerificar: () => widget.alCambiarVerificacion?.call(true),
      );
    }
    return OutlinedButton.icon(
      onPressed: _abrirHoja,
      icon: const Icon(LucideIcons.star, size: 18),
      label: const Text('Dejar una reseña'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(46),
        foregroundColor: AppColors.tinta,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resenas = _resenas;
    final dejarResena = resenas == null ? null : _dejarResena(resenas);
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
        if (dejarResena != null) ...[const SizedBox(height: 14), dejarResena],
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
              if (r.compraVerificada) const _CompraVerificada(),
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

/// Como InsigniaSocio pero en verde, para que no se confundan.
class _CompraVerificada extends StatelessWidget {
  const _CompraVerificada();

  static const _verde = Color(0xFF166534); // green-800

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Le compró a este productor por AgroConnect',
      triggerMode: TooltipTriggerMode.tap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFDCFCE7), // green-100
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF86EFAC)), // green-300
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.circleCheck, size: 13, color: _verde),
            SizedBox(width: 3),
            Text(
              'Compra verificada',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _verde,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
