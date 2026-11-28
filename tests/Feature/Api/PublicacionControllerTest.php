<?php

use App\Models\Categoria;
use App\Models\Publicacion;
use App\Models\User;
use Laravel\Sanctum\Sanctum;

test('los endpoints de publicaciones requieren autenticacion con token', function () {
    $publicacion = Publicacion::factory()->create();

    $this->getJson('/api/publicaciones')->assertUnauthorized();
    $this->getJson("/api/publicaciones/{$publicacion->id}")->assertUnauthorized();
    $this->postJson('/api/publicaciones', [])->assertUnauthorized();
    $this->putJson("/api/publicaciones/{$publicacion->id}", [])->assertUnauthorized();
    $this->patchJson("/api/publicaciones/{$publicacion->id}/estado", [])->assertUnauthorized();
});

test('el listado de publicaciones solo devuelve publicaciones activas', function () {
    $usuario = User::factory()->create();
    Sanctum::actingAs($usuario);

    $activa = Publicacion::factory()->create([
        'titulo' => 'Tomates frescos',
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $pausada = Publicacion::factory()->create([
        'titulo' => 'Papas pausadas',
        'estado' => Publicacion::ESTADO_PAUSADA,
    ]);

    $vendida = Publicacion::factory()->create([
        'titulo' => 'Lechugas agotadas',
        'estado' => Publicacion::ESTADO_VENDIDA,
    ]);

    $response = $this->getJson('/api/publicaciones');

    $response->assertOk();
    $response->assertJsonCount(1, 'data');
    $response->assertJsonPath('data.0.id', $activa->id);
    $response->assertJsonPath('data.0.titulo', 'Tomates frescos');
});

test('el listado de publicaciones puede filtrarse por categoria', function () {
    $usuario = User::factory()->create();
    Sanctum::actingAs($usuario);

    $catVerduras = Categoria::factory()->create(['nombre' => 'Verduras']);
    $catFrutas = Categoria::factory()->create(['nombre' => 'Frutas']);

    $pubVerdura = Publicacion::factory()->create([
        'categoria_id' => $catVerduras->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $pubFruta = Publicacion::factory()->create([
        'categoria_id' => $catFrutas->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $response = $this->getJson("/api/publicaciones?categoria_id={$catVerduras->id}");

    $response->assertOk();
    $response->assertJsonCount(1, 'data');
    $response->assertJsonPath('data.0.id', $pubVerdura->id);
    $response->assertJsonPath('data.0.categoria_id', $catVerduras->id);
});

test('el listado de publicaciones via api prioriza productores socios validados', function () {
    $usuario = User::factory()->create();
    Sanctum::actingAs($usuario);

    $socioValidado = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'socio_validado' => true,
    ]);

    $noSocio = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'socio_validado' => false,
    ]);

    $pubSocioVieja = Publicacion::factory()->create([
        'usuario_id' => $socioValidado->id,
        'titulo' => 'Publicacion de socio',
        'estado' => Publicacion::ESTADO_ACTIVA,
        'created_at' => now()->subDays(5),
    ]);

    $pubNoSocioReciente = Publicacion::factory()->create([
        'usuario_id' => $noSocio->id,
        'titulo' => 'Publicacion de no socio',
        'estado' => Publicacion::ESTADO_ACTIVA,
        'created_at' => now()->subDay(),
    ]);

    $response = $this->getJson('/api/publicaciones');

    $response->assertOk();
    $response->assertJsonCount(2, 'data');
    $response->assertJsonPath('data.0.id', $pubSocioVieja->id);
    $response->assertJsonPath('data.1.id', $pubNoSocioReciente->id);
});

test('un usuario puede ver el detalle de una publicacion', function () {
    $usuario = User::factory()->create();
    Sanctum::actingAs($usuario);

    $productor = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'name' => 'Don Pedro',
        'telefono' => '3718112233',
    ]);

    $categoria = Categoria::factory()->create(['nombre' => 'Citricos']);

    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'categoria_id' => $categoria->id,
        'titulo' => 'Pomelos rosados',
        'descripcion' => 'Cosechados en Laguna Naineck.',
        'precio' => 1200.50,
        'unidad' => 'cajón',
        'stock' => 15,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $response = $this->getJson("/api/publicaciones/{$publicacion->id}");

    $response->assertOk();
    $response->assertJsonPath('data.id', $publicacion->id);
    $response->assertJsonPath('data.titulo', 'Pomelos rosados');
    $response->assertJsonPath('data.precio', '1200.50');
    $response->assertJsonPath('data.unidad', 'cajón');
    $response->assertJsonPath('data.categoria.nombre', 'Citricos');
    $response->assertJsonPath('data.usuario.name', 'Don Pedro');
    $response->assertJsonPath('data.usuario.telefono', '3718112233');
});

