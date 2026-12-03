import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth/campo_auth.dart';
import '../../widgets/auth/partes_auth.dart';

/// Lo que se borra, igual que la página pública /eliminar-cuenta de la web
/// (KAN-367): tiene que coincidir con lo que hace el backend (KAN-365).
const _seBorra = [
  'Tus datos de cuenta: nombre, email, teléfono, localidad, ubicación y '
      'número de socio.',
  'Tus publicaciones, con sus fotos.',
  'Las reseñas que escribiste.',
  'Las solicitudes de compra que hiciste o recibiste.',
  'Tus favoritos, alertas y denuncias.',
  'Se cierran las sesiones abiertas en la web y en la app.',
];

/// Eliminar la cuenta (KAN-366): explica qué se borra y pide la contraseña
/// para confirmar. Si sale bien, cierra con `true` y la pantalla anterior
/// se encarga de salir de la app.
class EliminarCuentaScreen extends StatefulWidget {
  const EliminarCuentaScreen({super.key, this.auth});

  final AuthService? auth;

  @override
  State<EliminarCuentaScreen> createState() => _EliminarCuentaScreenState();
}

class _EliminarCuentaScreenState extends State<EliminarCuentaScreen> {
  late final AuthService _auth = widget.auth ?? AuthService();
  final _contrasena = TextEditingController();
  bool _eliminando = false;
  String? _errorContrasena;
  String? _errorGeneral;

  @override
  void dispose() {
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _eliminar() async {
    if (_eliminando) return;
    if (_contrasena.text.isEmpty) {
      setState(
        () => _errorContrasena =
            'Ingresá tu contraseña para confirmar la eliminación.',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _eliminando = true;
      _errorContrasena = null;
      _errorGeneral = null;
    });
    final navegador = Navigator.of(context);
    try {
      await _auth.eliminarCuenta(contrasena: _contrasena.text);
      navegador.pop(true);
    } on ErrorValidacion catch (e) {
      if (!mounted) return;
      setState(() {
        _errorContrasena = e.de('password');
        _errorGeneral = _errorContrasena == null ? e.mensaje : null;
      });
    } on ApiException catch (e) {
      // Por ejemplo, el único admin activo (403) o sin conexión.
      if (mounted) setState(() => _errorGeneral = e.mensaje);
    } finally {
      if (mounted) setState(() => _eliminando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Eliminar mi cuenta')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB), // amber-50
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFDE68A)), // amber-200
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  LucideIcons.triangleAlert,
                  size: 20,
                  color: Color(0xFFB45309), // amber-700
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No se puede deshacer. Si después querés volver a usar '
                    'AgroConnect, vas a tener que crear una cuenta nueva y '
                    'cargar todo otra vez.',
                    style: TextStyle(color: Color(0xFF78350F), height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Qué se borra', style: textos.titleMedium),
          const SizedBox(height: 8),
          for (final item in _seBorra)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      LucideIcons.trash2,
                      size: 16,
                      color: AppColors.texto2,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(item, style: const TextStyle(height: 1.4)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'Las copias de seguridad del sistema se borran solas a los 14 '
            'días, así que tus datos pueden quedar en ellas hasta entonces.',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.texto2,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 24),
          CampoAuth(
            etiqueta: 'Tu contraseña',
            controller: _contrasena,
            esContrasena: true,
            error: _errorContrasena,
            accion: TextInputAction.done,
            autocompletar: const [AutofillHints.password],
            alCambiar: (_) {
              if (_errorContrasena != null) {
                setState(() => _errorContrasena = null);
              }
            },
            alEnviar: (_) => _eliminar(),
          ),
          if (_errorGeneral != null) ...[
            const SizedBox(height: 8),
            AvisoError(_errorGeneral!),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _eliminando ? null : _eliminar,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              disabledBackgroundColor: AppColors.error.withValues(alpha: 0.6),
              disabledForegroundColor: Colors.white,
            ),
            child: _eliminando
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                      semanticsLabel: 'Eliminando',
                    ),
                  )
                : const Text('Eliminar mi cuenta definitivamente'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _eliminando ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }
}
