import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

/// "Verificá tu email" (KAN-330), como la de la web (KAN-312). Aparece
/// después de registrarse y desde el aviso del inicio. No bloquea: se puede
/// seguir y hacerlo después.
class VerificarEmailScreen extends StatefulWidget {
  const VerificarEmailScreen({
    super.key,
    required this.usuario,
    required this.alSeguir,
    this.auth,
  });

  final Usuario usuario;

  /// Al confirmar que ya está verificado (con el usuario actualizado) o al
  /// tocar "Ahora no" (con el mismo).
  final void Function(BuildContext context, Usuario usuario) alSeguir;
  final AuthService? auth;

  @override
  State<VerificarEmailScreen> createState() => _VerificarEmailScreenState();
}

class _VerificarEmailScreenState extends State<VerificarEmailScreen> {
  late final AuthService _auth = widget.auth ?? AuthService();
  bool _consultando = false;

  /// Segundos hasta poder pedir otro mail: la API deja uno por minuto.
  int _espera = 0;
  Timer? _reloj;

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  void _esperarUnMinuto() {
    _reloj?.cancel();
    setState(() => _espera = 60);
    _reloj = Timer.periodic(const Duration(seconds: 1), (reloj) {
      setState(() => _espera--);
      if (_espera <= 0) reloj.cancel();
    });
  }

  void _avisar(String mensaje) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));

  Future<void> _reenviar() async {
    setState(() => _consultando = true);
    try {
      final mensaje = await _auth.reenviarVerificacion();
      if (!mounted) return;
      _avisar(mensaje);
      _esperarUnMinuto();
    } on DemasiadosIntentos catch (e) {
      if (!mounted) return;
      _avisar(e.mensaje);
      _esperarUnMinuto();
    } on ApiException catch (e) {
      if (mounted) _avisar(e.mensaje);
    } finally {
      if (mounted) setState(() => _consultando = false);
    }
  }

  Future<void> _yaVerifique() async {
    setState(() => _consultando = true);
    try {
      final usuario = await _auth.usuarioActual();
      if (!mounted) return;
      if (usuario.emailVerificado) {
        _avisar('¡Listo! Tu email está verificado.');
        widget.alSeguir(context, usuario);
      } else {
        _avisar(
          'Todavía no figura verificado. Tocá el link del mail que te '
          'mandamos y volvé a probar.',
        );
      }
    } on ApiException catch (e) {
      if (mounted) _avisar(e.mensaje);
    } finally {
      if (mounted) setState(() => _consultando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: CircleAvatar(
                    radius: 36,
                    backgroundColor: Color(0xFFE0F2FE), // sky-100
                    child: Icon(
                      LucideIcons.mailCheck,
                      size: 34,
                      color: AppColors.azulProfundo,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Verificá tu email',
                  textAlign: TextAlign.center,
                  style: textos.headlineMedium,
                ),
                const SizedBox(height: 10),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Te mandamos un mail a '),
                      TextSpan(
                        text: widget.usuario.email,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.tinta,
                        ),
                      ),
                      const TextSpan(
                        text:
                            '. Tocá el link y volvé acá. Si no lo ves, fijate '
                            'en el correo no deseado.',
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.texto2, height: 1.5),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Lo necesitás para publicar, solicitar compras, reseñar y '
                  'denunciar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.texto2, height: 1.5),
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _consultando ? null : _yaVerifique,
                  child: const Text('Ya lo verifiqué'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _consultando || _espera > 0 ? null : _reenviar,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: Text(
                    _espera > 0
                        ? 'Podés pedir otro en $_espera s'
                        : 'Reenviar el mail',
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => widget.alSeguir(context, widget.usuario),
                  child: const Text('Ahora no'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
