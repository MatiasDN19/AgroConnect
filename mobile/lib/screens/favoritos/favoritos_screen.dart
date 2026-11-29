import 'package:material_ui/material_ui.dart';

import '../../models/publicacion.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/boton_favorito.dart';
import '../../widgets/publicacion_card.dart';
import '../auth/login_screen.dart';
import '../publicaciones/publicacion_detail_screen.dart';

/// Las que ya no se pueden comprar se muestran igual, más apagadas y con una
/// etiqueta (el mismo criterio que la web). "Pausada" a secas, como en el
/// detalle: "Pausada por el productor" no entra en una tarjeta del celular.
const etiquetasNoDisponible = {
  'pausada': 'Pausada',
  'vendida': 'Vendida',
  'bloqueada': 'Ya no disponible',
};

/// "Mis favoritos" (KAN-191), como la de la web (KAN-188): las publicaciones
/// guardadas con la misma tarjeta del inicio, de a páginas. El corazón de
/// cada una la saca de la lista, con "Deshacer" por si fue sin querer.
class FavoritosScreen extends StatefulWidget {
  const FavoritosScreen({
    super.key,
    this.servicio,
    this.usuarioId,
    this.emailVerificado = true,
    this.auth,
  });

  final PublicacionesService? servicio;
  final int? usuarioId;
  final bool emailVerificado;

  /// Para volver al login si se venció la sesión.
  final AuthService? auth;

  @override
  State<FavoritosScreen> createState() => _FavoritosScreenState();
}

class _FavoritosScreenState extends State<FavoritosScreen> {
  late final PublicacionesService _servicio =
      widget.servicio ?? PublicacionesService();
  final _scroll = ScrollController();

  List<Publicacion> _publicaciones = [];
  int _total = 0;
  int _porPagina = 12;
  bool _cargando = true;
  String? _error;
  bool _cargandoMas = false;
  String? _errorMas;

  /// Número del último pedido de la lista: si se recargó mientras llegaba
  /// una página vieja, esa respuesta se descarta.
  int _pedido = 0;

  bool get _hayMas => _publicaciones.length < _total;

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

