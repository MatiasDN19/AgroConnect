import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/selector_fotos.dart';
import '../../theme/app_theme.dart';

/// Los límites de fábrica de la web (KAN-225). El administrador los puede
/// cambiar y la API todavía no los informa: si no coinciden, el servidor
/// responde con el límite real y ese mensaje se muestra acá.
const maxFotos = 6;
const maxBytesFoto = 2 * 1024 * 1024;

typedef FotoGuardada = ({int id, String url});

/// Las fotos del formulario de publicar (KAN-206), como CampoFotos de la web:
/// - hasta [maxFotos] entre las que ya tenía y las nuevas;
/// - la primera es la portada. El servidor agrega las nuevas después de las
///   guardadas: una nueva es portada solo si no queda ninguna de antes;
/// - tocar una nueva permite ordenarla; con la ✕ se quita.
class CampoFotos extends StatefulWidget {
  const CampoFotos({
    super.key,
    required this.nuevas,
    required this.alCambiarNuevas,
    required this.selector,
    this.guardadas = const [],
    this.eliminar = const {},
    this.alCambiarEliminar,
    this.errores = const [],
  });

  final List<FotoNueva> nuevas;
  final ValueChanged<List<FotoNueva>> alCambiarNuevas;
  final SelectorFotos selector;

  /// Las que ya tiene la publicación y, de esas, los id que se van a sacar.
  final List<FotoGuardada> guardadas;
  final Set<int> eliminar;
  final ValueChanged<Set<int>>? alCambiarEliminar;
  final List<String> errores;

  @override
  State<CampoFotos> createState() => _CampoFotosState();
}

class _CampoFotosState extends State<CampoFotos> {
  bool _eligiendo = false;
  String? _aviso;

  List<FotoGuardada> get _quedan => [
    for (final f in widget.guardadas)
      if (!widget.eliminar.contains(f.id)) f,
  ];
  int get _total => _quedan.length + widget.nuevas.length;
  int get _lugares => maxFotos - _total;

  /// Galería o cámara, en una hoja abajo.
  Future<void> _agregar() async {
    if (_eligiendo) return;
    FocusScope.of(context).unfocus();
    final conCamara = await _elegirEnHoja<bool>([
      (icono: LucideIcons.images, texto: 'Elegir de la galería', valor: false),
      (icono: LucideIcons.camera, texto: 'Sacar una foto', valor: true),
    ]);
    if (!mounted || conCamara == null) return;

    setState(() {
      _eligiendo = true;
      _aviso = null;
    });
    final lugares = _lugares;
    var elegidas = <FotoNueva>[];
    String? aviso;
    try {
      elegidas = conCamara
          ? [?await widget.selector.camara()]
          : await widget.selector.galeria(maximo: lugares);
    } on PlatformException {
      aviso = conCamara
          ? 'No pudimos abrir la cámara. Probá elegir una foto de la galería.'
          : 'No pudimos abrir la galería. Probá de nuevo.';
    }
    if (!mounted) return;

    // Algunos celulares no respetan el límite al elegir.
    if (elegidas.length > lugares) {
      aviso =
          'Se agregaron $lugares de ${elegidas.length}: el máximo es '
          '$maxFotos fotos por publicación.';
      elegidas = elegidas.take(lugares).toList();
    }
    final entran = [
      for (final f in elegidas)
        if (f.bytes.length <= maxBytesFoto) f,
    ];
    final noEntran = elegidas.length - entran.length;
    if (noEntran > 0) {
      aviso = noEntran == 1
          ? 'Una foto pesa más de 2 MB y no se agregó. Probá con otra.'
          : '$noEntran fotos pesan más de 2 MB y no se agregaron. Probá con '
                'otras.';
    }
    setState(() {
      _eligiendo = false;
      _aviso = aviso;
    });
    if (entran.isNotEmpty) {
      widget.alCambiarNuevas([...widget.nuevas, ...entran]);
    }
  }

  void _quitarNueva(int i) {
    setState(() => _aviso = null);
    widget.alCambiarNuevas([...widget.nuevas]..removeAt(i));
  }

  void _mover(int desde, int hasta) {
    final lista = [...widget.nuevas];
    lista.insert(hasta, lista.removeAt(desde));
    widget.alCambiarNuevas(lista);
  }

  /// Marca una guardada para quitar, o lo deshace.
  void _alternarGuardada(int id) {
    final eliminar = {...widget.eliminar};
    final deshace = eliminar.remove(id);
    // Deshacer ocupa un lugar: puede que ya lo haya usado una nueva.
    if (deshace && _lugares <= 0) {
      setState(
        () => _aviso =
            'El máximo es $maxFotos fotos: quitá otra para conservar esta.',
      );
      return;
    }
    if (!deshace) eliminar.add(id);
    setState(() => _aviso = null);
    widget.alCambiarEliminar?.call(eliminar);
  }

