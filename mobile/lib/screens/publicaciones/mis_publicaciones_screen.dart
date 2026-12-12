import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/publicacion.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/categorias.dart';
import '../../utils/estado_publicacion.dart';
import '../../utils/formato.dart';
import '../../widgets/acciones_publicacion.dart';
import '../../widgets/auth/partes_auth.dart';
import '../solicitudes/solicitudes_recibidas_screen.dart';
import 'publicacion_detail_screen.dart';
import 'publicacion_form_screen.dart';

/// "Mis publicaciones" del productor (KAN-326), como la página de la web
/// (KAN-259): una pestaña por estado con su cantidad, las solicitudes por
/// responder y, en cada publicación, editar y cambiarle el estado.
///
/// Cada pestaña le pide a la API solo las suyas, de a páginas, y se vuelve a
/// pedir al entrar: una recién pausada ya aparece en "Pausadas".
class MisPublicacionesScreen extends StatefulWidget {
  const MisPublicacionesScreen({
    super.key,
    this.servicio,
    this.usuario,
    this.auth,
  });

  final PublicacionesService? servicio;
  final Usuario? usuario;
  final AuthService? auth;

  @override
  State<MisPublicacionesScreen> createState() => _MisPublicacionesScreenState();
}

class _MisPublicacionesScreenState extends State<MisPublicacionesScreen> {
  late final PublicacionesService _servicio =
      widget.servicio ?? PublicacionesService();

  /// null hasta la primera respuesta: las pestañas van sin número.
  ResumenPublicaciones? _resumen;

  /// Cambia al publicar, para que la pestaña abierta se pida de nuevo.
  int _version = 0;

  static const _pestanas = [
    (estado: null, nombre: 'Todas'),
    (estado: Publicacion.estadoActiva, nombre: 'Activas'),
    (estado: Publicacion.estadoPausada, nombre: 'Pausadas'),
    (estado: Publicacion.estadoVendida, nombre: 'Vendidas'),
    (estado: Publicacion.estadoBloqueada, nombre: 'Bloqueadas'),
  ];

  String _titulo(String? estado, String nombre) {
    final r = _resumen;
    if (r == null) return nombre;
    final cantidad = switch (estado) {
      Publicacion.estadoActiva => r.activas,
      Publicacion.estadoPausada => r.pausadas,
      Publicacion.estadoVendida => r.vendidas,
      Publicacion.estadoBloqueada => r.bloqueadas,
      _ => r.total,
    };
    return '$nombre ($cantidad)';
  }

  Future<void> _publicar() async {
    final nueva = await Navigator.of(context).push(
      MaterialPageRoute<Publicacion>(
        builder: (_) => PublicacionFormScreen(
          servicio: _servicio,
          usuario: widget.usuario,
          auth: widget.auth,
        ),
      ),
    );
    if (!mounted || nueva == null) return;
    setState(() => _version++);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('¡Listo! Publicaste “${nueva.titulo}”.')),
      );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _pestanas.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mis publicaciones'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final p in _pestanas) Tab(text: _titulo(p.estado, p.nombre)),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _publicar,
          backgroundColor: AppColors.ambar,
          foregroundColor: const Color(0xFF451A03), // amber-950
          icon: const Icon(LucideIcons.plus),
          label: const Text(
            'Publicar',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        body: TabBarView(
          children: [
            for (final p in _pestanas)
              _Lista(
                key: ValueKey((p.estado, _version)),
                estado: p.estado,
                servicio: _servicio,
                usuario: widget.usuario,
                auth: widget.auth,
                alResumir: (resumen) => setState(() => _resumen = resumen),
              ),
          ],
        ),
      ),
    );
  }
}

/// Las publicaciones de un estado, de a páginas ("scroll infinito").
class _Lista extends StatefulWidget {
  const _Lista({
    super.key,
    required this.estado,
    required this.servicio,
    required this.usuario,
    required this.auth,
    required this.alResumir,
  });

  final String? estado;
  final PublicacionesService servicio;
  final Usuario? usuario;
  final AuthService? auth;
  final ValueChanged<ResumenPublicaciones> alResumir;

