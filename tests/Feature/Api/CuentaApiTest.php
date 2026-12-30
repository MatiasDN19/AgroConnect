<?php

use App\Models\Categoria;
use App\Models\User;
use App\Notifications\RestablecerPasswordNotification;
use App\Notifications\VerificarEmailNotification;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;

test('reenviar verificacion de email por api envia notificacion y respeta limite de 1 por minuto', function () {
    Notification::fake();

    $usuario = User::factory()->unverified()->create();
    $token = $usuario->createToken('mobile')->plainTextToken;

    $primerIntento = $this->withToken($token)->postJson('/api/email/reenviar-verificacion');
    $primerIntento->assertOk()
        ->assertJson([
            'message' => 'Se envió un nuevo enlace de verificación a tu correo.',
        ]);

    Notification::assertSentTo($usuario, VerificarEmailNotification::class);

    // El segundo intento dentro del minuto es bloqueado con 429 y code = demasiados_intentos
    $segundoIntento = $this->withToken($token)->postJson('/api/email/reenviar-verificacion');
    $segundoIntento->assertStatus(429)
        ->assertJsonPath('code', 'demasiados_intentos');
    expect($segundoIntento->json('message'))->toContain('Demasiados intentos');
});

test('reenviar verificacion avisa si el usuario ya esta verificado', function () {
    Notification::fake();

    $usuario = User::factory()->create();
    $token = $usuario->createToken('mobile')->plainTextToken;

    $response = $this->withToken($token)->postJson('/api/email/reenviar-verificacion');
    $response->assertOk()
        ->assertJson([
            'message' => 'El correo electrónico ya está verificado.',
        ]);

    Notification::assertNothingSent();
});

test('olvide mi contrasena por api envia el mismo mail de recuperacion que la web', function () {
    Notification::fake();

    $usuario = User::factory()->create([
        'email' => 'olvido@agro.test',
    ]);

    $response = $this->postJson('/api/contrasena/olvide', [
        'email' => 'olvido@agro.test',
    ]);

    $response->assertOk();
    expect($response->json('message'))->toBeString()->not->toBeEmpty();

    Notification::assertSentTo($usuario, RestablecerPasswordNotification::class);
});

test('olvide mi contrasena por api devuelve 422 si el email no existe o es invalido', function () {
    $resInvalido = $this->postJson('/api/contrasena/olvide', [
        'email' => 'no-es-un-email',
    ]);
    $resInvalido->assertStatus(422)
        ->assertJsonValidationErrors(['email']);

    $resInexistente = $this->postJson('/api/contrasena/olvide', [
        'email' => 'nadie@agro.test',
    ]);
    $resInexistente->assertStatus(422)
        ->assertJsonValidationErrors(['email']);
});

test('cambiar contrasena por api valida la actual y Password defaults y revoca solo los otros tokens', function () {
    $usuario = User::factory()->create([
        'password' => Hash::make('claveVieja1'),
    ]);

    $tokenActual = $usuario->createToken('telefono-actual')->plainTextToken;
    $otroToken = $usuario->createToken('tablet-vieja')->plainTextToken;

    // Falla si current_password es incorrecta
    $resActualMala = $this->withToken($tokenActual)->putJson('/api/contrasena', [
        'current_password' => 'incorrecta1',
        'password' => 'agro2026nueva',
        'password_confirmation' => 'agro2026nueva',
    ]);
    $resActualMala->assertStatus(422)
        ->assertJsonValidationErrors(['current_password']);

    // Falla si nueva contraseña no cumple Password::defaults() (sin números)
    $resDebil = $this->withToken($tokenActual)->putJson('/api/contrasena', [
        'current_password' => 'claveVieja1',
        'password' => 'sololetras',
        'password_confirmation' => 'sololetras',
    ]);
    $resDebil->assertStatus(422)
        ->assertJsonValidationErrors(['password']);

    // Cambio exitoso
    $resOk = $this->withToken($tokenActual)->putJson('/api/contrasena', [
        'current_password' => 'claveVieja1',
        'password' => 'agro2026nueva',
        'password_confirmation' => 'agro2026nueva',
    ]);
    $resOk->assertOk()
        ->assertJson([
            'message' => 'Contraseña actualizada correctamente.',
        ]);

    expect(Hash::check('agro2026nueva', $usuario->fresh()->password))->toBeTrue();

    // Solo debe quedar 1 token activo (el actual) y el otro debe haber sido revocado
    expect($usuario->tokens()->count())->toBe(1);

    // El token actual sigue funcionando
    $this->withToken($tokenActual)->getJson('/api/perfil')->assertOk();

    // Limpiar guard web/sanctum en memoria antes de probar el token revocado
    auth()->forgetGuards();

    // El otro token fue revocado y devuelve 401 con code = no_autenticado
    $this->withToken($otroToken)->getJson('/api/perfil')
        ->assertUnauthorized()
        ->assertJson([
            'code' => 'no_autenticado',
        ]);
});

test('las respuestas de error uniformes de la api devuelven message y code para 401, 403, 409 y 429', function () {
    // 401 sin token -> code: no_autenticado
    $res401 = $this->getJson('/api/perfil');
    $res401->assertStatus(401)
        ->assertJsonStructure(['message', 'code'])
        ->assertJsonPath('code', 'no_autenticado');

    // 401 token vencido -> code: no_autenticado
    $usuarioVencido = User::factory()->create();
    $tokenVencido = $usuarioVencido->createToken('expirado');
    $tokenVencido->accessToken->forceFill(['created_at' => now()->subDays(31)])->save();

    $resExpirado = $this->withToken($tokenVencido->plainTextToken)->getJson('/api/perfil');
    $resExpirado->assertStatus(401)
        ->assertJsonPath('code', 'no_autenticado');

    // 403 cuenta inhabilitada -> code: cuenta_inhabilitada
    auth()->forgetGuards();
    $inhabilitado = User::factory()->create(['inhabilitado' => true]);
    $tokenInhabilitado = $inhabilitado->createToken('bloqueado')->plainTextToken;

    $res403 = $this->withToken($tokenInhabilitado)->getJson('/api/perfil');
    $res403->assertStatus(403)
        ->assertJsonStructure(['message', 'code'])
        ->assertJsonPath('code', 'cuenta_inhabilitada');

    // 409 email no verificado -> code: email_no_verificado
    auth()->forgetGuards();
    $sinVerificar = User::factory()->unverified()->create(['rol' => User::ROL_PRODUCTOR]);
    $tokenSinVerificar = $sinVerificar->createToken('sin-verificar')->plainTextToken;
    $categoria = Categoria::factory()->create();

    $res409 = $this->withToken($tokenSinVerificar)->postJson('/api/publicaciones', [
        'categoria_id' => $categoria->id,
        'titulo' => 'Tomates',
        'descripcion' => 'Frescos',
        'precio' => 1000,
        'unidad' => 'kg',
        'stock' => 10,
    ]);
    $res409->assertStatus(409)
        ->assertJsonStructure(['message', 'code'])
        ->assertJsonPath('code', 'email_no_verificado');

    // 429 demasiados intentos -> code: demasiados_intentos
    for ($i = 0; $i < 5; $i++) {
        $this->postJson('/api/contrasena/olvide', ['email' => 'spam@agro.test']);
    }
    $res429 = $this->postJson('/api/contrasena/olvide', ['email' => 'spam@agro.test']);
    $res429->assertStatus(429)
        ->assertJsonStructure(['message', 'code'])
        ->assertJsonPath('code', 'demasiados_intentos');
});
