import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../utils/limpiar_foto.dart';

/// Una foto elegida en el celular, todavía sin subir.
class FotoNueva {
  const FotoNueva({required this.nombre, required this.bytes});

  final String nombre;
  final Uint8List bytes;
}

/// Elegir fotos de la galería o sacarlas con la cámara (KAN-206).
///
/// Las achica al elegirlas, como la web: 1600 px de lado como máximo. Una
/// foto de 5 MB queda en unos cientos de KB, se sube rápido con poca señal y
/// entra en el límite del servidor.
///
/// También les quita la ubicación y los demás datos ocultos de la cámara.
///
/// No pide permisos: la galería la abre Android y devuelve solo las fotos
/// elegidas, y la foto la saca la app de cámara del celular.
class SelectorFotos {
  SelectorFotos({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  static const _lado = 1600.0;
  static const _calidad = 82;

  final ImagePicker _picker;

  /// Hasta [maximo] fotos de la galería; vacía si se canceló.
  Future<List<FotoNueva>> galeria({required int maximo}) async {
    // pickMultiImage no acepta un límite de 1.
    final elegidas = maximo == 1
        ? [?await _una(ImageSource.gallery)]
        : await _picker.pickMultiImage(
            maxWidth: _lado,
            maxHeight: _lado,
            imageQuality: _calidad,
            limit: maximo,
          );
    return Future.wait(elegidas.map(_leer));
  }

  /// La foto recién sacada, o null si se canceló.
  Future<FotoNueva?> camara() async {
    final foto = await _una(ImageSource.camera);
    return foto == null ? null : _leer(foto);
  }

  Future<XFile?> _una(ImageSource origen) => _picker.pickImage(
    source: origen,
    maxWidth: _lado,
    maxHeight: _lado,
    imageQuality: _calidad,
  );

  Future<FotoNueva> _leer(XFile foto) async => FotoNueva(
    nombre: foto.name,
    bytes: limpiarFoto(await foto.readAsBytes()),
  );
}
