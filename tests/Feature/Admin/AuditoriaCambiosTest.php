<?php

use App\Models\Auditoria;
use App\Models\Categoria;
use App\Models\Configuracion;
use App\Models\Publicacion;
use App\Models\ReferenciaMensual;
use App\Models\User;
use App\Services\CuentaService;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Inertia\Testing\AssertableInertia as Assert;

// Lo que cambia un administrador queda en Actividad con el antes y el después.

beforeEach(function () {
    $this->admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $this->productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $this->categoria = Categoria::factory()->create(['nombre' => 'Frutas']);
    $this->publicacion = Publicacion::factory()->create([
        'usuario_id' => $this->productor->id,
        'categoria_id' => $this->categoria->id,
        'titulo' => 'Banana',
        'precio' => 1000,
        'stock' => 10,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    $this->cambios = fn () => collect(Auditoria::sole()->detalle['cambios'])->keyBy('campo');
});

test('si un admin edita la publicación de otro queda el antes y el después', function () {
    $verduras = Categoria::factory()->create(['nombre' => 'Verduras']);

    $this->actingAs($this->admin)
        ->put(route('publicaciones.update', $this->publicacion), [
            'titulo' => 'Banana',
            'precio' => 1200,
            'categoria_id' => $verduras->id,
        ])
        ->assertSessionHasNoErrors();

    $auditoria = Auditoria::sole();
    expect($auditoria->accion)->toBe('editar_publicacion');
    expect($auditoria->admin_id)->toBe($this->admin->id);
    expect($auditoria->detalle['titulo'])->toBe('Banana');

    // Solo lo que cambió: el título se mandó igual.
    $cambios = ($this->cambios)();
    expect($cambios->keys()->sort()->values()->all())->toBe(['categoria', 'precio']);
    expect((float) $cambios['precio']['antes'])->toBe(1000.0);
    expect((float) $cambios['precio']['despues'])->toBe(1200.0);
    expect($cambios['categoria'])->toMatchArray(['antes' => 'Frutas', 'despues' => 'Verduras']);
});

test('también queda el cambio de estado, y lo que se hace desde la app', function () {
    $this->actingAs($this->admin)
        ->patch(route('publicaciones.estado', $this->publicacion), ['estado' => Publicacion::ESTADO_PAUSADA]);
    $this->actingAs($this->admin)
        ->putJson("/api/publicaciones/{$this->publicacion->id}", ['precio' => 900])->assertOk();
    $this->actingAs($this->admin)
        ->patchJson("/api/publicaciones/{$this->publicacion->id}/estado", ['estado' => Publicacion::ESTADO_ACTIVA])->assertOk();

    expect(Auditoria::orderBy('id')->get()->map(fn ($a) => $a->detalle['cambios'][0]['campo'])->all())
        ->toBe(['estado', 'precio', 'estado']);
});

test('queda si el admin agrega o elimina fotos', function () {
    Storage::fake('public');
    $foto = $this->publicacion->fotos()->create(['ruta' => 'publicaciones/x.jpg', 'orden' => 0]);

    $this->actingAs($this->admin)
        ->put(route('publicaciones.update', $this->publicacion), [
            'fotos' => [UploadedFile::fake()->image('a.jpg'), UploadedFile::fake()->image('b.jpg')],
            'fotos_eliminar' => [$foto->id],
        ])
        ->assertSessionHasNoErrors();

    $cambios = ($this->cambios)();
    expect($cambios['fotos_agregadas']['despues'])->toBe(2);
    expect($cambios['fotos_eliminadas']['despues'])->toBe(1);
});

test('no registra lo que el productor hace con lo suyo ni un guardado sin cambios', function () {
    $this->actingAs($this->productor)
        ->put(route('publicaciones.update', $this->publicacion), ['precio' => 1500]);
    $this->actingAs($this->admin)
        ->put(route('publicaciones.update', $this->publicacion), ['titulo' => 'Banana']);

    expect(Auditoria::count())->toBe(0);
});

test('crear, editar y eliminar una categoría queda registrado', function () {
    $this->actingAs($this->admin)->post(route('categorias.store'), ['nombre' => 'Miel', 'descripcion' => 'Pura']);
    $miel = Categoria::where('nombre', 'Miel')->sole();
    $this->actingAs($this->admin)->put(route('categorias.update', $miel), ['nombre' => 'Mieles', 'descripcion' => 'Pura']);
    $this->actingAs($this->admin)->delete(route('categorias.destroy', $miel));

    $auditorias = Auditoria::orderBy('id')->get();
    expect($auditorias->pluck('accion')->all())->toBe(Auditoria::GRUPOS['categorias']);
    expect($auditorias[1]->detalle)->toEqual([
        'titulo' => 'Miel',
        'cambios' => [['campo' => 'nombre', 'antes' => 'Miel', 'despues' => 'Mieles']],
    ]);
    expect($auditorias[2]->detalle['titulo'])->toBe('Mieles');
});

test('una categoría que no se pudo eliminar no queda registrada', function () {
    $this->actingAs($this->admin)->delete(route('categorias.destroy', $this->categoria))->assertSessionHas('error');

    expect(Auditoria::count())->toBe(0);
});

test('los precios de referencia quedan registrados', function () {
    $datos = [
        'mes' => '2026-12-01',
        'producto' => 'Banana',
        'categoria_id' => $this->categoria->id,
        'unidad' => 'kg',
        'precio_referencia' => 500,
    ];
    $this->actingAs($this->admin)->post(route('admin.referencias.store'), $datos)->assertSessionHasNoErrors();
    $referencia = ReferenciaMensual::sole();
    $this->actingAs($this->admin)
        ->put(route('admin.referencias.update', $referencia), [...$datos, 'precio_referencia' => 650])
        ->assertSessionHasNoErrors();
    $this->actingAs($this->admin)->post(route('admin.referencias.copiar-mes-anterior'), ['mes' => '2027-01-01']);
    // La segunda vez no hay nada nuevo para copiar: no se registra.
    $this->actingAs($this->admin)->post(route('admin.referencias.copiar-mes-anterior'), ['mes' => '2027-01-01']);
    $this->actingAs($this->admin)->delete(route('admin.referencias.destroy', $referencia));

    $auditorias = Auditoria::orderBy('id')->get();
    expect($auditorias->pluck('accion')->all())
        ->toBe(['crear_referencia', 'editar_referencia', 'copiar_referencias', 'eliminar_referencia']);
    expect($auditorias[1]->detalle['cambios'])->toHaveCount(1);
    expect($auditorias[1]->detalle['cambios'][0]['campo'])->toBe('precio_referencia');
    expect($auditorias[2]->detalle['datos'])->toEqual(['mes' => '2027-01-01', 'cantidad' => 1]);
    expect((float) $auditorias[3]->detalle['datos']['precio_referencia'])->toBe(650.0);
});

test('de la configuración solo queda lo que cambió', function () {
    Configuracion::fijar('fotos_maximo', 6);
    Configuracion::fijar('contacto_direccion', 'Ruta 86');

    $datos = ['fotos_maximo' => 8, 'contacto_direccion' => 'Ruta 86'];
    $this->actingAs($this->admin)->put(route('admin.configuracion.update'), $datos)->assertSessionHasNoErrors();
    $this->actingAs($this->admin)->put(route('admin.configuracion.update'), $datos);

    $cambios = ($this->cambios)();
    expect($cambios->keys()->all())->toBe(['fotos_maximo']);
    expect((int) $cambios['fotos_maximo']['antes'])->toBe(6);
    expect((int) $cambios['fotos_maximo']['despues'])->toBe(8);
});

test('el filtro de categorías junta las tres acciones', function () {
    foreach (['crear_categoria', 'eliminar_categoria', 'crear_referencia'] as $accion) {
        Auditoria::registrar($this->admin, $accion, null, ['titulo' => 'X']);
    }

    $this->actingAs($this->admin)->get(route('admin.actividad.index', ['accion' => 'categorias']))
        ->assertInertia(fn (Assert $page) => $page->has('actividades.data', 2));
    $this->actingAs($this->admin)->get(route('admin.actividad.index', ['accion' => 'crear_referencia']))
        ->assertInertia(fn (Assert $page) => $page->has('actividades.data', 1));
});

test('si el productor elimina su cuenta, de la edición no queda el contenido', function () {
    $this->actingAs($this->admin)
        ->put(route('publicaciones.update', $this->publicacion), ['descripcion' => 'Llamame al 3718 000000']);

    app(CuentaService::class)->eliminarCuenta($this->productor);

    $auditoria = Auditoria::sole();
    expect($auditoria->admin_id)->toBe($this->admin->id);
    expect($auditoria->detalle)->toBe(['titulo' => 'Banana']);
});
