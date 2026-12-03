<?php

use App\Models\Categoria;
use App\Models\Configuracion;
use App\Models\Denuncia;
use App\Models\Publicacion;
use App\Models\ReferenciaMensual;
use App\Models\Resena;
use App\Models\SolicitudCompra;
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

test('el endpoint api de precio sugerido devuelve exactamente lo mismo que la web incluyendo referencias', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $categoria = Categoria::factory()->create();

    foreach ([1000, 1200, 1400, 1600, 1800] as $precio) {
        Publicacion::factory()->create([
            'categoria_id' => $categoria->id,
            'precio' => $precio,
            'unidad' => 'kg',
            'estado' => Publicacion::ESTADO_ACTIVA,
        ]);
    }

    ReferenciaMensual::create([
        'mes' => now()->startOfMonth()->toDateString(),
        'categoria_id' => $categoria->id,
        'producto' => 'Tomate perita',
        'unidad' => 'kg',
        'precio_referencia' => 1350,
    ]);

    $webResponse = $this->actingAs($productor)
        ->getJson(route('categorias.precio-sugerido', [
            'categoria' => $categoria->id,
            'unidad' => 'kg',
            'titulo' => 'Tomate perita fresco',
        ]));
    $webResponse->assertOk();

    auth()->logout();
    Sanctum::actingAs($productor);

    $apiResponse = $this->getJson("/api/categorias/{$categoria->id}/precio-sugerido?unidad=kg&titulo=Tomate%20perita%20fresco");
    $apiResponse->assertOk();
    expect($apiResponse->json())->toBe($webResponse->json());
    $apiResponse->assertJsonPath('referencias.0.coincide', true);
});

test('el endpoint api del mapa devuelve exactamente lo mismo que la web', function () {
    $usuario = User::factory()->create();
    $prodConUbicacion = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'lat' => -25.2458,
        'lng' => -57.7345,
    ]);
    $prodSinUbicacion = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'lat' => null,
        'lng' => null,
    ]);

    $pubActiva = Publicacion::factory()->create([
        'usuario_id' => $prodConUbicacion->id,
        'titulo' => 'Pomelos mapa',
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    Publicacion::factory()->create([
        'usuario_id' => $prodConUbicacion->id,
        'estado' => Publicacion::ESTADO_PAUSADA,
    ]);
    Publicacion::factory()->create([
        'usuario_id' => $prodSinUbicacion->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $webResponse = $this->actingAs($usuario)->getJson(route('publicaciones.mapa'));
    $webResponse->assertOk();

    auth()->logout();
    Sanctum::actingAs($usuario);

    $apiResponse = $this->getJson('/api/publicaciones/mapa');
    $apiResponse->assertOk();
    expect($apiResponse->json())->toBe($webResponse->json());
    $apiResponse->assertJsonCount(1);
    $apiResponse->assertJsonPath('0.id', $pubActiva->id);
});

test('el endpoint api de mis publicaciones devuelve todos los estados, filtro y resumen y bloquea compradores', function () {
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    Sanctum::actingAs($comprador);

    $this->getJson('/api/mis-publicaciones')->assertForbidden();

    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $activa = Publicacion::factory()->create(['usuario_id' => $productor->id, 'estado' => Publicacion::ESTADO_ACTIVA]);
    $pausada = Publicacion::factory()->create(['usuario_id' => $productor->id, 'estado' => Publicacion::ESTADO_PAUSADA]);
    $bloqueada = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'estado' => Publicacion::ESTADO_BLOQUEADA,
        'motivo_bloqueo' => 'Precio incorrecto',
    ]);
    // Publicación de otro productor no debe aparecer
    Publicacion::factory()->create(['estado' => Publicacion::ESTADO_ACTIVA]);

    SolicitudCompra::create([
        'publicacion_id' => $activa->id,
        'usuario_id' => $comprador->id,
        'cantidad' => 1,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);

    $response = $this->getJson('/api/mis-publicaciones');
    $response->assertOk();
    $response->assertJsonCount(3, 'data');
    $response->assertJsonPath('resumen.activas', 1);
    $response->assertJsonPath('resumen.pausadas', 1);
    $response->assertJsonPath('resumen.vendidas', 0);
    $response->assertJsonPath('resumen.bloqueadas', 1);
    $response->assertJsonPath('resumen.solicitudes_pendientes', 1);

    // Filtro por estado bloqueada incluye motivo_bloqueo
    $resBloqueada = $this->getJson('/api/mis-publicaciones?estado=bloqueada');
    $resBloqueada->assertOk();
    $resBloqueada->assertJsonCount(1, 'data');
    $resBloqueada->assertJsonPath('data.0.id', $bloqueada->id);
    $resBloqueada->assertJsonPath('data.0.motivo_bloqueo', 'Precio incorrecto');

    // Filtro por pausada
    $resPausada = $this->getJson('/api/mis-publicaciones?estado=pausada');
    $resPausada->assertOk();
    $resPausada->assertJsonCount(1, 'data');
    $resPausada->assertJsonPath('data.0.id', $pausada->id);
});

test('el endpoint api de perfil publico de productor no expone email telefono ni coordenadas y devuelve 404 para no productores o inhabilitados', function () {
    $lector = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    Sanctum::actingAs($lector);

    $productor = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'name' => 'Don Raúl',
        'email' => 'privado@naineck.test',
        'telefono' => '3718554433',
        'localidad' => 'Laguna Naineck',
        'lat' => -25.2458,
        'lng' => -57.7345,
        'numero_socio' => 'SOC-777',
        'socio_validado' => true,
    ]);

    $pubActiva = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'estado' => Publicacion::ESTADO_PAUSADA,
    ]);

    Resena::factory()->create([
        'publicacion_id' => $pubActiva->id,
        'usuario_id' => $lector->id,
        'puntuacion' => 5,
    ]);

    $response = $this->getJson("/api/productores/{$productor->id}");
    $response->assertOk();
    $response->assertJsonCount(1, 'data');
    $response->assertJsonPath('data.0.id', $pubActiva->id);
    $response->assertJsonPath('productor.id', $productor->id);
    $response->assertJsonPath('productor.name', 'Don Raúl');
    $response->assertJsonPath('productor.socio_validado', true);
    $response->assertJsonPath('productor.localidad', 'Laguna Naineck');
    $response->assertJsonPath('cantidad_resenas', 1);
    $response->assertJsonPath('puntuacion_promedio', 5);
    $response->assertJsonMissingPath('productor.email');
    $response->assertJsonMissingPath('productor.telefono');
    $response->assertJsonMissingPath('productor.lat');
    $response->assertJsonMissingPath('productor.lng');
    $response->assertJsonMissingPath('productor.numero_socio');

    // No productor devuelve 404
    $this->getJson("/api/productores/{$lector->id}")->assertNotFound();

    // Productor inhabilitado devuelve 404
    $inhabilitado = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'inhabilitado' => true,
    ]);
    $this->getJson("/api/productores/{$inhabilitado->id}")->assertNotFound();
});

