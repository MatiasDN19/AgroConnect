<?php

use App\Models\Categoria;
use App\Models\Favorito;
use App\Models\Publicacion;
use App\Models\Resena;
use App\Models\User;
use Inertia\Testing\AssertableInertia as Assert;

test('los invitados no autenticados son redirigidos al login al intentar interactuar con favoritos', function () {
    $publicacion = Publicacion::factory()->create();

    $this->get(route('favoritos.index'))->assertRedirect(route('login'));
    $this->post(route('favoritos.store', $publicacion))->assertRedirect(route('login'));
    $this->delete(route('favoritos.destroy', $publicacion))->assertRedirect(route('login'));
});

test('un usuario autenticado puede agregar una publicación a sus favoritos', function () {
    $usuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create(['titulo' => 'Miel pura de monte']);

    $response = $this->actingAs($usuario)
        ->from(route('publicaciones.show', $publicacion))
        ->post(route('favoritos.store', $publicacion));

    $response->assertRedirect(route('publicaciones.show', $publicacion));
    $response->assertSessionHas('success', 'Publicación agregada a tus favoritos.');

    $this->assertDatabaseHas('favoritos', [
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion->id,
    ]);
});

test('agregar una publicación a favoritos es idempotente y no duplica registros', function () {
    $usuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    // Primer intento
    $this->actingAs($usuario)->post(route('favoritos.store', $publicacion));

    // Segundo intento con la misma publicación y usuario
    $response = $this->actingAs($usuario)->post(route('favoritos.store', $publicacion));

    $response->assertSessionHasNoErrors();

    // Debe existir exactamente 1 registro en la tabla
    expect(Favorito::where('usuario_id', $usuario->id)->where('publicacion_id', $publicacion->id)->count())->toBe(1);
});

test('el listado de favoritos muestra únicamente las publicaciones agregadas por el usuario autenticado', function () {
    $usuario = User::factory()->create();
    $otroUsuario = User::factory()->create();

    $categoria = Categoria::factory()->create(['nombre' => 'Frutas']);
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR, 'name' => 'Don Juan']);

    $publicacion1 = Publicacion::factory()->create([
        'categoria_id' => $categoria->id,
        'usuario_id' => $productor->id,
        'titulo' => 'Bananas',
    ]);

    $publicacion2 = Publicacion::factory()->create([
        'categoria_id' => $categoria->id,
        'usuario_id' => $productor->id,
        'titulo' => 'Mandarinas',
    ]);

    $publicacionAjena = Publicacion::factory()->create([
        'categoria_id' => $categoria->id,
        'usuario_id' => $productor->id,
        'titulo' => 'Naranjas de otro',
    ]);

    // Favoritos de usuario con timestamps diferenciados
    Favorito::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion1->id,
        'created_at' => now()->subMinutes(10),
    ]);
    Favorito::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion2->id,
        'created_at' => now(),
    ]);

    // Favorito de otro usuario
    Favorito::create(['usuario_id' => $otroUsuario->id, 'publicacion_id' => $publicacionAjena->id]);

    $response = $this->actingAs($usuario)->get(route('favoritos.index'));

    $response->assertOk();

    $response->assertInertia(fn (Assert $page) => $page
        ->component('Favoritos/Index')
        ->has('favoritos', 2)
        ->where('favoritos.0.publicacion.titulo', 'Mandarinas')
        ->where('favoritos.1.publicacion.titulo', 'Bananas')
    );
});

test('un usuario puede quitar su propio favorito', function () {
    $usuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    Favorito::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion->id,
    ]);

    $response = $this->actingAs($usuario)
        ->from(route('publicaciones.show', $publicacion))
        ->delete(route('favoritos.destroy', $publicacion));

    $response->assertRedirect(route('publicaciones.show', $publicacion));
    $response->assertSessionHas('success', 'Publicación eliminada de tus favoritos.');

    $this->assertDatabaseMissing('favoritos', [
        'usuario_id' => $usuario->id,
        'publicacion_id' => $publicacion->id,
    ]);
});

test('un usuario no puede eliminar el favorito de otro usuario', function () {
    $duenoFavorito = User::factory()->create();
    $otroUsuario = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    Favorito::create([
        'usuario_id' => $duenoFavorito->id,
        'publicacion_id' => $publicacion->id,
    ]);

    // Otro usuario intenta eliminar el favorito
    $response = $this->actingAs($otroUsuario)->delete(route('favoritos.destroy', $publicacion));

    $response->assertSessionHasNoErrors();

    // El favorito del dueño original sigue existiendo intacto
    $this->assertDatabaseHas('favoritos', [
        'usuario_id' => $duenoFavorito->id,
        'publicacion_id' => $publicacion->id,
    ]);
});

