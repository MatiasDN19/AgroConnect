import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/env.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/validaciones.dart';
import '../../widgets/auth/campo_auth.dart';
import '../../widgets/auth/layout_auth.dart';
import '../../widgets/auth/partes_auth.dart';
import '../sesion_provisoria_screen.dart';
import 'register_screen.dart';

/// Qué pantalla abrir después de ingresar o registrarse. Hasta que exista el
/// inicio del marketplace (KAN-233) es una pantalla provisoria.
typedef PantallaDeLaApp = Widget Function(Usuario usuario);

Widget pantallaProvisoria(Usuario usuario) =>
    SesionProvisoriaScreen(usuario: usuario);

/// Va a la app y saca del historial las pantallas de cuenta: con "atrás" no
/// se vuelve al login.
void irALaApp(BuildContext context, Usuario usuario, PantallaDeLaApp destino) {
  Navigator.of(context)
      .pushAndRemoveUntil(rutaAuth(destino(usuario)), (_) => false);
}

/// Primer mensaje de cada campo de un 422, con las claves de la API.
Map<String, String> erroresPorCampo(ErrorValidacion e) => {
  for (final MapEntry(:key, :value) in e.errores.entries)
    if (value.isNotEmpty) key: value.first,
};

/// Ingresar (KAN-232). Mismos textos y validación que el login de la web.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.auth,
    this.alIngresar = pantallaProvisoria,
  });

  final AuthService? auth;
  final PantallaDeLaApp alIngresar;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final AuthService _auth = widget.auth ?? AuthService();
  final _email = TextEditingController();
  final _contrasena = TextEditingController();
  final _validacion = ValidacionFormulario();
  bool _enviando = false;
  String? _errorGeneral;

  // Las claves son las de la API, así los errores del servidor caen solos
  // en su campo.
  Map<String, ReglaCampo> get _reglas => {
    'email': ReglaCampo(
      valor: _email.text,
      valido: emailValido(_email.text),
      mensaje: Mensajes.email,
    ),
    'password': ReglaCampo(
      valor: _contrasena.text,
      valido: _contrasena.text.isNotEmpty,
      mensaje: Mensajes.requerido,
    ),
  };

  @override
  void dispose() {
    _email.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _ingresar() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorGeneral = null);
    if (!_validacion.todoValido(_reglas)) {
      setState(() {});
      return;
    }

    setState(() => _enviando = true);
    try {
      final usuario = await _auth.ingresar(
        email: _email.text,
        contrasena: _contrasena.text,
      );
      if (mounted) irALaApp(context, usuario, widget.alIngresar);
    } on ErrorValidacion catch (e) {
      // Credenciales incorrectas o cuenta inhabilitada: debajo del email.
      setState(() => _validacion.erroresDelServidor(erroresPorCampo(e)));
    } on ApiException catch (e) {
      setState(() => _errorGeneral = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  /// Hasta que la API tenga "olvidé mi contraseña" (KAN-311), se abre la
  /// página de la web en el navegador: el mail y el link son los mismos.
  Future<void> _olvideContrasena() async {
    var abrio = false;
    try {
      abrio = await launchUrl(
        Uri.parse('${Env.webUrl}/forgot-password'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      abrio = false;
    }
    if (!abrio && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pudimos abrir el navegador.')),
      );
    }
  }

  void _irAlRegistro() {
    Navigator.of(context).pushReplacement(
      rutaAuth(
        RegisterScreen(auth: widget.auth, alIngresar: widget.alIngresar),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reglas = _reglas;

    return LayoutAuth(
      titulo: 'Ingresá a tu cuenta',
      bajada: 'Usá el correo y la contraseña con los que te registraste.',
      // AutofillGroup: el celu o el gestor de contraseñas puede completar
      // email y contraseña juntos.
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorGeneral != null) ...[
              AvisoError(_errorGeneral!),
              const SizedBox(height: 16),
            ],
            CampoAuth(
              etiqueta: 'Correo electrónico',
              controller: _email,
              pista: 'tucorreo@ejemplo.com',
              teclado: TextInputType.emailAddress,
              autocompletar: const [AutofillHints.email],
              estado: _validacion.estado('email', reglas['email']!),
              error: _validacion.error('email', reglas['email']!),
              alCambiar: (_) => setState(() => _validacion.editar('email')),
              alSalir: () => setState(() => _validacion.tocar('email')),
            ),
            const SizedBox(height: 16),
            CampoAuth(
              etiqueta: 'Contraseña',
              controller: _contrasena,
              esContrasena: true,
              accion: TextInputAction.done,
              autocompletar: const [AutofillHints.password],
              estado: _validacion.estado('password', reglas['password']!),
              error: _validacion.error('password', reglas['password']!),
              alCambiar: (_) => setState(() => _validacion.editar('password')),
              alSalir: () => setState(() => _validacion.tocar('password')),
              alEnviar: (_) => _ingresar(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _olvideContrasena,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.azulProfundo,
                ),
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
            ),
            const SizedBox(height: 8),
            BotonAuth(
              texto: 'Ingresar',
              cargando: _enviando,
              alTocar: _ingresar,
            ),
            const SizedBox(height: 16),
            CambiarPantalla(
              pregunta: '¿No tenés cuenta?',
              accion: 'Registrate',
              alTocar: _irAlRegistro,
            ),
          ],
        ),
      ),
    );
  }
}
