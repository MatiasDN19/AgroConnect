<?php

use App\Models\Categoria;
use App\Models\Publicacion;
use App\Models\User;
use App\Services\LimpiadorFotos;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;

/** Un bloque EXIF con el giro pedido y un texto que hace de ubicación. */
function exifDePrueba(int $giro, bool $chico = false): string
{
    $tiff = $chico
        ? "II*\0".pack('VvvvVvvV', 8, 1, 0x0112, 3, 1, $giro, 0, 0)
        : "MM\0*".pack('NnnnNnnN', 8, 1, 0x0112, 3, 1, $giro, 0, 0);

    return "Exif\0\0".$tiff.'UBICACION-SECRETA';
}

function parteJpeg(int $marca, string $contenido): string
{
    return "\xFF".chr($marca).pack('n', strlen($contenido) + 2).$contenido;
}

function partePng(string $tipo, string $contenido): string
{
    return pack('N', strlen($contenido)).$tipo.$contenido.pack('N', crc32($tipo.$contenido));
}

function imagenDePrueba(string $formato): string
{
    $imagen = imagecreatetruecolor(60, 40);
    imagefilledrectangle($imagen, 0, 0, 30, 40, imagecolorallocate($imagen, 200, 60, 30));
    ob_start();
    match ($formato) {
        'jpeg' => imagejpeg($imagen, null, 90),
        'png' => imagepng($imagen),
        'webp' => imagewebp($imagen, null, 90),
    };

    return ob_get_clean();
}

/** La misma imagen con ubicación en cada lugar donde la puede traer. */
function jpegConUbicacion(int $giro = 6, bool $chico = false): string
{
    return "\xFF\xD8"
        .parteJpeg(0xE1, exifDePrueba($giro, $chico))
        .parteJpeg(0xE1, "http://ns.adobe.com/xap/1.0/\0UBICACION-SECRETA")
        .parteJpeg(0xE2, "MPF\0UBICACION-SECRETA")
        .parteJpeg(0xE2, "ICC_PROFILE\0PERFIL-DE-COLOR")
        .parteJpeg(0xFE, 'UBICACION-SECRETA')
        .substr(imagenDePrueba('jpeg'), 2)
        // Algunos celulares agregan otra imagen o un video después del final.
        .'UBICACION-SECRETA';
}

/** @return array<int, int> */
function pixeles(string $foto): array
{
    $imagen = imagecreatefromstring($foto);

    return array_map(fn (int $x) => imagecolorat($imagen, $x, 20), range(0, imagesx($imagen) - 1));
}

test('a un jpg le saca la ubicacion sin cambiar la imagen', function () {
    $foto = jpegConUbicacion();
    $limpia = LimpiadorFotos::limpiar($foto);

    expect($limpia)->not->toContain('UBICACION-SECRETA')
        ->toContain('PERFIL-DE-COLOR')
        ->and(pixeles($limpia))->toBe(pixeles($foto));
});

test('conserva el giro de las fotos verticales', function (bool $chico) {
    $limpia = LimpiadorFotos::limpiar(jpegConUbicacion(6, $chico));

    expect($limpia)->toContain("Exif\0\0MM\0*".pack('NnnnNnnN', 8, 1, 0x0112, 3, 1, 6, 0, 0))
        ->and(LimpiadorFotos::limpiar(jpegConUbicacion(1, $chico)))->not->toContain('Exif');
})->with(['big endian' => false, 'little endian' => true]);

test('a un png le saca la ubicacion sin cambiar la imagen', function () {
    $png = imagenDePrueba('png');
    $foto = substr($png, 0, 33)
        .partePng('eXIf', 'UBICACION-SECRETA')
        .partePng('iTXt', 'UBICACION-SECRETA')
        .substr($png, 33).'UBICACION-SECRETA';
    $limpia = LimpiadorFotos::limpiar($foto);

    expect($limpia)->not->toContain('UBICACION-SECRETA')
        ->and(pixeles($limpia))->toBe(pixeles($png));
});

