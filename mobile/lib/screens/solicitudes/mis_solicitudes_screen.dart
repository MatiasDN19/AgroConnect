import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/solicitud_compra.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../services/solicitudes_compra_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/hoja_responder_solicitud.dart' show textoCantidad;
import '../../widgets/publicacion_card.dart' show InsigniaSocio;
import '../../widgets/whatsapp_button.dart';
import '../auth/login_screen.dart';
import '../publicaciones/publicacion_detail_screen.dart';

/// "Mis solicitudes" (KAN-328), como la página de la web (KAN-265): las
/// solicitudes de compra que mandó el usuario, todas en una lista de la más
/// nueva a la más vieja, con un chip de color por estado. En las aceptadas
/// aparece el WhatsApp del productor para coordinar.
class MisSolicitudesScreen extends StatefulWidget {
  const MisSolicitudesScreen({
    super.key,
    this.servicio,
    this.publicaciones,
    this.usuario,
    this.auth,
  });

  final SolicitudesCompraService? servicio;

  /// El que usa el detalle de la publicación al tocar una solicitud.
  final PublicacionesService? publicaciones;
  final Usuario? usuario;

  /// Para volver al login si se venció la sesión.
  final AuthService? auth;

  @override
  State<MisSolicitudesScreen> createState() => _MisSolicitudesScreenState();
}

class _MisSolicitudesScreenState extends State<MisSolicitudesScreen> {
  late final SolicitudesCompraService _servicio =
      widget.servicio ?? SolicitudesCompraService();
  final _scroll = ScrollController();

  List<SolicitudCompra> _solicitudes = [];
  int _total = 0;
  int _porPagina = 15;
  bool _cargando = true;
  String? _error;
  bool _cargandoMas = false;
  String? _errorMas;

  /// Número del último pedido: si se recargó mientras llegaba una página
  /// vieja, esa respuesta se descarta.
  int _pedido = 0;

  /// Las que se están cancelando ahora (para no mandar dos veces).
  final _cancelando = <int?>{};

