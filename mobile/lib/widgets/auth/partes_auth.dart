import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Botón principal de los formularios de cuenta. Mientras se envía muestra
/// una ruedita y no se puede volver a tocar (evita registros dobles).
class BotonAuth extends StatelessWidget {
  const BotonAuth({
    super.key,
    required this.texto,
    required this.alTocar,
    this.cargando = false,
  });

  final String texto;
  final VoidCallback alTocar;
  final bool cargando;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: cargando ? null : alTocar,
      style: FilledButton.styleFrom(
        disabledBackgroundColor: AppColors.azulProfundo.withValues(alpha: 0.7),
        disabledForegroundColor: Colors.white,
      ),
      child: cargando
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
                semanticsLabel: 'Enviando',
              ),
            )
          : Text(texto),
    );
  }
}

/// Error que no es de un campo en particular (sin conexión, servidor caído,
/// demasiados intentos). Se anuncia al lector de pantalla apenas aparece.
class AvisoError extends StatelessWidget {
  const AvisoError(this.mensaje, {super.key});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2), // red-50
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECACA)), // red-200
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              LucideIcons.circleAlert,
              color: AppColors.error,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                mensaje,
                style: const TextStyle(
                  color: Color(0xFF991B1B), // red-800
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "¿No tenés cuenta? Registrate" / "¿Ya tenés cuenta? Ingresá".
class CambiarPantalla extends StatelessWidget {
  const CambiarPantalla({
    super.key,
    required this.pregunta,
    required this.accion,
    required this.alTocar,
  });

  final String pregunta;
  final String accion;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    // Wrap y no Row: si no entra en una línea (letra grande, pantalla
    // angosta), el botón baja a la siguiente en vez de desbordarse.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(pregunta, style: const TextStyle(color: AppColors.texto2)),
        TextButton(
          onPressed: alTocar,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.azulProfundo,
            textStyle: const TextStyle(
              fontFamily: AppFonts.texto,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Text(accion),
        ),
      ],
    );
  }
}

/// Pasa a otra pantalla de cuenta con un fundido corto (sin el deslizamiento
/// lateral, que se siente como "ir para adelante").
Route<void> rutaAuth(Widget pantalla) => PageRouteBuilder<void>(
  // Para saber si ya se está en el login (ver utils/sesion_perdida.dart).
  settings: RouteSettings(name: nombreDeRuta(pantalla.runtimeType)),
  transitionDuration: const Duration(milliseconds: 220),
  pageBuilder: (_, _, _) => pantalla,
  transitionsBuilder: (_, animacion, _, hijo) => FadeTransition(
    opacity: CurvedAnimation(parent: animacion, curve: Curves.easeOut),
    child: hijo,
  ),
);

String nombreDeRuta(Type pantalla) => '$pantalla';
