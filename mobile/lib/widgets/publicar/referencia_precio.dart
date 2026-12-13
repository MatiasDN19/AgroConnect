import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/precios_sugeridos.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';

/// Referencias de precio al publicar (KAN-137), como el recuadro de la web
/// (KAN-340). Es una ayuda: no completa el precio ni impide publicar.
///  1. El precio de referencia del Consorcio del producto que se nombra en
///     el título; si no coincide ninguno, los del mes de esa categoría.
///  2. Más chico, entre cuánto y cuánto se publica en AgroConnect.
///  3. Un aviso si el precio se aleja más de un 30 % de la referencia.
class ReferenciaDePrecio extends StatelessWidget {
  const ReferenciaDePrecio({
    super.key,
    required this.precios,
    required this.unidad,
    required this.precio,
    this.categoria,
  });

  final PreciosSugeridos precios;
  final String unidad;

  /// Lo escrito en el campo, o null si está vacío.
  final double? precio;
  final String? categoria;

  static const _desvioParaAvisar = 0.3;
  static const _maximoLista = 4;

  static const _chico = TextStyle(
    fontSize: 13,
    color: AppColors.texto2,
    height: 1.4,
  );

  @override
  Widget build(BuildContext context) {
    if (!precios.hayAlgo) return const SizedBox.shrink();

    final referencias = precios.referencias;
    final delProducto = precios.delProducto;
    final mercado = precios.mercado;
    final mes = formatearMes(DateTime.now());
    final desvio =
        delProducto != null && delProducto.precio > 0 && (precio ?? 0) > 0
        ? (precio! - delProducto.precio) / delProducto.precio
        : 0.0;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC), // slate-50
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)), // slate-200
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (delProducto != null)
              _DelProducto(referencia: delProducto, mes: mes)
            else if (referencias.isNotEmpty) ...[
              Text(
                'Precios de referencia del Consorcio · $mes'
                '${categoria == null ? '' : ' · $categoria'}',
                style: _chico,
              ),
              const SizedBox(height: 4),
              for (final r in referencias.take(_maximoLista))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text.rich(
                    TextSpan(
                      text: '${r.producto}: ',
                      children: [
                        TextSpan(
                          text: formatearPrecio(r.precio),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: ' por ${r.unidad}'),
                      ],
                    ),
                    style: const TextStyle(color: AppColors.tinta),
                  ),
                ),
              if (referencias.length > _maximoLista)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Y ${referencias.length - _maximoLista} más. Nombrá el '
                    'producto en el título para ver el suyo.',
                    style: _chico,
                  ),
                ),
            ],
            if (desvio.abs() > _desvioParaAvisar) ...[
              const SizedBox(height: 10),
              _AvisoDesvio(desvio: desvio),
            ],
            if (mercado != null) ...[
              if (referencias.isNotEmpty) const SizedBox(height: 10),
              Text(
                'En AgroConnect se publica entre '
                '${formatearPrecio(mercado.minimo)} y '
                '${formatearPrecio(mercado.maximo)} por ${unidad.trim()} '
                '(precio típico ${formatearPrecio(mercado.mediana)}, según '
                '${mercado.cantidad} publicaciones).',
                style: _chico,
              ),
            ],
            if (referencias.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'El precio de referencia lo define cada mes la mesa '
                'administrativa del Consorcio.',
                style: TextStyle(fontSize: 12, color: AppColors.texto2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DelProducto extends StatelessWidget {
  const _DelProducto({required this.referencia, required this.mes});

  final ReferenciaPrecio referencia;
  final String mes;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          LucideIcons.badgeCheck,
          size: 22,
          color: AppColors.azulProfundo,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Precio de referencia del Consorcio · $mes',
                style: ReferenciaDePrecio._chico,
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  text: formatearPrecio(referencia.precio),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.tinta,
                  ),
                  children: [
                    TextSpan(
                      text:
                          ' por ${referencia.unidad} · ${referencia.producto}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.texto2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AvisoDesvio extends StatelessWidget {
  const _AvisoDesvio({required this.desvio});

  final double desvio;

  @override
  Widget build(BuildContext context) {
    final porcentaje = formatearCantidad((desvio.abs() * 100).roundToDouble());
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB), // amber-50
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            LucideIcons.triangleAlert,
            size: 18,
            color: Color(0xFFD97706), // amber-600
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Tu precio está un $porcentaje % '
              '${desvio > 0 ? 'por encima' : 'por debajo'} de la referencia '
              'del Consorcio. Podés publicarlo igual.',
              style: const TextStyle(color: Color(0xFF78350F), height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
