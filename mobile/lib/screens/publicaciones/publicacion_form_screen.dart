import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/categoria.dart';
import '../../models/precios_sugeridos.dart';
import '../../models/publicacion.dart';
import '../../models/usuario.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../services/publicaciones_service.dart';
import '../../services/selector_fotos.dart';
import '../../theme/app_theme.dart';
import '../../utils/categorias.dart';
import '../../utils/formato.dart';
import '../../utils/unidades.dart';
import '../../widgets/auth/partes_auth.dart';
import '../../widgets/aviso_verificar_email.dart';
import '../../widgets/publicar/campo_fotos.dart';
import '../../widgets/publicar/referencia_precio.dart';

/// Cuánto se espera a que se deje de escribir para pedir las referencias de
/// precio (como la web): no se manda un pedido por letra.
const esperaPrecios = Duration(milliseconds: 400);

/// Publicar un producto (KAN-97) o, con [publicacionId], editarlo (KAN-102).
/// Es la misma pantalla porque es el mismo formulario, con sus fotos
/// (KAN-206) y las referencias de precio (KAN-137).
///
/// Al guardar se cierra devolviendo la publicación; si se sale sin guardar,
/// devuelve null.
class PublicacionFormScreen extends StatefulWidget {
  const PublicacionFormScreen({
    super.key,
    this.publicacionId,
    this.precarga,
    this.servicio,
    this.selector,
    this.usuario,
    this.auth,
  });

  final int? publicacionId;

  /// Lo que pide el Plan Nutrir, para arrancar con eso ya completado.
  final DemandaPlanNutrir? precarga;
  final PublicacionesService? servicio;
  final SelectorFotos? selector;
  final Usuario? usuario;
  final AuthService? auth;

  @override
  State<PublicacionFormScreen> createState() => _PublicacionFormScreenState();
}

/// Los campos, con el nombre que usa la API para sus errores.
enum _Campo {
  categoria('categoria_id'),
  titulo('titulo'),
  descripcion('descripcion'),
  unidad('unidad'),
  precio('precio'),
  stock('stock');

  const _Campo(this.api);
  final String api;
}

class _PublicacionFormScreenState extends State<PublicacionFormScreen> {
  late final PublicacionesService _servicio =
      widget.servicio ?? PublicacionesService();
  late final SelectorFotos _selector = widget.selector ?? SelectorFotos();

  final _scroll = ScrollController();
  final _titulo = TextEditingController();
  final _descripcion = TextEditingController();
  final _precio = TextEditingController();
  final _unidad = TextEditingController();
  final _stock = TextEditingController();
  int? _categoriaId;
  List<FotoNueva> _fotos = [];
  Set<int> _fotosEliminar = {};

  List<Categoria> _categorias = [];

  /// La que se está editando, ya con todas sus fotos.
  Publicacion? _original;

  bool _cargando = true;
  String? _errorCarga;

  bool _guardando = false;
  Map<_Campo, String> _errores = {};
  List<String> _erroresFotos = [];
  String? _errorGeneral;
  late bool _emailVerificado = widget.usuario?.emailVerificado ?? true;

  /// Cómo estaba el formulario al abrirlo, para saber si hay algo sin guardar.
  Object? _alAbrir;

  PreciosSugeridos _precios = const PreciosSugeridos();
  Timer? _espera;
  int _pedidoPrecios = 0;

  final _claves = {for (final c in _Campo.values) c: GlobalKey()};

