import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/perfil_productor.dart';
import '../../models/publicacion.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/estrellas.dart';
import '../../widgets/publicacion_card.dart';
import '../auth/login_screen.dart';
import '../perfil/perfil_screen.dart' show iniciales;
import '../publicaciones/publicacion_detail_screen.dart';

/// El perfil público de un productor (KAN-327), como el de la web (KAN-262):
/// quién es, sus reseñas y sus publicaciones activas, de a páginas. De dónde
/// es, solo la localidad: nunca la ubicación exacta.
class PerfilProductorScreen extends StatefulWidget {
  const PerfilProductorScreen({
    super.key,
    required this.id,
    this.servicio,
    this.usuario,
    this.auth,
  });

  final int id;
  final PublicacionesService? servicio;
  final Usuario? usuario;
  final AuthService? auth;

  @override
  State<PerfilProductorScreen> createState() => _PerfilProductorScreenState();
}

class _PerfilProductorScreenState extends State<PerfilProductorScreen> {
  late final PublicacionesService _servicio =
      widget.servicio ?? PublicacionesService();
  final _scroll = ScrollController();

  PerfilProductor? _perfil;
  List<Publicacion> _publicaciones = [];
  int _pagina = 0;
  int _ultimaPagina = 1;
  String? _error;
  bool _cargandoMas = false;
  String? _errorMas;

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
    setState(() {
      _error = null;
      _errorMas = null;
    });
    try {
      final perfil = await _servicio.productor(widget.id);
      if (!mounted) return;
      setState(() {
        _perfil = perfil;
        _publicaciones = perfil.publicaciones.publicaciones;
        _pagina = perfil.publicaciones.pagina;
        _ultimaPagina = perfil.publicaciones.ultimaPagina;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _alDesplazar());
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on NoEncontrado {
      if (mounted) {
        setState(() => _error = 'Este productor ya no está en AgroConnect.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _cargarMas() async {
    if (_cargandoMas || _errorMas != null || _pagina >= _ultimaPagina) return;
    setState(() => _cargandoMas = true);
    try {
      final perfil = await _servicio.productor(widget.id, pagina: _pagina + 1);
      if (!mounted) return;
      final ya = {for (final p in _publicaciones) p.id};
      setState(() {
        _publicaciones = [
          ..._publicaciones,
          ...perfil.publicaciones.publicaciones.where(
            (p) => !ya.contains(p.id),
          ),
        ];
        _pagina = perfil.publicaciones.pagina;
        _ultimaPagina = perfil.publicaciones.ultimaPagina;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _alDesplazar());
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMas = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoMas = false);
    }
  }

  void _alDesplazar() {
    if (!mounted || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 400) _cargarMas();
  }

  void _abrir(Publicacion publicacion) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicacionDetailScreen(
          id: publicacion.id,
          inicial: publicacion,
          servicio: _servicio,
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
    final perfil = _perfil;
    return Scaffold(
      appBar: AppBar(title: const Text('Productor')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (_error != null)
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList.list(
                  children: [
                    AvisoError(_error!),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _cargar,
                        child: const Text('Reintentar'),
                      ),
                    ),
                  ],
                ),
              )
            else if (perfil == null)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
            if (perfil != null) ..._contenido(perfil),
          ],
        ),
      ),
    );
  }

  List<Widget> _contenido(PerfilProductor perfil) {
    final total = perfil.publicaciones.total;
    return [
      SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverList.list(
          children: [
            _Cabecera(perfil: perfil),
            const SizedBox(height: 20),
            Text(
              'Publicaciones activas ($total)',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_publicaciones.isEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '${perfil.productor.nombre} no tiene publicaciones activas en '
                'este momento.',
                style: const TextStyle(color: AppColors.texto2),
              ),
            ],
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
              itemBuilder: (_, i) => PublicacionCard(
                publicacion: _publicaciones[i],
                alTocar: () => _abrir(_publicaciones[i]),
              ),
            );
          },
        ),
      ),
      SliverToBoxAdapter(child: _pie()),
    ];
  }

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

class _Cabecera extends StatelessWidget {
  const _Cabecera({required this.perfil});

  final PerfilProductor perfil;

  @override
  Widget build(BuildContext context) {
    final p = perfil.productor;
    final promedio = perfil.promedio;
    final n = perfil.cantidadResenas;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.azulProfundo,
                  child: Text(
                    iniciales(p.nombre),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.nombre,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (p.esSocio) ...[
                        const SizedBox(height: 4),
                        const InsigniaSocio(completa: true),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (p.localidad != null)
              _Dato(icono: LucideIcons.mapPin, texto: p.localidad!),
            if (perfil.desde != null)
              _Dato(
                icono: LucideIcons.calendar,
                texto: 'En AgroConnect desde ${formatearMes(perfil.desde!)}',
              ),
            const SizedBox(height: 6),
            if (promedio == null)
              const Text(
                'Sin reseñas todavía',
                style: TextStyle(color: AppColors.texto2),
              )
            else
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Estrellas(valor: promedio),
                  Text(
                    '${formatearPuntuacion(promedio)} · '
                    '$n ${n == 1 ? 'reseña' : 'reseñas'} en sus publicaciones',
                    style: const TextStyle(color: AppColors.texto2),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({required this.icono, required this.texto});

  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icono, size: 16, color: AppColors.azulProfundo),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texto, style: const TextStyle(color: AppColors.texto2)),
          ),
        ],
      ),
    );
  }
}