test('un productor puede crear una publicacion via API', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $categoria = Categoria::factory()->create();

    $payload = [
        'categoria_id' => $categoria->id,
        'titulo' => 'Miel pura de monte',
        'descripcion' => 'Frasco de miel 1kg',
        'precio' => 2500,
        'unidad' => 'frasco',
        'stock' => 20,
    ];

    $response = $this->postJson('/api/publicaciones', $payload);

    $response->assertCreated();
    $response->assertJsonPath('data.titulo', 'Miel pura de monte');
    $response->assertJsonPath('data.precio', '2500.00');
    $response->assertJsonPath('data.usuario_id', $productor->id);

    $this->assertDatabaseHas('publicaciones', [
        'usuario_id' => $productor->id,
        'categoria_id' => $categoria->id,
        'titulo' => 'Miel pura de monte',
        'stock' => 20,
    ]);
});

test('un comprador no puede crear una publicacion via API y recibe 403', function () {
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    Sanctum::actingAs($comprador);

    $categoria = Categoria::factory()->create();

    $payload = [
        'categoria_id' => $categoria->id,
        'titulo' => 'Intento Comprador',
        'descripcion' => 'No debería permitirse',
        'precio' => 1000,
        'unidad' => 'kg',
        'stock' => 5,
    ];

    $response = $this->postJson('/api/publicaciones', $payload);

    $response->assertForbidden();
    $this->assertDatabaseMissing('publicaciones', [
        'titulo' => 'Intento Comprador',
    ]);
});

test('el dueno de la publicacion puede editarla via API', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'titulo' => 'Titulo Original',
        'precio' => 1000,
    ]);

    $payload = [
        'titulo' => 'Titulo Actualizado',
        'precio' => 1500,
    ];

    $response = $this->putJson("/api/publicaciones/{$publicacion->id}", $payload);

    $response->assertOk();
    $response->assertJsonPath('data.titulo', 'Titulo Actualizado');
    $response->assertJsonPath('data.precio', '1500.00');

    $this->assertDatabaseHas('publicaciones', [
        'id' => $publicacion->id,
        'titulo' => 'Titulo Actualizado',
        'precio' => 1500,
    ]);
});

test('un usuario que no es el dueno recibe 403 al intentar editar una publicacion', function () {
    $dueno = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $otroUsuario = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);

    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $dueno->id,
        'titulo' => 'Titulo Original',
    ]);

    Sanctum::actingAs($otroUsuario);

    $response = $this->putJson("/api/publicaciones/{$publicacion->id}", [
        'titulo' => 'Intento Hacker',
    ]);

    $response->assertForbidden();
    $this->assertDatabaseMissing('publicaciones', [
        'titulo' => 'Intento Hacker',
    ]);
});

test('el dueno puede cambiar el estado de su publicacion via API', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $response = $this->patchJson("/api/publicaciones/{$publicacion->id}/estado", [
        'estado' => Publicacion::ESTADO_PAUSADA,
    ]);

    $response->assertOk();
    $response->assertJsonPath('data.estado', Publicacion::ESTADO_PAUSADA);

    $this->assertDatabaseHas('publicaciones', [
        'id' => $publicacion->id,
        'estado' => Publicacion::ESTADO_PAUSADA,
    ]);
});

test('cambiar estado con un valor invalido devuelve 422', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    Sanctum::actingAs($productor);

    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
    ]);

    $response = $this->patchJson("/api/publicaciones/{$publicacion->id}/estado", [
        'estado' => 'estado_inventado',
    ]);

    $response->assertStatus(422);
    $response->assertJsonValidationErrors(['estado']);
});

