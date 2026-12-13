import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/solicitud_compra.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/solicitudes_compra_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/hoja_responder_solicitud.dart';
import '../../widgets/whatsapp_button.dart';
import '../auth/login_screen.dart';
import '../publicaciones/publicacion_detail_screen.dart';

/// "Solicitudes recibidas" del productor (KAN-155), como la página de la web:
/// una pestaña por estado y, en las pendientes, aceptar o rechazar.
///
/// Cada pestaña le pide a la API solo las de su estado (`?estado=`), de a
/// páginas. Las pestañas no se guardan al salir de ellas: al volver se piden
/// de nuevo, así una solicitud recién aceptada ya aparece en "Aceptadas".
class SolicitudesRecibidasScreen extends StatelessWidget {
  const SolicitudesRecibidasScreen({
    super.key,
    this.servicio,
    this.usuario,
    this.auth,
  });

  final SolicitudesCompraService? servicio;
  final Usuario? usuario;

  /// Para volver al login si se venció la sesión.
  final AuthService? auth;

  static const _pestanas = [
    (estado: SolicitudCompra.pendiente, nombre: 'Pendientes'),
    (estado: SolicitudCompra.aceptada, nombre: 'Aceptadas'),
    (estado: SolicitudCompra.rechazada, nombre: 'Rechazadas'),
    (estado: SolicitudCompra.cancelada, nombre: 'Canceladas'),
  ];

  @override
  Widget build(BuildContext context) {
    final servicio = this.servicio ?? SolicitudesCompraService();
    return DefaultTabController(
      length: _pestanas.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Solicitudes recibidas'),
          bottom: TabBar(
            // Cuatro no entran en un celular: se deslizan.
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final p in _pestanas) Tab(text: p.nombre)],
          ),
        ),
        body: TabBarView(
          children: [
            for (final p in _pestanas)
              _ListaSolicitudes(
                key: ValueKey(p.estado),
                estado: p.estado,
                servicio: servicio,
                usuario: usuario,
                auth: auth,
              ),
          ],
        ),
      ),
    );
  }
}

/// Las solicitudes de un estado, de a páginas ("scroll infinito"), con
/// "tirar para recargar".
class _ListaSolicitudes extends StatefulWidget {
  const _ListaSolicitudes({
    super.key,
    required this.estado,
    required this.servicio,
    required this.usuario,
    required this.auth,
  });

  final String estado;
  final SolicitudesCompraService servicio;
  final Usuario? usuario;
  final AuthService? auth;

  @override
  State<_ListaSolicitudes> createState() => _ListaSolicitudesState();
}

class _ListaSolicitudesState extends State<_ListaSolicitudes> {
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
      final pagina = await widget.servicio.recibidas(estado: widget.estado);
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

  /// La página siguiente, sumada abajo. Se calcula por cuántas hay en la
  /// lista (como en favoritos): al responder pendientes, las de más abajo se
  /// corren hacia arriba en el servidor y alguna quedaría salteada.
  Future<void> _cargarMas() async {
    if (_cargando || _cargandoMas || _errorMas != null || !_hayMas) return;
    final pedido = _pedido;
    setState(() => _cargandoMas = true);
    try {
      final pagina = await widget.servicio.recibidas(
        estado: widget.estado,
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

  /// Confirma en la hoja y, si salió bien, la saca de "Pendientes".
  Future<void> _responder(SolicitudCompra solicitud, String estado) async {
    final resultado = await mostrarHojaResponder(
      context,
      solicitud: solicitud,
      estado: estado,
      servicio: widget.servicio,
    );
    if (!mounted || resultado == null) return;

    final respondida = resultado.respondida;
    if (respondida == null) {
      if (resultado.recargar) _cargar();
      return;
    }

    setState(() {
      _solicitudes = [
        for (final s in _solicitudes)
          if (s.id != solicitud.id) s,
      ];
      _total--;
    });
    final aceptada = respondida.estado == SolicitudCompra.aceptada;
    final pestanas = DefaultTabController.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            aceptada
                ? 'Aceptaste la solicitud. El contacto del comprador está '
                      'en "Aceptadas".'
                : 'Rechazaste la solicitud.',
          ),
          persist: false, // con una acción, si no, queda fijo
          action: aceptada
              ? SnackBarAction(
                  label: 'Ver',
                  onPressed: () => pestanas.animateTo(1),
                )
              : null,
        ),
      );
  }

