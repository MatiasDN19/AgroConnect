import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../services/api_exception.dart';
import '../services/auth_service.dart';

/// Como el BloqueVerificarEmail de la web (KAN-312), para las acciones que la
/// API pide con el email verificado (reseñar, solicitar una compra,
/// denunciar), con lo que se puede hacer desde el celular: pedir el mail de
/// nuevo y, después de tocar el link, avisar que ya está.
///
/// [accion] completa las frases: "Para [accion] tenés que verificar tu
/// email" y "¡Listo! Ya podés [accion]".
class AvisoVerificarEmail extends StatefulWidget {
  const AvisoVerificarEmail({
    super.key,
    required this.accion,
    required this.alVerificar,
    this.auth,
  });

  final String accion;

  /// Cuando "Ya lo verifiqué" confirma que el email está verificado.
  final VoidCallback alVerificar;
  final AuthService? auth;

  @override
  State<AvisoVerificarEmail> createState() => _AvisoVerificarEmailState();
}

class _AvisoVerificarEmailState extends State<AvisoVerificarEmail> {
  late final AuthService _auth = widget.auth ?? AuthService();
  bool _consultando = false;

  static const _texto = Color(0xFF451A03); // amber-950

  Future<void> _reenviar() => _consultar(() => _auth.reenviarVerificacion());

  Future<void> _yaVerifique() => _consultar(() async {
    final usuario = await _auth.usuarioActual();
    if (!usuario.emailVerificado) {
      return 'Todavía no figura verificado. Tocá el link del mail que te '
          'mandamos y volvé a probar.';
    }
    widget.alVerificar();
    return '¡Listo! Ya podés ${widget.accion}.';
  });

  /// Los dos botones avisan cómo les fue con un mensaje abajo.
  Future<void> _consultar(Future<String> Function() pedido) async {
    if (_consultando) return;
    final avisos = ScaffoldMessenger.of(context);
    setState(() => _consultando = true);
    String mensaje;
    try {
      mensaje = await pedido();
    } on ApiException catch (e) {
      mensaje = e.mensaje;
    }
    if (mounted) setState(() => _consultando = false);
    avisos
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB), // amber-50
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)), // amber-200
      ),
      child: Column(
        // En una hoja, que ocupe lo justo y no se estire hasta abajo.
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.mailWarning,
                size: 20,
                color: Color(0xFFD97706), // amber-600
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Para ${widget.accion} tenés que verificar tu email. '
                  'Buscá el mail que te mandamos y tocá el link.',
                  style: const TextStyle(color: _texto, height: 1.4),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: _consultando ? null : _reenviar,
                style: TextButton.styleFrom(foregroundColor: _texto),
                child: const Text('Reenviar el email'),
              ),
              TextButton(
                onPressed: _consultando ? null : _yaVerifique,
                style: TextButton.styleFrom(foregroundColor: _texto),
                child: const Text('Ya lo verifiqué'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