  /// Ordenar o quitar una nueva. -1 es quitarla; si no, a qué lugar va.
  Future<void> _opcionesNueva(int i) async {
    final hasta = await _elegirEnHoja<int>([
      if (i > 0 && _quedan.isEmpty)
        (icono: LucideIcons.star, texto: 'Usar como portada', valor: 0),
      if (i > 0)
        (icono: LucideIcons.arrowLeft, texto: 'Mover antes', valor: i - 1),
      if (i < widget.nuevas.length - 1)
        (icono: LucideIcons.arrowRight, texto: 'Mover después', valor: i + 1),
      (icono: LucideIcons.trash2, texto: 'Quitar esta foto', valor: -1),
    ]);
    if (!mounted || hasta == null) return;
    if (hasta == -1) {
      _quitarNueva(i);
    } else {
      _mover(i, hasta);
    }
  }

  Future<T?> _elegirEnHoja<T>(
    List<({IconData icono, String texto, T valor})> opciones,
  ) => showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (hoja) => Padding(
      padding: EdgeInsets.only(bottom: 8 + MediaQuery.paddingOf(hoja).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in opciones)
            ListTile(
              leading: Icon(o.icono, color: AppColors.azulProfundo),
              title: Text(o.texto),
              onTap: () => Navigator.of(hoja).pop(o.valor),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final quedan = _quedan;
    const ayuda = TextStyle(fontSize: 13, color: AppColors.texto2, height: 1.4);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Fotos (opcional)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.tinta,
                ),
              ),
            ),
            Text('$_total de $maxFotos', style: ayuda),
          ],
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final (i, f) in widget.guardadas.indexed)
              _Foto(
                key: ValueKey('guardada-${f.id}'),
                imagen: NetworkImage(f.url),
                nombre: 'Foto ${i + 1}',
                esPortada: quedan.firstOrNull?.id == f.id,
                seQuita: widget.eliminar.contains(f.id),
                alQuitar: () => _alternarGuardada(f.id),
              ),
            for (final (i, f) in widget.nuevas.indexed)
              _Foto(
                key: ObjectKey(f),
                imagen: MemoryImage(f.bytes),
                nombre: 'Foto nueva ${i + 1}',
                esPortada: quedan.isEmpty && i == 0,
                alTocar: () => _opcionesNueva(i),
                alQuitar: () => _quitarNueva(i),
              ),
            if (_lugares > 0)
              _BotonAgregar(cargando: _eligiendo, alTocar: _agregar),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          quedan.isNotEmpty && widget.nuevas.isNotEmpty
              ? 'Las fotos nuevas van después de las que ya tenía. Para usar '
                    'una nueva como portada, quitá las anteriores.'
              : widget.nuevas.length > 1
              ? 'La primera es la portada. Tocá una foto para cambiarla de '
                    'lugar.'
              : 'Una buena foto ayuda a vender. Las achicamos solas para que '
                    'suban rápido.',
          style: ayuda,
        ),
        if (_aviso != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _aviso!,
                style: const TextStyle(color: Color(0xFFB45309)), // amber-700
              ),
            ),
          ),
        for (final error in widget.errores)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(error, style: const TextStyle(color: AppColors.error)),
          ),
      ],
    );
  }
}

class _Foto extends StatelessWidget {
  const _Foto({
    super.key,
    required this.imagen,
    required this.nombre,
    required this.esPortada,
    required this.alQuitar,
    this.seQuita = false,
    this.alTocar,
  });

  final ImageProvider imagen;
  final String nombre;
  final bool esPortada;
  final bool seQuita;
  final VoidCallback? alTocar;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: seQuita ? 0.3 : 1,
            child: Image(
              // Alcanza para la miniatura: no se decodifica entera.
              image: ResizeImage(imagen, width: 400),
              fit: BoxFit.cover,
              semanticLabel: nombre,
              errorBuilder: (_, _, _) => const ColoredBox(
                color: Color(0xFFE2E8F0),
                child: Icon(LucideIcons.imageOff),
              ),
            ),
          ),
          if (alTocar != null)
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: alTocar),
            ),
          if (esPortada)
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.ambar,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Portada',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF451A03), // amber-950
                  ),
                ),
              ),
            ),
          if (seQuita)
            const Center(
              child: Text(
                'Se va a quitar',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: seQuita
                  ? 'Deshacer: no quitar ${nombre.toLowerCase()}'
                  : 'Quitar ${nombre.toLowerCase()}',
              onPressed: alQuitar,
              icon: CircleAvatar(
                radius: 13,
                backgroundColor: Colors.white,
                child: Icon(
                  seQuita ? LucideIcons.undo2 : LucideIcons.x,
                  size: 16,
                  color: AppColors.tinta,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BotonAgregar extends StatelessWidget {
  const _BotonAgregar({required this.cargando, required this.alTocar});

  final bool cargando;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF0F9FF), // sky-50
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFBAE6FD), width: 1.5), // sky-200
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: cargando ? null : alTocar,
        child: cargando
            ? const Center(
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    semanticsLabel: 'Preparando fotos',
                  ),
                ),
              )
            : const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.imagePlus, color: AppColors.azulProfundo),
                  SizedBox(height: 4),
                  Flexible(
                    child: Text(
                      'Agregar fotos',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.azulProfundo,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
