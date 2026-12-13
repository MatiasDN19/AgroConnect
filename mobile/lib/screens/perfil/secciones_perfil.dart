import 'package:material_ui/material_ui.dart';

import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/perfil_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/validaciones.dart';
import '../../utils/whatsapp.dart';
import '../../widgets/auth/campo_auth.dart';
import '../../widgets/publicacion_card.dart' show InsigniaSocio;

// Las secciones de "Mi perfil" que se pueden cambiar. Cada una guarda lo suyo
// y avisa con [alGuardar] cómo quedó el usuario en el servidor.

void _avisar(BuildContext context, String mensaje) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));

/// El teléfono de contacto (KAN-88). Avisa en vivo si con ese número le van a
/// poder escribir por WhatsApp, como en la web.
class SeccionTelefono extends StatefulWidget {
  const SeccionTelefono({
    super.key,
    required this.usuario,
    required this.servicio,
    required this.alGuardar,
  });

  final Usuario usuario;
  final PerfilService servicio;
  final ValueChanged<Usuario> alGuardar;

  @override
  State<SeccionTelefono> createState() => _SeccionTelefonoState();
}

class _SeccionTelefonoState extends State<SeccionTelefono> {
  late final _telefono = TextEditingController(text: widget.usuario.telefono);
  bool _guardando = false;
  String? _error;

  bool get _cambio =>
      _telefono.text.trim() != (widget.usuario.telefono ?? '').trim();

  @override
  void dispose() {
    _telefono.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando || !_cambio) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final usuario = await widget.servicio.cambiarTelefono(
        widget.usuario,
        _telefono.text,
      );
      if (!mounted) return;
      widget.alGuardar(usuario);
      _avisar(context, 'Guardamos tu teléfono.');
    } on ErrorValidacion catch (e) {
      if (mounted) setState(() => _error = e.de('telefono') ?? e.mensaje);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texto = _telefono.text.trim();
    final (ayuda, color) = texto.isEmpty
        ? (
            'Celular con código de área, sin 0 ni 15. Ej: 3718 123456.',
            AppColors.texto2,
          )
        : numeroWhatsapp(texto) != null
        ? ('✓ Te van a poder escribir por WhatsApp.', const Color(0xFF15803D))
        : (
            'No lo reconocemos como celular argentino: revisá que tenga el '
                'código de área. Sin eso, no vas a tener botón de WhatsApp.',
            const Color(0xFFB45309),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampoAuth(
          etiqueta: 'Teléfono',
          controller: _telefono,
          pista: 'Ej: +54 9 3718 123456',
          teclado: TextInputType.phone,
          accion: TextInputAction.done,
          autocompletar: const [AutofillHints.telephoneNumber],
          estado: _error == null ? null : EstadoCampo.error,
          error: _error,
          alCambiar: (_) => setState(() => _error = null),
          alEnviar: (_) => _guardar(),
        ),
        const SizedBox(height: 6),
        Text(ayuda, style: TextStyle(fontSize: 13, color: color)),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _guardando || !_cambio ? null : _guardar,
          child: const Text('Guardar teléfono'),
        ),
      ],
    );
  }
}

/// Socio del Consorcio (KAN-136): el productor carga su número y un
/// administrador lo valida. Guardar reinicia la validación, así que ya
/// validado queda bloqueado hasta tocar "Cambiar número", como en la web.
class SeccionSocio extends StatefulWidget {
  const SeccionSocio({
    super.key,
    required this.usuario,
    required this.servicio,
    required this.alGuardar,
  });

  final Usuario usuario;
  final PerfilService servicio;
  final ValueChanged<Usuario> alGuardar;

  @override
  State<SeccionSocio> createState() => _SeccionSocioState();
}

