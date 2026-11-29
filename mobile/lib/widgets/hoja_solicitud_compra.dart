import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/publicacion.dart';
import '../models/solicitud_compra.dart';
import '../services/api_exception.dart';
import '../services/solicitudes_compra_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import 'auth/partes_auth.dart';

const maxMensajeSolicitud = 2000;

/// Cómo terminó la hoja: con la solicitud enviada, o cerrada porque la API
/// pidió verificar el email. Si se cerró sin enviar, la hoja devuelve null.
typedef ResultadoSolicitud = ({SolicitudCompra? solicitud, bool sinVerificar});

/// Abre la hoja para solicitar la compra (KAN-120) desde abajo.
Future<ResultadoSolicitud?> mostrarHojaSolicitud(
  BuildContext context, {
  required Publicacion publicacion,
  required SolicitudesCompraService servicio,
}) => showModalBottomSheet<ResultadoSolicitud>(
  context: context,
  isScrollControlled: true, // que suba con el teclado
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (_) =>
      HojaSolicitudCompra(publicacion: publicacion, servicio: servicio),
);

/// Como el modal de la web (KAN-116): qué se pide, la cantidad (de 1 al
/// stock, con − y + o escribiéndola), el subtotal estimado y un mensaje
/// opcional para el productor.
class HojaSolicitudCompra extends StatefulWidget {
  const HojaSolicitudCompra({
    super.key,
    required this.publicacion,
    required this.servicio,
  });

  final Publicacion publicacion;
  final SolicitudesCompraService servicio;

  @override
  State<HojaSolicitudCompra> createState() => _HojaSolicitudCompraState();
}

class _HojaSolicitudCompraState extends State<HojaSolicitudCompra> {
  final _cantidad = TextEditingController(text: '1');
  final _mensaje = TextEditingController();
  bool _enviando = false;
  String? _errorCantidad;
  String? _errorMensaje;
  String? _errorGeneral;

  Publicacion get _p => widget.publicacion;
  int get _maximo => math.max(1, _p.stock);

  /// Lo escrito en el campo; 0 si está vacío.
  int get _valor => int.tryParse(_cantidad.text) ?? 0;

  @override
  void dispose() {
    _cantidad.dispose();
    _mensaje.dispose();
    super.dispose();
  }

  void _poner(int valor) {
    final texto = '${valor.clamp(1, _maximo)}';
    setState(() {
      _cantidad.value = TextEditingValue(
        text: texto,
        selection: TextSelection.collapsed(offset: texto.length),
      );
      _errorCantidad = null;
    });
  }

  Future<void> _enviar() async {
    if (_enviando) return;
    if (_valor < 1 || _valor > _maximo) {
      setState(() => _errorCantidad = 'Elegí una cantidad entre 1 y $_maximo.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _enviando = true;
      _errorCantidad = null;
      _errorMensaje = null;
      _errorGeneral = null;
    });
    final navegador = Navigator.of(context);
    try {
      final solicitud = await widget.servicio.solicitar(
        _p.id,
        cantidad: _valor,
        mensaje: _mensaje.text,
      );
      navegador.pop<ResultadoSolicitud>((
        solicitud: solicitud,
        sinVerificar: false,
      ));
    } on EmailSinVerificar {
      navegador.pop<ResultadoSolicitud>((solicitud: null, sinVerificar: true));
    } on ErrorValidacion catch (e) {
      if (!mounted) return;
      setState(() {
        _errorCantidad = e.de('cantidad');
        _errorMensaje = e.de('mensaje');
        _errorGeneral =
            e.de('publicacion') ??
            (_errorCantidad == null && _errorMensaje == null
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
    final unidad = _p.unidad.isEmpty ? '' : ' ${_p.unidad}';
    final valido = _valor >= 1 && _valor <= _maximo;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + abajo),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Solicitar compra', style: textos.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'El productor va a ver tu solicitud y la puede aceptar o '
              'rechazar. El pago y la entrega los coordinan entre ustedes.',
              style: TextStyle(color: AppColors.texto2, height: 1.4),
            ),
            const SizedBox(height: 14),
            // Qué se está pidiendo.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC), // slate-50
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _p.titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.tinta,
                    ),
                  ),
                  Text(
                    '${formatearPrecio(_p.precio)}'
                    '${_p.unidad.isEmpty ? '' : ' por ${_p.unidad}'}',
                    style: const TextStyle(color: AppColors.texto2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Cantidad',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.tinta,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.outlined(
                      tooltip: 'Uno menos',
                      onPressed: _valor > 1 ? () => _poner(_valor - 1) : null,
                      icon: const Icon(LucideIcons.minus, size: 18),
                    ),
                    SizedBox(
                      width: 84,
                      child: TextField(
                        controller: _cantidad,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(7),
                        ],
                        onChanged: (_) => setState(() => _errorCantidad = null),
                        decoration: const InputDecoration(
                          isDense: true,
                          semanticCounterText: '',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    IconButton.outlined(
                      tooltip: 'Uno más',
                      onPressed: _valor < _maximo
                          ? () => _poner(_valor + 1)
                          : null,
                      icon: const Icon(LucideIcons.plus, size: 18),
                    ),
                  ],
                ),
                Text(
                  'Disponibles: ${formatearCantidad(_p.stock.toDouble())}'
                  '$unidad',
                  style: const TextStyle(color: AppColors.texto2),
                ),
              ],
            ),
            if (_errorCantidad != null) ...[
              const SizedBox(height: 4),
              Text(
                _errorCantidad!,
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            // Referencia: el precio final lo acuerdan entre ellos.
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF), // sky-50
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Subtotal estimado',
                        style: TextStyle(color: Color(0xFF0C4A6E)), // sky-900
                      ),
                    ),
                    Text(
                      valido ? formatearPrecio(_p.precio * _valor) : '—',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Color(0xFF0C4A6E),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _mensaje,
              minLines: 2,
              maxLines: 5,
              maxLength: maxMensajeSolicitud,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                // Corta, para que entre con la letra agrandada.
                labelText: 'Mensaje (opcional)',
                hintText: 'Ej.: Paso a retirar el sábado.',
                alignLabelWithHint: true,
                errorText: _errorMensaje,
              ),
            ),
            if (_errorGeneral != null) ...[
              const SizedBox(height: 8),
              AvisoError(_errorGeneral!),
            ],
            const SizedBox(height: 12),
            BotonAuth(
              texto: 'Enviar solicitud',
              cargando: _enviando,
              alTocar: _enviar,
            ),
          ],
        ),
      ),
    );
  }
}
