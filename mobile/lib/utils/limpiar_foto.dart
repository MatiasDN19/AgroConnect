import 'dart:typed_data';

/// Quita de una foto los datos ocultos que agregan las cámaras (ubicación,
/// modelo del celular, fecha, miniaturas), para que no salgan del celular.
/// image_picker achica la foto, pero le vuelve a copiar la ubicación.
///
/// No vuelve a comprimir la imagen: copia solo las partes que hacen falta para
/// verla. El servidor hace lo mismo (app/Services/LimpiadorFotos.php).
Uint8List limpiarFoto(Uint8List foto) {
  if (_dice(foto, 0, '\xFF\xD8')) return _jpeg(foto);
  if (_dice(foto, 0, _firmaPng)) return _png(foto);
  if (_dice(foto, 0, 'RIFF') && _dice(foto, 8, 'WEBP')) return _webp(foto);
  return foto;
}

const _firmaPng = '\x89PNG\r\n\x1a\n';

/// Partes opcionales de un PNG que cambian cómo se ve. El resto se descarta.
const _pngOpcionales = {
  'tRNS', 'gAMA', 'cHRM', 'sRGB', 'iCCP', 'cICP', //
  'sBIT', 'bKGD', 'pHYs', 'acTL', 'fcTL', 'fdAT',
};

const _partesWebp = {'VP8 ', 'VP8L', 'VP8X', 'ALPH', 'ANIM', 'ANMF', 'ICCP'};

bool _dice(Uint8List datos, int desde, String texto) {
  if (desde + texto.length > datos.length) return false;
  for (var n = 0; n < texto.length; n++) {
    if (datos[desde + n] != texto.codeUnitAt(n)) return false;
  }
  return true;
}

Uint8List _jpeg(Uint8List foto) {
  final datos = ByteData.sublistView(foto);
  final salida = BytesBuilder();
  var giro = 1;
  var i = 2;

  while (i + 1 < foto.length) {
    final marca = foto[i + 1];
    // Bytes sueltos que no son una marca, o relleno.
    if (foto[i] != 0xFF || marca == 0xFF) {
      i++;
      continue;
    }
    // Fin de la imagen. Lo que sigue (miniaturas, video) también puede traer
    // ubicación.
    if (marca == 0xD9) break;
    // Marcas sin contenido.
    if (marca <= 0x01 || (marca >= 0xD0 && marca <= 0xD8)) {
      i += 2;
      continue;
    }
    if (i + 4 > foto.length) break;

    final tamano = datos.getUint16(i + 2);
    final fin = i + 2 + tamano;
    if (tamano < 2 || fin > foto.length) break;

    if (marca == 0xE1 && _dice(foto, i + 4, 'Exif\x00')) {
      giro = _giro(Uint8List.sublistView(foto, i + 4, fin));
    }
    if (_sirveEnJpeg(foto, marca, i + 4)) {
      salida.add(Uint8List.sublistView(foto, i, fin));
    }
    i = fin;

    // Después de SOS viene la imagen comprimida, hasta la próxima marca.
    if (marca == 0xDA) {
      final finDeDatos = _finDeDatos(foto, i);
      salida.add(Uint8List.sublistView(foto, i, finDeDatos));
      i = finDeDatos;
    }
  }

  return (BytesBuilder()
        ..add(const [0xFF, 0xD8])
        ..add(_exifConGiro(giro))
        ..add(salida.takeBytes())
        ..add(const [0xFF, 0xD9]))
      .takeBytes();
}

bool _sirveEnJpeg(Uint8List foto, int marca, int desde) => switch (marca) {
  0xE0 => _dice(foto, desde, 'JFIF\x00'),
  0xE2 => _dice(foto, desde, 'ICC_PROFILE\x00'),
  0xEE => _dice(foto, desde, 'Adobe'),
  // Los demás datos de aplicación y los comentarios.
  >= 0xE1 && <= 0xEF || 0xFE => false,
  _ => true,
};

