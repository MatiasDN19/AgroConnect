import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/categoria.dart';
import '../../models/publicacion.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/categorias.dart';
import '../../utils/formato.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/categoria_chip.dart';
import '../../widgets/publicacion_card.dart';
import '../auth/login_screen.dart';
import '../publicaciones/publicacion_detail_screen.dart';

/// Inicio del marketplace (KAN-233), equivalente al de la web (KAN-211):
/// saludo según el rol, buscador, categorías, lo que pide el Plan Nutrir
/// (productores), sugeridos y el catálogo. Se actualiza tirando hacia abajo.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.usuario, this.auth, this.servicio});

  /// Si viene del login ya se conoce; con una sesión guardada se pide a la API.
  final Usuario? usuario;
  final AuthService? auth;
  final PublicacionesService? servicio;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AuthService _auth = widget.auth ?? AuthService();
  late final PublicacionesService _servicio =
      widget.servicio ?? PublicacionesService();
  final _busqueda = TextEditingController();

  late Usuario? _usuario = widget.usuario;
  List<Categoria> _categorias = [];
  List<Publicacion> _publicaciones = [];
  List<Publicacion> _sugeridas = [];
  List<DemandaPlanNutrir> _demanda = [];
  int? _categoriaId;
  bool _cargando = true;
  bool _cargandoCatalogo = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  /// Todo el inicio. Si falla algo secundario (sugeridos, Plan Nutrir,
  /// categorías), esa sección no se muestra; si falla el catálogo, se avisa.
  Future<void> _cargarTodo() async {
    setState(() {
      _cargando = _publicaciones.isEmpty;
      _error = null;
    });
    try {
      final usuario = _usuario ?? await _auth.usuarioActual();
      final resultados = await Future.wait<Object>([
        _servicio.listar(categoriaId: _categoriaId),
        _servicio.categorias().catchError((Object _) => <Categoria>[]),
        _servicio.sugeridas().catchError((Object _) => <Publicacion>[]),
        if (usuario.esProductor)
          _servicio.demandaPlanNutrir().catchError(
            (Object _) => <DemandaPlanNutrir>[],
          ),
      ]);
      if (!mounted) return;
      setState(() {
        _usuario = usuario;
        _publicaciones = resultados[0] as List<Publicacion>;
        _categorias = resultados[1] as List<Categoria>;
        _sugeridas = resultados[2] as List<Publicacion>;
        _demanda = resultados.length > 3
            ? resultados[3] as List<DemandaPlanNutrir>
            : [];
      });
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirCategoria(int? id) async {
    if (id == _categoriaId) return;
    setState(() {
      _categoriaId = id;
      _cargandoCatalogo = true;
      _error = null;
    });
    try {
      final lista = await _servicio.listar(categoriaId: id);
      if (mounted) setState(() => _publicaciones = lista);
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoCatalogo = false);
    }
  }

  void _abrir(Publicacion publicacion) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicacionDetailScreen(
          id: publicacion.id,
          inicial: publicacion,
          servicio: _servicio,
        ),
      ),
    );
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
    final buscando = _busqueda.text.trim().isNotEmpty;
    final catalogo = filtrar(_publicaciones, _busqueda.text);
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
            // Siempre se puede tirar para actualizar, aunque haya poco.
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _BarraSuperior(
                  usuario: usuario,
                  alCerrarSesion: _cerrarSesion,
                ),
              ),
              if (usuario != null)
                SliverToBoxAdapter(child: _BannerBienvenida(usuario: usuario)),
              SliverToBoxAdapter(
                child: _Buscador(
                  controller: _busqueda,
                  alCambiar: () => setState(() {}),
                ),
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
                SliverToBoxAdapter(child: _PlanNutrir(demanda: _demanda)),
              if (_sugeridas.isNotEmpty && !buscando && _categoriaId == null)
                SliverToBoxAdapter(
                  child: _Sugeridos(sugeridas: _sugeridas, alAbrir: _abrir),
                ),
              SliverToBoxAdapter(
                child: _TituloCatalogo(
                  titulo: categoria?.nombre ?? 'Todas las publicaciones',
                  cantidad: _cargando || _error != null
                      ? null
                      : catalogo.length,
                ),
              ),
              ..._catalogo(catalogo, buscando),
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

  List<Widget> _catalogo(List<Publicacion> catalogo, bool buscando) {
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
                ? 'No encontramos publicaciones con “${_busqueda.text.trim()}”.'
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
    ];
  }
}

class _BarraSuperior extends StatelessWidget {
  const _BarraSuperior({required this.usuario, required this.alCerrarSesion});

  final Usuario? usuario;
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
          Text('AgroConnect', style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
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
              ],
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
                        _iniciales(u.nombre),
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

  static String _iniciales(String nombre) {
    final partes = nombre.trim().split(RegExp(r'\s+'));
    final letras = partes.take(2).map((p) => p.isEmpty ? '' : p[0]).join();
    return letras.toUpperCase();
  }
}

class _BannerBienvenida extends StatelessWidget {
  const _BannerBienvenida({required this.usuario});

  final Usuario usuario;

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
          height: 104,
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
  const _PlanNutrir({required this.demanda});

  final List<DemandaPlanNutrir> demanda;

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
