<?php

namespace App\Services;

/**
 * Quita de una foto los datos ocultos que agregan las cámaras (ubicación, modelo del
 * celular, fecha, miniaturas). Las fotos se ven sin iniciar sesión: con la ubicación
 * adentro, cualquiera sabría dónde se sacaron.
 *
 * No vuelve a comprimir la imagen: copia solo las partes que hacen falta para verla.
 * La app hace lo mismo antes de subirlas (mobile/lib/utils/limpiar_foto.dart).
 */
class LimpiadorFotos
{
    private const PNG = "\x89PNG\r\n\x1a\n";

    // Partes opcionales de un PNG que cambian cómo se ve. El resto se descarta.
    private const PNG_OPCIONALES = [
        'tRNS', 'gAMA', 'cHRM', 'sRGB', 'iCCP', 'cICP', 'sBIT', 'bKGD', 'pHYs', 'acTL', 'fcTL', 'fdAT',
    ];

    private const WEBP = ['VP8 ', 'VP8L', 'VP8X', 'ALPH', 'ANIM', 'ANMF', 'ICCP'];

    public static function limpiar(string $foto): string
    {
        return match (true) {
            str_starts_with($foto, "\xFF\xD8") => self::jpeg($foto),
            str_starts_with($foto, self::PNG) => self::png($foto),
            str_starts_with($foto, 'RIFF') && substr($foto, 8, 4) === 'WEBP' => self::webp($foto),
            default => $foto,
        };
    }

    private static function jpeg(string $foto): string
    {
        $largo = strlen($foto);
        $salida = '';
        $giro = 1;
        $i = 2;

        while (($i = strpos($foto, "\xFF", $i)) !== false && $i + 1 < $largo) {
            $marca = ord($foto[$i + 1]);

            // Relleno, o bytes sueltos que no son una marca.
            if ($marca === 0xFF || $marca === 0x00) {
                $i += $marca === 0xFF ? 1 : 2;

                continue;
            }
            // Fin de la imagen. Lo que sigue (miniaturas, video) también puede traer ubicación.
            if ($marca === 0xD9) {
                break;
            }
            // Marcas sin contenido.
            if ($marca === 0x01 || ($marca >= 0xD0 && $marca <= 0xD8)) {
                $i += 2;

                continue;
            }
            if ($i + 4 > $largo) {
                break;
            }

            $tamano = unpack('n', $foto, $i + 2)[1];
            if ($tamano < 2 || $i + 2 + $tamano > $largo) {
                break;
            }

            $contenido = substr($foto, $i + 4, $tamano - 2);
            if ($marca === 0xE1 && str_starts_with($contenido, "Exif\0")) {
                $giro = self::giro(substr($contenido, 6));
            }
            if (self::sirveEnJpeg($marca, $contenido)) {
                $salida .= substr($foto, $i, $tamano + 2);
            }
            $i += 2 + $tamano;

            // Después de SOS viene la imagen comprimida, hasta la próxima marca.
            if ($marca === 0xDA) {
                $fin = self::finDeDatos($foto, $i, $largo);
                $salida .= substr($foto, $i, $fin - $i);
                $i = $fin;
            }
        }

        return "\xFF\xD8".self::exifConGiro($giro).$salida."\xFF\xD9";
    }

    private static function sirveEnJpeg(int $marca, string $contenido): bool
    {
        return match (true) {
            $marca === 0xE0 => str_starts_with($contenido, "JFIF\0"),
            $marca === 0xE2 => str_starts_with($contenido, "ICC_PROFILE\0"),
            $marca === 0xEE => str_starts_with($contenido, 'Adobe'),
            // Los demás datos de aplicación y los comentarios.
            $marca >= 0xE1 && $marca <= 0xEF, $marca === 0xFE => false,
            default => true,
        };
    }

    private static function finDeDatos(string $foto, int $i, int $largo): int
    {
        while (($i = strpos($foto, "\xFF", $i)) !== false && $i + 1 < $largo) {
            $marca = ord($foto[$i + 1]);
            if ($marca !== 0x00 && $marca !== 0xFF && ! ($marca >= 0xD0 && $marca <= 0xD7)) {
                return $i;
            }
            $i += $marca === 0xFF ? 1 : 2;
        }

        return $largo;
    }

    /** El giro que anota la cámara (1 a 8). Sin él, las fotos verticales se ven acostadas. */
    private static function giro(string $tiff): int
    {
        $chico = str_starts_with($tiff, 'II');
        if (strlen($tiff) < 10 || (! $chico && ! str_starts_with($tiff, 'MM'))) {
            return 1;
        }
        [$corto, $largo] = $chico ? ['v', 'V'] : ['n', 'N'];

        $inicio = unpack($largo, $tiff, 4)[1];
        if ($inicio + 2 > strlen($tiff)) {
            return 1;
        }
        $entradas = unpack($corto, $tiff, $inicio)[1];
        for ($n = 0; $n < $entradas; $n++) {
            $entrada = $inicio + 2 + $n * 12;
            if ($entrada + 12 > strlen($tiff)) {
                break;
            }
            if (unpack($corto, $tiff, $entrada)[1] === 0x0112) {
                $giro = unpack($corto, $tiff, $entrada + 8)[1];

                return $giro >= 1 && $giro <= 8 ? $giro : 1;
            }
        }

        return 1;
    }

    /** Un bloque EXIF nuevo que lleva el giro y nada más. */
    private static function exifConGiro(int $giro): string
    {
        if ($giro === 1) {
            return '';
        }
        $exif = "Exif\0\0MM\0*".pack('NnnnNnnN', 8, 1, 0x0112, 3, 1, $giro, 0, 0);

        return "\xFF\xE1".pack('n', strlen($exif) + 2).$exif;
    }

    private static function png(string $foto): string
    {
        $salida = self::PNG;
        $i = 8;

        while ($i + 12 <= strlen($foto)) {
            $tamano = unpack('N', $foto, $i)[1] + 12;
            $tipo = substr($foto, $i + 4, 4);
            if ($i + $tamano > strlen($foto)) {
                break;
            }
            // Las partes obligatorias empiezan con mayúscula.
            if (ctype_upper($tipo[0]) || in_array($tipo, self::PNG_OPCIONALES, true)) {
                $salida .= substr($foto, $i, $tamano);
            }
            if ($tipo === 'IEND') {
                break;
            }
            $i += $tamano;
        }

        return $salida;
    }

    private static function webp(string $foto): string
    {
        $salida = '';
        $i = 12;

        while ($i + 8 <= strlen($foto)) {
            $tipo = substr($foto, $i, 4);
            $tamano = unpack('V', $foto, $i + 4)[1];
            if ($i + 8 + $tamano > strlen($foto)) {
                break;
            }
            if (in_array($tipo, self::WEBP, true)) {
                $parte = substr($foto, $i, 8 + $tamano);
                if ($tipo === 'VP8X' && $tamano > 0) {
                    // Apaga los avisos de "trae EXIF" y "trae XMP".
                    $parte[8] = chr(ord($parte[8]) & ~0x0C);
                }
                // Cada parte ocupa una cantidad par de bytes.
                $salida .= $parte.($tamano % 2 === 1 ? "\0" : '');
            }
            $i += 8 + $tamano + $tamano % 2;
        }

        return 'RIFF'.pack('V', strlen($salida) + 4).'WEBP'.$salida;
    }
}
