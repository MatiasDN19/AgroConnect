import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Ícono y colores de una categoría según su nombre (como estiloCategoria de
/// la web, KAN-211). Las categorías las crea el admin, así que se busca por
/// palabras clave y, si no coincide ninguna, va un ícono genérico.
///
/// Los íconos son los mismos de la web (Lucide).
class EstiloCategoria {
  const EstiloCategoria({
    required this.icono,
    required this.fondoClaro,
    required this.fondoOscuro,
    required this.color,
  });

  final IconData icono;
  final Color fondoClaro;
  final Color fondoOscuro;
  final Color color;

  LinearGradient get degrade => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [fondoClaro, fondoOscuro],
  );
}

const _estilos = <(List<String>, EstiloCategoria)>[
  (
    ['verdura', 'hortaliza'],
    EstiloCategoria(
      icono: LucideIcons.carrot,
      fondoClaro: Color(0xFFFFF7ED), // orange-50
      fondoOscuro: Color(0xFFFEF3C7), // amber-100
      color: Color(0xFFEA580C), // orange-600
    ),
  ),
  (
    ['fruta'],
    EstiloCategoria(
      icono: LucideIcons.apple,
      fondoClaro: Color(0xFFFFF1F2), // rose-50
      fondoOscuro: Color(0xFFFEE2E2), // red-100
      color: Color(0xFFE11D48), // rose-600
    ),
  ),
  (
    ['lácteo', 'lacteo', 'leche', 'queso'],
    EstiloCategoria(
      icono: LucideIcons.milk,
      fondoClaro: Color(0xFFF0F9FF), // sky-50
      fondoOscuro: Color(0xFFDBEAFE), // blue-100
      color: Color(0xFF0284C7), // sky-600
    ),
  ),
  (
    ['huevo'],
    EstiloCategoria(
      icono: LucideIcons.egg,
      fondoClaro: Color(0xFFFFFBEB), // amber-50
      fondoOscuro: Color(0xFFFEF9C3), // yellow-100
      color: Color(0xFFD97706), // amber-600
    ),
  ),
  (
    ['carne', 'pollo', 'cerdo'],
    EstiloCategoria(
      icono: LucideIcons.beef,
      fondoClaro: Color(0xFFFEF2F2), // red-50
      fondoOscuro: Color(0xFFFFE4E6), // rose-100
      color: Color(0xFFDC2626), // red-600
    ),
  ),
  (
    ['pescado', 'pesca'],
    EstiloCategoria(
      icono: LucideIcons.fish,
      fondoClaro: Color(0xFFECFEFF), // cyan-50
      fondoOscuro: Color(0xFFE0F2FE), // sky-100
      color: Color(0xFF0891B2), // cyan-600
    ),
  ),
  (
    ['miel', 'conserva', 'dulce'],
    EstiloCategoria(
      icono: LucideIcons.cookingPot,
      fondoClaro: Color(0xFFFFFBEB), // amber-50
      fondoOscuro: Color(0xFFFFEDD5), // orange-100
      color: Color(0xFFD97706), // amber-600
    ),
  ),
  (
    ['cereal', 'grano', 'harina', 'semilla'],
    EstiloCategoria(
      icono: LucideIcons.wheat,
      fondoClaro: Color(0xFFFEFCE8), // yellow-50
      fondoOscuro: Color(0xFFFEF3C7), // amber-100
      color: Color(0xFFCA8A04), // yellow-600
    ),
  ),
];

const _generico = EstiloCategoria(
  icono: LucideIcons.sprout,
  fondoClaro: Color(0xFFECFDF5), // emerald-50
  fondoOscuro: Color(0xFFDCFCE7), // green-100
  color: Color(0xFF059669), // emerald-600
);

EstiloCategoria estiloCategoria(String? nombre) {
  final texto = (nombre ?? '').toLowerCase();
  for (final (palabras, estilo) in _estilos) {
    if (palabras.any(texto.contains)) return estilo;
  }
  return _generico;
}