  bool get _hayMas => _solicitudes.length < _total;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_alDesplazar);
    _cargar();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final pedido = ++_pedido;
    setState(() {
      _error = null;
      _errorMas = null;
    });
    try {
      final pagina = await _servicio.enviadas();
      if (mounted && pedido == _pedido) {
        setState(() {
          _solicitudes = pagina.solicitudes;
          _total = pagina.total;
          _porPagina = pagina.porPagina;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _alDesplazar());
      }
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted && pedido == _pedido) setState(() => _error = e.mensaje);
    } finally {
      if (mounted && pedido == _pedido) setState(() => _cargando = false);
    }
  }

  /// La página siguiente, sumada abajo. Si mientras tanto mandó otra
  /// solicitud, las de más abajo se corren en el servidor: las repetidas se
  /// descartan por id.
  Future<void> _cargarMas() async {
    if (_cargando || _cargandoMas || _errorMas != null || !_hayMas) return;
    final pedido = _pedido;
    setState(() => _cargandoMas = true);
    try {
      final pagina = await _servicio.enviadas(
        pagina: _solicitudes.length ~/ _porPagina + 1,
      );
      if (mounted && pedido == _pedido) {
        final ya = {for (final s in _solicitudes) s.id};
        final nuevas = pagina.solicitudes.where((s) => !ya.contains(s.id));
        setState(() {
          _solicitudes = [..._solicitudes, ...nuevas];
          // Si no trajo ninguna nueva, no hay más (evita pedir sin fin).
          _total = nuevas.isEmpty ? _solicitudes.length : pagina.total;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _alDesplazar());
      }
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted && pedido == _pedido) setState(() => _errorMas = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoMas = false);
    }
  }

  void _alDesplazar() {
    if (!mounted || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 400) _cargarMas();
  }

  /// Pregunta y, si confirma, la cancela: la tarjeta pasa a "Cancelada" ahí
  /// mismo. Si el productor ya la había respondido, avisa y recarga la lista
  /// para mostrar en qué quedó.
  Future<void> _cancelar(SolicitudCompra solicitud) async {
    final id = solicitud.id;
    if (id == null || _cancelando.contains(id)) return;
    final confirmo = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('¿Cancelar la solicitud?'),
        content: Text(
          'El productor va a ver que la cancelaste. Si cambiás de idea, '
          'podés volver a pedir desde la publicación.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogo).pop(false),
            child: const Text('Volver'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogo).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (confirmo != true || !mounted) return;

    final avisos = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    setState(() => _cancelando.add(id));
    try {
      await _servicio.cancelar(id);
      if (!mounted) return;
      setState(() {
        _solicitudes = [
          for (final s in _solicitudes)
            s.id == id ? s.conEstado(SolicitudCompra.cancelada) : s,
        ];
      });
      avisos.showSnackBar(
        const SnackBar(content: Text('Cancelaste la solicitud.')),
      );
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ErrorValidacion catch (e) {
      avisos.showSnackBar(SnackBar(content: Text(e.de('estado') ?? e.mensaje)));
      if (mounted) _cargar();
    } on ApiException catch (e) {
      avisos.showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _cancelando.remove(id));
    }
  }

  void _abrirPublicacion(int id) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicacionDetailScreen(
          id: id,
          servicio: widget.publicaciones,
          usuario: widget.usuario,
          auth: widget.auth,
        ),
      ),
    );
  }

  void _irAlLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      rutaAuth(LoginScreen(auth: widget.auth)),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis solicitudes')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: CustomScrollView(
          controller: _scroll,
          // Para poder tirar hacia abajo aunque la lista sea corta.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: _contenido(),
        ),
      ),
    );
  }

  List<Widget> _contenido() {
    if (_cargando) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null && _solicitudes.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList.list(
            children: [
              AvisoError(_error!),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    setState(() => _cargando = true);
                    _cargar();
                  },
                  child: const Text('Reintentar'),
                ),
              ),
            ],
          ),
        ),
      ];
    }
    if (_solicitudes.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _SinSolicitudes(alVolver: () => Navigator.of(context).pop()),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        sliver: SliverList.list(
          children: [
            // Falló una recarga: la lista de antes sigue, con el aviso.
            if (_error != null) ...[
              AvisoError(_error!),
              const SizedBox(height: 8),
            ],
            const Text(
              'Seguí el estado de las solicitudes que enviaste a los '
              'productores.',
              style: TextStyle(color: AppColors.texto2),
            ),
          ],
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: _solicitudes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final s = _solicitudes[i];
            final publicacionId = s.publicacion?.id;
            return _TarjetaEnviada(
              key: ValueKey(s.id),
              solicitud: s,
              alTocar: publicacionId == null
                  ? null
                  : () => _abrirPublicacion(publicacionId),
              alCancelar: () => _cancelar(s),
              cancelando: _cancelando.contains(s.id),
            );
          },
        ),
      ),
      SliverToBoxAdapter(child: _pie()),
    ];
  }

  /// Debajo de la lista: cargando la página siguiente o su error.
  Widget _pie() {
    final abajo = 24 + MediaQuery.paddingOf(context).bottom;
    if (_cargandoMas) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, abajo),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_errorMas != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, abajo),
        child: Column(
          children: [
            AvisoError(_errorMas!),
            TextButton(
              onPressed: () {
                setState(() => _errorMas = null);
                _cargarMas();
              },
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    return SizedBox(height: abajo);
  }
}

/// Colores del chip de cada estado, los mismos que la web (Tailwind -100 de
/// fondo y -800 de texto). "Cancelada" todavía no se puede hacer (KAN-333),
/// pero la API ya la tiene: va en gris.
const _chips = {
  SolicitudCompra.pendiente: (
    texto: 'Pendiente',
    fondo: Color(0xFFFEF3C7), // amber-100
    color: Color(0xFF92400E), // amber-800
  ),
  SolicitudCompra.aceptada: (
    texto: 'Aceptada',
    fondo: Color(0xFFD1FAE5), // emerald-100
    color: Color(0xFF065F46), // emerald-800
  ),
  SolicitudCompra.rechazada: (
    texto: 'Rechazada',
    fondo: Color(0xFFFFE4E6), // rose-100
    color: Color(0xFF9F1239), // rose-800
  ),
  SolicitudCompra.cancelada: (
    texto: 'Cancelada',
    fondo: Color(0xFFF1F5F9), // slate-100
    color: Color(0xFF334155), // slate-700
  ),
};

/// Una solicitud enviada: foto y título de la publicación, estado, fecha,
/// productor, cantidad, el mensaje que se mandó y, si la aceptaron, el
/// WhatsApp del productor; si sigue pendiente, el botón para cancelarla.
/// Tocarla abre la publicación.
class _TarjetaEnviada extends StatelessWidget {
  const _TarjetaEnviada({
    super.key,
    required this.solicitud,
    required this.alTocar,
    required this.alCancelar,
    this.cancelando = false,
  });

  final SolicitudCompra solicitud;
  final VoidCallback? alTocar;
  final VoidCallback alCancelar;

  /// Mientras la API la cancela: el botón queda con la ruedita.
  final bool cancelando;

  @override
  Widget build(BuildContext context) {
    final s = solicitud;
    final p = s.publicacion;
    final productor = s.productor;
    final cantidad = textoCantidad(s);
    final telefono = productor?.telefono;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Portada(url: p?.portadaUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _ChipEstado(s.estado),
                            Text(
                              formatearFecha(s.fecha),
                              style: const TextStyle(
                                color: AppColors.texto2,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p?.titulo ?? 'Publicación no disponible',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: p == null
                                ? AppColors.texto2
                                : AppColors.tinta,
                            fontStyle: p == null ? FontStyle.italic : null,
                          ),
                        ),
                        if (productor != null) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(
                                      text: 'Productor: ',
                                      style: TextStyle(color: AppColors.texto2),
                                    ),
                                    TextSpan(
                                      text: productor.nombre,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                style: const TextStyle(
                                  color: AppColors.tinta,
                                  fontSize: 13,
                                ),
                              ),
                              if (productor.socio) const InsigniaSocio(),
                            ],
                          ),
                        ],
                        if (cantidad != null) ...[
                          const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(
                                  text: 'Cantidad: ',
                                  style: TextStyle(color: AppColors.texto2),
                                ),
                                TextSpan(
                                  text: cantidad,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            style: const TextStyle(
                              color: AppColors.tinta,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (s.mensaje != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC), // slate-50
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFF1F5F9), // slate-100
                    ),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Tu mensaje: ',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: s.mensaje),
                      ],
                    ),
                    style: const TextStyle(
                      color: AppColors.texto2,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
              // Aceptada: el WhatsApp del productor para coordinar. No
              // aparece si el teléfono no es un número de WhatsApp válido.
              if (s.estado == SolicitudCompra.aceptada &&
                  productor != null &&
                  telefono != null) ...[
                const SizedBox(height: 12),
                WhatsappButton(
                  telefono: telefono,
                  mensaje:
                      'Hola ${productor.nombre}, te escribo por la solicitud '
                      'de compra aceptada de ${cantidad ?? 'tu producto'} '
                      'de "${p?.titulo ?? 'tu publicación'}" en AgroConnect.',
                ),
              ],
              // Pendiente: todavía se puede cancelar (KAN-333).
              if (s.estaPendiente && s.id != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: cancelando ? null : alCancelar,
                  icon: cancelando
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.x, size: 18),
                  label: const Text('Cancelar solicitud'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(
                      color: Color(0xFFFECACA), // red-200
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChipEstado extends StatelessWidget {
  const _ChipEstado(this.estado);

  final String estado;

  @override
  Widget build(BuildContext context) {
    final chip =
        _chips[estado] ??
        (
          texto: estado,
          fondo: const Color(0xFFF1F5F9),
          color: const Color(0xFF334155),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: chip.fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        chip.texto,
        style: TextStyle(
          color: chip.color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// La foto de la publicación, o un ícono si no tiene (o no carga).
class _Portada extends StatelessWidget {
  const _Portada({required this.url});

  final String? url;

  static const _lado = 72.0;

  @override
  Widget build(BuildContext context) {
    final sinFoto = Container(
      width: _lado,
      height: _lado,
      color: const Color(0xFFF1F5F9), // slate-100
      child: const Icon(
        LucideIcons.package,
        color: Color(0xFF94A3B8), // slate-400
        size: 30,
        semanticLabel: 'Sin foto',
      ),
    );
    final foto = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: foto == null
          ? sinFoto
          : Image.network(
              foto,
              width: _lado,
              height: _lado,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => sinFoto,
            ),
    );
  }
}

class _SinSolicitudes extends StatelessWidget {
  const _SinSolicitudes({required this.alVolver});

  final VoidCallback alVolver;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: Color(0xFFE0F2FE), // sky-100
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.inbox,
              color: AppColors.azulProfundo,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No enviaste ninguna solicitud todavía.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.tinta,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Explorá las publicaciones del catálogo y pedile a los '
            'productores lo que necesites.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.texto2),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: alVolver,
            child: const Text('Ver publicaciones'),
          ),
        ],
      ),
    );
  }
}