  @override
  State<_Lista> createState() => _ListaState();
}

class _ListaState extends State<_Lista> {
  final _scroll = ScrollController();

  List<Publicacion> _publicaciones = [];
  int _pendientes = 0;
  int _pagina = 0;
  int _ultimaPagina = 1;
  bool _cargando = true;
  bool _cargandoMas = false;
  String? _error;
  String? _errorMas;

  /// La publicación a la que se le está cambiando el estado.
  int? _ocupada;

  /// Número del último pedido: las respuestas viejas se descartan.
  int _pedido = 0;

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
      final (:pagina, :resumen) = await widget.servicio.misPublicaciones(
        estado: widget.estado,
      );
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _publicaciones = pagina.publicaciones;
        _pendientes = resumen.solicitudesPendientes;
        _pagina = pagina.pagina;
        _ultimaPagina = pagina.ultimaPagina;
      });
      widget.alResumir(resumen);
      WidgetsBinding.instance.addPostFrameCallback((_) => _alDesplazar());
    } on ApiException catch (e) {
      if (mounted && pedido == _pedido) setState(() => _error = e.mensaje);
    } finally {
      if (mounted && pedido == _pedido) setState(() => _cargando = false);
    }
  }

  Future<void> _cargarMas() async {
    if (_cargando ||
        _cargandoMas ||
        _errorMas != null ||
        _pagina >= _ultimaPagina) {
      return;
    }
    final pedido = _pedido;
    setState(() => _cargandoMas = true);
    try {
      final (:pagina, resumen: _) = await widget.servicio.misPublicaciones(
        estado: widget.estado,
        pagina: _pagina + 1,
      );
      if (mounted && pedido == _pedido) {
        final ya = {for (final p in _publicaciones) p.id};
        setState(() {
          _publicaciones = [
            ..._publicaciones,
            ...pagina.publicaciones.where((p) => !ya.contains(p.id)),
          ];
          _pagina = pagina.pagina;
          _ultimaPagina = pagina.ultimaPagina;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _alDesplazar());
      }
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

  /// Abre [pantalla] y, al volver, se actualiza: pudo editarla, cambiarle el
  /// estado o responder una solicitud.
  Future<Object?> _irA(Widget pantalla) async {
    final resultado = await Navigator.of(context)
        .push(MaterialPageRoute<Object?>(builder: (_) => pantalla));
    if (mounted) _cargar();
    return resultado;
  }

  void _abrir(Publicacion p) => _irA(
    PublicacionDetailScreen(
      id: p.id,
      servicio: widget.servicio,
      usuario: widget.usuario,
      auth: widget.auth,
    ),
  );

  Future<void> _editar(Publicacion p) async {
    final guardada = await _irA(
      PublicacionFormScreen(
        publicacionId: p.id,
        servicio: widget.servicio,
        usuario: widget.usuario,
        auth: widget.auth,
      ),
    );
    if (!mounted || guardada == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Guardamos los cambios.')));
  }

  Future<void> _cambiarEstado(Publicacion p, String estado) async {
    if (_ocupada != null) return;
    setState(() => _ocupada = p.id);
    final cambio = await cambiarEstadoPublicacion(
      context,
      publicacion: p,
      estado: estado,
      servicio: widget.servicio,
    );
    if (!mounted) return;
    if (cambio) await _cargar();
    if (mounted) setState(() => _ocupada = null);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargar,
      child: CustomScrollView(
        controller: _scroll,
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
    return [
      if (_error != null)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AvisoError(_error!),
                TextButton(onPressed: _cargar, child: const Text('Reintentar')),
              ],
            ),
          ),
        ),
      if (_pendientes > 0)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(
            child: _AvisoPendientes(
              cantidad: _pendientes,
              alTocar: () => _irA(
                SolicitudesRecibidasScreen(
                  usuario: widget.usuario,
                  auth: widget.auth,
                ),
              ),
            ),
          ),
        ),
      if (_publicaciones.isEmpty && _error == null)
        SliverFillRemaining(
          hasScrollBody: false,
          child: _Vacio(estado: widget.estado),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverList.separated(
            itemCount: _publicaciones.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final p = _publicaciones[i];
              return _Tarjeta(
                key: ValueKey(p.id),
                publicacion: p,
                ocupada: _ocupada == p.id,
                alAbrir: () => _abrir(p),
                alEditar: () => _editar(p),
                alCambiarEstado: (estado) => _cambiarEstado(p, estado),
              );
            },
          ),
        ),
      SliverToBoxAdapter(child: _pie()),
    ];
  }

  Widget _pie() {
    // Lugar para que el botón "Publicar" no tape la última.
    final abajo = 96 + MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, abajo),
      child: _cargandoMas
          ? const Center(child: CircularProgressIndicator())
          : _errorMas == null
          ? null
          : Column(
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
}

