import 'package:material_ui/material_ui.dart';

import '../models/usuario.dart';
import '../services/api_exception.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth/partes_auth.dart';
import 'auth/login_screen.dart';

/// Pantalla provisoria después de ingresar, hasta que exista el inicio del
/// marketplace (KAN-233): muestra con qué cuenta se entró y permite cerrar
/// la sesión, para poder probar el circuito completo.
class SesionProvisoriaScreen extends StatefulWidget {
  const SesionProvisoriaScreen({super.key, this.usuario, this.auth});

  /// Si viene del login ya se conoce; si se abrió con una sesión guardada,
  /// se pide a la API.
  final Usuario? usuario;
  final AuthService? auth;

  @override
  State<SesionProvisoriaScreen> createState() => _SesionProvisoriaScreenState();
}

class _SesionProvisoriaScreenState extends State<SesionProvisoriaScreen> {
  late final AuthService _auth = widget.auth ?? AuthService();
  late Usuario? _usuario = widget.usuario;
  String? _error;
  bool _cerrando = false;

  @override
  void initState() {
    super.initState();
    if (_usuario == null) _cargar();
  }

  Future<void> _cargar() async {
    try {
      final usuario = await _auth.usuarioActual();
      if (mounted) setState(() => _usuario = usuario);
    } on SesionVencida {
      if (mounted) _alLogin();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _cerrarSesion() async {
    setState(() => _cerrando = true);
    await _auth.cerrarSesion();
    if (mounted) _alLogin();
  }

  void _alLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      rutaAuth(LoginScreen(auth: widget.auth)),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final usuario = _usuario;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null)
                      AvisoError(_error!)
                    else if (usuario == null)
                      const Center(child: CircularProgressIndicator())
                    else ...[
                      Text(
                        'Hola, ${usuario.nombre.split(' ').first}',
                        style: textos.headlineMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Ingresaste como ${usuario.esProductor ? 'productor' : (usuario.esComprador ? 'comprador' : 'administrador')} con ${usuario.email}.',
                        style: textos.bodyMedium?.copyWith(
                          color: AppColors.texto2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pantalla provisoria: acá va a ir el inicio del marketplace.',
                        style: textos.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      onPressed: _cerrando ? null : _cerrarSesion,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Cerrar sesión'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppColors.tinta,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