test('las respuestas del listado y detalle de publicaciones via API incluyen socio_validado y no exponen numero_socio', function () {
    $lector = User::factory()->create();
    Sanctum::actingAs($lector);

    $socio = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'numero_socio' => 'SOCIO-SECRET-999',
        'socio_validado' => true,
    ]);

    $noSocio = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'numero_socio' => null,
        'socio_validado' => false,
    ]);

    $pubSocio = Publicacion::factory()->create([
        'usuario_id' => $socio->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $pubNoSocio = Publicacion::factory()->create([
        'usuario_id' => $noSocio->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $responseIndex = $this->getJson('/api/publicaciones');
    $responseIndex->assertOk();
    $responseIndex->assertJsonPath('data.0.id', $pubSocio->id);
    $responseIndex->assertJsonPath('data.0.usuario.socio_validado', true);
    $responseIndex->assertJsonMissingPath('data.0.usuario.numero_socio');
    $responseIndex->assertJsonPath('data.1.id', $pubNoSocio->id);
    $responseIndex->assertJsonPath('data.1.usuario.socio_validado', false);
    $responseIndex->assertJsonMissingPath('data.1.usuario.numero_socio');

    $responseShowSocio = $this->getJson("/api/publicaciones/{$pubSocio->id}");
    $responseShowSocio->assertOk();
    $responseShowSocio->assertJsonPath('data.usuario.socio_validado', true);
    $responseShowSocio->assertJsonMissingPath('data.usuario.numero_socio');

    $responseShowNoSocio = $this->getJson("/api/publicaciones/{$pubNoSocio->id}");
    $responseShowNoSocio->assertOk();
    $responseShowNoSocio->assertJsonPath('data.usuario.socio_validado', false);
    $responseShowNoSocio->assertJsonMissingPath('data.usuario.numero_socio');
});

test('ni el listado ni el detalle en la api exponen email ni coordenadas del productor pero incluyen localidad', function () {
    $comprador = User::factory()->create([
        'lat' => null,
        'lng' => null,
    ]);
    Sanctum::actingAs($comprador);

    $productor = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'email' => 'privado@chacra.test',
        'localidad' => 'Laguna Naineck',
        'lat' => -25.2111,
        'lng' => -58.1111,
    ]);

    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $responseIndex = $this->getJson('/api/publicaciones');
    $responseIndex->assertOk();
    $responseIndex->assertJsonPath('data.0.usuario.localidad', 'Laguna Naineck');
    $responseIndex->assertJsonMissingPath('data.0.usuario.email');
    $responseIndex->assertJsonMissingPath('data.0.usuario.lat');
    $responseIndex->assertJsonMissingPath('data.0.usuario.lng');

    $responseShow = $this->getJson("/api/publicaciones/{$publicacion->id}");
    $responseShow->assertOk();
    $responseShow->assertJsonPath('data.usuario.localidad', 'Laguna Naineck');
    $responseShow->assertJsonMissingPath('data.usuario.email');
    $responseShow->assertJsonMissingPath('data.usuario.lat');
    $responseShow->assertJsonMissingPath('data.usuario.lng');
    $responseShow->assertJsonMissingPath('data.distancia_km');
});

test('el detalle en la api incluye distancia_km solo cuando comprador y productor tienen ubicacion', function () {
    $comprador = User::factory()->create([
        'lat' => -25.2000,
        'lng' => -58.1000,
    ]);
    Sanctum::actingAs($comprador);

    $productorConUbicacion = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'localidad' => 'Colonia Sarmiento',
        'lat' => -25.2500,
        'lng' => -58.1500,
    ]);

    $productorSinUbicacion = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'localidad' => null,
        'lat' => null,
        'lng' => null,
    ]);

    $pubConUbicacion = Publicacion::factory()->create([
        'usuario_id' => $productorConUbicacion->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $pubSinUbicacion = Publicacion::factory()->create([
        'usuario_id' => $productorSinUbicacion->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $distanciaEsperada = $comprador->distanciaKmHasta($productorConUbicacion);

    $responseCon = $this->getJson("/api/publicaciones/{$pubConUbicacion->id}");
    $responseCon->assertOk();
    $responseCon->assertJsonPath('data.distancia_km', $distanciaEsperada);
    $responseCon->assertJsonPath('data.usuario.localidad', 'Colonia Sarmiento');
    $responseCon->assertJsonMissingPath('data.usuario.lat');
    $responseCon->assertJsonMissingPath('data.usuario.lng');

    $responseSin = $this->getJson("/api/publicaciones/{$pubSinUbicacion->id}");
    $responseSin->assertOk();
    $responseSin->assertJsonMissingPath('data.distancia_km');
});