  /// La primera página. Al recargar, la lista vieja se sigue viendo hasta
  /// que llega la nueva.
  Future<void> _cargar() async {
    final pedido = ++_pedido;
    setState(() {
      _error = null;
      _errorMas = null;
    });
    try {
      final pagina = await _servicio.favoritos();
      if (mounted && pedido == _pedido) {
        setState(() {
          _publicaciones = pagina.publicaciones;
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
  /// lista y no por la última página pedida: si se sacaron favoritos, las de
  /// más abajo se corrieron hacia arriba en el servidor y, pidiendo la
  /// página siguiente sin más, alguna quedaría salteada.
  Future<void> _cargarMas() async {
    if (_cargando || _cargandoMas || _errorMas != null || !_hayMas) return;
    final pedido = _pedido;
    setState(() => _cargandoMas = true);
    try {
      final pagina = await _servicio.favoritos(
        pagina: _publicaciones.length ~/ _porPagina + 1,
      );
      if (mounted && pedido == _pedido) {
        final ya = {for (final p in _publicaciones) p.id};
        setState(() {
          _publicaciones = [
            ..._publicaciones,
            ...pagina.publicaciones.where((p) => !ya.contains(p.id)),
          ];
          // Si no trajo ninguna nueva, no hay más (evita pedir sin fin).
          _total = pagina.publicaciones.any((p) => !ya.contains(p.id))
              ? pagina.total
              : _publicaciones.length;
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

  /// La saca de la lista al toque y, cuando el servidor confirma, ofrece
  /// "Deshacer". Si el servidor no la saca, vuelve a su lugar y avisa.
  Future<void> _sacar(Publicacion publicacion) async {
    final indice = _publicaciones.indexWhere((p) => p.id == publicacion.id);
    if (indice < 0) return;
    final avisos = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    setState(() {
      _publicaciones = [..._publicaciones]..removeAt(indice);
      _total--;
    });
    try {
      await _servicio.sacarFavorito(publicacion.id);
    } on ApiException catch (e) {
      if (mounted) setState(() => _volverAPoner(publicacion, indice));
      avisos.showSnackBar(SnackBar(content: Text(e.mensaje)));
      return;
    }
    avisos.showSnackBar(
      SnackBar(
        content: Text('Sacaste "${publicacion.titulo}" de tus favoritos.'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () => _deshacer(publicacion, indice),
        ),
      ),
    );
  }

  Future<void> _deshacer(Publicacion publicacion, int indice) async {
    if (!mounted) return;
    final avisos = ScaffoldMessenger.of(context);
    setState(() => _volverAPoner(publicacion, indice));
    try {
      await _servicio.guardarFavorito(publicacion.id);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _publicaciones = [
            for (final p in _publicaciones)
              if (p.id != publicacion.id) p,
          ];
          _total--;
        });
      }
      avisos.showSnackBar(SnackBar(content: Text(e.mensaje)));
    }
  }

  void _volverAPoner(Publicacion publicacion, int indice) {
    if (_publicaciones.any((p) => p.id == publicacion.id)) return;
    _publicaciones = [..._publicaciones]
      ..insert(indice.clamp(0, _publicaciones.length), publicacion);
    _total++;
  }

  /// Abre el detalle. Si ahí la sacó (o la volvió a guardar), al volver se
  /// recarga la lista para que coincida con el servidor.
  Future<void> _abrir(Publicacion publicacion) async {
    var cambio = false;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicacionDetailScreen(
          id: publicacion.id,
          inicial: publicacion,
          servicio: _servicio,
          usuarioId: widget.usuarioId,
          emailVerificado: widget.emailVerificado,
          auth: widget.auth,
          alCambiarFavorito: (_) => cambio = true,
        ),
      ),
    );
    if (cambio && mounted) _cargar();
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
      appBar: AppBar(title: const Text('Mis favoritos')),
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
    if (_error != null && _publicaciones.isEmpty) {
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
    if (_publicaciones.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _SinFavoritos(alVolver: () => Navigator.of(context).pop()),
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
            Text(
              _total == 1
                  ? '1 publicación guardada'
                  : '$_total publicaciones guardadas',
              style: const TextStyle(color: AppColors.texto2),
            ),
          ],
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverLayoutBuilder(
          builder: (context, restricciones) {
            final ancho = (restricciones.crossAxisExtent - 12) / 2;
            return SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: PublicacionCard.alto(context, ancho),
              ),
              itemCount: _publicaciones.length,
              itemBuilder: (_, i) {
                final p = _publicaciones[i];
                return _Favorito(
                  key: ValueKey(p.id),
                  publicacion: p,
                  altoFoto: ancho * 3 / 4,
                  alTocar: () => _abrir(p),
                  alSacar: () => _sacar(p),
                );
              },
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

/// Una tarjeta de la lista con el corazón para sacarla y, si ya no está
/// disponible, apagada y con su etiqueta sobre la foto.
class _Favorito extends StatelessWidget {
  const _Favorito({
    super.key,
    required this.publicacion,
    required this.altoFoto,
    required this.alTocar,
    required this.alSacar,
  });

  final Publicacion publicacion;
  final double altoFoto;
  final VoidCallback alTocar;
  final VoidCallback alSacar;

  @override
  Widget build(BuildContext context) {
    final etiqueta = etiquetasNoDisponible[publicacion.estado];
    final tarjeta = PublicacionCard(publicacion: publicacion, alTocar: alTocar);

    return Stack(
      children: [
        Positioned.fill(
          child: etiqueta == null
              ? tarjeta
              : Opacity(opacity: 0.6, child: tarjeta),
        ),
        if (etiqueta != null)
          Positioned(
            left: 8,
            right: 8,
            top: altoFoto - 34,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xCC0F172A), // slate-900 al 80 %
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: 8,
          right: 8,
          child: BotonFavorito(activo: true, alTocar: alSacar, chico: true),
        ),
      ],
    );
  }
}

class _SinFavoritos extends StatelessWidget {
  const _SinFavoritos({required this.alVolver});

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
              color: Color(0xFFFFF1F2), // rose-50
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.favorite_border_rounded,
              color: BotonFavorito.rosa,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Todavía no guardaste publicaciones.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.tinta,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tocá el corazón en una publicación para tenerla a mano acá.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.texto2),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: alVolver,
            child: const Text('Ir al inicio'),
          ),
        ],
      ),
    );
  }
}