int _finDeDatos(Uint8List foto, int desde) {
  for (var i = desde; i + 1 < foto.length; i++) {
    if (foto[i] != 0xFF) continue;
    final marca = foto[i + 1];
    final esImagen =
        marca == 0x00 || marca == 0xFF || (marca >= 0xD0 && marca <= 0xD7);
    if (!esImagen) return i;
  }
  return foto.length;
}

/// El giro que anota la cámara (1 a 8). Sin él, las fotos verticales se ven
/// acostadas.
int _giro(Uint8List exif) {
  // Los primeros 6 bytes son "Exif" y dos ceros.
  if (exif.length < 16) return 1;
  final tiff = ByteData.sublistView(exif, 6);
  final Endian orden;
  if (_dice(exif, 6, 'II')) {
    orden = Endian.little;
  } else if (_dice(exif, 6, 'MM')) {
    orden = Endian.big;
  } else {
    return 1;
  }

  final inicio = tiff.getUint32(4, orden);
  if (inicio + 2 > tiff.lengthInBytes) return 1;
  final entradas = tiff.getUint16(inicio, orden);
  for (var n = 0; n < entradas; n++) {
    final entrada = inicio + 2 + n * 12;
    if (entrada + 12 > tiff.lengthInBytes) break;
    if (tiff.getUint16(entrada, orden) == 0x0112) {
      final giro = tiff.getUint16(entrada + 8, orden);
      return giro >= 1 && giro <= 8 ? giro : 1;
    }
  }
  return 1;
}

/// Un bloque EXIF nuevo que lleva el giro y nada más.
List<int> _exifConGiro(int giro) => giro == 1
    ? const []
    : [
        0xFF, 0xE1, 0, 34, // Marca y tamaño.
        ...'Exif\x00\x00MM\x00*'.codeUnits,
        0, 0, 0, 8, 0, 1, // Una sola entrada:
        0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, giro, 0, 0, // el giro.
        0, 0, 0, 0,
      ];

Uint8List _png(Uint8List foto) {
  final datos = ByteData.sublistView(foto);
  final salida = BytesBuilder()..add(_firmaPng.codeUnits);
  var i = 8;

  while (i + 12 <= foto.length) {
    final fin = i + 12 + datos.getUint32(i);
    if (fin > foto.length) break;
    final tipo = String.fromCharCodes(foto, i + 4, i + 8);
    // Las partes obligatorias empiezan con mayúscula.
    final obligatoria = foto[i + 4] >= 0x41 && foto[i + 4] <= 0x5A;
    if (obligatoria || _pngOpcionales.contains(tipo)) {
      salida.add(Uint8List.sublistView(foto, i, fin));
    }
    if (tipo == 'IEND') break;
    i = fin;
  }
  return salida.takeBytes();
}

Uint8List _webp(Uint8List foto) {
  final datos = ByteData.sublistView(foto);
  final salida = BytesBuilder();
  var i = 12;

  while (i + 8 <= foto.length) {
    final tamano = datos.getUint32(i + 4, Endian.little);
    final fin = i + 8 + tamano;
    if (fin > foto.length) break;
    final tipo = String.fromCharCodes(foto, i, i + 4);
    if (_partesWebp.contains(tipo)) {
      final parte = foto.sublist(i, fin);
      // Apaga los avisos de "trae EXIF" y "trae XMP".
      if (tipo == 'VP8X' && tamano > 0) parte[8] &= ~0x0C;
      salida.add(parte);
      // Cada parte ocupa una cantidad par de bytes.
      if (tamano.isOdd) salida.addByte(0);
    }
    i = fin + tamano % 2;
  }

  final partes = salida.takeBytes();
  final cabecera = Uint8List(12)
    ..setAll(0, 'RIFF'.codeUnits)
    ..setAll(8, 'WEBP'.codeUnits);
  ByteData.sublistView(cabecera).setUint32(4, partes.length + 4, Endian.little);
  return (BytesBuilder()
        ..add(cabecera)
        ..add(partes))
      .takeBytes();
}
