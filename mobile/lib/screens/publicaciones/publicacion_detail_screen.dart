import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/publicacion.dart';
import '../../models/solicitud_compra.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../services/solicitudes_compra_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/categorias.dart';
import '../../utils/estado_publicacion.dart';
import '../../utils/formato.dart';
import '../../utils/whatsapp.dart';
import '../../widgets/acciones_publicacion.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/aviso_verificar_email.dart';
import '../../widgets/barra_compra.dart';
import '../../widgets/boton_favorito.dart';
import '../../widgets/hoja_denuncia.dart';
import '../../widgets/hoja_solicitud_compra.dart';
import '../../widgets/seccion_resenas.dart';
import '../../widgets/whatsapp_button.dart';
import '../productores/perfil_productor_screen.dart';
import 'publicacion_form_screen.dart';

/// Detalle de una publicación (KAN-118): galería, precio, stock, descripción
/// y el productor con su teléfono. Arranca mostrando lo que ya se sabía por
/// la tarjeta del inicio y completa el resto cuando responde la API.
///
/// Arriba a la derecha, el corazón para guardarla en favoritos (KAN-191) y
/// el menú ⋮ para denunciarla (KAN-133).
/// Abajo, una barra fija para solicitar la compra (KAN-120).
///
/// El dueño, en cambio, la puede editar (KAN-102) y cambiarle el estado
/// (KAN-107).
class PublicacionDetailScreen extends StatefulWidget {
  const PublicacionDetailScreen({
    super.key,
    required this.id,
    this.inicial,
    this.servicio,
    this.usuario,
    this.auth,
    this.solicitudes,
    this.alCambiarFavorito,
  });

  final int id;

  /// Lo que ya mostraba la tarjeta, para no arrancar con la pantalla vacía.
  final Publicacion? inicial;
  final PublicacionesService? servicio;

  /// Quién está mirando:
  /// - si es el dueño, ve su teléfono sin botones de contacto y no puede
  ///   reseñar ni comprar lo suyo;
  /// - el admin no compra (modera desde su panel), como en la web;
  /// - sin el email verificado, se le avisa antes de reseñar o comprar.
  final Usuario? usuario;
  final AuthService? auth;
  final SolicitudesCompraService? solicitudes;

  /// Avisa cuando se guardó o sacó de favoritos, ya confirmado por el
  /// servidor (así "Mis favoritos" sabe que tiene que actualizarse).
  final ValueChanged<bool>? alCambiarFavorito;

  @override
  State<PublicacionDetailScreen> createState() =>
      _PublicacionDetailScreenState();
}

class _PublicacionDetailScreenState extends State<PublicacionDetailScreen> {
  late final PublicacionesService _servicio =
      widget.servicio ?? PublicacionesService();
  late Publicacion? _publicacion = widget.inicial;
  bool _completa = false;
  String? _error;
  bool _noDisponible = false;

  /// null hasta que llega el detalle (la tarjeta del inicio no lo sabe).
  bool? _esFavorito;
  bool _guardandoFavorito = false;

  /// Lo comparten las reseñas y la barra de compra: si se verifica en uno,
  /// el otro se entera.
  late bool _emailVerificado = widget.usuario?.emailVerificado ?? true;

  /// La última solicitud de compra de quien mira (o la que acaba de mandar).
  SolicitudCompra? _miSolicitud;
  late final SolicitudesCompraService _solicitudes =
      widget.solicitudes ?? SolicitudesCompraService();

  /// Si ya la denunció: lo dice el detalle, o acaba de hacerlo acá.
  bool _yaDenuncio = false;

  bool _cambiandoEstado = false;

  int? get _usuarioId => widget.usuario?.id;

  // El título va en la barra de arriba solo cuando la galería ya se achicó al
  // bajar; con la galería abierta ya está escrito abajo, en grande.
  final _scroll = ScrollController();
  bool _galeriaAchicada = false;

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

