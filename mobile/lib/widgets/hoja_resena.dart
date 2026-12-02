import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/resena.dart';
import '../services/api_exception.dart';
import '../services/publicaciones_service.dart';
import '../theme/app_theme.dart';
import 'auth/partes_auth.dart';

/// Lo mismo que muestra la web al elegir estrellas.
const etiquetasPuntuacion = [
  'Malo',
  'Regular',
  'Bueno',
  'Muy bueno',
  'Excelente',
];

const maxComentarioResena = 2000;

/// Cómo terminó la hoja: con la reseña publicada, o cerrada porque la API
/// pidió verificar el email. Si se cerró sin publicar, la hoja devuelve null.
typedef ResultadoResena = ({Resena? resena, bool sinVerificar});

/// Abre la hoja para dejar una reseña (KAN-122) desde abajo de la pantalla.
Future<ResultadoResena?> mostrarHojaResena(
  BuildContext context, {
  required int publicacionId,
  required PublicacionesService servicio,
}) => showModalBottomSheet<ResultadoResena>(
  context: context,
  isScrollControlled: true, // que suba con el teclado
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (_) => HojaResena(publicacionId: publicacionId, servicio: servicio),
);

/// Las estrellas (de 1 a 5, obligatorias) y el comentario (opcional), como
/// el formulario de la web. Los errores del servidor van debajo de su campo;
/// "ya la reseñaste" o "es tuya" (en `publicacion`) van arriba del botón.
class HojaResena extends StatefulWidget {
  const HojaResena({
    super.key,
    required this.publicacionId,
    required this.servicio,
  });

  final int publicacionId;
  final PublicacionesService servicio;

  @override
  State<HojaResena> createState() => _HojaResenaState();
}

class _HojaResenaState extends State<HojaResena> {
  final _comentario = TextEditingController();
  int _puntuacion = 0; // 0 = todavía no eligió
  bool _enviando = false;
  String? _errorPuntuacion;
  String? _errorComentario;
  String? _errorGeneral;

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  Future<void> _publicar() async {
    if (_enviando) return;
    if (_puntuacion == 0) {
      setState(() => _errorPuntuacion = 'Elegí de 1 a 5 estrellas.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _enviando = true;
      _errorPuntuacion = null;
      _errorComentario = null;
      _errorGeneral = null;
    });
    final navegador = Navigator.of(context);
    try {
      final resena = await widget.servicio.crearResena(
        widget.publicacionId,
        puntuacion: _puntuacion,
        comentario: _comentario.text,
      );
      navegador.pop<ResultadoResena>((resena: resena, sinVerificar: false));
    } on EmailSinVerificar {
      navegador.pop<ResultadoResena>((resena: null, sinVerificar: true));
    } on ErrorValidacion catch (e) {
      if (!mounted) return;
      setState(() {
        _errorPuntuacion = e.de('puntuacion');
        _errorComentario = e.de('comentario');
        _errorGeneral =
            e.de('publicacion') ??
            (_errorPuntuacion == null && _errorComentario == null
                ? e.mensaje
                : null);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorGeneral = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    // Abajo, lo que tape más: el teclado (la hoja sube esa altura) o la
    // barra de navegación del celular (la app se dibuja de borde a borde).
    final abajo = math.max(
      MediaQuery.viewInsetsOf(context).bottom,
      MediaQuery.paddingOf(context).bottom,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + abajo),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Dejá tu reseña', style: textos.titleLarge),
            const SizedBox(height: 4),
            const Text(
              '¿Cómo fue tu experiencia con el producto y el productor?',
              style: TextStyle(color: AppColors.texto2),
            ),
            const SizedBox(height: 16),
            _SelectorEstrellas(
              valor: _puntuacion,
              alElegir: (n) => setState(() {
                _puntuacion = n;
                _errorPuntuacion = null;
              }),
            ),
            const SizedBox(height: 4),
            // Debajo de las estrellas: el error (en rojo, en lugar de la
            // pista, para no repetir lo mismo dos veces) o qué se eligió.
            Text(
              _errorPuntuacion ??
                  (_puntuacion == 0
                      ? 'Elegí de 1 a 5'
                      : etiquetasPuntuacion[_puntuacion - 1]),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: _errorPuntuacion != null
                    ? AppColors.error
                    : AppColors.texto2,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _comentario,
              minLines: 3,
              maxLines: 6,
              maxLength: maxComentarioResena,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Comentario (opcional)',
                alignLabelWithHint: true,
                errorText: _errorComentario,
              ),
            ),
            if (_errorGeneral != null) ...[
              const SizedBox(height: 8),
              AvisoError(_errorGeneral!),
            ],
            const SizedBox(height: 12),
            BotonAuth(
              texto: 'Publicar reseña',
              cargando: _enviando,
              alTocar: _publicar,
            ),
          ],
        ),
      ),
    );
  }
}

/// Cinco estrellas grandes para tocar. Cada una es un botón de 48 (lo mínimo
/// para un dedo) y un lector de pantalla lee "4 estrellas (Muy bueno)".
class _SelectorEstrellas extends StatelessWidget {
  const _SelectorEstrellas({required this.valor, required this.alElegir});

  final int valor;
  final ValueChanged<int> alElegir;

  static const _llena = Color(0xFFF59E0B); // amber-500
  static const _vacia = Color(0xFFCBD5E1); // slate-300

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var n = 1; n <= 5; n++)
          Semantics(
            selected: n == valor,
            child: IconButton(
              tooltip:
                  '$n ${n == 1 ? 'estrella' : 'estrellas'} '
                  '(${etiquetasPuntuacion[n - 1]})',
              iconSize: 40,
              onPressed: () => alElegir(n),
              icon: Icon(
                n <= valor ? Icons.star_rounded : Icons.star_outline_rounded,
                color: n <= valor ? _llena : _vacia,
              ),
            ),
          ),
      ],
    );
  }
}
