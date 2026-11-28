import 'package:material_ui/material_ui.dart';

import '../utils/formato.dart';

/// Puntuación de 0 a 5 en estrellas, con media estrella para los promedios
/// (3,5 = tres llenas y una a la mitad). Para los lectores de pantalla se lee
/// "4,0 de 5 estrellas" en vez de cinco íconos sueltos.
class Estrellas extends StatelessWidget {
  const Estrellas({super.key, required this.valor, this.tamano = 18});

  final double valor;
  final double tamano;

  static const _llena = Color(0xFFF59E0B); // amber-500
  static const _vacia = Color(0xFFCBD5E1); // slate-300

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Nodo propio: si no, se fusiona con los textos de al lado (el nombre,
      // la fecha) y se lee todo pegado.
      container: true,
      label: '${formatearPuntuacion(valor)} de 5 estrellas',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 5; i++)
            Icon(
              valor >= i + 0.75
                  ? Icons.star_rounded
                  : valor >= i + 0.25
                  ? Icons.star_half_rounded
                  : Icons.star_outline_rounded,
              size: tamano,
              color: valor >= i + 0.25 ? _llena : _vacia,
            ),
        ],
      ),
    );
  }
}
