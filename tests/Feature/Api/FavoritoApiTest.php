<?php

use App\Models\Favorito;
use App\Models\Publicacion;
use App\Models\User;
use Laravel\Sanctum\Sanctum;

test('los endpoints de favoritos requieren autenticacion con token', function () {
    $publicacion = Publicacion::factory()->create();

    $this->getJson('/api/favoritos')->assertUnauthorized();
    $this->postJson("/api/publicaciones/{$publicacion->id}/favorito")->assertUnauthorized();
    $this->deleteJson("/api/publicaciones/{$publicacion->id}/favorito")->assertUnauthorized();
});

test('un usuario autenticado puede agregar una publicacion a favoritos', function () {
    $usuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    Sanctum::actingAs($usuario);

    $response = $this->postJson("/api/publicaciones/{$publicacion->id}/favorito");

    $response->assertOk()
        ->assertJson([
            'message' => 'Publicación agregada a favoritos.',
            'es_favorito' => true,
        ]);

    $this->assertDatabaseHas('favoritos', [
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion->id,
    ]);
});

test('agregar dos veces la misma publicacion a favoritos es idempotente y no duplica', function () {
    $usuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    Sanctum::actingAs($usuario);

    $this->postJson("/api/publicaciones/{$publicacion->id}/favorito")->assertOk();
    $this->postJson("/api/publicaciones/{$publicacion->id}/favorito")->assertOk();

    expect(Favorito::where('usuario_id', $usuario->id)->where('publicacion_id', $publicacion->id)->count())->toBe(1);
});

test('un usuario autenticado puede quitar una publicacion de favoritos', function () {
    $usuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    Favorito::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion->id,
    ]);

    Sanctum::actingAs($usuario);

    $response = $this->deleteJson("/api/publicaciones/{$publicacion->id}/favorito");

    $response->assertOk()
        ->assertJson([
            'message' => 'Publicación eliminada de favoritos.',
            'es_favorito' => false,
        ]);

    $this->assertDatabaseMissing('favoritos', [
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion->id,
    ]);
});

test('quitar una publicacion que no era favorita no da error', function () {
    $usuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    Sanctum::actingAs($usuario);

    $response = $this->deleteJson("/api/publicaciones/{$publicacion->id}/favorito");

    $response->assertOk()
        ->assertJson([
            'message' => 'Publicación eliminada de favoritos.',
            'es_favorito' => false,
        ]);
});

test('un usuario solo ve sus propias publicaciones favoritas y no las de otros', function () {
    $usuario1 = User::factory()->create();
    $usuario2 = User::factory()->create();

    $pub1 = Publicacion::factory()->create(['titulo' => 'Miel orgánica']);
    $pub2 = Publicacion::factory()->create(['titulo' => 'Queso criollo']);

    Favorito::create(['usuario_id' => $usuario1->id, 'publicacion_id' => $pub1->id]);
    Favorito::create(['usuario_id' => $usuario2->id, 'publicacion_id' => $pub2->id]);

    Sanctum::actingAs($usuario1);

    $response = $this->getJson('/api/favoritos');

    $response->assertOk()
        ->assertJsonCount(1, 'data')
        ->assertJsonPath('data.0.id', $pub1->id)
        ->assertJsonPath('data.0.es_favorito', true);
});

test('el detalle de publicacion en la API devuelve es_favorito correctamente', function () {
    $usuario = User::factory()->create();
    $publicacionFavorita = Publicacion::factory()->create();
    $publicacionNoFavorita = Publicacion::factory()->create();

    Favorito::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacionFavorita->id,
    ]);

    Sanctum::actingAs($usuario);

    $res1 = $this->getJson("/api/publicaciones/{$publicacionFavorita->id}");
    $res1->assertOk()->assertJsonPath('data.es_favorito', true);

    $res2 = $this->getJson("/api/publicaciones/{$publicacionNoFavorita->id}");
    $res2->assertOk()->assertJsonPath('data.es_favorito', false);
});