class _SeccionSocioState extends State<SeccionSocio> {
  late final _numero = TextEditingController(text: widget.usuario.numeroSocio);
  bool _editando = false;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _numero.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    if (_numero.text.trim().isEmpty) {
      setState(() => _error = 'El número de socio es obligatorio.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final usuario = await widget.servicio.solicitarSocio(_numero.text);
      if (!mounted) return;
      setState(() => _editando = false);
      widget.alGuardar(usuario);
      _avisar(context, 'Enviamos tu número de socio para que lo validen.');
    } on ErrorValidacion catch (e) {
      if (mounted) setState(() => _error = e.de('numero_socio') ?? e.mensaje);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _cancelar() => setState(() {
    _editando = false;
    _error = null;
    _numero.text = widget.usuario.numeroSocio ?? '';
  });

  @override
  Widget build(BuildContext context) {
    final validado = widget.usuario.socioValidado;
    final pendiente = !validado && widget.usuario.numeroSocio != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Socio del Consorcio',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'Cuando un administrador valide tu número, tus publicaciones van a '
          'aparecer primero en las búsquedas.',
          style: TextStyle(color: AppColors.texto2, height: 1.4),
        ),
        const SizedBox(height: 12),
        if (validado && !_editando) ...[
          Row(
            children: [
              Expanded(child: Text('N.º ${widget.usuario.numeroSocio}')),
              const InsigniaSocio(),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _editando = true),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              child: const Text('Cambiar número'),
            ),
          ),
        ] else ...[
          CampoAuth(
            etiqueta: 'Número de socio',
            controller: _numero,
            accion: TextInputAction.done,
            estado: _error == null ? null : EstadoCampo.error,
            error: _error,
            alCambiar: (_) => setState(() => _error = null),
            alEnviar: (_) => _guardar(),
          ),
          if (pendiente || _editando) ...[
            const SizedBox(height: 8),
            Text(
              _editando
                  ? 'Si cambiás tu número, dejás de figurar como socio hasta '
                        'que un administrador lo vuelva a revisar.'
                  : 'Pendiente: está esperando la validación de un '
                        'administrador.',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFFB45309), // amber-700
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _guardando ? null : _guardar,
            child: Text(
              pendiente || _editando
                  ? 'Guardar número'
                  : 'Solicitar validación',
            ),
          ),
          if (_editando)
            TextButton(onPressed: _cancelar, child: const Text('Cancelar')),
        ],
      ],
    );
  }
}

/// El interruptor de los avisos por mail (KAN-143): se guarda al tocarlo.
class SeccionAvisosPorMail extends StatefulWidget {
  const SeccionAvisosPorMail({
    super.key,
    required this.usuario,
    required this.servicio,
    required this.alGuardar,
  });

  final Usuario usuario;
  final PerfilService servicio;
  final ValueChanged<Usuario> alGuardar;

  @override
  State<SeccionAvisosPorMail> createState() => _SeccionAvisosPorMailState();
}

class _SeccionAvisosPorMailState extends State<SeccionAvisosPorMail> {
  late bool _activado = widget.usuario.avisosPorMail;
  bool _guardando = false;

  /// Se mueve enseguida; si falla, vuelve a como estaba.
  Future<void> _cambiar(bool nuevo) async {
    setState(() {
      _activado = nuevo;
      _guardando = true;
    });
    try {
      final usuario = await widget.servicio.avisarPorMail(
        widget.usuario,
        nuevo,
      );
      if (!mounted) return;
      widget.alGuardar(usuario);
      _avisar(
        context,
        nuevo
            ? 'Vas a recibir los avisos por mail.'
            : 'Ya no vas a recibir avisos por mail.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _activado = !nuevo);
      _avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // SwitchListTile pinta el toque sobre un Material.
    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _activado,
        onChanged: _guardando ? null : _cambiar,
        title: const Text(
          'Recibir avisos por mail',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'De solicitudes de compra, reseñas y denuncias. La campanita te '
          'avisa igual.',
          style: TextStyle(color: AppColors.texto2),
        ),
      ),
    );
  }
}
