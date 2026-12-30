<?php

use App\Mail\NuevaAlertaMail;
use App\Models\Alerta;
use App\Models\Auditoria;
use App\Models\Categoria;
use App\Models\Denuncia;
use App\Models\Favorito;
use App\Models\Publicacion;
use App\Models\Resena;
use App\Models\SolicitudCompra;
use App\Models\User;
use App\Services\CuentaService;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Storage;
use Inertia\Testing\AssertableInertia as Assert;

// Las publicaciones que elimina un administrador se conservan y se pueden restaurar.

beforeEach(function () {
    Mail::fake();
    $this->admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $this->productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $this->comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $this->publicacion = Publicacion::factory()->create([
        'usuario_id' => $this->productor->id,
        'titulo' => 'Banana de Naineck',
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    $this->eliminar = fn () => $this->actingAs($this->admin)
        ->delete(route('admin.publicaciones.destroy', $this->publicacion))
        ->assertSessionHas('success');
    $this->solicitar = fn (string $estado, ?User $comprador = null) => SolicitudCompra::create([
        'usuario_id' => ($comprador ?? $this->comprador)->id,
        'publicacion_id' => $this->publicacion->id,
        'cantidad' => 2,
        'estado' => $estado,
    ]);
});

test('una eliminada solo la ve el administrador', function () {
    ($this->eliminar)();
    $url = route('publicaciones.show', $this->publicacion);

    $this->actingAs($this->comprador)->get($url)->assertNotFound();
    $this->actingAs($this->productor)->get($url)->assertNotFound();
    $this->actingAs($this->comprador)->getJson("/api/publicaciones/{$this->publicacion->id}")->assertNotFound();
    $this->actingAs($this->comprador)->get(route('publicaciones.index'))
        ->assertInertia(fn (Assert $page) => $page->has('publicaciones.data', 0));

    $this->actingAs($this->admin)->get($url)
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page->whereNot('publicacion.deleted_at', null));
});

test('el panel muestra las eliminadas solo con su filtro', function () {
    ($this->eliminar)();

    $this->actingAs($this->admin)->get(route('admin.publicaciones.index'))
        ->assertInertia(fn (Assert $page) => $page->has('publicaciones.data', 0));
    $this->actingAs($this->admin)->get(route('admin.publicaciones.index', ['estado' => 'eliminada']))
        ->assertInertia(fn (Assert $page) => $page
            ->has('publicaciones.data', 1)
            ->where('publicaciones.data.0.id', $this->publicacion->id));
});

test('al eliminar se rechazan las solicitudes pendientes y se avisa solo a esos compradores', function () {
    $otro = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $pendiente = ($this->solicitar)(SolicitudCompra::ESTADO_PENDIENTE);
    $aceptada = ($this->solicitar)(SolicitudCompra::ESTADO_ACEPTADA, $otro);

    ($this->eliminar)();

    expect($pendiente->fresh()->estado)->toBe(SolicitudCompra::ESTADO_RECHAZADA);
    expect($aceptada->fresh()->estado)->toBe(SolicitudCompra::ESTADO_ACEPTADA);

    $alerta = Alerta::sole();
    expect($alerta->usuario_id)->toBe($this->comprador->id);
    expect($alerta->mensaje)->toContain('Banana de Naineck')->toContain('se eliminó');
    expect($alerta->publicacion_id)->toBeNull();
    Mail::assertQueued(NuevaAlertaMail::class, 1);
});

test('comprador y productor conservan sus solicitudes con el titulo', function () {
    ($this->solicitar)(SolicitudCompra::ESTADO_ACEPTADA);
    ($this->eliminar)();

    $this->actingAs($this->comprador)->get(route('solicitudes-compra.enviadas'))
        ->assertInertia(fn (Assert $page) => $page
            ->where('solicitudes.data.0.publicacion.titulo', 'Banana de Naineck')
            ->where('solicitudes.data.0.publicacion.eliminada', true));
    $this->actingAs($this->productor)->get(route('solicitudes-compra.index'))
        ->assertInertia(fn (Assert $page) => $page
            ->where('solicitudes.0.publicacion.titulo', 'Banana de Naineck')
            ->where('solicitudes.0.publicacion.eliminada', true));
    $this->actingAs($this->comprador)->getJson('/api/solicitudes-compra/enviadas')
        ->assertOk()
        ->assertJsonPath('data.0.publicacion.titulo', 'Banana de Naineck');
});

test('restaurar la deja pausada, con sus reseñas, y queda en la auditoría', function () {
    Resena::factory()->create(['publicacion_id' => $this->publicacion->id]);
    ($this->eliminar)();

    $this->actingAs($this->admin)
        ->patch(route('admin.publicaciones.restaurar', $this->publicacion))
        ->assertSessionHas('success');

    $this->assertNotSoftDeleted($this->publicacion);
    expect($this->publicacion->fresh()->estado)->toBe(Publicacion::ESTADO_PAUSADA);
    expect($this->publicacion->resenas()->count())->toBe(1);
    expect(Auditoria::where('accion', 'restaurar_publicacion')->sole()->auditable_id)->toBe($this->publicacion->id);
});

test('una bloqueada sigue bloqueada al restaurarla', function () {
    $this->publicacion->update(['estado' => Publicacion::ESTADO_BLOQUEADA]);
    ($this->eliminar)();

    $this->actingAs($this->admin)->patch(route('admin.publicaciones.restaurar', $this->publicacion));

    expect($this->publicacion->fresh()->estado)->toBe(Publicacion::ESTADO_BLOQUEADA);
});

test('solo un administrador puede restaurar, y solo si está eliminada', function () {
    $url = route('admin.publicaciones.restaurar', $this->publicacion);

    $this->actingAs($this->admin)->patch($url)->assertSessionHas('error');
    expect($this->publicacion->fresh()->estado)->toBe(Publicacion::ESTADO_ACTIVA);

    ($this->eliminar)();
    $this->actingAs($this->productor)->patch($url)->assertForbidden();
    $this->assertSoftDeleted($this->publicacion);
});

test('la denuncia sigue mostrando la publicación y al resolverla no la enlaza', function () {
    $denuncia = Denuncia::factory()->create([
        'usuario_id' => $this->comprador->id,
        'publicacion_id' => $this->publicacion->id,
        'estado' => Denuncia::ESTADO_PENDIENTE,
    ]);
    ($this->eliminar)();

    $this->actingAs($this->admin)->get(route('admin.denuncias.index'))
        ->assertInertia(fn (Assert $page) => $page
            ->where('denuncias.0.publicacion.titulo', 'Banana de Naineck')
            ->whereNot('denuncias.0.publicacion.deleted_at', null));

    $this->actingAs($this->admin)
        ->patch(route('admin.denuncias.update', $denuncia), ['estado' => Denuncia::ESTADO_REVISADA])
        ->assertSessionHasNoErrors();
    expect(Alerta::count())->toBe(2);
    expect(Alerta::whereNotNull('publicacion_id')->count())->toBe(0);
});

test('desaparece de favoritos y no cuenta en las métricas', function () {
    Favorito::create(['usuario_id' => $this->comprador->id, 'publicacion_id' => $this->publicacion->id]);
    Resena::factory()->create(['publicacion_id' => $this->publicacion->id]);
    ($this->eliminar)();

    $this->actingAs($this->comprador)->get(route('favoritos.index'))
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page->has('favoritos', 0));
    $this->actingAs($this->admin)->getJson(route('admin.metricas.index'))
        ->assertJson(['total_publicaciones_activas' => 0, 'total_resenas' => 0]);
});

