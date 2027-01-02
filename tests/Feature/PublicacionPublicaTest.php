<?php

use App\Models\Publicacion;
use App\Models\User;
use Inertia\Testing\AssertableInertia as Assert;

beforeEach(function () {
    $this->productor = User::factory()->create([
        'name' => 'Ramona Díaz',
        'email' => 'ramona@example.com',
        'telefono' => '3718455667',
        'localidad' => 'Laguna Naineck',
    ]);
    $this->publicacion = Publicacion::factory()->create([
        'usuario_id' => $this->productor->id,
        'titulo' => 'Mandarina "criolla"',
        'precio' => 1500,
        'unidad' => 'kg',
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    $this->url = route('publicaciones.show', $this->publicacion);
});

test('sin cuenta se ve una publicación activa, sin datos de contacto ni nombres de quienes reseñaron', function () {
    $comprador = User::factory()->create(['name' => 'Anselmo Quiroga', 'rol' => User::ROL_COMPRADOR]);
    $this->publicacion->resenas()->create(['usuario_id' => $comprador->id, 'puntuacion' => 5, 'comentario' => 'Muy rica']);

    $respuesta = $this->get($this->url)->assertOk();

    $respuesta->assertInertia(fn (Assert $page) => $page
        ->component('Publicaciones/Show')
        ->where('auth.user', null)
        ->where('publicacion.usuario.name', 'Ramona Díaz')
        ->where('publicacion.usuario.localidad', 'Laguna Naineck')
        ->missing('publicacion.usuario.telefono')
        ->missing('publicacion.usuario.email')
        ->missing('publicacion.usuario.lat')
        ->where('publicacion.resenas.0.comentario', 'Muy rica')
        ->missing('publicacion.resenas.0.usuario')
        ->missing('publicacion.resenas.0.usuario_id')
        ->where('distancia_km', null)
        ->where('mi_solicitud', null)
        ->where('mi_denuncia', null)
        ->where('es_favorito', false)
    );

    // En todo lo que viaja, no solo en los campos esperados.
    $respuesta->assertDontSee('3718455667')
        ->assertDontSee('ramona@example.com')
        ->assertDontSee('Anselmo');
});

test('sin cuenta, una publicación que no está activa pide iniciar sesión', function (string $estado) {
    $this->publicacion->update(['estado' => $estado]);

    $this->get($this->url)->assertRedirect(route('login'));
})->with([Publicacion::ESTADO_PAUSADA, Publicacion::ESTADO_VENDIDA]);

test('sin cuenta, una publicación de un productor inhabilitado pide iniciar sesión', function () {
    $this->productor->update(['inhabilitado' => true]);

    $this->get($this->url)->assertRedirect(route('login'));
});

test('sin cuenta, una publicación bloqueada o eliminada no existe', function () {
    $this->publicacion->update(['estado' => Publicacion::ESTADO_BLOQUEADA]);
    $this->get($this->url)->assertNotFound();

    $this->publicacion->update(['estado' => Publicacion::ESTADO_ACTIVA]);
    $this->publicacion->delete();
    $this->get($this->url)->assertNotFound();
});

test('lo demás del marketplace sigue pidiendo iniciar sesión', function (string $ruta) {
    $this->get($ruta)->assertRedirect(route('login'));
})->with(['/publicaciones', '/publicaciones/crear', '/publicaciones/mapa', '/publicaciones/sugeridas']);

test('al iniciar sesión o registrarse desde una publicación compartida se vuelve a esa publicación', function () {
    $this->get($this->url);
    $this->post(route('login'), ['email' => 'ramona@example.com', 'password' => 'password'])
        ->assertRedirect($this->url);

    $this->post(route('logout'));

    $this->get($this->url);
    $this->post(route('register'), [
        'name' => 'Nueva Compradora',
        'email' => 'nueva@example.com',
        'password' => 'Clave-segura-2027',
        'password_confirmation' => 'Clave-segura-2027',
        'rol' => User::ROL_COMPRADOR,
        'telefono' => '3718400000',
        'terminos' => true,
    ])->assertSessionHasNoErrors()->assertRedirect($this->url);
});

test('el link compartido lleva la vista previa con foto, precio y sin indexar', function () {
    $this->publicacion->fotos()->create(['ruta' => 'publicaciones/1/portada.webp', 'orden' => 0]);

    $this->get($this->url)
        ->assertSee('<meta property="og:title" content="Mandarina &quot;criolla&quot; · $1.500 por kg">', false)
        ->assertSee('publicaciones/1/portada.webp">', false)
        ->assertSee('<meta name="robots" content="noindex">', false);

    // El resto de las páginas no cambia.
    $this->get('/')->assertDontSee('og:title', false)->assertDontSee('noindex', false);
});

test('el detalle trae otras publicaciones activas del mismo productor', function () {
    $otra = Publicacion::factory()->create(['usuario_id' => $this->productor->id, 'estado' => Publicacion::ESTADO_ACTIVA]);
    Publicacion::factory()->create(['usuario_id' => $this->productor->id, 'estado' => Publicacion::ESTADO_PAUSADA]);
    Publicacion::factory()->create(['estado' => Publicacion::ESTADO_ACTIVA]);

    $this->get($this->url)->assertInertia(fn (Assert $page) => $page
        ->has('mas_del_productor', 1)
        ->where('mas_del_productor.0.id', $otra->id)
        ->missing('mas_del_productor.0.usuario.telefono')
    );
});
