<?php

use App\Models\Alerta;
use App\Models\Publicacion;
use App\Models\SolicitudCompra;
use App\Models\User;
use Laravel\Sanctum\Sanctum;

function crearSolicitudCompraApi(User $comprador, Publicacion $publicacion, array $atributos = []): SolicitudCompra
{
    return SolicitudCompra::create(array_merge([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $publicacion->id,
        'cantidad' => 1,
        'mensaje' => 'Solicitud de prueba',
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ], $atributos));
}

test('los endpoints de solicitudes de compra requieren autenticación', function () {
    $publicacion = Publicacion::factory()->create();
    $solicitud = crearSolicitudCompraApi(User::factory()->create(), $publicacion);

    $this->postJson("/api/publicaciones/{$publicacion->id}/solicitudes-compra", [])
        ->assertUnauthorized();

    $this->getJson('/api/solicitudes-compra/recibidas')
        ->assertUnauthorized();

    $this->getJson('/api/solicitudes-compra/enviadas')
        ->assertUnauthorized();

    $this->getJson('/api/solicitudes-compra/pendientes/cantidad')
        ->assertUnauthorized();

    $this->patchJson("/api/solicitudes-compra/{$solicitud->id}", [])
        ->assertUnauthorized();

    $this->patchJson("/api/solicitudes-compra/{$solicitud->id}/cancelar")
        ->assertUnauthorized();
});

test('un comprador autenticado puede crear una solicitud de compra vía api', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'stock' => 10,
    ]);

    Sanctum::actingAs($comprador);

    $response = $this->postJson("/api/publicaciones/{$publicacion->id}/solicitudes-compra", [
        'cantidad' => 3,
        'mensaje' => 'Hola, quiero 3 unidades.',
    ]);

    $response->assertCreated();
    $response->assertJsonPath('data.cantidad', 3);
    $response->assertJsonPath('data.mensaje', 'Hola, quiero 3 unidades.');
    $response->assertJsonPath('data.estado', SolicitudCompra::ESTADO_PENDIENTE);

    $this->assertDatabaseHas('solicitudes_compra', [
        'usuario_id' => $comprador->id,
        'publicacion_id' => $publicacion->id,
        'cantidad' => 3,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);

    // Genera alerta al productor
    $this->assertDatabaseHas('alertas', [
        'usuario_id' => $productor->id,
        'tipo' => 'nueva_solicitud_compra',
    ]);
});

test('un comprador no puede solicitar más del stock disponible vía api', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'stock' => 5,
    ]);

    Sanctum::actingAs($comprador);

    $response = $this->postJson("/api/publicaciones/{$publicacion->id}/solicitudes-compra", [
        'cantidad' => 10,
    ]);

    $response->assertUnprocessable();
    $response->assertJsonValidationErrors(['cantidad']);
});

test('un productor no puede solicitar la compra de su propia publicación vía api', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'stock' => 5,
    ]);

    Sanctum::actingAs($productor);

    $response = $this->postJson("/api/publicaciones/{$publicacion->id}/solicitudes-compra", [
        'cantidad' => 1,
    ]);

    $response->assertUnprocessable();
    $response->assertJsonValidationErrors(['publicacion']);
});

test('un productor puede listar las solicitudes recibidas y filtrarlas por estado vía api', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $otroProductor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create([
        'rol' => User::ROL_COMPRADOR,
        'email' => 'comprador@agroconnect.test',
        'telefono' => '3718112233',
    ]);

    $pub1 = Publicacion::factory()->create(['usuario_id' => $productor->id]);
    $pub2 = Publicacion::factory()->create(['usuario_id' => $otroProductor->id]);

    $solicitudPendiente = crearSolicitudCompraApi($comprador, $pub1, ['estado' => SolicitudCompra::ESTADO_PENDIENTE]);
    $solicitudAceptada = crearSolicitudCompraApi($comprador, $pub1, ['estado' => SolicitudCompra::ESTADO_ACEPTADA]);
    crearSolicitudCompraApi($comprador, $pub2, ['estado' => SolicitudCompra::ESTADO_PENDIENTE]); // de otro productor

    Sanctum::actingAs($productor);

    // Listado completo del productor
    $response = $this->getJson('/api/solicitudes-compra/recibidas');
    $response->assertOk();
    $response->assertJsonCount(2, 'data');

    // Oculta email y teléfono del comprador si no está aceptada
    $items = collect($response->json('data'));
    $itemPendiente = $items->firstWhere('id', $solicitudPendiente->id);
    expect($itemPendiente['comprador'])->not->toHaveKey('email');
    expect($itemPendiente['comprador'])->not->toHaveKey('telefono');

    $itemAceptada = $items->firstWhere('id', $solicitudAceptada->id);
    expect($itemAceptada['comprador']['email'])->toBe('comprador@agroconnect.test');
    expect($itemAceptada['comprador']['telefono'])->toBe('3718112233');

    // Filtro por estado
    $responseFiltrada = $this->getJson('/api/solicitudes-compra/recibidas?estado=pendiente');
    $responseFiltrada->assertOk();
    $responseFiltrada->assertJsonCount(1, 'data');
    expect($responseFiltrada->json('data.0.id'))->toBe($solicitudPendiente->id);
});