  void _abrirPublicacion(int id) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicacionDetailScreen(
          id: id,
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
    return RefreshIndicator(
      onRefresh: _cargar,
      child: CustomScrollView(
        controller: _scroll,
        // Para poder tirar hacia abajo aunque la lista sea corta.
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: _contenido(),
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
          child: _SinSolicitudes(estado: widget.estado),
        ),
      ];
    }

    return [
      if (_error != null)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(child: AvisoError(_error!)),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        sliver: SliverList.separated(
          itemCount: _solicitudes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final s = _solicitudes[i];
            final publicacionId = s.publicacion?.id;
            return _TarjetaSolicitud(
              key: ValueKey(s.id),
              solicitud: s,
              alAbrirPublicacion: publicacionId == null
                  ? null
                  : () => _abrirPublicacion(publicacionId),
              alAceptar: () => _responder(s, SolicitudCompra.aceptada),
              alRechazar: () => _responder(s, SolicitudCompra.rechazada),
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

/// Una solicitud, con lo mismo que la tarjeta de la web: qué pidió, quién,
/// cuánto, su mensaje y, según el estado, los botones o el contacto.
class _TarjetaSolicitud extends StatelessWidget {
  const _TarjetaSolicitud({
    super.key,
    required this.solicitud,
    required this.alAbrirPublicacion,
    required this.alAceptar,
    required this.alRechazar,
  });

  final SolicitudCompra solicitud;
  final VoidCallback? alAbrirPublicacion;
  final VoidCallback alAceptar;
  final VoidCallback alRechazar;

  @override
  Widget build(BuildContext context) {
    final s = solicitud;
    final p = s.publicacion;
    final cantidad = textoCantidad(s);
    final subtotal = p != null && s.cantidad != null
        ? formatearPrecio(p.precio * s.cantidad!)
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: InkWell(
                    onTap: alAbrirPublicacion,
                    borderRadius: BorderRadius.circular(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p?.titulo ?? 'Publicación eliminada',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: p == null
                                ? AppColors.texto2
                                : AppColors.tinta,
                          ),
                        ),
                        if (p != null)
                          Text(
                            '${formatearPrecio(p.precio)} por ${p.unidad}',
                            style: const TextStyle(
                              color: AppColors.texto2,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatearFecha(s.fecha),
                  style: const TextStyle(color: AppColors.texto2, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Comprador: ',
                    style: TextStyle(color: AppColors.texto2),
                  ),
                  TextSpan(
                    text: s.comprador?.nombre ?? 'Usuario eliminado',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              style: const TextStyle(color: AppColors.tinta),
            ),
            if (cantidad != null) ...[
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Pide: ',
                      style: TextStyle(color: AppColors.texto2),
                    ),
                    TextSpan(
                      text: cantidad,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (subtotal != null)
                      TextSpan(
                        text: ' · aprox. $subtotal',
                        style: const TextStyle(color: AppColors.texto2),
                      ),
                  ],
                ),
                style: const TextStyle(color: AppColors.tinta),
              ),
            ],
            const SizedBox(height: 12),
            _Mensaje(s.mensaje),
            ..._segunEstado(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _segunEstado(BuildContext context) {
    final s = solicitud;
    switch (s.estado) {
      case SolicitudCompra.pendiente:
        return [
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: alRechazar,
                  child: const Text('Rechazar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: alAceptar,
                  child: const Text('Aceptar'),
                ),
              ),
            ],
          ),
        ];
      case SolicitudCompra.aceptada when s.comprador != null:
        return [
          const SizedBox(height: 12),
          _Contacto(comprador: s.comprador!, titulo: s.publicacion?.titulo),
        ];
      case SolicitudCompra.rechazada:
        return [
          const SizedBox(height: 10),
          Text(
            'La rechazaste el ${formatearFecha(s.actualizada ?? s.fecha)}.',
            style: const TextStyle(color: AppColors.texto2, fontSize: 13),
          ),
        ];
      case SolicitudCompra.cancelada:
        return [
          const SizedBox(height: 10),
          Text(
            'El comprador la canceló el '
            '${formatearFecha(s.actualizada ?? s.fecha)}.',
            style: const TextStyle(color: AppColors.texto2, fontSize: 13),
          ),
        ];
      default:
        return const [];
    }
  }
}

/// El mensaje del comprador, o que no dejó ninguno.
class _Mensaje extends StatelessWidget {
  const _Mensaje(this.mensaje);

  final String? mensaje;

  @override
  Widget build(BuildContext context) {
    final texto = mensaje;
    if (texto == null) {
      return const Text(
        'No dejó un mensaje.',
        style: TextStyle(
          color: AppColors.texto2,
          fontStyle: FontStyle.italic,
          fontSize: 13,
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC), // slate-50
        border: Border(
          left: BorderSide(color: Color(0xFFE2E8F0), width: 4), // slate-200
        ),
      ),
      child: Text(texto, style: const TextStyle(color: AppColors.tinta)),
    );
  }
}

/// Con la solicitud aceptada, cómo contactar al comprador: llamarlo,
/// escribirle un mail o por WhatsApp (si el teléfono sirve para eso).
class _Contacto extends StatelessWidget {
  const _Contacto({required this.comprador, required this.titulo});

  final CompradorDeSolicitud comprador;
  final String? titulo;

  static const _verdeTexto = Color(0xFF14532D); // green-900

  Future<void> _abrir(BuildContext context, Uri link) async {
    var abrio = false;
    try {
      abrio = await launchUrl(link);
    } catch (_) {
      abrio = false;
    }
    if (!abrio && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pudimos abrir esa app.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final telefono = comprador.telefono;
    final email = comprador.email;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4), // green-50
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Contacto para coordinar la entrega y el pago',
            style: TextStyle(fontWeight: FontWeight.w700, color: _verdeTexto),
          ),
          const SizedBox(height: 4),
          if (telefono != null)
            _FilaContacto(
              icono: LucideIcons.phone,
              texto: telefono,
              alTocar: () =>
                  _abrir(context, Uri(scheme: 'tel', path: telefono)),
            )
          else
            const _FilaContacto(
              icono: LucideIcons.phone,
              texto: 'No cargó un teléfono.',
            ),
          if (email != null)
            _FilaContacto(
              icono: LucideIcons.mail,
              texto: email,
              alTocar: () =>
                  _abrir(context, Uri(scheme: 'mailto', path: email)),
            ),
          // No aparece si el teléfono no es un número de WhatsApp válido.
          if (telefono != null) ...[
            const SizedBox(height: 8),
            WhatsappButton(
              telefono: telefono,
              texto: 'Escribirle por WhatsApp',
              mensaje:
                  '¡Hola ${comprador.nombre}! Acepté tu solicitud de compra '
                  'de "${titulo ?? 'mi publicación'}" en AgroConnect. '
                  '¿Coordinamos la entrega y el pago?',
            ),
          ],
        ],
      ),
    );
  }
}

