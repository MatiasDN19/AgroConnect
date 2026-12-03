<?php

use App\Mail\CodigoVerificacionMail;
use App\Models\CodigoVerificacion;
use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;

test('productores y compradores no pasan por dos pasos al iniciar sesion', function () {
    Mail::fake();

    $productor = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'password' => Hash::make('password123'),
    ]);

    $response = $this->post('/login', [
        'email' => $productor->email,
        'password' => 'password123',
    ]);

    $this->assertAuthenticatedAs($productor);
    $response->assertRedirect(route('publicaciones.index', absolute: false));
    $this->assertFalse(session()->has('dos_pasos_pendiente'));
    Mail::assertNothingSent();
});

test('un admin al iniciar sesion genera codigo de 6 digitos, envia mail y redirige a dos pasos', function () {
    Mail::fake();

    $admin = User::factory()->admin()->create([
        'password' => Hash::make('password123'),
    ]);

    $response = $this->post('/login', [
        'email' => $admin->email,
        'password' => 'password123',
    ]);

    $this->assertAuthenticatedAs($admin);
    $response->assertRedirect(route('dos-pasos.index'));
    $this->assertTrue(session('dos_pasos_pendiente'));

    Mail::assertSent(CodigoVerificacionMail::class, function ($mail) use ($admin) {
        return $mail->hasTo($admin->email) && strlen($mail->codigo) === 6;
    });

    $registro = CodigoVerificacion::where('usuario_id', $admin->id)->first();
    expect($registro)->not->toBeNull();
    expect($registro->intentos)->toBe(0);
    expect($registro->estaVencido())->toBeFalse();
});

test('un admin no puede entrar al panel de administracion mientras dos pasos este pendiente', function () {
    $admin = User::factory()->admin()->create();

    $this->actingAs($admin)
        ->withSession(['dos_pasos_pendiente' => true]);

    $response = $this->get('/admin/resumen');

    $response->assertRedirect(route('dos-pasos.index'));
});

test('un admin con el codigo correcto completa la verificacion y puede acceder al panel', function () {
    $admin = User::factory()->admin()->create();
    $codigoPlano = '123456';

    CodigoVerificacion::create([
        'usuario_id' => $admin->id,
        'codigo' => Hash::make($codigoPlano),
        'expira_at' => now()->addMinutes(10),
        'intentos' => 0,
    ]);

    $response = $this->actingAs($admin)
        ->withSession(['dos_pasos_pendiente' => true])
        ->post('/dos-pasos', [
            'codigo' => $codigoPlano,
        ]);

    $response->assertSessionHasNoErrors();
    $response->assertRedirect(route('admin.resumen', absolute: false));
    $this->assertFalse(session()->has('dos_pasos_pendiente'));

    // El código se elimina tras usarse
    expect(CodigoVerificacion::where('usuario_id', $admin->id)->exists())->toBeFalse();

    // Ahora puede ingresar al panel sin redirección
    $this->get('/admin/resumen')->assertOk();
});

test('codigo incorrecto incrementa intentos y avisa cuantos quedan', function () {
    $admin = User::factory()->admin()->create();

    CodigoVerificacion::create([
        'usuario_id' => $admin->id,
        'codigo' => Hash::make('123456'),
        'expira_at' => now()->addMinutes(10),
        'intentos' => 0,
    ]);

    $response = $this->actingAs($admin)
        ->withSession(['dos_pasos_pendiente' => true])
        ->post('/dos-pasos', [
            'codigo' => '999999',
        ]);

    $response->assertSessionHasErrors([
        'codigo' => 'Código incorrecto. Te quedan 4 intentos.',
    ]);

    $registro = CodigoVerificacion::where('usuario_id', $admin->id)->first();
    expect($registro->intentos)->toBe(1);
});

test('al quinto intento fallido el codigo es invalidado', function () {
    $admin = User::factory()->admin()->create();

    CodigoVerificacion::create([
        'usuario_id' => $admin->id,
        'codigo' => Hash::make('123456'),
        'expira_at' => now()->addMinutes(10),
        'intentos' => 4,
    ]);

    $response = $this->actingAs($admin)
        ->withSession(['dos_pasos_pendiente' => true])
        ->post('/dos-pasos', [
            'codigo' => '000000',
        ]);

    $response->assertSessionHasErrors('codigo');
    expect(session('errors')->get('codigo')[0])->toContain('Superaste el límite de intentos permitidos');

    // El código fue eliminado por superar los intentos
    expect(CodigoVerificacion::where('usuario_id', $admin->id)->exists())->toBeFalse();
});