test('un comprador puede listar las solicitudes enviadas vía api', function () {
    $productor = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'telefono' => '3718445566',
        'socio_validado' => true,
    ]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $otroComprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);

    $pub = Publicacion::factory()->create(['usuario_id' => $productor->id]);

    $solicitudPendiente = crearSolicitudCompraApi($comprador, $pub, ['estado' => SolicitudCompra::ESTADO_PENDIENTE]);
    $solicitudAceptada = crearSolicitudCompraApi($comprador, $pub, ['estado' => SolicitudCompra::ESTADO_ACEPTADA]);
    crearSolicitudCompraApi($otroComprador, $pub);

    Sanctum::actingAs($comprador);

    $response = $this->getJson('/api/solicitudes-compra/enviadas');
    $response->assertOk();
    $response->assertJsonCount(2, 'data');

    $items = collect($response->json('data'));
    $itemPendiente = $items->firstWhere('id', $solicitudPendiente->id);
    expect($itemPendiente['productor'])->not->toHaveKey('telefono');

    $itemAceptada = $items->firstWhere('id', $solicitudAceptada->id);
    expect($itemAceptada['productor']['telefono'])->toBe('3718445566');
    expect($itemAceptada['productor']['socio_validado'])->toBeTrue();
});

test('un productor puede responder aceptando una solicitud de compra vía api', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'stock' => 10,
    ]);

    $solicitud = crearSolicitudCompraApi($comprador, $publicacion, [
        'cantidad' => 4,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);

    Sanctum::actingAs($productor);

    $response = $this->patchJson("/api/solicitudes-compra/{$solicitud->id}", [
        'estado' => SolicitudCompra::ESTADO_ACEPTADA,
    ]);

    $response->assertOk();
    $response->assertJsonPath('data.estado', SolicitudCompra::ESTADO_ACEPTADA);

    // Descuenta stock
    expect($publicacion->fresh()->stock)->toBe(6);

    // Alerta al comprador
    $this->assertDatabaseHas('alertas', [
        'usuario_id' => $comprador->id,
        'tipo' => 'solicitud_compra_aceptada',
    ]);
});

test('un productor puede responder rechazando una solicitud de compra vía api sin descontar stock', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'stock' => 10,
    ]);

    $solicitud = crearSolicitudCompraApi($comprador, $publicacion, [
        'cantidad' => 4,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);

    Sanctum::actingAs($productor);

    $response = $this->patchJson("/api/solicitudes-compra/{$solicitud->id}", [
        'estado' => SolicitudCompra::ESTADO_RECHAZADA,
    ]);

    $response->assertOk();
    $response->assertJsonPath('data.estado', SolicitudCompra::ESTADO_RECHAZADA);

    // Stock inalterado
    expect($publicacion->fresh()->stock)->toBe(10);
});

test('un usuario no puede responder una solicitud de otro productor', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $otroProductor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create(['usuario_id' => $productor->id]);

    $solicitud = crearSolicitudCompraApi($comprador, $publicacion);

    Sanctum::actingAs($otroProductor);

    $response = $this->patchJson("/api/solicitudes-compra/{$solicitud->id}", [
        'estado' => SolicitudCompra::ESTADO_ACEPTADA,
    ]);

    $response->assertForbidden();
});

test('un comprador puede cancelar su propia solicitud pendiente vía api', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create(['usuario_id' => $productor->id]);

    $solicitud = crearSolicitudCompraApi($comprador, $publicacion, [
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);

    Sanctum::actingAs($comprador);

    $response = $this->patchJson("/api/solicitudes-compra/{$solicitud->id}/cancelar");

    $response->assertOk();
    $response->assertJsonPath('data.estado', SolicitudCompra::ESTADO_CANCELADA);
    expect($solicitud->fresh()->estado)->toBe(SolicitudCompra::ESTADO_CANCELADA);

    // Alerta al productor
    $this->assertDatabaseHas('alertas', [
        'usuario_id' => $productor->id,
        'tipo' => 'solicitud_compra_cancelada',
    ]);
});

test('un comprador no puede cancelar una solicitud que ya fue aceptada', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $publicacion = Publicacion::factory()->create(['usuario_id' => $productor->id]);

    $solicitud = crearSolicitudCompraApi($comprador, $publicacion, [
        'estado' => SolicitudCompra::ESTADO_ACEPTADA,
    ]);

    Sanctum::actingAs($comprador);

    $response = $this->patchJson("/api/solicitudes-compra/{$solicitud->id}/cancelar");

    $response->assertUnprocessable();
    expect($solicitud->fresh()->estado)->toBe(SolicitudCompra::ESTADO_ACEPTADA);
});

test('un productor puede consultar la cantidad de solicitudes pendientes vía api', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);
    $pub = Publicacion::factory()->create(['usuario_id' => $productor->id]);

    crearSolicitudCompraApi($comprador, $pub, ['estado' => SolicitudCompra::ESTADO_PENDIENTE]);
    crearSolicitudCompraApi(User::factory()->create(), $pub, ['estado' => SolicitudCompra::ESTADO_PENDIENTE]);
    crearSolicitudCompraApi(User::factory()->create(), $pub, ['estado' => SolicitudCompra::ESTADO_ACEPTADA]);

    Sanctum::actingAs($productor);

    $response = $this->getJson('/api/solicitudes-compra/pendientes/cantidad');

    $response->assertOk();
    $response->assertJson(['pendientes' => 2]);
});
