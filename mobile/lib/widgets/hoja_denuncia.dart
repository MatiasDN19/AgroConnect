import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/api_exception.dart';
import '../services/publicaciones_service.dart';
import '../theme/app_theme.dart';
import 'auth/partes_auth.dart';

/// Los mismos motivos fijos que la web (DenunciarPublicacion.tsx): así en el
/// panel admin las denuncias de la web y de la app quedan parejas.
const motivosDenuncia = [
  'Posible estafa',
  'Información falsa o engañosa',
  'Precio abusivo',
  'Contenido inapropiado',
  'Otro',
];
const motivoOtro = 'Otro';
const maxDescripcionDenuncia = 2000;

/// Cómo terminó la hoja: enviada, o cerrada porque la API pidió verificar el
/// email. Si se cerró sin enviar, la hoja devuelve null.
typedef ResultadoDenuncia = ({bool enviada, bool sinVerificar});

/// Abre la hoja para denunciar la publicación (KAN-133) desde abajo.
Future<ResultadoDenuncia?> mostrarHojaDenuncia(
  BuildContext context, {
  required int publicacionId,
  required PublicacionesService servicio,
}) => showModalBottomSheet<ResultadoDenuncia>(
  context: context,
  isScrollControlled: true, // que suba con el teclado
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (_) =>
      HojaDenuncia(publicacionId: publicacionId, servicio: servicio),
);

/// Como el modal de la web (KAN-65): el motivo (obligatorio) y detalles
/// (opcionales, salvo con "Otro", que no dice nada por sí solo).
class HojaDenuncia extends StatefulWidget {
  const HojaDenuncia({
    super.key,
    required this.publicacionId,
    required this.servicio,
  });

  final int publicacionId;
  final PublicacionesService servicio;

  @override
  State<HojaDenuncia> createState() => _HojaDenunciaState();
}

class _HojaDenunciaState extends State<HojaDenuncia> {
  final _descripcion = TextEditingController();
  String? _motivo;
  bool _enviando = false;
  String? _errorMotivo;
  String? _errorDescripcion;
  String? _errorGeneral;

  bool get _esOtro => _motivo == motivoOtro;

  @override
  void dispose() {
    _descripcion.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_enviando) return;
    // Lo mismo que pide el formulario de la web, antes de molestar a la API.
    final sinMotivo = _motivo == null;
    final otroSinDetalle = _esOtro && _descripcion.text.trim().isEmpty;
    if (sinMotivo || otroSinDetalle) {
      setState(() {
        _errorMotivo = sinMotivo ? 'Elegí un motivo.' : null;
        _errorDescripcion = otroSinDetalle
            ? 'Contanos qué pasa con esta publicación.'
            : null;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _enviando = true;
      _errorMotivo = null;
      _errorDescripcion = null;
      _errorGeneral = null;
    });
    final navegador = Navigator.of(context);
    try {
      await widget.servicio.denunciar(
        widget.publicacionId,
        motivo: _motivo!,
        descripcion: _descripcion.text,
      );
      navegador.pop<ResultadoDenuncia>((enviada: true, sinVerificar: false));
    } on EmailSinVerificar {
      navegador.pop<ResultadoDenuncia>((enviada: false, sinVerificar: true));
    } on ErrorValidacion catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMotivo = e.de('motivo');
        _errorDescripcion = e.de('descripcion');
        // "Ya denunciaste esta publicación" o "No podés denunciar tu propia
        // publicación" vienen en `publicacion`.
        _errorGeneral =
            e.de('publicacion') ??
            (_errorMotivo == null && _errorDescripcion == null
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
    // Abajo, lo que tape más: el teclado o la barra de navegación del celu.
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
            Text('Denunciar publicación', style: textos.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'Un administrador va a revisar tu denuncia. Tus datos no se le '
              'muestran al productor.',
              style: TextStyle(color: AppColors.texto2, height: 1.4),
            ),
            const SizedBox(height: 14),
            const Text(
              'Motivo',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.tinta,
              ),
            ),
            RadioGroup<String>(
              groupValue: _motivo,
              onChanged: (valor) => setState(() {
                _motivo = valor;
                _errorMotivo = null;
                _errorDescripcion = null;
              }),
              child: Column(
                children: [
                  for (final motivo in motivosDenuncia)
                    RadioListTile<String>(
                      value: motivo,
                      title: Text(motivo),
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
            if (_errorMotivo != null)
              Text(
                _errorMotivo!,
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _descripcion,
              minLines: 3,
              maxLines: 6,
              maxLength: maxDescripcionDenuncia,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_errorDescripcion != null) {
                  setState(() => _errorDescripcion = null);
                }
              },
              decoration: InputDecoration(
                labelText: _esOtro
                    ? 'Contanos qué pasa'
                    : 'Detalles (opcional)',
                hintText: 'Ej.: pide pagar por adelantado.',
                alignLabelWithHint: true,
                errorText: _errorDescripcion,
              ),
            ),
            if (_errorGeneral != null) ...[
              const SizedBox(height: 8),
              AvisoError(_errorGeneral!),
            ],
            const SizedBox(height: 12),
            BotonAuth(
              texto: 'Enviar denuncia',
              cargando: _enviando,
              alTocar: _enviar,
            ),
          ],
        ),
      ),
    );
  }
}
