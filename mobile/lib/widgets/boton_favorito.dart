import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// El corazón de favoritos (KAN-191), sobre un círculo blanco para que se vea
/// encima de cualquier foto (como el de volver del detalle). Se rellena con
/// un "pop" corto al guardar, como en la web; sin animación si el celular
/// tiene pedido reducir el movimiento.
///
/// Solo dibuja: qué pasa al tocarlo lo decide cada pantalla. [chico] es para
/// ponerlo encima de una tarjeta (como la variante "icono" de la web).
class BotonFavorito extends StatelessWidget {
  const BotonFavorito({
    super.key,
    required this.activo,
    required this.alTocar,
    this.chico = false,
  });

  final bool activo;
  final VoidCallback alTocar;
  final bool chico;

  static const rosa = Color(0xFFF43F5E); // rose-500

  @override
  Widget build(BuildContext context) {
    final sinAnimar = MediaQuery.disableAnimationsOf(context);
    // El círculo blanco lo dibuja el propio botón: se ve de 40 (34 chico),
    // como el de volver, pero se toca en 48 (lo mínimo para un dedo).
    return IconButton(
      tooltip: activo ? 'Sacar de favoritos' : 'Guardar en favoritos',
      isSelected: activo,
      onPressed: alTocar,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        elevation: 1,
        shadowColor: Colors.black,
        fixedSize: Size.square(chico ? 34 : 40),
        minimumSize: Size.square(chico ? 34 : 40),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      icon: AnimatedSwitcher(
        duration: sinAnimar ? Duration.zero : const Duration(milliseconds: 260),
        transitionBuilder: (hijo, animacion) => ScaleTransition(
          scale: CurvedAnimation(parent: animacion, curve: Curves.easeOutBack),
          child: hijo,
        ),
        child: Icon(
          activo ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          key: ValueKey(activo),
          size: chico ? 18 : 22,
          color: activo ? rosa : AppColors.tinta,
        ),
      ),
    );
  }
}
