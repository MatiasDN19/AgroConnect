<?php

use App\Models\User;
use Laravel\Sanctum\Sanctum;

test('los endpoints de perfil y solicitud de socio requieren autenticacion', function () {
    $this->getJson('/api/perfil')->assertUnauthorized();
    $this->patchJson('/api/perfil', [])->assertUnauthorized();
    $this->patchJson('/api/perfil/socio', [])->assertUnauthorized();
});

test('el usuario autenticado puede ver su perfil y api user devuelve los campos de UsuarioResource', function () {
    $usuario = User::factory()->create([
        'name' => 'María Productora',
        'email' => 'maria@agro.test',
        'rol' => User::ROL_PRODUCTOR,
        'telefono' => '3718123456',
        'localidad' => 'Laguna Naineck',
        'lat' => -25.2458,
        'lng' => -57.7345,
        'notificar_por_mail' => false,
        'numero_socio' => 'SOC-102',
        'socio_validado' => true,
    ]);

    Sanctum::actingAs($usuario);

    $resPerfil = $this->getJson('/api/perfil');
    $resPerfil->assertOk();
    $resPerfil->assertJsonStructure([
        'data' => [
            'id',
            'name',
            'email',
            'rol',
            'telefono',
            'lat',
            'lng',
            'localidad',
            'notificar_por_mail',
            'numero_socio',
            'socio_validado',
            'email_verified_at',
        ],
    ]);
    $resPerfil->assertJsonPath('data.name', 'María Productora');
    $resPerfil->assertJsonPath('data.localidad', 'Laguna Naineck');
    $resPerfil->assertJsonPath('data.notificar_por_mail', false);
    $resPerfil->assertJsonPath('data.numero_socio', 'SOC-102');
    $resPerfil->assertJsonPath('data.socio_validado', true);

    $resUser = $this->getJson('/api/user');
    $resUser->assertOk();
    expect($resUser->json())->toBe($resPerfil->json('data'));
});

test('el usuario puede editar su perfil via api manteniendo su verificacion si no cambia el email', function () {
    $usuario = User::factory()->create([
        'name' => 'Pedro Original',
        'email' => 'pedro@agro.test',
        'telefono' => null,
        'localidad' => null,
        'notificar_por_mail' => true,
    ]);

    Sanctum::actingAs($usuario);

    $response = $this->patchJson('/api/perfil', [
        'name' => 'Pedro Actualizado',
        'email' => 'pedro@agro.test',
        'telefono' => '+54 9 3718 998877',
        'localidad' => 'Clorinda',
        'lat' => -25.2914,
        'lng' => -57.7186,
        'notificar_por_mail' => false,
    ]);

    $response->assertOk();
    $response->assertJsonPath('data.name', 'Pedro Actualizado');
    $response->assertJsonPath('data.telefono', '+54 9 3718 998877');
    $response->assertJsonPath('data.localidad', 'Clorinda');
    $response->assertJsonPath('data.notificar_por_mail', false);

    $usuario->refresh();
    expect($usuario->email_verified_at)->not->toBeNull();
    expect((float) $usuario->lat)->toBe(-25.2914);
    expect((float) $usuario->lng)->toBe(-57.7186);
});

test('si el usuario cambia el email al editar el perfil su email_verified_at vuelve a null', function () {
    $usuario = User::factory()->create([
        'email' => 'viejo@agro.test',
        'email_verified_at' => now(),
    ]);

    Sanctum::actingAs($usuario);

    $response = $this->patchJson('/api/perfil', [
        'name' => $usuario->name,
        'email' => 'nuevo@agro.test',
    ]);

    $response->assertOk();
    $response->assertJsonPath('data.email', 'nuevo@agro.test');
    $response->assertJsonPath('data.email_verified_at', null);

    expect($usuario->fresh()->email_verified_at)->toBeNull();
});

test('editar perfil via api devuelve 422 con mensajes en castellano ante datos invalidos', function () {
    $otro = User::factory()->create(['email' => 'ocupado@agro.test']);
    $usuario = User::factory()->create();

    Sanctum::actingAs($usuario);

    $response = $this->patchJson('/api/perfil', [
        'name' => '',
        'email' => $otro->email,
        'lat' => 120,
    ]);

    $response->assertStatus(422)
        ->assertJsonValidationErrors(['name', 'email', 'lat']);

    expect($response->json('errors.name.0'))->toBe('El campo nombre es obligatorio.');
    expect($response->json('errors.email.0'))->toBe('El correo electrónico ya ha sido registrado.');
});

test('solicitar socio via api guarda el numero y deja socio_validado en false', function () {
    $usuario = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'numero_socio' => 'SOC-001',
        'socio_validado' => true,
    ]);

    Sanctum::actingAs($usuario);

    // Validación en castellano si falta numero_socio
    $resVacio = $this->patchJson('/api/perfil/socio', []);
    $resVacio->assertStatus(422)
        ->assertJsonValidationErrors(['numero_socio']);
    expect($resVacio->json('errors.numero_socio.0'))->toBe('El número de socio es obligatorio.');

    // Envío válido resetea socio_validado a false
    $response = $this->patchJson('/api/perfil/socio', [
        'numero_socio' => 'SOC-999',
    ]);

    $response->assertOk();
    $response->assertJsonPath('data.numero_socio', 'SOC-999');
    $response->assertJsonPath('data.socio_validado', false);

    $this->assertDatabaseHas('users', [
        'id' => $usuario->id,
        'numero_socio' => 'SOC-999',
        'socio_validado' => false,
    ]);
});