class _AvisoPendientes extends StatelessWidget {
  const _AvisoPendientes({required this.cantidad, required this.alTocar});

  final int cantidad;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF78350F); // amber-900
    return Material(
      color: const Color(0xFFFFFBEB), // amber-50
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFFDE68A)), // amber-200
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(LucideIcons.inbox, size: 20, color: Color(0xFFD97706)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  cantidad == 1
                      ? 'Tenés 1 solicitud de compra por responder.'
                      : 'Tenés $cantidad solicitudes de compra por responder.',
                  style: const TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(LucideIcons.chevronRight, size: 20, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.estado});

  final String? estado;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(LucideIcons.package, size: 48, color: Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(
            switch (estado) {
              Publicacion.estadoActiva => 'No tenés publicaciones activas.',
              Publicacion.estadoPausada => 'No tenés publicaciones pausadas.',
              Publicacion.estadoVendida => 'No tenés publicaciones vendidas.',
              Publicacion.estadoBloqueada =>
                'No tenés publicaciones bloqueadas.',
              _ => 'Publicá lo que producís',
            },
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (estado == null) ...[
            const SizedBox(height: 6),
            const Text(
              'Cargá el producto, el precio y unas fotos. Los compradores de '
              'la zona lo van a ver en el marketplace.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.texto2, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({
    super.key,
    required this.publicacion,
    required this.ocupada,
    required this.alAbrir,
    required this.alEditar,
    required this.alCambiarEstado,
  });

  final Publicacion publicacion;
  final bool ocupada;
  final VoidCallback alAbrir;
  final VoidCallback alEditar;
  final ValueChanged<String> alCambiarEstado;

  @override
  Widget build(BuildContext context) {
    final p = publicacion;
    final chip = chipEstado(p.estado);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alAbrir,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Miniatura(publicacion: p),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: chip.fondo,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            chip.texto,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: chip.color,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.titulo,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.tinta,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatearPrecio(p.precio)} por ${p.unidad} · '
                          '${p.stock > 0 ? 'Stock: ${formatearCantidad(p.stock.toDouble())}' : 'Sin stock'}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.texto2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (p.pausadaSinStock)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Se pausó automáticamente por falta de stock. Al '
                    'reponerlo vuelve a estar activa.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF92400E)),
                  ),
                ),
              if (p.estaBloqueada)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: AvisoError(
                    'La bloqueó un administrador.'
                    '${p.motivoBloqueo == null ? '' : ' Motivo: ${p.motivoBloqueo}'}',
                  ),
                )
              else ...[
                const SizedBox(height: 6),
                AccionesPublicacion(
                  publicacion: p,
                  ocupada: ocupada,
                  alEditar: alEditar,
                  alCambiarEstado: alCambiarEstado,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// La portada, o el ícono de la categoría si no tiene fotos.
class _Miniatura extends StatelessWidget {
  const _Miniatura({required this.publicacion});

  final Publicacion publicacion;

  @override
  Widget build(BuildContext context) {
    final estilo = estiloCategoria(publicacion.categoria?.nombre);
    final sinFoto = DecoratedBox(
      decoration: BoxDecoration(gradient: estilo.degrade),
      child: Icon(estilo.icono, color: estilo.color.withValues(alpha: 0.6)),
    );
    final url = publicacion.portadaUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: 84,
        child: url == null
            ? sinFoto
            : Image.network(
                url,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => sinFoto,
              ),
      ),
    );
  }
}