test('el detalle de publicacion indica es_favorito true cuando el usuario la tiene en favoritos y false en caso contrario', function () {
    $usuarioConFav = User::factory()->create();
    $usuarioSinFav = User::factory()->create();
    $publicacion = Publicacion::factory()->create();

    Favorito::create([
        'usuario_id' => $usuarioConFav->id,
        'publicacion_id' => $publicacion->id,
    ]);

    // Para el usuario que marcó como favorito debe ser true
    $resConFav = $this->actingAs($usuarioConFav)->get(route('publicaciones.show', $publicacion));
    $resConFav->assertOk();
    $resConFav->assertInertia(fn (Assert $page) => $page
        ->component('Publicaciones/Show')
        ->where('es_favorito', true)
    );

    // Para otro usuario que no la marcó debe ser false
    $resSinFav = $this->actingAs($usuarioSinFav)->get(route('publicaciones.show', $publicacion));
    $resSinFav->assertOk();
    $resSinFav->assertInertia(fn (Assert $page) => $page
        ->component('Publicaciones/Show')
        ->where('es_favorito', false)
    );
});

test('el listado de favoritos incluye solo la foto de portada, socio_validado, puntuacion_promedio y estados no activos', function () {
    $usuario = User::factory()->create();
    $comprador1 = User::factory()->create();
    $comprador2 = User::factory()->create();

    $productorSocio = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'socio_validado' => true,
        'email' => 'privado@productor.test',
    ]);
    $productorNoSocio = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'socio_validado' => false,
    ]);

    $pubConFotosYResenas = Publicacion::factory()->create([
        'usuario_id' => $productorSocio->id,
        'titulo' => 'Zapallos orgánicos',
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    $pubConFotosYResenas->fotos()->create(['ruta' => 'publicaciones/1/segunda.jpg', 'orden' => 1]);
    $pubConFotosYResenas->fotos()->create(['ruta' => 'publicaciones/1/portada.jpg', 'orden' => 0]);

    Resena::factory()->create(['publicacion_id' => $pubConFotosYResenas->id, 'usuario_id' => $comprador1->id, 'puntuacion' => 5]);
    Resena::factory()->create(['publicacion_id' => $pubConFotosYResenas->id, 'usuario_id' => $comprador2->id, 'puntuacion' => 4]);

    $pubPausada = Publicacion::factory()->create([
        'usuario_id' => $productorNoSocio->id,
        'titulo' => 'Batatas pausadas',
        'estado' => Publicacion::ESTADO_PAUSADA,
    ]);
    $pubPausada->fotos()->create(['ruta' => 'publicaciones/2/portada2.jpg', 'orden' => 0]);

    // Guardar en distinto orden para verificar que devuelve los más recientes primero
    Favorito::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => $pubPausada->id,
        'created_at' => now()->subMinutes(5),
    ]);
    Favorito::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => $pubConFotosYResenas->id,
        'created_at' => now(),
    ]);

    $response = $this->actingAs($usuario)->get(route('favoritos.index'));

    $response->assertOk();
    $response->assertInertia(fn (Assert $page) => $page
        ->component('Favoritos/Index')
        ->has('favoritos', 2)
        ->where('favoritos.0.publicacion.titulo', 'Zapallos orgánicos')
        ->has('favoritos.0.publicacion.fotos', 1)
        ->where('favoritos.0.publicacion.fotos.0.ruta', 'publicaciones/1/portada.jpg')
        ->where('favoritos.0.publicacion.usuario.socio_validado', true)
        ->missing('favoritos.0.publicacion.usuario.email')
        ->where('favoritos.0.publicacion.puntuacion_promedio', 4.5)
        ->where('favoritos.1.publicacion.titulo', 'Batatas pausadas')
        ->where('favoritos.1.publicacion.estado', Publicacion::ESTADO_PAUSADA)
        ->has('favoritos.1.publicacion.fotos', 1)
        ->where('favoritos.1.publicacion.fotos.0.ruta', 'publicaciones/2/portada2.jpg')
        ->where('favoritos.1.publicacion.usuario.socio_validado', false)
        ->where('favoritos.1.publicacion.puntuacion_promedio', null)
    );
});

test('puntuacion_promedio se serializa como float incluso cuando el motor de base de datos devuelve texto decimal como MySQL', function () {
    $publicacion = Publicacion::factory()->create();

    // MySQL devuelve AVG(puntuacion) como string DECIMAL (ej. '4.5000')
    $publicacion->setRawAttributes([
        ...$publicacion->getAttributes(),
        'puntuacion_promedio' => '4.5000',
    ], sync: true);

    expect($publicacion->puntuacion_promedio)->toBeFloat()->toBe(4.5);
    expect($publicacion->toArray()['puntuacion_promedio'])->toBeFloat()->toBe(4.5);

    // Cuando no tiene reseñas sigue devolviendo null y no 0.0
    $publicacion->setRawAttributes([
        ...$publicacion->getAttributes(),
        'puntuacion_promedio' => null,
    ], sync: true);

    expect($publicacion->puntuacion_promedio)->toBeNull();
    expect($publicacion->toArray()['puntuacion_promedio'])->toBeNull();
});