  bool get _editando => widget.publicacionId != null;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _scroll.dispose();
    for (final c in [_titulo, _descripcion, _precio, _unidad, _stock]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    final id = widget.publicacionId;
    try {
      final datos = await Future.wait<Object>([
        _servicio.categorias(),
        if (id != null) _servicio.detalle(id),
      ]);
      if (!mounted) return;
      setState(() {
        _categorias = datos.first as List<Categoria>;
        _original = id == null ? null : datos.last as Publicacion;
        _completar();
        _alAbrir = _loCargado();
        _cargando = false;
      });
      _pedirPrecios();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorCarga = e.mensaje;
        _cargando = false;
      });
    }
  }

  /// Con lo que ya tiene la publicación o lo que pide el Plan Nutrir.
  void _completar() {
    final p = _original;
    final demanda = widget.precarga;
    final categoria = p?.categoria?.id ?? demanda?.categoria?.id;
    _categoriaId = _categorias.any((c) => c.id == categoria) ? categoria : null;
    _titulo.text = p?.titulo ?? demanda?.producto ?? '';
    _unidad.text = p?.unidad ?? demanda?.unidad ?? '';
    if (p == null) return;
    _descripcion.text = p.descripcion;
    _precio.text = precioParaEditar(p.precio);
    _stock.text = '${p.stock}';
  }

  /// Todo lo cargado, para comparar si cambió algo.
  Object _loCargado() => (
    _categoriaId,
    _titulo.text,
    _descripcion.text,
    _precio.text,
    _unidad.text,
    _stock.text,
    _fotos.length,
    _fotosEliminar.length,
  );

  bool get _hayCambios => _alAbrir != null && _alAbrir != _loCargado();

  /// Al tocar un campo se va su error; algunos actualizan las referencias.
  void _alCambiar(_Campo campo) {
    setState(() => _errores = {..._errores}..remove(campo));
    if (campo case _Campo.categoria || _Campo.titulo || _Campo.unidad) {
      _pedirPrecios();
    }
  }

  void _pedirPrecios() {
    _espera?.cancel();
    final pedido = ++_pedidoPrecios;
    final categoria = _categoriaId;
    if (categoria == null || _unidad.text.trim().isEmpty) {
      setState(() => _precios = const PreciosSugeridos());
      return;
    }
    _espera = Timer(esperaPrecios, () async {
      var precios = const PreciosSugeridos();
      try {
        precios = await _servicio.precioSugerido(
          categoria,
          unidad: _unidad.text,
          titulo: _titulo.text,
        );
      } on ApiException {
        // Es solo una ayuda: si falla, no se muestra.
      }
      // Si mientras tanto cambió algo, estas ya no son las que van.
      if (mounted && pedido == _pedidoPrecios) {
        setState(() => _precios = precios);
      }
    });
  }

  /// Lo mismo que valida la API (StorePublicacionRequest), sin esperarla.
  Map<_Campo, String> _validar() {
    final precio = leerPrecio(_precio.text);
    return {
      if (_categoriaId == null) _Campo.categoria: 'Elegí una categoría.',
      if (_titulo.text.trim().isEmpty)
        _Campo.titulo: 'Escribí un título, por ejemplo el producto.',
      if (_descripcion.text.trim().isEmpty)
        _Campo.descripcion: 'Contá algo del producto.',
      if (_unidad.text.trim().isEmpty)
        _Campo.unidad: 'Elegí o escribí la unidad.',
      if (_precio.text.trim().isEmpty)
        _Campo.precio: 'Poné el precio.'
      else if (precio == null)
        _Campo.precio: 'No entendemos ese precio. Ej: 1500 o 1500,50.'
      else if (precio > 9999999.99)
        _Campo.precio: 'El precio es demasiado alto.',
      if (int.tryParse(_stock.text) == null)
        _Campo.stock: 'Poné cuánto tenés para vender.',
    };
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    FocusScope.of(context).unfocus();
    final errores = _validar();
    setState(() {
      _errores = errores;
      _erroresFotos = [];
      _errorGeneral = null;
      _guardando = errores.isEmpty;
    });
    if (errores.isNotEmpty) {
      _irAlPrimerError();
      return;
    }

    final datos = (
      categoriaId: _categoriaId!,
      titulo: _titulo.text.trim(),
      descripcion: _descripcion.text.trim(),
      precio: leerPrecio(_precio.text)!,
      unidad: _unidad.text.trim(),
      stock: int.parse(_stock.text),
    );
    final id = widget.publicacionId;
    try {
      final guardada = id == null
          ? await _servicio.crear(datos, fotos: _fotos)
          : await _servicio.actualizar(
              id,
              datos,
              fotos: _fotos,
              fotosEliminar: _fotosEliminar.toList(),
            );
      if (mounted) Navigator.of(context).pop(guardada);
      return;
    } on EmailSinVerificar {
      if (mounted) {
        setState(() => _emailVerificado = false);
        _irArriba();
      }
    } on ErrorValidacion catch (e) {
      if (mounted) _mostrarErrores(e);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorGeneral = e.mensaje);
    }
    if (mounted) setState(() => _guardando = false);
  }

  void _mostrarErrores(ErrorValidacion e) {
    setState(() {
      _errores = {for (final c in _Campo.values) c: ?e.de(c.api)};
      // "fotos" (la cantidad) y "fotos.0", "fotos.1"... (cada una).
      _erroresFotos = {
        for (final MapEntry(:key, :value) in e.errores.entries)
          if (key.startsWith('fotos')) ...value,
      }.toList();
      if (_errores.isEmpty && _erroresFotos.isEmpty) _errorGeneral = e.mensaje;
    });
    if (_erroresFotos.isNotEmpty) {
      _irArriba();
    } else {
      _irAlPrimerError();
    }
  }

  static const _duracionScroll = Duration(milliseconds: 250);

  void _irArriba() =>
      _scroll.animateTo(0, duration: _duracionScroll, curve: Curves.easeOut);

  void _irAlPrimerError() {
    final campo = _Campo.values.where(_errores.containsKey).firstOrNull;
    final contexto = _claves[campo]?.currentContext;
    if (contexto == null) return;
    Scrollable.ensureVisible(
      contexto,
      duration: _duracionScroll,
      alignment: 0.1,
    );
  }

  Future<void> _confirmarSalida() async {
    final salir = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: const Text('Se va a perder lo que cargaste.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogo).pop(false),
            child: const Text('Seguir acá'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogo).pop(true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (mounted && salir == true) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_hayCambios && !_guardando,
      onPopInvokedWithResult: (salio, _) {
        // Mientras se sube, salir dejaría sin saber si se publicó.
        if (!salio && !_guardando) _confirmarSalida();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_editando ? 'Editar publicación' : 'Nueva publicación'),
        ),
        body: _contenido(),
      ),
    );
  }

  Widget _contenido() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_errorCarga != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AvisoError(_errorCarga!),
            TextButton(onPressed: _cargar, child: const Text('Reintentar')),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Arriba y no al final: la API no deja publicar sin verificarlo.
          if (!_emailVerificado) ...[
            AvisoVerificarEmail(
              accion: _editando ? 'editar tu publicación' : 'publicar',
              auth: widget.auth,
              alVerificar: () => setState(() => _emailVerificado = true),
            ),
            const SizedBox(height: 16),
          ],
          CampoFotos(
            nuevas: _fotos,
            alCambiarNuevas: (fotos) => setState(() {
              _fotos = fotos;
              _erroresFotos = [];
            }),
            selector: _selector,
            guardadas: _original?.fotosGuardadas ?? const [],
            eliminar: _fotosEliminar,
            alCambiarEliminar: (ids) => setState(() {
              _fotosEliminar = ids;
              _erroresFotos = [];
            }),
            errores: _erroresFotos,
          ),
          const SizedBox(height: 20),
          _campoCategoria(),
          const SizedBox(height: 16),
          _campoTexto(
            _Campo.titulo,
            'Título',
            _titulo,
            pista: 'Ej: Tomate perita de estación',
            maximo: 255,
          ),
          const SizedBox(height: 16),
          _campoTexto(
            _Campo.descripcion,
            'Descripción',
            _descripcion,
            pista:
                'Contá cómo es el producto, cómo se produce, cómo se entrega…',
            maximo: 5000,
            lineas: 4,
          ),
          const SizedBox(height: 16),
          _campoTexto(
            _Campo.unidad,
            'Unidad',
            _unidad,
            pista: 'Ej: kg',
            maximo: 50,
            mayusculas: TextCapitalization.none,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final unidad in unidadesSugeridas)
                ChoiceChip(
                  label: Text(unidad),
                  showCheckmark: false,
                  selected: _unidad.text.trim().toLowerCase() == unidad,
                  onSelected: (_) {
                    _unidad.text = unidad;
                    _alCambiar(_Campo.unidad);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _campoTexto(
                  _Campo.precio,
                  'Precio (\$)',
                  _precio,
                  pista: 'Ej: 1500',
                  teclado: const TextInputType.numberWithOptions(decimal: true),
                  formatos: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    LengthLimitingTextInputFormatter(13),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _campoTexto(
                  _Campo.stock,
                  'Stock disponible',
                  _stock,
                  pista: 'Ej: 50',
                  teclado: TextInputType.number,
                  formatos: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(9),
                  ],
                  accion: TextInputAction.done,
                ),
              ),
            ],
          ),
          _ayudaPrecio(),
          if (_precios.hayAlgo) ...[
            const SizedBox(height: 14),
            ReferenciaDePrecio(
              precios: _precios,
              unidad: _unidad.text,
              precio: leerPrecio(_precio.text),
              categoria: _categorias
                  .where((c) => c.id == _categoriaId)
                  .firstOrNull
                  ?.nombre,
            ),
          ],
          const SizedBox(height: 20),
          if (_errorGeneral != null) ...[
            AvisoError(_errorGeneral!),
            const SizedBox(height: 12),
          ],
          BotonAuth(
            texto: _editando ? 'Guardar cambios' : 'Publicar',
            cargando: _guardando,
            alTocar: _guardar,
          ),
          if (_guardando && _fotos.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Subiendo las fotos. Con poca señal puede tardar un poco.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.texto2),
              ),
            ),
        ],
      ),
    );
  }

  /// Cómo se va a ver el precio: saca la duda entre puntos y comas.
  Widget _ayudaPrecio() {
    final precio = leerPrecio(_precio.text);
    if (precio == null) return const SizedBox.shrink();
    final unidad = _unidad.text.trim();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        'Se va a ver: ${formatearPrecio(precio)}'
        '${unidad.isEmpty ? '' : ' por $unidad'}',
        style: const TextStyle(fontSize: 13, color: AppColors.texto2),
      ),
    );
  }

  static const _estiloEtiqueta = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.tinta,
  );

  Widget _campoCategoria() => Column(
    key: _claves[_Campo.categoria],
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const ExcludeSemantics(child: Text('Categoría', style: _estiloEtiqueta)),
      const SizedBox(height: 6),
      Semantics(
        label: 'Categoría',
        child: DropdownButtonFormField<int>(
          initialValue: _categoriaId,
          isExpanded: true,
          hint: const Text('Elegí una categoría'),
          icon: const Icon(LucideIcons.chevronDown, size: 20),
          decoration: InputDecoration(errorText: _errores[_Campo.categoria]),
          items: [
            for (final c in _categorias)
              DropdownMenuItem(
                value: c.id,
                child: Row(
                  children: [
                    Icon(
                      estiloCategoria(c.nombre).icono,
                      size: 20,
                      color: estiloCategoria(c.nombre).color,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(c.nombre, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (id) {
            _categoriaId = id;
            _alCambiar(_Campo.categoria);
          },
        ),
      ),
    ],
  );

  Widget _campoTexto(
    _Campo campo,
    String etiqueta,
    TextEditingController controller, {
    required String pista,
    int? maximo,
    int lineas = 1,
    TextInputType? teclado,
    List<TextInputFormatter>? formatos,
    TextInputAction accion = TextInputAction.next,
    TextCapitalization mayusculas = TextCapitalization.sentences,
  }) => Column(
    key: _claves[campo],
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(child: Text(etiqueta, style: _estiloEtiqueta)),
      const SizedBox(height: 6),
      Semantics(
        label: etiqueta,
        child: TextField(
          controller: controller,
          minLines: lineas,
          maxLines: lineas == 1 ? 1 : 10,
          keyboardType: teclado,
          textCapitalization: mayusculas,
          // En los de varias líneas, Enter baja de renglón.
          textInputAction: lineas == 1 ? accion : TextInputAction.newline,
          inputFormatters:
              formatos ??
              [if (maximo != null) LengthLimitingTextInputFormatter(maximo)],
          onChanged: (_) => _alCambiar(campo),
          decoration: InputDecoration(
            hintText: pista,
            hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
            hintMaxLines: lineas,
            errorText: _errores[campo],
            errorMaxLines: 3,
          ),
        ),
      ),
    ],
  );
}