test('un codigo vencido no es aceptado', function () {
    $admin = User::factory()->admin()->create();

    CodigoVerificacion::create([
        'usuario_id' => $admin->id,
        'codigo' => Hash::make('123456'),
        'expira_at' => now()->subMinutes(1),
        'intentos' => 0,
    ]);

    $response = $this->actingAs($admin)
        ->withSession(['dos_pasos_pendiente' => true])
        ->post('/dos-pasos', [
            'codigo' => '123456',
        ]);

    $response->assertSessionHasErrors([
        'codigo' => 'El código venció o es inválido. Por favor, solicitá uno nuevo.',
    ]);
});

test('reenviar codigo genera un nuevo codigo e invalida el anterior', function () {
    Mail::fake();

    $admin = User::factory()->admin()->create();

    CodigoVerificacion::create([
        'usuario_id' => $admin->id,
        'codigo' => Hash::make('111111'),
        'expira_at' => now()->addMinutes(10),
        'intentos' => 2,
    ]);

    $response = $this->actingAs($admin)
        ->withSession(['dos_pasos_pendiente' => true])
        ->post('/dos-pasos/reenviar');

    $response->assertSessionHas('status', 'codigo-enviado');

    Mail::assertSent(CodigoVerificacionMail::class);

    $nuevoRegistro = CodigoVerificacion::where('usuario_id', $admin->id)->first();
    expect($nuevoRegistro)->not->toBeNull();
    expect($nuevoRegistro->intentos)->toBe(0);
    expect(Hash::check('111111', $nuevoRegistro->codigo))->toBeFalse();
});

test('usuario sin dos pasos pendiente es redirigido fuera de dos pasos', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);

    $this->actingAs($productor)
        ->get('/dos-pasos')
        ->assertRedirect(route('publicaciones.index'));
});

test('si falla el envio sincrono del codigo 2FA al iniciar sesion muestra error claro y cierra la sesion', function () {
    $admin = User::factory()->admin()->create([
        'password' => Hash::make('AdminClave1'),
    ]);

    Mail::shouldReceive('to')
        ->once()
        ->with($admin->email)
        ->andThrow(new RuntimeException('SMTP connection timed out'));

    $response = $this->post('/login', [
        'email' => $admin->email,
        'password' => 'AdminClave1',
    ]);

    $response->assertRedirect(route('login'))
        ->assertSessionHasErrors([
            'email' => 'No pudimos enviar el código de verificación a tu correo. Intentá nuevamente en unos minutos.',
        ]);

    $this->assertGuest();
    expect(CodigoVerificacion::where('usuario_id', $admin->id)->exists())->toBeFalse();
});

test('si falla el reenvio del codigo 2FA muestra error claro y conserva el codigo anterior', function () {
    $admin = User::factory()->admin()->create();

    CodigoVerificacion::create([
        'usuario_id' => $admin->id,
        'codigo' => Hash::make('222222'),
        'expira_at' => now()->addMinutes(10),
        'intentos' => 0,
    ]);

    Mail::shouldReceive('to')
        ->once()
        ->with($admin->email)
        ->andThrow(new RuntimeException('SMTP error'));

    $response = $this->actingAs($admin)
        ->from('/dos-pasos')
        ->withSession(['dos_pasos_pendiente' => true])
        ->post('/dos-pasos/reenviar');

    $response->assertRedirect('/dos-pasos')
        ->assertSessionHasErrors([
            'codigo' => 'No pudimos reenviar el código de verificación a tu correo. Intentá nuevamente en unos minutos.',
        ]);

    $codigoPersistido = CodigoVerificacion::where('usuario_id', $admin->id)->first();
    expect($codigoPersistido)->not->toBeNull();
    expect(Hash::check('222222', $codigoPersistido->codigo))->toBeTrue();
});
