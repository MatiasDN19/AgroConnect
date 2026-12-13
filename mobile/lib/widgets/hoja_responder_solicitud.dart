import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/solicitud_compra.dart';
import '../services/api_exception.dart';
import '../services/solicitudes_compra_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import 'auth/partes_auth.dart';

/// Cómo se cerró la hoja: con la solicitud ya respondida, o sin responder
/// pero avisando que la lista quedó vieja (la API dijo que ya no estaba
/// pendiente o que no alcanza el stock). Cerrada sin más, devuelve null.
typedef ResultadoRespuesta = ({SolicitudCompra? respondida, bool recargar});

/// Abre desde abajo la confirmación para aceptar o rechazar (KAN-155).
/// [estado] es [SolicitudCompra.aceptada] o [SolicitudCompra.rechazada].
Future<ResultadoRespuesta?> mostrarHojaResponder(
  BuildContext context, {
  required SolicitudCompra solicitud,
  required String estado,
  required SolicitudesCompraService servicio,
}) => showModalBottomSheet<ResultadoRespuesta>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (_) => HojaResponderSolicitud(
    solicitud: solicitud,
    estado: estado,
    servicio: servicio,
  ),
);

/// Como el modal de la web: las dos respuestas se confirman porque no se
/// pueden deshacer (la API solo deja responder las pendientes). Al aceptar
/// avisa que se descuenta del stock y que se ve el contacto del comprador.
class HojaResponderSolicitud extends StatefulWidget {
  const HojaResponderSolicitud({
    super.key,
    required this.solicitud,
    required this.estado,
    required this.servicio,
  });

  final SolicitudCompra solicitud;
  final String estado;
  final SolicitudesCompraService servicio;

  @override
  State<HojaResponderSolicitud> createState() => _HojaResponderSolicitudState();
}

class _HojaResponderSolicitudState extends State<HojaResponderSolicitud> {
  bool _enviando = false;
  String? _error;

  /// Si la API rechazó la respuesta, la lista de atrás puede estar vieja.
  bool _recargar = false;

  bool get _esAceptar => widget.estado == SolicitudCompra.aceptada;

  Future<void> _confirmar() async {
    final id = widget.solicitud.id;
    if (_enviando || id == null) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    final navegador = Navigator.of(context);
    try {
      final respondida = await widget.servicio.responder(id, widget.estado);
      navegador.pop<ResultadoRespuesta>((
        respondida: respondida,
        recargar: false,
      ));
    } on SesionVencida {
      // La pantalla de atrás se encarga de mandar al login.
      navegador.pop<ResultadoRespuesta>((respondida: null, recargar: true));
    } on ErrorValidacion catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.de('estado') ?? e.mensaje;
        _recargar = true;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final s = widget.solicitud;
    final p = s.publicacion;
    final cantidad = textoCantidad(s);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + math.max(0, MediaQuery.paddingOf(context).bottom),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _esAceptar
                  ? '¿Aceptar la solicitud de compra?'
                  : '¿Rechazar la solicitud de compra?',
              style: textos.titleLarge,
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC), // slate-50
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _Dato('Publicación', p?.titulo ?? 'Publicación eliminada'),
                  _Dato(
                    'Comprador',
                    s.comprador?.nombre ?? 'Usuario eliminado',
                  ),
                  if (cantidad != null) _Dato('Cantidad', cantidad),
                ],
              ),
            ),
            // Al aceptar, la API descuenta la cantidad del stock (KAN-251) y,
            // si llega a 0, la publicación se pausa sola (KAN-180).
            if (_esAceptar && cantidad != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB), // amber-50
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Se van a descontar '),
                      TextSpan(
                        text: cantidad,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(
                        text:
                            ' del stock de la publicación. Si se queda sin '
                            'stock, se pausa automáticamente.',
                      ),
                    ],
                  ),
                  style: const TextStyle(color: Color(0xFF78350F)), // amber-900
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              _esAceptar
                  ? 'Vas a ver el teléfono y el email del comprador para '
                        'coordinar la entrega y el pago. No se puede deshacer.'
                  : 'El comprador va a ver que rechazaste su solicitud y '
                        'podrá enviarte otra si quiere. No se puede deshacer.',
              style: const TextStyle(color: AppColors.texto2),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              AvisoError(_error!),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _enviando
                        ? null
                        : () => Navigator.of(context).pop<ResultadoRespuesta>((
                            respondida: null,
                            recargar: _recargar,
                          )),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    // Si la API ya dijo que no se puede, no tiene sentido
                    // volver a intentar: queda solo "Cancelar".
                    onPressed: _enviando || _recargar ? null : _confirmar,
                    style: _esAceptar
                        ? null
                        : FilledButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: Colors.white,
                          ),
                    child: _enviando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(_esAceptar ? 'Sí, aceptar' : 'Sí, rechazar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "3 kg", "1 docena": la unidad la escribe el productor, va tal cual.
String? textoCantidad(SolicitudCompra s) {
  final cantidad = s.cantidad;
  if (cantidad == null) return null;
  final unidad = s.publicacion?.unidad ?? '';
  return '${formatearCantidad(cantidad.toDouble())}'
      '${unidad.isEmpty ? '' : ' $unidad'}';
}

class _Dato extends StatelessWidget {
  const _Dato(this.nombre, this.valor);

  final String nombre;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              nombre,
              style: const TextStyle(color: AppColors.texto2),
            ),
          ),
          Expanded(
            child: Text(
              valor,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.tinta,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