  void _alDesplazar() {
    final altoGaleria = MediaQuery.sizeOf(context).width * 3 / 4;
    final achicada = _scroll.offset > altoGaleria - kToolbarHeight - 24;
    if (achicada != _galeriaAchicada) {
      setState(() => _galeriaAchicada = achicada);
    }
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final publicacion = await _servicio.detalle(widget.id);
      if (mounted) {
        setState(() {
          _publicacion = publicacion;
          _completa = true;
          _esFavorito = publicacion.esFavorito;
          _miSolicitud = publicacion.miSolicitud ?? _miSolicitud;
          _yaDenuncio = _yaDenuncio || publicacion.yaDenunciada;
        });
      }
    } on NoEncontrado {
      if (mounted) setState(() => _noDisponible = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  /// Cambia al toque y, si el servidor no lo guarda, vuelve a como estaba y
  /// avisa (como la web). Mientras se guarda, otro toque no hace nada.
  Future<void> _cambiarFavorito() async {
    if (_guardandoFavorito) return;
    final nuevo = !(_esFavorito ?? false);
    final avisos = ScaffoldMessenger.of(context);
    setState(() {
      _esFavorito = nuevo;
      _guardandoFavorito = true;
    });
    try {
      if (nuevo) {
        await _servicio.guardarFavorito(widget.id);
      } else {
        await _servicio.sacarFavorito(widget.id);
      }
      widget.alCambiarFavorito?.call(nuevo);
      avisos
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              nuevo
                  ? 'La guardaste en Mis favoritos.'
                  : 'La sacaste de Mis favoritos.',
            ),
          ),
        );
    } on ApiException catch (e) {
      if (mounted) setState(() => _esFavorito = !nuevo);
      avisos
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _guardandoFavorito = false);
    }
  }

  /// "Solicitar compra": sin el email verificado, primero el aviso; si no,
  /// la hoja con la cantidad y el mensaje.
  Future<void> _solicitar() async {
    final p = _publicacion;
    if (p == null) return;
    if (!_emailVerificado) {
      await _avisarVerificacion();
      return;
    }
    final resultado = await mostrarHojaSolicitud(
      context,
      publicacion: p,
      servicio: _solicitudes,
    );
    if (!mounted || resultado == null) return;
    if (resultado.sinVerificar) {
      setState(() => _emailVerificado = false);
      await _avisarVerificacion();
      return;
    }
    setState(() => _miSolicitud = resultado.solicitud);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Le mandamos tu solicitud al productor.')),
    );
  }

  /// "Denunciar publicación" (KAN-133): como solicitar, primero el aviso si
  /// falta verificar el email; si no, la hoja con el motivo.
  Future<void> _denunciar() async {
    if (!_emailVerificado) {
      await _avisarVerificacion(accion: 'denunciar una publicación');
      return;
    }
    final resultado = await mostrarHojaDenuncia(
      context,
      publicacionId: widget.id,
      servicio: _servicio,
    );
    if (!mounted || resultado == null) return;
    if (resultado.sinVerificar) {
      setState(() => _emailVerificado = false);
      await _avisarVerificacion(accion: 'denunciar una publicación');
      return;
    }
    setState(() => _yaDenuncio = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Gracias. Un administrador va a revisar tu denuncia.'),
      ),
    );
  }

  /// Denuncia el que mira la publicación de otro: no el dueño ni el admin
  /// (que modera desde su panel), como en la web.
  bool _puedeDenunciar(Publicacion p) =>
      _completa &&
      widget.usuario != null &&
      _usuarioId != p.productor.id &&
      widget.usuario?.rol != Roles.admin;

  /// El aviso de verificar el email en una hoja; se cierra solo cuando
  /// "Ya lo verifiqué" confirma que está verificado.
  Future<void> _avisarVerificacion({String accion = 'solicitar una compra'}) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: Colors.white,
        builder: (hoja) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.paddingOf(hoja).bottom,
          ),
          child: AvisoVerificarEmail(
            accion: accion,
            auth: widget.auth,
            alVerificar: () {
              setState(() => _emailVerificado = true);
              Navigator.of(hoja).pop();
            },
          ),
        ),
      );

  /// Editar y cambiar el estado: el dueño o un admin, como en la web.
  bool _puedeEditar(Publicacion p) =>
      _completa &&
      !p.estaBloqueada &&
      ((_usuarioId != null && _usuarioId == p.productor.id) ||
          widget.usuario?.rol == Roles.admin);

  Future<void> _editar() async {
    final guardada = await Navigator.of(context).push(
      MaterialPageRoute<Publicacion>(
        builder: (_) => PublicacionFormScreen(
          publicacionId: widget.id,
          servicio: _servicio,
          usuario: widget.usuario,
          auth: widget.auth,
        ),
      ),
    );
    if (!mounted || guardada == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Guardamos los cambios.')));
    _cargar();
  }

  Future<void> _cambiarEstado(Publicacion p, String estado) async {
    if (_cambiandoEstado) return;
    setState(() => _cambiandoEstado = true);
    final cambio = await cambiarEstadoPublicacion(
      context,
      publicacion: p,
      estado: estado,
      servicio: _servicio,
    );
    if (mounted && cambio) await _cargar();
    if (mounted) setState(() => _cambiandoEstado = false);
  }

  void _abrirProductor(int id) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PerfilProductorScreen(
          id: id,
          servicio: _servicio,
          usuario: widget.usuario,
          auth: widget.auth,
        ),
      ),
    );
  }

  /// La barra de compra, o null si no corresponde: al dueño y al admin no se
  /// les muestra; pausada o vendida, solo si ya había una solicitud (para
  /// ver en qué quedó), como la web.
  Widget? _barraCompra(Publicacion p) {
    if (!_completa) return null;
    final esDueno = _usuarioId == p.productor.id;
    if (esDueno || widget.usuario?.rol == Roles.admin) return null;
    if (!p.estaActiva && _miSolicitud == null) return null;
    final puedePedir =
        p.estaActiva && p.stock > 0 && !(_miSolicitud?.estaPendiente ?? false);
    return BarraCompra(
      publicacion: p,
      miSolicitud: _miSolicitud,
      alSolicitar: puedePedir ? _solicitar : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _publicacion;

    if (_noDisponible) {
      return const _Mensaje(
        icono: LucideIcons.packageX,
        texto: 'Esta publicación ya no está disponible.',
      );
    }
    if (p == null) {
      return _error == null
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _Mensaje(
              icono: LucideIcons.wifiOff,
              texto: _error!,
              alReintentar: _cargar,
            );
    }

    final textos = Theme.of(context).textTheme;
    final ancho = MediaQuery.sizeOf(context).width;

    return Scaffold(
      bottomNavigationBar: _barraCompra(p),
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: ancho * 3 / 4,
            backgroundColor: Colors.white,
            foregroundColor: AppColors.tinta,
            title: AnimatedOpacity(
              opacity: _galeriaAchicada ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: Text(
                p.titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: _Galeria(publicacion: p),
            ),
            leading: const Padding(
              padding: EdgeInsets.all(8),
              child: _BotonVolver(),
            ),
            // Como en la web, no en las publicaciones propias.
            actions: [
              if (_esFavorito != null && _usuarioId != p.productor.id)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: BotonFavorito(
                    activo: _esFavorito!,
                    alTocar: _cambiarFavorito,
                  ),
                ),
              if (_puedeDenunciar(p))
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                  child: _MenuMas(
                    yaDenuncio: _yaDenuncio,
                    alDenunciar: _denunciar,
                  ),
                ),
            ],
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverList.list(
              children: [
                _Etiquetas(publicacion: p),
                const SizedBox(height: 10),
                Text(p.titulo, style: textos.headlineSmall),
                const SizedBox(height: 10),
                _Precio(publicacion: p),
                const SizedBox(height: 6),
                _StockYResenas(publicacion: p),
                if (p.pausadaSinStock) ...[
                  const SizedBox(height: 12),
                  _AvisoSinStock(esDueno: _usuarioId == p.productor.id),
                ],
                if (p.estaBloqueada) ...[
                  const SizedBox(height: 12),
                  AvisoError(
                    'La bloqueó un administrador.'
                    '${p.motivoBloqueo == null ? '' : ' Motivo: ${p.motivoBloqueo}'}',
                  ),
                ],
                if (_puedeEditar(p)) ...[
                  const SizedBox(height: 12),
                  AccionesPublicacion(
                    publicacion: p,
                    ocupada: _cambiandoEstado,
                    alEditar: _editar,
                    alCambiarEstado: (estado) => _cambiarEstado(p, estado),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  AvisoError(_error!),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _cargar,
                    child: const Text('Reintentar'),
                  ),
                ] else if (!_completa) ...[
                  const SizedBox(height: 24),
                  const Center(child: CircularProgressIndicator()),
                ] else ...[
                  const SizedBox(height: 20),
                  _Seccion(
                    titulo: 'Descripción',
                    child: Text(
                      p.descripcion.trim().isEmpty
                          ? 'El productor no agregó una descripción.'
                          : p.descripcion,
                      style: textos.bodyMedium?.copyWith(height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _Seccion(
                    titulo: 'Productor',
                    child: _Productor(
                      publicacion: p,
                      esDueno: _usuarioId == p.productor.id,
                      alAbrirPerfil: () => _abrirProductor(p.productor.id),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SeccionResenas(
                    publicacionId: widget.id,
                    servicio: _servicio,
                    usuarioId: _usuarioId,
                    esDueno: _usuarioId == p.productor.id,
                    emailVerificado: _emailVerificado,
                    alCambiarVerificacion: (verificado) =>
                        setState(() => _emailVerificado = verificado),
                    auth: widget.auth,
                    // Para que el promedio de arriba sume la reseña nueva.
                    alPublicar: _cargar,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fotos deslizables con un contador ("2 / 5"). Sin fotos, el fondo e ícono
/// de su categoría, como en la tarjeta.
class _Galeria extends StatefulWidget {
  const _Galeria({required this.publicacion});

  final Publicacion publicacion;

  @override
  State<_Galeria> createState() => _GaleriaState();
}

class _GaleriaState extends State<_Galeria> {
  int _actual = 0;

  @override
  Widget build(BuildContext context) {
    final fotos = widget.publicacion.fotos;
    if (fotos.isEmpty) {
      final estilo = estiloCategoria(widget.publicacion.categoria?.nombre);
      return DecoratedBox(
        decoration: BoxDecoration(gradient: estilo.degrade),
        child: Center(
          child: Icon(
            estilo.icono,
            size: 72,
            color: estilo.color.withValues(alpha: 0.5),
            semanticLabel: 'Sin fotos',
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Mientras carga la foto, que no quede un hueco en blanco.
        const ColoredBox(color: Color(0xFFE2E8F0)),
        PageView.builder(
          itemCount: fotos.length,
          onPageChanged: (i) => setState(() => _actual = i),
          itemBuilder: (_, i) => Image.network(
            fotos[i],
            fit: BoxFit.cover,
            semanticLabel:
                'Foto ${i + 1} de ${fotos.length} de ${widget.publicacion.titulo}',
            errorBuilder: (_, _, _) => const ColoredBox(
              color: Color(0xFFE2E8F0),
              child: Center(child: Icon(LucideIcons.imageOff)),
            ),
          ),
        ),
        if (fotos.length > 1)
          Positioned(
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xB30F2540), // tinta al 70 %
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_actual + 1} / ${fotos.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Volver, sobre un círculo blanco para que se vea encima de cualquier foto.
class _BotonVolver extends StatelessWidget {
  const _BotonVolver();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 1,
      child: IconButton(
        tooltip: 'Volver',
        icon: const Icon(LucideIcons.arrowLeft, size: 20),
        color: AppColors.tinta,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    );
  }
}

/// El menú ⋮ de arriba (KAN-133), con el mismo círculo blanco que volver y
/// el corazón para que se vea encima de la foto. Por ahora solo denunciar;
/// después de denunciar queda la opción, deshabilitada, diciendo que ya está.
class _MenuMas extends StatelessWidget {
  const _MenuMas({required this.yaDenuncio, required this.alDenunciar});

  final bool yaDenuncio;
  final VoidCallback alDenunciar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 1,
      child: PopupMenuButton<void>(
        tooltip: 'Más opciones',
        icon: const Icon(
          LucideIcons.ellipsisVertical,
          size: 20,
          color: AppColors.tinta,
        ),
        color: Colors.white,
        position: PopupMenuPosition.under,
        itemBuilder: (_) => [
          PopupMenuItem<void>(
            enabled: !yaDenuncio,
            onTap: alDenunciar,
            child: Row(
              children: [
                Icon(
                  yaDenuncio ? LucideIcons.circleCheck : LucideIcons.flag,
                  size: 18,
                  color: yaDenuncio ? AppColors.exito : AppColors.error,
                ),
                const SizedBox(width: 12),
                // Flexible: con la letra agrandada pasa a dos renglones en
                // vez de salirse del menú.
                Flexible(
                  child: Text(
                    yaDenuncio ? 'Ya la denunciaste' : 'Denunciar publicación',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Etiquetas extends StatelessWidget {
  const _Etiquetas({required this.publicacion});

  final Publicacion publicacion;

  @override
  Widget build(BuildContext context) {
    final p = publicacion;
    final estilo = estiloCategoria(p.categoria?.nombre);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (p.categoria != null)
          _Etiqueta(
            icono: estilo.icono,
            texto: p.categoria!.nombre,
            fondo: estilo.fondoClaro,
            color: estilo.color,
          ),
        if (p.productor.esSocio)
          const _Etiqueta(
            icono: LucideIcons.badgeCheck,
            texto: 'Socio del Consorcio',
            fondo: Color(0xFFFEF3C7), // amber-100
            color: Color(0xFF92400E), // amber-800
          ),
        if (!p.estaActiva)
          _Etiqueta(
            icono: LucideIcons.circlePause,
            texto: chipEstado(p.estado).texto,
            fondo: const Color(0xFFF1F5F9), // slate-100
            color: AppColors.texto2,
          ),
      ],
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({
    required this.icono,
    required this.texto,
    required this.fondo,
    required this.color,
  });

  final IconData icono;
  final String texto;
  final Color fondo;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            texto,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _Precio extends StatelessWidget {
  const _Precio({required this.publicacion});

  final Publicacion publicacion;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: formatearPrecio(publicacion.precio),
            style: const TextStyle(
              fontFamily: AppFonts.titulos,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.azulProfundo,
            ),
          ),
          if (publicacion.unidad.isNotEmpty)
            TextSpan(
              text: '  por ${publicacion.unidad}',
              style: const TextStyle(fontSize: 15, color: AppColors.texto2),
            ),
        ],
      ),
    );
  }
}

class _StockYResenas extends StatelessWidget {
  const _StockYResenas({required this.publicacion});

  final Publicacion publicacion;

  @override
  Widget build(BuildContext context) {
    final p = publicacion;
    final promedio = p.puntuacionPromedio;
    final cantidad = p.cantidadResenas;
    const estilo = TextStyle(color: AppColors.texto2);

    return Wrap(
      spacing: 16,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.package,
              size: 16,
              color: p.stock > 0 ? AppColors.exito : AppColors.error,
            ),
            const SizedBox(width: 5),
            Text(
              p.stock > 0
                  ? '${p.stock} disponible${p.stock == 1 ? '' : 's'}'
                  : 'Sin stock',
              style: estilo,
            ),
          ],
        ),
        if (promedio != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.star_rounded,
                size: 18,
                color: Color(0xFFF59E0B), // amber-500
              ),
              const SizedBox(width: 3),
              Text(
                '${promedio.toStringAsFixed(1).replaceAll('.', ',')}'
                '${cantidad == null ? '' : ' · $cantidad reseña${cantidad == 1 ? '' : 's'}'}',
                style: estilo,
              ),
            ],
          )
        else if (cantidad == 0)
          const Text('Todavía sin reseñas', style: estilo),
      ],
    );
  }
}

/// La pausa automática (KAN-180/234), con el mismo texto que la web.
class _AvisoSinStock extends StatelessWidget {
  const _AvisoSinStock({required this.esDueno});

  final bool esDueno;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB), // amber-50
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Esta publicación se pausó automáticamente por falta de stock.'
        '${esDueno ? ' Al reponerlo vuelve a estar activa.' : ''}',
        style: const TextStyle(color: Color(0xFF78350F)), // amber-900
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.child});

  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(titulo, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _Productor extends StatelessWidget {
  const _Productor({
    required this.publicacion,
    required this.esDueno,
    required this.alAbrirPerfil,
  });

  final Publicacion publicacion;
  final bool esDueno;
  final VoidCallback alAbrirPerfil;

  Productor get productor => publicacion.productor;

  /// "Laguna Naineck · a 12 km" (KAN-335): lo que haya, o null. Al dueño no se
  /// le muestra la distancia (sería a sí mismo).
  String? get _ubicacion {
    final km = esDueno ? null : publicacion.distanciaKm;
    final partes = [?productor.localidad, if (km != null) textoDistancia(km)];
    if (partes.isEmpty) return null;
    // Si solo está la distancia, arranca con mayúscula: "A 12 km".
    return partes.join(' · ').replaceFirst(RegExp('^a '), 'A ');
  }

  Future<void> _llamar(BuildContext context, String telefono) async {
    final numero = telefono.replaceAll(RegExp(r'[^\d+]'), '');
    var abrio = false;
    try {
      abrio = await launchUrl(Uri(scheme: 'tel', path: numero));
    } catch (_) {
      abrio = false;
    }
    if (!abrio && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pudimos abrir el teléfono.')),
      );
    }
  }

  /// Un solo camino de contacto, sin repetir el número (como la web, KAN-271):
  /// - sin teléfono cargado: se avisa;
  /// - el dueño: su número, sin botones;
  /// - celular que sirve para WhatsApp: el botón de WhatsApp (KAN-182);
  /// - fijo o mal cargado: "Llamar al …".
  Widget _contacto(BuildContext context, String? telefono) {
    const estilo = TextStyle(color: AppColors.texto2);
    if (telefono == null) {
      return const Text('No cargó un teléfono de contacto.', style: estilo);
    }
    if (esDueno) {
      return Text.rich(
        TextSpan(
          text: 'Tu teléfono de contacto: ',
          style: estilo,
          children: [
            TextSpan(
              text: telefono,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.tinta,
              ),
            ),
          ],
        ),
      );
    }
    if (numeroWhatsapp(telefono) != null) {
      return WhatsappButton(
        telefono: telefono,
        mensaje:
            '¡Hola ${productor.nombre}! Vi tu publicación '
            '"${publicacion.titulo}" en AgroConnect y quería hacerte una '
            'consulta.',
      );
    }
    return OutlinedButton.icon(
      onPressed: () => _llamar(context, telefono),
      icon: const Icon(LucideIcons.phone, size: 18),
      label: Text('Llamar al $telefono'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(46),
        foregroundColor: AppColors.tinta,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final telefono = productor.telefono;
    final ubicacion = _ubicacion;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFFE0F2FE), // sky-100
                  child: Text(
                    productor.nombre.isEmpty
                        ? '?'
                        : productor.nombre.trim()[0].toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.azulProfundo,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        productor.nombre,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.tinta,
                        ),
                      ),
                      if (productor.esSocio)
                        const Text(
                          'Socio del Consorcio de Laguna Naineck',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF92400E), // amber-800
                          ),
                        ),
                      if (ubicacion != null) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.mapPin,
                              size: 14,
                              color: AppColors.azulProfundo,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                ubicacion,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.texto2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: alAbrirPerfil,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.azulProfundo,
                  padding: EdgeInsets.zero,
                ),
                child: const Text('Ver perfil y otras publicaciones'),
              ),
            ),
            const SizedBox(height: 4),
            _contacto(context, telefono),
          ],
        ),
      ),
    );
  }
}

/// Pantalla entera para "no disponible" o un error sin datos para mostrar.
class _Mensaje extends StatelessWidget {
  const _Mensaje({required this.icono, required this.texto, this.alReintentar});

  final IconData icono;
  final String texto;
  final VoidCallback? alReintentar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 48, color: const Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              Text(
                texto,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.texto2),
              ),
              if (alReintentar != null) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: alReintentar,
                  child: const Text('Reintentar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