test('no se puede borrar la categoría de una publicación eliminada', function () {
    ($this->eliminar)();
    $categoria = $this->publicacion->categoria;

    $this->actingAs($this->admin)->delete(route('categorias.destroy', $categoria))
        ->assertSessionHas('error');
    expect(Categoria::find($categoria->id))->not->toBeNull();
});

test('si el productor elimina su cuenta, la publicación eliminada se borra de verdad con sus fotos', function () {
    Storage::fake('public');
    $ruta = "publicaciones/{$this->publicacion->id}/foto.jpg";
    Storage::disk('public')->put($ruta, 'x');
    $this->publicacion->fotos()->create(['ruta' => $ruta, 'orden' => 0]);
    ($this->eliminar)();

    app(CuentaService::class)->eliminarCuenta($this->productor);

    expect(Publicacion::withTrashed()->find($this->publicacion->id))->toBeNull();
    Storage::disk('public')->assertMissing($ruta);

    // Queda el registro de lo que hizo el administrador, sin link.
    $this->actingAs($this->admin)->get(route('admin.actividad.index'))
        ->assertInertia(fn (Assert $page) => $page
            ->where('actividades.data.0.afectado', 'Banana de Naineck')
            ->where('actividades.data.0.publicacion_id', null));
});

test('si el administrador elimina su cuenta, la auditoría queda sin su nombre ni su IP', function () {
    ($this->eliminar)();
    $otroAdmin = User::factory()->create(['rol' => User::ROL_ADMIN]);

    app(CuentaService::class)->eliminarCuenta($this->admin);

    $auditoria = Auditoria::sole();
    expect($auditoria->admin_id)->toBeNull();
    expect($auditoria->ip)->toBeNull();

    $this->actingAs($otroAdmin)->get(route('admin.actividad.index'))
        ->assertInertia(fn (Assert $page) => $page
            ->where('actividades.data.0.admin', null)
            ->where('actividades.data.0.afectado', 'Banana de Naineck')
            ->where('actividades.data.0.publicacion_id', $this->publicacion->id));
});
