import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../utils/validaciones.dart';

/// Campo de los formularios de cuenta (equivale a CampoAuth.tsx de la web):
/// etiqueta arriba, borde verde o rojo según la validación con su ícono ✓/✕,
/// el mensaje de error debajo y, en las contraseñas, el botón para verla.
class CampoAuth extends StatefulWidget {
  const CampoAuth({
    super.key,
    required this.etiqueta,
    required this.controller,
    this.estado,
    this.error,
    this.pista,
    this.teclado,
    this.esContrasena = false,
    this.accion = TextInputAction.next,
    this.autocompletar,
    this.alCambiar,
    this.alSalir,
    this.alEnviar,
  });

  final String etiqueta;
  final TextEditingController controller;
  final EstadoCampo? estado;
  final String? error;
  final String? pista;
  final TextInputType? teclado;
  final bool esContrasena;

  /// La tecla de "acción" del teclado: siguiente campo, o enviar en el último.
  final TextInputAction accion;

  /// Para que el celular o el gestor de contraseñas ofrezcan autocompletar.
  final Iterable<String>? autocompletar;

  final ValueChanged<String>? alCambiar;

  /// Al salir del campo (el "onBlur" de la web): desde ahí puede ir en rojo.
  final VoidCallback? alSalir;
  final ValueChanged<String>? alEnviar;

  @override
  State<CampoAuth> createState() => _CampoAuthState();
}

class _CampoAuthState extends State<CampoAuth> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final color = switch (widget.estado) {
      EstadoCampo.ok => AppColors.exito,
      EstadoCampo.error => AppColors.error,
      null => null,
    };
    OutlineInputBorder borde(Color c, double ancho) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: ancho),
    );

    final iconoEstado = switch (widget.estado) {
      EstadoCampo.ok => const Icon(
        Icons.check_circle_rounded,
        color: AppColors.exito,
        size: 20,
        semanticLabel: 'Correcto',
      ),
      EstadoCampo.error => const Icon(
        Icons.error_rounded,
        color: AppColors.error,
        size: 20,
        semanticLabel: 'Con error',
      ),
      null => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // La etiqueta visible no la lee el lector de pantalla: se la pasamos
        // al campo con Semantics, así al enfocarlo dice "Correo electrónico".
        ExcludeSemantics(
          child: Text(
            widget.etiqueta,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.tinta,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Focus(
          onFocusChange: (enfocado) {
            if (!enfocado) widget.alSalir?.call();
          },
          child: Semantics(
            label: widget.etiqueta,
            child: TextField(
              controller: widget.controller,
              obscureText: widget.esContrasena && !_visible,
              keyboardType: widget.teclado,
              textInputAction: widget.accion,
              autofillHints: widget.autocompletar,
              autocorrect: !widget.esContrasena,
              enableSuggestions: !widget.esContrasena,
              onChanged: widget.alCambiar,
              onSubmitted: widget.alEnviar,
              decoration: InputDecoration(
                hintText: widget.pista,
                hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                errorText: widget.error,
                errorMaxLines: 3,
                enabledBorder: color == null ? null : borde(color, 1.5),
                focusedBorder: color == null ? null : borde(color, 2),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ?iconoEstado,
                    if (widget.esContrasena)
                      IconButton(
                        tooltip: _visible
                            ? 'Ocultar contraseña'
                            : 'Mostrar contraseña',
                        icon: Icon(
                          _visible
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: AppColors.texto2,
                        ),
                        onPressed: () => setState(() => _visible = !_visible),
                      )
                    else
                      const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
