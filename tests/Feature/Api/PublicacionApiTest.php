<?php

use App\Models\Categoria;
use App\Models\Configuracion;
use App\Models\Publicacion;
use App\Models\User;
use Illuminate\Database\SQLiteConnection;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;

function imagenPngValida(string $nombre = 'foto.png'): UploadedFile
{
    $bytesPng = base64_decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='
    );

    return UploadedFile::fake()->createWithContent($nombre, $bytesPng);
}

test('el listado api soporta busqueda por texto q, paginacion de a 12 y categorias con conteo de activas', function () {
    $usuario = User::factory()->create();
    Sanctum::actingAs($usuario);

    $catFrutas = Categoria::factory()->create(['nombre' => 'Frutas']);
    $catVerduras = Categoria::factory()->create(['nombre' => 'Verduras']);

    Publicacion::factory()->count(13)->create([
        'categoria_id' => $catFrutas->id,
        'titulo' => 'Banana dulce',
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    Publicacion::factory()->create([
        'categoria_id' => $catFrutas->id,
        'titulo' => 'Banana pausada',
        'estado' => Publicacion::ESTADO_PAUSADA,
    ]);

    $pubZapallo = Publicacion::factory()->create([
        'categoria_id' => $catVerduras->id,
        'titulo' => 'Zapallo criollo',
        'descripcion' => 'Ideal para locro',
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    // Página 1 (12 items) + metadata de paginación + categorías con conteo de activas
    $resPagina1 = $this->getJson('/api/publicaciones');
    $resPagina1->assertOk();
    $resPagina1->assertJsonCount(12, 'data');
    $resPagina1->assertJsonPath('meta.per_page', 12);
    $resPagina1->assertJsonPath('meta.total', 14);
    $resPagina1->assertJsonPath('categorias.0.nombre', 'Frutas');
    $resPagina1->assertJsonPath('categorias.0.publicaciones_count', 13);
    $resPagina1->assertJsonPath('categorias.1.nombre', 'Verduras');
    $resPagina1->assertJsonPath('categorias.1.publicaciones_count', 1);

    // Página 2 (los 2 restantes)
    $resPagina2 = $this->getJson('/api/publicaciones?page=2');
    $resPagina2->assertOk();
    $resPagina2->assertJsonCount(2, 'data');

    // Búsqueda por texto ?q= en descripción
    $resBusqueda = $this->getJson('/api/publicaciones?q=locro');
    $resBusqueda->assertOk();
    $resBusqueda->assertJsonCount(1, 'data');
    $resBusqueda->assertJsonPath('data.0.id', $pubZapallo->id);
});

test('el listado api ordena por cercania e incluye distancia cuando se envian lat y lng', function () {
    if (DB::connection() instanceof SQLiteConnection) {
        $pdo = DB::connection()->getPdo();
        $pdo->sqliteCreateFunction('cos', 'cos', 1);
        $pdo->sqliteCreateFunction('sin', 'sin', 1);
        $pdo->sqliteCreateFunction('acos', 'acos', 1);
        $pdo->sqliteCreateFunction('radians', fn ($deg) => deg2rad((float) $deg), 1);
    }

    $comprador = User::factory()->create();
    Sanctum::actingAs($comprador);

    $prodCercano = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'lat' => -25.2460,
        'lng' => -57.7340,
    ]);
    $prodLejano = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'lat' => -26.1850,
        'lng' => -58.1750,
    ]);

    $pubLejana = Publicacion::factory()->create([
        'usuario_id' => $prodLejano->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    $pubCercana = Publicacion::factory()->create([
        'usuario_id' => $prodCercano->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $response = $this->getJson('/api/publicaciones?lat=-25.2458&lng=-57.7345');

    $response->assertOk();
    $response->assertJsonCount(2, 'data');
    $response->assertJsonPath('data.0.id', $pubCercana->id);
    $response->assertJsonPath('data.1.id', $pubLejana->id);
    expect($response->json('data.0.distancia'))->toBeFloat();
    expect($response->json('data.0.distancia'))->toBeLessThan($response->json('data.1.distancia'));
});

test('un productor puede crear una publicacion con 3 fotos via api y recibe sus urls y orden', function () {
    Storage::fake('public');

    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $categoria = Categoria::factory()->create();

    $response = $this->post('/api/publicaciones', [
        'categoria_id' => $categoria->id,
        'titulo' => 'Mandioca fresca',
        'descripcion' => 'Recién cosechada',
        'precio' => 800,
        'unidad' => 'kg',
        'stock' => 100,
        'fotos' => [
            imagenPngValida('uno.png'),
            imagenPngValida('dos.png'),
            imagenPngValida('tres.png'),
        ],
    ], ['Accept' => 'application/json']);

    $response->assertCreated();
    $response->assertJsonCount(3, 'data.fotos');
    $response->assertJsonPath('data.fotos.0.orden', 0);
    $response->assertJsonPath('data.fotos.1.orden', 1);
    $response->assertJsonPath('data.fotos.2.orden', 2);

    $fotos = $response->json('data.fotos');
    foreach ($fotos as $foto) {
        expect($foto['url'])->toBeString()->not->toBeEmpty();
        Storage::disk('public')->assertExists($foto['ruta']);
    }
});

test('crear una publicacion via api con un archivo no valido o superando el maximo de fotos devuelve 422', function () {
    Storage::fake('public');
    Configuracion::fijar('fotos_maximo', 2);

    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $categoria = Categoria::factory()->create();

    $archivoPdf = UploadedFile::fake()->create('documento.pdf', 100, 'application/pdf');

    $resInvalida = $this->post('/api/publicaciones', [
        'categoria_id' => $categoria->id,
        'titulo' => 'Con archivo invalido',
        'descripcion' => 'Desc',
        'precio' => 500,
        'unidad' => 'kg',
        'stock' => 10,
        'fotos' => [$archivoPdf],
    ], ['Accept' => 'application/json']);

    $resInvalida->assertStatus(422)
        ->assertJsonValidationErrors(['fotos.0']);

    $resExceso = $this->post('/api/publicaciones', [
        'categoria_id' => $categoria->id,
        'titulo' => 'Muchas fotos',
        'descripcion' => 'Desc',
        'precio' => 500,
        'unidad' => 'kg',
        'stock' => 10,
        'fotos' => [
            imagenPngValida('1.png'),
            imagenPngValida('2.png'),
            imagenPngValida('3.png'),
        ],
    ], ['Accept' => 'application/json']);

    $resExceso->assertStatus(422)
        ->assertJsonValidationErrors(['fotos']);
});

test('editar una publicacion via api permite borrar, reordenar y agregar fotos', function () {
    Storage::fake('public');

    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $publicacion = Publicacion::factory()->create(['usuario_id' => $productor->id]);
    $ruta1 = imagenPngValida('a.png')->store("publicaciones/{$publicacion->id}", 'public');
    $ruta2 = imagenPngValida('b.png')->store("publicaciones/{$publicacion->id}", 'public');
    $ruta3 = imagenPngValida('c.png')->store("publicaciones/{$publicacion->id}", 'public');

    $foto1 = $publicacion->fotos()->create(['ruta' => $ruta1, 'orden' => 0]);
    $foto2 = $publicacion->fotos()->create(['ruta' => $ruta2, 'orden' => 1]);
    $foto3 = $publicacion->fotos()->create(['ruta' => $ruta3, 'orden' => 2]);

    $response = $this->post("/api/publicaciones/{$publicacion->id}", [
        '_method' => 'PUT',
        'titulo' => 'Actualizada con fotos',
        'fotos_eliminar' => [$foto1->id],
        'fotos_orden' => [$foto3->id, $foto2->id],
        'fotos' => [imagenPngValida('d.png')],
    ], ['Accept' => 'application/json']);

    $response->assertOk();
    $response->assertJsonCount(3, 'data.fotos');
    $response->assertJsonPath('data.fotos.0.id', $foto3->id);
    $response->assertJsonPath('data.fotos.0.orden', 0);
    $response->assertJsonPath('data.fotos.1.id', $foto2->id);
    $response->assertJsonPath('data.fotos.1.orden', 1);
    $response->assertJsonPath('data.fotos.2.orden', 2);

    Storage::disk('public')->assertMissing($ruta1);
    $this->assertDatabaseMissing('publicacion_fotos', ['id' => $foto1->id]);
});