test('a un webp le saca la ubicacion sin cambiar la imagen', function () {
    $webp = imagenDePrueba('webp');
    $partes = 'VP8X'.pack('V', 10).chr(0x0C)."\0\0\0".substr(pack('V', 59), 0, 3).substr(pack('V', 39), 0, 3)
        .substr($webp, 12)
        .'EXIF'.pack('V', 17)."UBICACION-SECRETA\0"
        .'XMP '.pack('V', 17)."UBICACION-SECRETA\0";
    $limpia = LimpiadorFotos::limpiar('RIFF'.pack('V', strlen($partes) + 4).'WEBP'.$partes);

    expect($limpia)->not->toContain('UBICACION-SECRETA')
        ->and(ord($limpia[20]))->toBe(0)
        ->and(unpack('V', $limpia, 4)[1])->toBe(strlen($limpia) - 8)
        ->and(pixeles($limpia))->toBe(pixeles($webp));
});

test('una foto sin datos ocultos queda igual', function (string $formato) {
    $foto = LimpiadorFotos::limpiar(imagenDePrueba($formato));

    expect(LimpiadorFotos::limpiar($foto))->toBe($foto)
        ->and(pixeles($foto))->toBe(pixeles(imagenDePrueba($formato)));
})->with(['jpeg', 'png', 'webp']);

test('un archivo cortado no da error ni deja pasar la ubicacion', function () {
    $foto = jpegConUbicacion();

    foreach (range(0, strlen($foto), 7) as $largo) {
        expect(LimpiadorFotos::limpiar(substr($foto, 0, $largo)))->not->toContain('UBICACION-SECRETA');
    }
});

test('al publicar, la foto se guarda sin la ubicacion', function () {
    Storage::fake('public');

    $this->actingAs(User::factory()->create(['rol' => User::ROL_PRODUCTOR]))
        ->post(route('publicaciones.store'), [
            'categoria_id' => Categoria::factory()->create()->id,
            'titulo' => 'Tomates',
            'descripcion' => 'Cosechados hoy.',
            'precio' => 1500,
            'unidad' => 'kg',
            'stock' => 10,
            'fotos' => [UploadedFile::fake()->createWithContent('campo.jpg', jpegConUbicacion())],
        ])
        ->assertSessionHasNoErrors();

    $ruta = Publicacion::sole()->fotos->sole()->ruta;
    expect($ruta)->toEndWith('.jpg')
        ->and(Storage::disk('public')->get($ruta))->not->toBeEmpty()->not->toContain('UBICACION-SECRETA');
});

test('el comando limpia las fotos ya publicadas', function () {
    Storage::fake('public');
    $disco = Storage::disk('public');
    $limpia = LimpiadorFotos::limpiar(imagenDePrueba('png'));
    $disco->put('publicaciones/1/vieja.jpg', jpegConUbicacion());
    $disco->put('publicaciones/2/limpia.png', $limpia);

    $this->artisan('agroconnect:limpiar-fotos --simular')
        ->expectsOutput('Fotos revisadas: 2. Con datos para quitar: 1.')
        ->assertSuccessful();
    expect($disco->get('publicaciones/1/vieja.jpg'))->toContain('UBICACION-SECRETA');

    $this->artisan('agroconnect:limpiar-fotos')
        ->expectsOutput('Fotos revisadas: 2. Limpiadas: 1.')
        ->assertSuccessful();
    expect($disco->get('publicaciones/1/vieja.jpg'))->not->toContain('UBICACION-SECRETA')
        ->and($disco->get('publicaciones/2/limpia.png'))->toBe($limpia)
        ->and($disco->allFiles('publicaciones'))->toHaveCount(2);

    $this->artisan('agroconnect:limpiar-fotos')
        ->expectsOutput('Fotos revisadas: 2. Limpiadas: 0.')
        ->assertSuccessful();
});
