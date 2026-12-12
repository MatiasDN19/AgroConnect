import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/categoria.dart';
import '../../models/publicacion.dart';
import '../../models/usuario.dart';
import '../../services/alertas_service.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../services/solicitudes_compra_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/categorias.dart';
import '../../utils/formato.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/campanita.dart';
import '../../widgets/categoria_chip.dart';
import '../../widgets/publicacion_card.dart';
import '../alertas/alertas_screen.dart';
import '../auth/login_screen.dart';
import '../auth/verificar_email_screen.dart';
import '../favoritos/favoritos_screen.dart';
import '../perfil/perfil_screen.dart';
import '../publicaciones/mis_publicaciones_screen.dart';
import '../publicaciones/publicacion_detail_screen.dart';
import '../publicaciones/publicacion_form_screen.dart';
import '../solicitudes/mis_solicitudes_screen.dart';
import '../solicitudes/solicitudes_recibidas_screen.dart';

/// Cuánto espera el buscador a que se deje de escribir antes de buscar (como
/// el de la web): así no se manda un pedido por cada letra.
const esperaBusqueda = Duration(milliseconds: 400);

/// Inicio del marketplace (KAN-233), equivalente al de la web (KAN-211):
/// saludo según el rol, buscador, categorías, lo que pide el Plan Nutrir
/// (productores), sugeridos y el catálogo. Se actualiza tirando hacia abajo.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.usuario,
    this.auth,
    this.servicio,
    this.alertas,
    this.solicitudes,
  });

  /// Si viene del login ya se conoce; con una sesión guardada se pide a la API.
  final Usuario? usuario;
  final AuthService? auth;
  final PublicacionesService? servicio;
  final AlertasService? alertas;
  final SolicitudesCompraService? solicitudes;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final AuthService _auth = widget.auth ?? AuthService();
  late final AlertasService _alertas = widget.alertas ?? AlertasService();

  late final SolicitudesCompraService _solicitudes =
      widget.solicitudes ?? SolicitudesCompraService();

  /// El número del globito de la campanita (KAN-138).
  int _noLeidas = 0;

  /// Solicitudes por responder, para el globito del menú (KAN-334).
  int _pendientes = 0;
  late final PublicacionesService _servicio =
      widget.servicio ?? PublicacionesService();
  final _busqueda = TextEditingController();
  final _scroll = ScrollController();

  Timer? _espera;

  /// Número del último pedido del catálogo. Si llega tarde la respuesta de
  /// uno anterior (ej. "tom" después de "tomate"), se descarta.
  int _pedido = 0;

  late Usuario? _usuario = widget.usuario;
  List<Categoria> _categorias = [];
  List<Publicacion> _sugeridas = [];
  List<DemandaPlanNutrir> _demanda = [];
  int? _categoriaId;
  String _textoBuscado = '';

  /// Si el catálogo va por cercanía (KAN-175) en vez de por fecha.
  bool _porCercania = false;
  ({double lat, double lng})? get _cerca =>
      _porCercania ? _usuario?.ubicacion : null;

  // El catálogo, de a páginas (KAN-309).
  List<Publicacion> _publicaciones = [];
  int _pagina = 0;
  int _ultimaPagina = 1;
  int _total = 0;

  bool _cargando = true;
  bool _cargandoCatalogo = false;
  bool _cargandoMas = false;
  String? _error;
  String? _errorMas;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_alDesplazar);
    WidgetsBinding.instance.addObserver(this);
    _cargarTodo();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _espera?.cancel();
    _scroll.dispose();
    _busqueda.dispose();
    super.dispose();
  }

  /// Al volver a la app (estaba en segundo plano), los globitos se ponen al
  /// día: mientras tanto pudo llegar una notificación o una solicitud.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) _actualizarContadores();
  }

  /// Los números de la barra: notificaciones sin leer y, para el productor,
  /// solicitudes por responder. Se piden al abrir el inicio, al
  /// tirar para actualizar, al volver de otra pantalla y al volver a la app
  /// (no cada tantos segundos como la web: en el celular gasta batería y
  /// datos). Si fallan, quedan como estaban: no es para avisar.
  void _actualizarContadores() {
    _actualizarNoLeidas();
    if (_usuario?.esProductor ?? false) _actualizarPendientes();
  }

  Future<void> _actualizarPendientes() async {
    try {
      final cantidad = await _solicitudes.cantidadPendientes();
      if (mounted) setState(() => _pendientes = cantidad);
    } on ApiException {
      // Igual que las notificaciones.
    }
  }

  Future<void> _actualizarNoLeidas() async {
    try {
      final cantidad = await _alertas.cantidadNoLeidas();
      if (mounted) setState(() => _noLeidas = cantidad);
    } on ApiException {
      // Sin conexión o sesión vencida: lo resuelve la carga del inicio.
    }
  }

  void _abrirAlertas() =>
      _irA(AlertasScreen(servicio: _alertas, usuario: _usuario, auth: _auth));

  /// Abre [pantalla] y, al volver, actualiza los globitos.
  Future<void> _irA(Widget pantalla) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => pantalla));
    if (mounted) _actualizarContadores();
  }

  /// Todo el inicio (al abrir y al tirar para actualizar). Si falla algo
  /// secundario (sugeridos, Plan Nutrir), esa sección no se muestra; si falla
  /// el catálogo, se avisa.
  Future<void> _cargarTodo() async {
    final pedido = ++_pedido;
    _actualizarContadores();
    setState(() {
      _cargando = _publicaciones.isEmpty;
      _error = null;
      _errorMas = null;
    });
    try {
      final usuario = _usuario ?? await _auth.usuarioActual();
      final resultados = await Future.wait<Object>([
        _servicio.listar(
          categoriaId: _categoriaId,
          busqueda: _textoBuscado,
          cerca: _cerca,
        ),
        _servicio.sugeridas().catchError((Object _) => <Publicacion>[]),
        if (usuario.esProductor)
          _servicio.demandaPlanNutrir().catchError(
            (Object _) => <DemandaPlanNutrir>[],
          ),
      ]);
      if (!mounted) return;
      // Recién ahora se sabe si es productor (con la sesión guardada).
      if (_usuario == null && usuario.esProductor) _actualizarPendientes();
      setState(() {
        _usuario = usuario;
        _sugeridas = resultados[1] as List<Publicacion>;
        _demanda = resultados.length > 2
            ? resultados[2] as List<DemandaPlanNutrir>
            : [];
        if (pedido == _pedido) {
          _aplicar(resultados[0] as PaginaPublicaciones, reemplazar: true);
        }
      });
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted && pedido == _pedido) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// El catálogo desde la primera página (al cambiar la categoría o buscar).
  Future<void> _recargarCatalogo() async {
    final pedido = ++_pedido;
    setState(() {
      _cargandoCatalogo = true;
      _error = null;
      _errorMas = null;
    });
    try {
      final pagina = await _servicio.listar(
        categoriaId: _categoriaId,
        busqueda: _textoBuscado,
        cerca: _cerca,
      );
      if (mounted && pedido == _pedido) {
        setState(() => _aplicar(pagina, reemplazar: true));
      }
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted && pedido == _pedido) setState(() => _error = e.mensaje);
    } finally {
      if (mounted && pedido == _pedido) {
        setState(() => _cargandoCatalogo = false);
      }
    }
  }

  /// La página siguiente, sumada abajo ("scroll infinito").
  Future<void> _cargarMas() async {
    if (_cargando ||
        _cargandoCatalogo ||
        _cargandoMas ||
        _errorMas != null ||
        _pagina >= _ultimaPagina) {
      return;
    }
    final pedido = _pedido;
    setState(() => _cargandoMas = true);
    try {
      final pagina = await _servicio.listar(
        pagina: _pagina + 1,
        categoriaId: _categoriaId,
        busqueda: _textoBuscado,
        cerca: _cerca,
      );
      if (mounted && pedido == _pedido) {
        setState(() => _aplicar(pagina, reemplazar: false));
      }
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted && pedido == _pedido) setState(() => _errorMas = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoMas = false);
    }
  }

  void _aplicar(PaginaPublicaciones pagina, {required bool reemplazar}) {
    if (reemplazar) {
      _publicaciones = pagina.publicaciones;
    } else {
      // Si entró una publicación nueva mientras tanto, la página siguiente
      // puede repetir alguna: se evitan duplicados.
      final ya = {for (final p in _publicaciones) p.id};
      _publicaciones = [
        ..._publicaciones,
        ...pagina.publicaciones.where((p) => !ya.contains(p.id)),
      ];
    }
    _pagina = pagina.pagina;
    _ultimaPagina = pagina.ultimaPagina;
    _total = pagina.total;
    if (pagina.categorias.isNotEmpty) _categorias = pagina.categorias;
    // Si lo cargado no llega a llenar la pantalla, no hay "scroll" que pida
    // la siguiente: se pide sola.
    WidgetsBinding.instance.addPostFrameCallback((_) => _alDesplazar());
  }

  /// Cerca del final del catálogo, pide la página siguiente.
  void _alDesplazar() {
    if (!mounted || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 400) _cargarMas();
  }

  void _alEscribir() {
    setState(() {}); // la X para borrar aparece o se va
    _espera?.cancel();
    _espera = Timer(esperaBusqueda, () {
      final texto = _busqueda.text.trim();
      if (texto == _textoBuscado) return;
      _textoBuscado = texto;
      _recargarCatalogo();
    });
  }

  void _elegirCategoria(int? id) {
    if (id == _categoriaId) return;
    _categoriaId = id;
    _recargarCatalogo();
  }

  void _ordenar({required bool porCercania}) {
    if (porCercania == _porCercania) return;
    _porCercania = porCercania;
    _recargarCatalogo();
  }

  void _abrir(Publicacion publicacion) {
    _irA(
      PublicacionDetailScreen(
        id: publicacion.id,
        inicial: publicacion,
        servicio: _servicio,
        usuario: _usuario,
        auth: _auth,
      ),
    );
  }

  /// "Nueva publicación" (KAN-97). Desde el Plan Nutrir, con el producto que
  /// piden ya completado. Al publicar, el catálogo se actualiza.
  Future<void> _publicar([DemandaPlanNutrir? demanda]) async {
    final nueva = await Navigator.of(context).push(
      MaterialPageRoute<Publicacion>(
        builder: (_) => PublicacionFormScreen(
          precarga: demanda,
          servicio: _servicio,
          usuario: _usuario,
          auth: _auth,
        ),
      ),
    );
    if (!mounted || nueva == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('¡Listo! Publicaste “${nueva.titulo}”.'),
          action: SnackBarAction(label: 'Ver', onPressed: () => _abrir(nueva)),
          persist: false, // con una acción, si no, queda fijo
        ),
      );
    _cargarTodo();
  }

  /// Al volver se actualiza el catálogo: pudo pausar o editar alguna.
  Future<void> _abrirMisPublicaciones() async {
    await _irA(
      MisPublicacionesScreen(
        servicio: _servicio,
        usuario: _usuario,
        auth: _auth,
      ),
    );
    if (mounted) _cargarTodo();
  }

  void _abrirFavoritos() {
    _irA(FavoritosScreen(servicio: _servicio, usuario: _usuario, auth: _auth));
  }

  void _abrirMisSolicitudes() {
    _irA(MisSolicitudesScreen(usuario: _usuario, auth: _auth));
  }

  void _abrirSolicitudes() {
    _irA(SolicitudesRecibidasScreen(usuario: _usuario, auth: _auth));
  }

  void _abrirPerfil() {
    final usuario = _usuario;
    if (usuario == null) return;
    _irA(
      PerfilScreen(
        usuario: usuario,
        auth: _auth,
        alCambiar: (nuevo) => setState(() => _usuario = nuevo),
        alCerrarSesion: _cerrarSesion,
        alEliminarCuenta: _cuentaEliminada,
      ),
    );
  }

  void _verificarEmail() {
    final usuario = _usuario;
    if (usuario == null) return;
    _irA(
      VerificarEmailScreen(
        usuario: usuario,
        auth: _auth,
        alSeguir: (context, nuevo) {
          setState(() => _usuario = nuevo);
          Navigator.of(context).pop();
        },
      ),
    );
  }

  /// La cuenta ya no existe (y el token se borró): al login, avisando.
  void _cuentaEliminada() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tu cuenta y tus datos fueron eliminados.')),
    );
    _irAlLogin();
  }

  Future<void> _cerrarSesion() async {
    await _auth.cerrarSesion();
    if (mounted) _irAlLogin();
  }

  void _irAlLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      rutaAuth(LoginScreen(auth: widget.auth)),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final usuario = _usuario;
    final buscando = _textoBuscado.isNotEmpty;
    final categoria = _categorias
        .where((c) => c.id == _categoriaId)
        .firstOrNull;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _cargarTodo,
          color: AppColors.azulProfundo,
          child: CustomScrollView(
            controller: _scroll,
            // Siempre se puede tirar para actualizar, aunque haya poco.
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _BarraSuperior(
                  usuario: usuario,
                  alAbrirPerfil: _abrirPerfil,
                  alAbrirFavoritos: _abrirFavoritos,
                  alAbrirMisPublicaciones: _abrirMisPublicaciones,
                  alAbrirSolicitudes: _abrirSolicitudes,
                  alAbrirMisSolicitudes: _abrirMisSolicitudes,
                  noLeidas: _noLeidas,
                  pendientes: _pendientes,
                  alAbrirAlertas: _abrirAlertas,
                  alCerrarSesion: _cerrarSesion,
                ),
              ),
              if (usuario != null && !usuario.emailVerificado)
                SliverToBoxAdapter(
                  child: _AvisoEmail(alTocar: _verificarEmail),
                ),
              if (usuario != null)
                SliverToBoxAdapter(
                  child: _BannerBienvenida(
                    usuario: usuario,
                    alPublicar: _publicar,
                  ),
                ),
              SliverToBoxAdapter(
                child: _Buscador(controller: _busqueda, alCambiar: _alEscribir),
              ),
              if (_categorias.isNotEmpty)
                SliverToBoxAdapter(
                  child: _Categorias(
                    categorias: _categorias,
                    elegida: _categoriaId,
                    alElegir: _elegirCategoria,
                  ),
                ),
              if (_demanda.isNotEmpty && !buscando && _categoriaId == null)
                SliverToBoxAdapter(
                  child: _PlanNutrir(demanda: _demanda, alPublicar: _publicar),
                ),
              if (_sugeridas.isNotEmpty && !buscando && _categoriaId == null)
                SliverToBoxAdapter(
                  child: _Sugeridos(sugeridas: _sugeridas, alAbrir: _abrir),
                ),
              SliverToBoxAdapter(
                child: _TituloCatalogo(
                  titulo: categoria?.nombre ?? 'Todas las publicaciones',
                  cantidad: _cargando || _cargandoCatalogo || _error != null
                      ? null
                      : _total,
                ),
              ),
              // Solo con la ubicación cargada en el perfil.
              if (usuario?.ubicacion != null)
                SliverToBoxAdapter(
                  child: _Orden(
                    porCercania: _porCercania,
                    alElegir: (cerca) => _ordenar(porCercania: cerca),
                  ),
                ),
              ..._catalogo(buscando),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 24 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _catalogo(bool buscando) {
    final catalogo = _publicaciones;
    if (_cargando || _cargandoCatalogo) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (_error != null) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                AvisoError(_error!),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _cargarTodo,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    if (catalogo.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _SinResultados(
            texto: buscando
                ? 'No encontramos publicaciones con “$_textoBuscado”.'
                : 'Todavía no hay publicaciones acá.',
          ),
        ),
      ];
    }

    return [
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
              itemCount: catalogo.length,
              itemBuilder: (_, i) => PublicacionCard(
                publicacion: catalogo[i],
                alTocar: () => _abrir(catalogo[i]),
              ),
            );
          },
        ),
      ),
      SliverToBoxAdapter(child: _pieCatalogo()),
    ];
  }

  /// Debajo del catálogo: cargando la página siguiente, el error de esa
  /// página con "Reintentar", o el aviso de que no hay más.
  Widget _pieCatalogo() {
    if (_cargandoMas) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_errorMas != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
    if (_pagina > 1 && _pagina >= _ultimaPagina) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'Estas son todas las publicaciones.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.texto2),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _BarraSuperior extends StatelessWidget {
  const _BarraSuperior({
    required this.usuario,
    required this.alAbrirPerfil,
    required this.alAbrirFavoritos,
    required this.alAbrirMisPublicaciones,
    required this.alAbrirSolicitudes,
    required this.alAbrirMisSolicitudes,
    required this.noLeidas,
    required this.pendientes,
    required this.alAbrirAlertas,
    required this.alCerrarSesion,
  });

  final Usuario? usuario;
  final VoidCallback alAbrirPerfil;
  final VoidCallback alAbrirFavoritos;
  final VoidCallback alAbrirMisPublicaciones;
  final VoidCallback alAbrirSolicitudes;
  final VoidCallback alAbrirMisSolicitudes;
  final int noLeidas;
  final int pendientes;
  final VoidCallback alAbrirAlertas;
  final VoidCallback alCerrarSesion;

  @override
  Widget build(BuildContext context) {
    final u = usuario;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Row(
        children: [
          Image.asset(
            'assets/images/logo.webp',
            width: 36,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: 8),
          // Con la letra agrandada, el nombre cede lugar a la campanita y al
          // menú (que no pueden achicarse).
          Expanded(
            child: Text(
              'AgroConnect',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Campanita(noLeidas: noLeidas, alTocar: alAbrirAlertas),
          // Aunque no se hayan podido cargar los datos (sin conexión), el
          // menú está, así siempre se puede cerrar la sesión.
          PopupMenuButton<void>(
            tooltip: 'Tu cuenta',
            position: PopupMenuPosition.under,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            itemBuilder: (_) => [
              if (u != null) ...[
                PopupMenuItem<void>(
                  enabled: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        u.nombre,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.tinta,
                        ),
                      ),
                      Text(
                        u.email,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.texto2,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem<void>(
                  onTap: alAbrirPerfil,
                  child: const Row(
                    children: [
                      Icon(LucideIcons.userRound, size: 20),
                      SizedBox(width: 10),
                      Text('Mi perfil'),
                    ],
                  ),
                ),
                // Publicar y recibir solicitudes, solo los productores.
                if (u.esProductor) ...[
                  PopupMenuItem<void>(
                    onTap: alAbrirMisPublicaciones,
                    child: const Row(
                      children: [
                        Icon(LucideIcons.package, size: 20),
                        SizedBox(width: 10),
                        Flexible(child: Text('Mis publicaciones')),
                      ],
                    ),
                  ),
                  PopupMenuItem<void>(
                    onTap: alAbrirSolicitudes,
                    child: Row(
                      children: [
                        const Icon(LucideIcons.inbox, size: 20),
                        const SizedBox(width: 10),
                        const Flexible(child: Text('Solicitudes')),
                        if (pendientes > 0) ...[
                          const SizedBox(width: 8),
                          // Ámbar, como en la web (KAN-276).
                          Badge(
                            backgroundColor: AppColors.ambar,
                            textColor: const Color(0xFF451A03), // amber-950
                            label: Text(
                              pendientes > 9 ? '9+' : '$pendientes',
                              semanticsLabel: '$pendientes por responder',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                // Las que mandó: todos compran menos el admin (modera).
                if (!u.esAdmin)
                  PopupMenuItem<void>(
                    onTap: alAbrirMisSolicitudes,
                    child: const Row(
                      children: [
                        Icon(LucideIcons.shoppingBag, size: 20),
                        SizedBox(width: 10),
                        Flexible(child: Text('Mis solicitudes')),
                      ],
                    ),
                  ),
              ],
              PopupMenuItem<void>(
                onTap: alAbrirFavoritos,
                child: const Row(
                  children: [
                    Icon(LucideIcons.heart, size: 20),
                    SizedBox(width: 10),
                    Text('Mis favoritos'),
                  ],
                ),
              ),
              PopupMenuItem<void>(
                onTap: alCerrarSesion,
                child: const Row(
                  children: [
                    Icon(LucideIcons.logOut, size: 20),
                    SizedBox(width: 10),
                    Text('Cerrar sesión'),
                  ],
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.azulProfundo,
                child: u == null
                    ? const Icon(LucideIcons.user, color: Colors.white)
                    : Text(
                        iniciales(u.nombre),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerBienvenida extends StatelessWidget {
  const _BannerBienvenida({required this.usuario, required this.alPublicar});

  final Usuario usuario;
  final VoidCallback alPublicar;

  @override
  Widget build(BuildContext context) {
    final bajada = usuario.esProductor
        ? 'Mirá cómo van tus publicaciones y sumá tu producción para que te encuentren los compradores de la zona.'
        : 'Encontrá productos frescos y comprale directo a los productores de la zona, sin intermediarios.';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          // Los azules más oscuros de la marca: el texto blanco chico se lee
          // bien (contraste de 5,6:1 o más).
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.azulProfundo, Color(0xFF094A7D)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${saludo()}, ${usuario.nombre.split(' ').first}',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 6),
            Text(
              bajada,
              style: const TextStyle(color: Colors.white, height: 1.4),
            ),
            if (usuario.esProductor) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: alPublicar,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ambar,
                  foregroundColor: const Color(0xFF451A03), // amber-950
                  minimumSize: const Size(0, 46),
                ),
                icon: const Icon(LucideIcons.plus, size: 20),
                label: const Text('Nueva publicación'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Buscador extends StatelessWidget {
  const _Buscador({required this.controller, required this.alCambiar});

  final TextEditingController controller;
  final VoidCallback alCambiar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: controller,
        onChanged: (_) => alCambiar(),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: '¿Qué estás buscando? Ej: tomate, miel…',
          hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
          prefixIcon: const Icon(LucideIcons.search),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Borrar la búsqueda',
                  icon: const Icon(LucideIcons.x),
                  onPressed: () {
                    controller.clear();
                    alCambiar();
                  },
                ),
        ),
      ),
    );
  }
}

class _Categorias extends StatelessWidget {
  const _Categorias({
    required this.categorias,
    required this.elegida,
    required this.alElegir,
  });

  final List<Categoria> categorias;
  final int? elegida;
  final ValueChanged<int?> alElegir;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _TituloSeccion('Categorías'),
        SizedBox(
          height: CategoriaChip.alto(context),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: [
              CategoriaChip(
                nombre: 'Todas',
                todas: true,
                elegida: elegida == null,
                alTocar: () => alElegir(null),
              ),
              for (final c in categorias)
                CategoriaChip(
                  nombre: c.nombre,
                  cantidad: c.cantidad,
                  elegida: elegida == c.id,
                  alTocar: () => alElegir(c.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanNutrir extends StatelessWidget {
  const _PlanNutrir({required this.demanda, required this.alPublicar});

  final List<DemandaPlanNutrir> demanda;
  final ValueChanged<DemandaPlanNutrir> alPublicar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Image.asset(
                    'assets/images/plan_nutrir.webp',
                    height: 32,
                    semanticLabel: 'Plan Nutrir',
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Este mes el Plan Nutrir necesita…',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          demanda.length == 1
                              ? '1 producto pedido por el Consorcio.'
                              : '${demanda.length} productos pedidos por el Consorcio.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final d in demanda)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Icon(
                        estiloCategoria(d.categoria?.nombre).icono,
                        size: 20,
                        color: estiloCategoria(d.categoria?.nombre).color,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          d.producto,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${formatearCantidad(d.cantidad)} ${d.unidad}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.exito,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Publicar ${d.producto}',
                        onPressed: () => alPublicar(d),
                        icon: const Icon(
                          LucideIcons.circlePlus,
                          size: 22,
                          color: AppColors.azulProfundo,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sugeridos extends StatelessWidget {
  const _Sugeridos({required this.sugeridas, required this.alAbrir});

  final List<Publicacion> sugeridas;
  final ValueChanged<Publicacion> alAbrir;

  @override
  Widget build(BuildContext context) {
    final ancho = 168.0;
    final alto = PublicacionCard.alto(context, ancho);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _TituloSeccion(
          'Sugeridos para vos',
          bajada: 'Elegidas a partir de lo que te interesa.',
        ),
        SizedBox(
          height: alto,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: sugeridas.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => SizedBox(
              width: ancho,
              child: PublicacionCard(
                publicacion: sugeridas[i],
                alTocar: () => alAbrir(sugeridas[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TituloSeccion extends StatelessWidget {
  const _TituloSeccion(this.titulo, {this.bajada});

  final String titulo;
  final String? bajada;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: textos.titleLarge),
          if (bajada != null) Text(bajada!, style: textos.bodySmall),
        ],
      ),
    );
  }
}

class _TituloCatalogo extends StatelessWidget {
  const _TituloCatalogo({required this.titulo, this.cantidad});

  final String titulo;
  final int? cantidad;

  @override
  Widget build(BuildContext context) {
    final n = cantidad;
    return _TituloSeccion(
      titulo,
      bajada: n == null
          ? null
          : (n == 1 ? '1 publicación' : '$n publicaciones'),
    );
  }
}

/// "Más recientes" o "Más cercanas" (KAN-175), como en la web.
class _Orden extends StatelessWidget {
  const _Orden({required this.porCercania, required this.alElegir});

  final bool porCercania;
  final ValueChanged<bool> alElegir;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Wrap(
        spacing: 8,
        children: [
          for (final (cerca, texto) in const [
            (false, 'Más recientes'),
            (true, 'Más cercanas'),
          ])
            ChoiceChip(
              label: Text(texto),
              selected: porCercania == cerca,
              onSelected: (_) => alElegir(cerca),
            ),
        ],
      ),
    );
  }
}

/// Mientras no verifique el email (KAN-330): un aviso suave que lleva a la
/// pantalla para hacerlo.
class _AvisoEmail extends StatelessWidget {
  const _AvisoEmail({required this.alTocar});

  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Material(
        color: const Color(0xFFFFFBEB), // amber-50
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFFDE68A)), // amber-200
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: const Padding(
            padding: EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(
                  LucideIcons.mailWarning,
                  size: 20,
                  color: Color(0xFFD97706), // amber-600
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Verificá tu email para publicar y solicitar compras.',
                    style: TextStyle(color: Color(0xFF451A03)), // amber-950
                  ),
                ),
                Icon(LucideIcons.chevronRight, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SinResultados extends StatelessWidget {
  const _SinResultados({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
      child: Column(
        children: [
          const Icon(LucideIcons.searchX, size: 48, color: Color(0xFF94A3B8)),
          const SizedBox(height: 8),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.texto2),
          ),
        ],
      ),
    );
  }
}