class _FilaContacto extends StatelessWidget {
  const _FilaContacto({required this.icono, required this.texto, this.alTocar});

  final IconData icono;
  final String texto;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final fila = Padding(
      // Alto mínimo de 44 para que se pueda tocar cómodo con el dedo.
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icono, size: 18, color: _Contacto._verdeTexto),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                color: _Contacto._verdeTexto,
                decoration: alTocar == null ? null : TextDecoration.underline,
                decorationColor: _Contacto._verdeTexto,
              ),
            ),
          ),
        ],
      ),
    );
    if (alTocar == null) return Opacity(opacity: 0.75, child: fila);
    return InkWell(onTap: alTocar, child: fila);
  }
}

/// Cuando no hay ninguna en esa pestaña.
class _SinSolicitudes extends StatelessWidget {
  const _SinSolicitudes({required this.estado});

  final String estado;

  @override
  Widget build(BuildContext context) {
    final (titulo, bajada) = switch (estado) {
      SolicitudCompra.pendiente => (
        'No tenés solicitudes pendientes.',
        'Cuando alguien quiera comprarte, la vas a ver acá para aceptarla '
            'o rechazarla.',
      ),
      SolicitudCompra.aceptada => (
        'Todavía no aceptaste solicitudes.',
        'Las que aceptes quedan acá, con el contacto del comprador.',
      ),
      SolicitudCompra.cancelada => (
        'Ningún comprador canceló una solicitud.',
        'Si alguien se arrepiente antes de que respondas, aparece acá.',
      ),
      _ => ('No rechazaste solicitudes.', 'Las que rechaces van a quedar acá.'),
    };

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
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.tinta,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            bajada,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.texto2),
          ),
        ],
      ),
    );
  }
}
