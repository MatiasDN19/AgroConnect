import 'dart:convert';
import 'dart:typed_data';

import 'package:agroconnect/services/selector_fotos.dart';
import 'package:agroconnect/utils/limpiar_foto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

const _secreto = 'UBICACION-SECRETA';

List<int> _parte(int marca, List<int> contenido) => [
  0xFF, marca, (contenido.length + 2) >> 8, (contenido.length + 2) & 0xFF, //
  ...contenido,
];

List<int> _exif(int giro, {bool chico = false}) => [
  ...'Exif\x00\x00'.codeUnits,
  if (chico) ...[
    ...'II*\x00'.codeUnits, 8, 0, 0, 0, 1, 0, //
    0x12, 0x01, 3, 0, 1, 0, 0, 0, giro, 0, 0, 0, 0, 0, 0, 0,
  ] else ...[
    ...'MM\x00*'.codeUnits, 0, 0, 0, 8, 0, 1, //
    0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, giro, 0, 0, 0, 0, 0, 0,
  ],
  ..._secreto.codeUnits,
];

/// Lo que hace falta para ver la imagen: no es una foto real, pero tiene la
/// misma estructura. Los datos comprimidos llevan un FF 00 y un reinicio.
final _imagen = [
  ..._parte(0xDB, [1, 2, 3]),
  ..._parte(0xDA, [4, 5]),
  ...[10, 0xFF, 0x00, 11, 0xFF, 0xD0, 12],
];

Uint8List _jpeg(int giro, {bool chico = false}) => Uint8List.fromList([
  0xFF, 0xD8, //
  ..._parte(0xE1, _exif(giro, chico: chico)),
  ..._parte(0xE1, 'http://ns.adobe.com/xap/1.0/\x00$_secreto'.codeUnits),
  ..._parte(0xE2, 'MPF\x00$_secreto'.codeUnits),
  ..._parte(0xFE, _secreto.codeUnits),
  ..._imagen,
  ...[0xFF, 0xD9],
  ..._secreto.codeUnits,
]);

String _texto(Uint8List datos) => latin1.decode(datos);

class _PickerFalso extends ImagePicker {
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async => XFile.fromData(_jpeg(6), name: 'campo.jpg');
}

void main() {
  test('a un jpg le saca la ubicación y deja la imagen igual', () {
    expect(limpiarFoto(_jpeg(1)), [0xFF, 0xD8, ..._imagen, 0xFF, 0xD9]);
  });

  test('conserva el giro de las fotos verticales', () {
    for (final chico in [false, true]) {
      final limpia = limpiarFoto(_jpeg(6, chico: chico));
      final giro = _exif(6).take(32).toList();
      expect(limpia, [
        ...[0xFF, 0xD8],
        ..._parte(0xE1, giro),
        ..._imagen,
        ...[0xFF, 0xD9],
      ]);
      expect(limpiarFoto(limpia), limpia);
    }
  });

  test('a un png le saca la ubicación', () {
    List<int> parte(String tipo, List<int> datos) => [
      ...[0, 0, 0, datos.length, ...tipo.codeUnits, ...datos, 9, 9, 9, 9],
    ];
    final firma = '\x89PNG\r\n\x1a\n'.codeUnits;
    final foto = Uint8List.fromList([
      ...firma,
      ...parte('IHDR', [1]),
      ...parte('eXIf', _secreto.codeUnits),
      ...parte('iTXt', _secreto.codeUnits),
      ...parte('tRNS', [2]),
      ...parte('IEND', []),
      ..._secreto.codeUnits,
    ]);
    expect(limpiarFoto(foto), [
      ...firma,
      ...parte('IHDR', [1]),
      ...parte('tRNS', [2]),
      ...parte('IEND', []),
    ]);
  });

  test('a un webp le saca la ubicación', () {
    final foto = Uint8List.fromList([
      ...'RIFF'.codeUnits, 48, 0, 0, 0, ...'WEBP'.codeUnits, //
      ...'VP8X'.codeUnits, 2, 0, 0, 0, 0x1C, 0,
      ...'VP8 '.codeUnits, 1, 0, 0, 0, 7, 0,
      ...'EXIF'.codeUnits, 17, 0, 0, 0, ..._secreto.codeUnits, 0,
    ]);
    expect(limpiarFoto(foto), [
      ...'RIFF'.codeUnits, 24, 0, 0, 0, ...'WEBP'.codeUnits, //
      ...'VP8X'.codeUnits, 2, 0, 0, 0, 0x10, 0,
      ...'VP8 '.codeUnits, 1, 0, 0, 0, 7, 0,
    ]);
  });

  test('un archivo cortado no da error ni deja pasar la ubicación', () {
    final foto = _jpeg(6);
    for (var largo = 0; largo <= foto.length; largo++) {
      final limpia = limpiarFoto(Uint8List.sublistView(foto, 0, largo));
      expect(_texto(limpia), isNot(contains(_secreto)));
    }
  });

  test('la foto de la cámara sale del selector sin la ubicación', () async {
    final foto = await SelectorFotos(picker: _PickerFalso()).camara();
    expect(_texto(foto!.bytes), isNot(contains(_secreto)));
    expect(_texto(foto.bytes), contains('Exif'));
  });
}
