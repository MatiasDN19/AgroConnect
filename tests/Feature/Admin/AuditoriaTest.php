<?php

use App\Models\Auditoria;
use App\Models\Denuncia;
use App\Models\Publicacion;
use App\Models\User;
use Inertia\Testing\AssertableInertia as Assert;

test('un usuario no administrador no puede acceder a la actividad del panel admin', function () {
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);

    $this->get(route('admin.actividad.index'))
        ->assertRedirect(route('login'));

    $this->actingAs($comprador)
        ->get(route('admin.actividad.index'))
        ->assertForbidden();

    $this->actingAs($productor)
        ->get(route('admin.actividad.index'))
        ->assertForbidden();
});

test('un administrador puede ver el listado paginado de actividades y filtrarlas por acción', function () {
    $admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $usuario = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);

    Auditoria::registrar($admin, 'inhabilitar_usuario', $usuario);
    Auditoria::registrar($admin, 'validar_socio', $usuario);

    $response = $this->actingAs($admin)->get(route('admin.actividad.index'));

    $response->assertOk();
    $response->assertInertia(fn (Assert $page) => $page
        ->component('Admin/Actividad/Index')
        ->has('actividades.data', 2)
        ->where('actividades.data.0.admin.id', $admin->id)
        // El nombre del afectado, sin el resto de sus datos (KAN-315)
        ->where('actividades.data.0.afectado', $usuario->name)
        ->missing('actividades.data.0.auditable')
    );

    // Filtro por acción
    $responseFiltrada = $this->actingAs($admin)->get(route('admin.actividad.index', ['accion' => 'validar_socio']));
    $responseFiltrada->assertOk();
    $responseFiltrada->assertInertia(fn (Assert $page) => $page
        ->component('Admin/Actividad/Index')
        ->has('actividades.data', 1)
        ->where('actividades.data.0.accion', 'validar_socio')
    );
});

test('inhabilitar o reactivar usuario registra una auditoría con la ip del admin', function () {
    $admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $usuario = User::factory()->create(['rol' => User::ROL_PRODUCTOR, 'inhabilitado' => false]);

    $this->actingAs($admin)
        ->withServerVariables(['REMOTE_ADDR' => '192.168.1.50'])
        ->patch(route('admin.usuarios.inhabilitar', $usuario), [
            'inhabilitado' => true,
        ])
        ->assertRedirect();

    $this->assertDatabaseHas('auditorias', [
        'admin_id' => $admin->id,
        'accion' => 'inhabilitar_usuario',
        'auditable_type' => $usuario->getMorphClass(),
        'auditable_id' => $usuario->id,
        'ip' => '192.168.1.50',
    ]);

    // Reactivar
    $this->actingAs($admin)
        ->patch(route('admin.usuarios.inhabilitar', $usuario), [
            'inhabilitado' => false,
        ])
        ->assertRedirect();

    $this->assertDatabaseHas('auditorias', [
        'admin_id' => $admin->id,
        'accion' => 'reactivar_usuario',
        'auditable_type' => $usuario->getMorphClass(),
        'auditable_id' => $usuario->id,
    ]);
});

test('cambiar rol de usuario registra una auditoría con rol anterior y nuevo en detalle', function () {
    $admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $usuario = User::factory()->create(['rol' => User::ROL_COMPRADOR]);

    $this->actingAs($admin)
        ->patch(route('admin.usuarios.rol', $usuario), [
            'rol' => User::ROL_PRODUCTOR,
        ])
        ->assertRedirect();

    $auditoria = Auditoria::where('accion', 'cambiar_rol')->first();
    expect($auditoria)->not->toBeNull();
    expect($auditoria->admin_id)->toBe($admin->id);
    expect($auditoria->auditable_id)->toBe($usuario->id);
    expect($auditoria->detalle['rol_anterior'])->toBe(User::ROL_COMPRADOR);
    expect($auditoria->detalle['rol_nuevo'])->toBe(User::ROL_PRODUCTOR);
});

test('validar o rechazar socio registra una auditoría', function () {
    $admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $usuario = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'numero_socio' => '12345',
        'socio_validado' => false,
    ]);

    // Aceptar
    $this->actingAs($admin)
        ->patch(route('admin.socios.aceptar', $usuario))
        ->assertRedirect();

    $this->assertDatabaseHas('auditorias', [
        'admin_id' => $admin->id,
        'accion' => 'validar_socio',
        'auditable_id' => $usuario->id,
    ]);

    // Rechazar (otra solicitud: a un socio ya validado se le quita la validación)
    $usuario = User::factory()->create(['numero_socio' => '67890', 'socio_validado' => false]);

    $this->actingAs($admin)
        ->patch(route('admin.socios.rechazar', $usuario), ['motivo' => 'No figura en el padrón.'])
        ->assertRedirect();

    $this->assertDatabaseHas('auditorias', [
        'admin_id' => $admin->id,
        'accion' => 'rechazar_socio',
        'auditable_id' => $usuario->id,
    ]);
});

test('resolver denuncia registra una auditoría', function () {
    $admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $denuncia = Denuncia::factory()->create(['estado' => Denuncia::ESTADO_PENDIENTE]);

    $this->actingAs($admin)
        ->patch(route('admin.denuncias.update', $denuncia), [
            'estado' => Denuncia::ESTADO_REVISADA,
        ])
        ->assertRedirect();

    $auditoria = Auditoria::where('accion', 'resolver_denuncia')->first();
    expect($auditoria)->not->toBeNull();
    expect($auditoria->admin_id)->toBe($admin->id);
    expect($auditoria->detalle['estado'])->toBe(Denuncia::ESTADO_REVISADA);
});

test('bloquear, desbloquear y eliminar publicación registran auditoría', function () {
    $admin = User::factory()->create(['rol' => User::ROL_ADMIN]);
    $publicacion = Publicacion::factory()->create(['titulo' => 'Miel orgánica pura']);

    // Bloquear
    $this->actingAs($admin)
        ->patch(route('admin.publicaciones.bloquear', $publicacion), [
            'motivo' => 'Incumple normas de calidad',
        ])
        ->assertRedirect();

    $auditoriaBloqueo = Auditoria::where('accion', 'bloquear_publicacion')->first();
    expect($auditoriaBloqueo)->not->toBeNull();
    expect($auditoriaBloqueo->detalle['motivo'])->toBe('Incumple normas de calidad');
    expect($auditoriaBloqueo->detalle['titulo'])->toBe('Miel orgánica pura');

    // Desbloquear
    $this->actingAs($admin)
        ->patch(route('admin.publicaciones.desbloquear', $publicacion))
        ->assertRedirect();

    $this->assertDatabaseHas('auditorias', [
        'admin_id' => $admin->id,
        'accion' => 'desbloquear_publicacion',
        'auditable_id' => $publicacion->id,
    ]);

    // Eliminar
    $this->actingAs($admin)
        ->delete(route('admin.publicaciones.destroy', $publicacion))
        ->assertRedirect();

    $auditoriaEliminacion = Auditoria::where('accion', 'eliminar_publicacion')->first();
    expect($auditoriaEliminacion)->not->toBeNull();
    expect($auditoriaEliminacion->detalle['titulo'])->toBe('Miel orgánica pura');
    expect($auditoriaEliminacion->auditable_id)->toBe($publicacion->id);
});