test('el endpoint api de publicaciones sugeridas devuelve publicaciones activas ajenas priorizando socios validados', function () {
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    Sanctum::actingAs($comprador);

    $productorSocio = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'socio_validado' => true,
    ]);
    $productorNoSocio = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'socio_validado' => false,
    ]);

    $pubSocio = Publicacion::factory()->create([
        'usuario_id' => $productorSocio->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
        'created_at' => now()->subDays(3),
    ]);
    $pubNoSocio = Publicacion::factory()->create([
        'usuario_id' => $productorNoSocio->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
        'created_at' => now()->subDay(),
    ]);
    Publicacion::factory()->create([
        'usuario_id' => $comprador->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $response = $this->getJson('/api/publicaciones/sugeridas');
    $response->assertOk()
        ->assertJsonCount(2, 'data')
        ->assertJsonPath('data.0.id', $pubSocio->id)
        ->assertJsonPath('data.1.id', $pubNoSocio->id);
});

test('el detalle api devuelve mi_solicitud y mi_denuncia en null si el usuario no tiene y no los incluye en el listado', function () {
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $otroComprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create(['estado' => Publicacion::ESTADO_ACTIVA]);

    // Solicitud y denuncia de otro usuario no deben filtrarse al comprador actual
    SolicitudCompra::create([
        'publicacion_id' => $publicacion->id,
        'usuario_id' => $otroComprador->id,
        'cantidad' => 1,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);
    Denuncia::create([
        'publicacion_id' => $publicacion->id,
        'usuario_id' => $otroComprador->id,
        'motivo' => 'Motivo ajeno',
        'estado' => Denuncia::ESTADO_PENDIENTE,
    ]);

    Sanctum::actingAs($comprador);

    // En el detalle aparecen explícitamente en null
    $detalle = $this->getJson("/api/publicaciones/{$publicacion->id}");
    $detalle->assertOk();
    expect($detalle->json('data'))->toHaveKeys(['mi_solicitud', 'mi_denuncia']);
    expect($detalle->json('data.mi_solicitud'))->toBeNull();
    expect($detalle->json('data.mi_denuncia'))->toBeNull();

    // En el listado no se exponen para no alterar la respuesta
    $listado = $this->getJson('/api/publicaciones');
    $listado->assertOk()
        ->assertJsonMissingPath('data.0.mi_solicitud')
        ->assertJsonMissingPath('data.0.mi_denuncia');
});

test('el detalle api devuelve la ultima solicitud de compra y la denuncia propias con solo estado y created_at', function () {
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create(['estado' => Publicacion::ESTADO_ACTIVA]);

    // Una solicitud rechazada más vieja y otra pendiente más reciente
    SolicitudCompra::create([
        'publicacion_id' => $publicacion->id,
        'usuario_id' => $comprador->id,
        'cantidad' => 1,
        'estado' => SolicitudCompra::ESTADO_RECHAZADA,
        'created_at' => now()->subDays(2),
    ]);
    SolicitudCompra::create([
        'publicacion_id' => $publicacion->id,
        'usuario_id' => $comprador->id,
        'cantidad' => 2,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
        'created_at' => now()->subHour(),
    ]);

    Denuncia::create([
        'publicacion_id' => $publicacion->id,
        'usuario_id' => $comprador->id,
        'motivo' => 'Precio engañoso',
        'descripcion' => 'No coincide con lo publicado',
        'estado' => Denuncia::ESTADO_PENDIENTE,
    ]);

    Sanctum::actingAs($comprador);

    $response = $this->getJson("/api/publicaciones/{$publicacion->id}");
    $response->assertOk()
        ->assertJsonPath('data.mi_solicitud.estado', SolicitudCompra::ESTADO_PENDIENTE)
        ->assertJsonPath('data.mi_denuncia.estado', Denuncia::ESTADO_PENDIENTE);

    expect(array_keys($response->json('data.mi_solicitud')))->toEqualCanonicalizing(['estado', 'created_at']);
    expect(array_keys($response->json('data.mi_denuncia')))->toEqualCanonicalizing(['estado', 'created_at']);
    expect($response->json('data.mi_solicitud.created_at'))->toBeString()->not->toBeEmpty();
    expect($response->json('data.mi_denuncia.created_at'))->toBeString()->not->toBeEmpty();
});
