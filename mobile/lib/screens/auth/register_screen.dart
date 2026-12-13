import 'package:material_ui/material_ui.dart';

import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../utils/validaciones.dart';
import '../../widgets/auth/campo_auth.dart';
import '../../widgets/auth/checklist_contrasena.dart';
import '../../widgets/auth/layout_auth.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/auth/selector_rol.dart';
import 'login_screen.dart';
import 'verificar_email_screen.dart';

/// Registrarse (KAN-232) eligiendo si se es productor o comprador (KAN-85).
/// Mismos campos, textos y validación que el registro de la web.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    this.auth,
    this.alIngresar = pantallaInicio,
  });

  final AuthService? auth;
  final PantallaDeLaApp alIngresar;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  late final AuthService _auth = widget.auth ?? AuthService();
  final _nombre = TextEditingController();
  final _email = TextEditingController();
  final _contrasena = TextEditingController();
  final _confirmacion = TextEditingController();
  final _validacion = ValidacionFormulario();
  String? _rol;
  bool _enviando = false;
  String? _errorGeneral;

  // Claves de la API (name, email, password...): los errores del servidor
  // caen solos en su campo.
  Map<String, ReglaCampo> get _reglas {
    final confirmacion = _confirmacion.text;
    return {
      'rol': ReglaCampo(
        valor: _rol ?? '',
        valido: _rol != null,
        mensaje: Mensajes.rol,
      ),
      'name': ReglaCampo(
        valor: _nombre.text,
        valido: nombreValido(_nombre.text),
        mensaje: Mensajes.nombre,
      ),
      'email': ReglaCampo(
        valor: _email.text,
        valido: emailValido(_email.text),
        mensaje: Mensajes.email,
      ),
      'password': ReglaCampo(
        valor: _contrasena.text,
        valido: contrasenaValida(_contrasena.text),
        mensaje: Mensajes.contrasena,
      ),
      'password_confirmation': ReglaCampo(
        valor: confirmacion,
        valido: confirmacion.isNotEmpty && confirmacion == _contrasena.text,
        mensaje: confirmacion.isEmpty
            ? Mensajes.repetir
            : Mensajes.confirmacion,
      ),
    };
  }

  @override
  void dispose() {
    _nombre.dispose();
    _email.dispose();
    _contrasena.dispose();
    _confirmacion.dispose();
    super.dispose();
  }

  Future<void> _registrarse() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorGeneral = null);
    if (!_validacion.todoValido(_reglas)) {
      setState(() {});
      return;
    }

    setState(() => _enviando = true);
    try {
      final usuario = await _auth.registrarse(
        nombre: _nombre.text,
        email: _email.text,
        contrasena: _contrasena.text,
        confirmacion: _confirmacion.text,
        rol: _rol!,
      );
      if (!mounted) return;
      if (usuario.emailVerificado) {
        irALaApp(context, usuario, widget.alIngresar);
        return;
      }
      Navigator.of(context).pushAndRemoveUntil(
        rutaAuth(
          VerificarEmailScreen(
            usuario: usuario,
            auth: widget.auth,
            alSeguir: (context, usuario) =>
                irALaApp(context, usuario, widget.alIngresar),
          ),
        ),
        (_) => false,
      );
    } on ErrorValidacion catch (e) {
      // Ej. el email ya está registrado o la contraseña apareció en una
      // filtración: debajo del campo que corresponde.
      setState(() => _validacion.erroresDelServidor(erroresPorCampo(e)));
    } on ApiException catch (e) {
      setState(() => _errorGeneral = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _irAlLogin() {
    Navigator.of(context).pushReplacement(
      rutaAuth(LoginScreen(auth: widget.auth, alIngresar: widget.alIngresar)),
    );
  }

  /// Las propiedades comunes de cada campo de texto.
  CampoAuth _campo(
    String clave, {
    required String etiqueta,
    required TextEditingController controller,
    String? pista,
    TextInputType? teclado,
    bool esContrasena = false,
    TextInputAction accion = TextInputAction.next,
    Iterable<String>? autocompletar,
    ValueChanged<String>? alEnviar,
  }) {
    final regla = _reglas[clave]!;
    return CampoAuth(
      etiqueta: etiqueta,
      controller: controller,
      pista: pista,
      teclado: teclado,
      esContrasena: esContrasena,
      accion: accion,
      autocompletar: autocompletar,
      estado: _validacion.estado(clave, regla),
      error: _validacion.error(clave, regla),
      alCambiar: (_) => setState(() => _validacion.editar(clave)),
      alSalir: () => setState(() => _validacion.tocar(clave)),
      alEnviar: alEnviar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final reglas = _reglas;

    return LayoutAuth(
      titulo: 'Creá tu cuenta',
      bajada: 'Es gratis y te lleva un minuto.',
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorGeneral != null) ...[
              AvisoError(_errorGeneral!),
              const SizedBox(height: 16),
            ],
            SelectorRol(
              valor: _rol,
              error: _validacion.error('rol', reglas['rol']!),
              alElegir: (rol) => setState(() {
                _rol = rol;
                _validacion.editar('rol');
              }),
            ),
            const SizedBox(height: 20),
            _campo(
              'name',
              etiqueta: 'Nombre y apellido',
              controller: _nombre,
              pista: 'Ej: Juana Pérez',
              teclado: TextInputType.name,
              autocompletar: const [AutofillHints.name],
            ),
            const SizedBox(height: 16),
            _campo(
              'email',
              etiqueta: 'Correo electrónico',
              controller: _email,
              pista: 'tucorreo@ejemplo.com',
              teclado: TextInputType.emailAddress,
              autocompletar: const [AutofillHints.email],
            ),
            const SizedBox(height: 16),
            _campo(
              'password',
              etiqueta: 'Contraseña',
              controller: _contrasena,
              esContrasena: true,
              autocompletar: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: 10),
            ChecklistContrasena(contrasena: _contrasena.text),
            const SizedBox(height: 16),
            _campo(
              'password_confirmation',
              etiqueta: 'Repetí la contraseña',
              controller: _confirmacion,
              esContrasena: true,
              accion: TextInputAction.done,
              autocompletar: const [AutofillHints.newPassword],
              alEnviar: (_) => _registrarse(),
            ),
            const SizedBox(height: 24),
            BotonAuth(
              texto: 'Crear mi cuenta',
              cargando: _enviando,
              alTocar: _registrarse,
            ),
            const SizedBox(height: 16),
            CambiarPantalla(
              pregunta: '¿Ya tenés cuenta?',
              accion: 'Ingresá',
              alTocar: _irAlLogin,
            ),
          ],
        ),
      ),
    );
  }
}
