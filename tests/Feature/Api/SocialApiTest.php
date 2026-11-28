<?php

use App\Models\CuentaSocial;
use App\Models\User;
use Illuminate\Support\Facades\Http;
use Laravel\Socialite\Contracts\Provider;
use Laravel\Socialite\Contracts\User as SocialiteUser;
use Laravel\Socialite\Facades\Socialite;

function mockSocialiteToken(string $proveedor, string $token, ?array $datosUsuario = null, ?Throwable $excepcion = null): void
{
    $providerMock = Mockery::mock(Provider::class);
    $providerMock->shouldReceive('stateless')->andReturnSelf();

    if ($excepcion !== null) {
        $providerMock->shouldReceive('userFromToken')
            ->with($token)
            ->andThrow($excepcion);
    } else {
        $socialUser = Mockery::mock(SocialiteUser::class);
        $socialUser->shouldReceive('getId')->andReturn($datosUsuario['id'] ?? 'social-id-123');
        $socialUser->shouldReceive('getName')->andReturn($datosUsuario['name'] ?? 'Productor Social');
        $socialUser->shouldReceive('getNickname')->andReturn($datosUsuario['nickname'] ?? null);
        $socialUser->shouldReceive('getEmail')->andReturn($datosUsuario['email'] ?? 'social@example.com');

        $providerMock->shouldReceive('userFromToken')
            ->with($token)
            ->andReturn($socialUser);
    }

    Socialite::shouldReceive('driver')
        ->with($proveedor)
        ->andReturn($providerMock);
}

test('un usuario no autenticado recibe 401 al intentar elegir rol por api', function () {
    $this->postJson('/api/auth/rol', ['rol' => User::ROL_COMPRADOR])
        ->assertStatus(401)
        ->assertJson([
            'code' => 'no_autenticado',
        ]);
});

test('rechaza con 404 proveedores no soportados y con 422 si falta el token', function () {
    $this->postJson('/api/auth/apple', ['token' => 'tok-123'])->assertNotFound();
    $this->postJson('/api/auth/twitter', ['token' => 'tok-123'])->assertNotFound();

    $this->postJson('/api/auth/google', [])
        ->assertStatus(422)
        ->assertJsonValidationErrors(['token']);
});

test('inicia sesion con google creando usuario verificado con rol pendiente y devuelve necesita_rol true', function () {
    mockSocialiteToken('google', 'google-oauth-token', [
        'id' => 'google-uid-1',
        'name' => 'Maria Lopez',
        'email' => 'maria.social@example.com',
    ]);

    $response = $this->postJson('/api/auth/google', [
        'token' => 'google-oauth-token',
    ]);

    $response->assertOk()
        ->assertJsonPath('necesita_rol', true)
        ->assertJsonPath('user.email', 'maria.social@example.com')
        ->assertJsonPath('user.name', 'Maria Lopez')
        ->assertJsonStructure([
            'token',
            'user' => ['id', 'name', 'email', 'rol', 'telefono'],
            'necesita_rol',
        ]);

    $user = User::where('email', 'maria.social@example.com')->firstOrFail();

    expect($user->email_verified_at)->not->toBeNull();
    expect($user->rol_pendiente)->toBeTrue();

    $this->assertDatabaseHas('cuentas_sociales', [
        'usuario_id' => $user->id,
        'proveedor' => 'google',
        'proveedor_id' => 'google-uid-1',
    ]);
});

test('inicia sesion con facebook creando usuario verificado y cuenta social', function () {
    mockSocialiteToken('facebook', 'fb-oauth-token', [
        'id' => 'fb-uid-99',
        'name' => 'Carlos Gomez',
        'email' => 'carlos.fb@example.com',
    ]);

    $this->postJson('/api/auth/facebook', [
        'token' => 'fb-oauth-token',
    ])
        ->assertOk()
        ->assertJsonPath('necesita_rol', true)
        ->assertJsonPath('user.email', 'carlos.fb@example.com');

    $user = User::where('email', 'carlos.fb@example.com')->firstOrFail();

    expect($user->email_verified_at)->not->toBeNull();
    expect($user->rol_pendiente)->toBeTrue();

    $this->assertDatabaseHas('cuentas_sociales', [
        'usuario_id' => $user->id,
        'proveedor' => 'facebook',
        'proveedor_id' => 'fb-uid-99',
    ]);
});

test('inicia sesion con google id_token jwt valido validando audiencia android configurada', function () {
    config([
        'services.google.client_id' => 'web-client-id',
        'services.google.android_client_id' => 'android-client-id',
        'services.google.ios_client_id' => 'ios-client-id',
    ]);

    Http::fake([
        'https://oauth2.googleapis.com/tokeninfo*' => Http::response([
            'sub' => 'google-jwt-sub-77',
            'email' => 'jwt.user@example.com',
            'email_verified' => 'true',
            'name' => 'Usuario JWT',
            'picture' => 'https://example.com/pic.png',
            'aud' => 'android-client-id',
        ], 200),
    ]);

    $this->postJson('/api/auth/google', [
        'token' => 'header.payload.signature',
    ])
        ->assertOk()
        ->assertJsonPath('necesita_rol', true)
        ->assertJsonPath('user.email', 'jwt.user@example.com');

    $this->assertDatabaseHas('cuentas_sociales', [
        'proveedor' => 'google',
        'proveedor_id' => 'google-jwt-sub-77',
    ]);
});

test('rechaza google id_token jwt cuando la audiencia no coincide con ningun client_id configurado', function () {
    config([
        'services.google.client_id' => 'web-client-id',
        'services.google.android_client_id' => 'android-client-id',
        'services.google.ios_client_id' => 'ios-client-id',
    ]);

    Http::fake([
        'https://oauth2.googleapis.com/tokeninfo*' => Http::response([
            'sub' => 'google-jwt-sub-88',
            'email' => 'otro@example.com',
            'email_verified' => 'true',
            'aud' => 'otra-app-maliciosa',
        ], 200),
    ]);

    $this->postJson('/api/auth/google', [
        'token' => 'header.payload.signature',
    ])
        ->assertStatus(401)
        ->assertJson([
            'code' => 'token_social_invalido',
        ]);
});

test('vincula cuenta social a usuario existente por email sin duplicar usuario y devuelve necesita_rol false', function () {
    $existente = User::factory()->create([
        'email' => 'existente@example.com',
        'rol' => User::ROL_COMPRADOR,
        'rol_pendiente' => false,
        'email_verified_at' => null,
    ]);

    mockSocialiteToken('google', 'token-vinculo', [
        'id' => 'google-link-55',
        'name' => 'Nombre Google',
        'email' => 'existente@example.com',
    ]);

    $this->postJson('/api/auth/google', [
        'token' => 'token-vinculo',
    ])
        ->assertOk()
        ->assertJsonPath('necesita_rol', false)
        ->assertJsonPath('user.id', $existente->id)
        ->assertJsonPath('user.rol', User::ROL_COMPRADOR);

    expect(User::where('email', 'existente@example.com')->count())->toBe(1);
    expect($existente->fresh()->email_verified_at)->not->toBeNull();
    expect($existente->fresh()->rol_pendiente)->toBeFalse();

    $this->assertDatabaseHas('cuentas_sociales', [
        'usuario_id' => $existente->id,
        'proveedor' => 'google',
        'proveedor_id' => 'google-link-55',
    ]);
});

test('reutiliza cuenta social ya vinculada sin crear duplicados', function () {
    $user = User::factory()->create([
        'email' => 'vinculado@example.com',
        'rol' => User::ROL_PRODUCTOR,
        'rol_pendiente' => false,
    ]);

    CuentaSocial::create([
        'usuario_id' => $user->id,
        'proveedor' => 'facebook',
        'proveedor_id' => 'fb-existente-1',
    ]);

    mockSocialiteToken('facebook', 'fb-repeat-token', [
        'id' => 'fb-existente-1',
        'name' => 'Vinculado',
        'email' => 'vinculado@example.com',
    ]);

    $this->postJson('/api/auth/facebook', [
        'token' => 'fb-repeat-token',
    ])
        ->assertOk()
        ->assertJsonPath('necesita_rol', false)
        ->assertJsonPath('user.id', $user->id);

    expect(CuentaSocial::where('usuario_id', $user->id)->count())->toBe(1);
});

test('devuelve 401 token_social_invalido cuando el proveedor rechaza el token o falta el email', function () {
    mockSocialiteToken('google', 'token-roto', null, new RuntimeException('Invalid token'));

    $this->postJson('/api/auth/google', ['token' => 'token-roto'])
        ->assertStatus(401)
        ->assertJson(['code' => 'token_social_invalido']);

    mockSocialiteToken('facebook', 'token-sin-email', [
        'id' => 'fb-no-mail',
        'name' => 'Sin Mail',
        'email' => '',
    ]);

    $this->postJson('/api/auth/facebook', ['token' => 'token-sin-email'])
        ->assertStatus(401)
        ->assertJson(['code' => 'token_social_invalido']);
});

test('impide ingreso social a usuario inhabilitado devolviendo 403 sin emitir token', function () {
    $inhabilitado = User::factory()->inhabilitado()->create([
        'email' => 'inhabilitado@example.com',
    ]);

    mockSocialiteToken('google', 'token-baneado', [
        'id' => 'google-baneado-1',
        'name' => $inhabilitado->name,
        'email' => $inhabilitado->email,
    ]);

    $this->postJson('/api/auth/google', ['token' => 'token-baneado'])
        ->assertStatus(403)
        ->assertJson([
            'code' => 'cuenta_inhabilitada',
        ])
        ->assertJsonMissingPath('token');

    expect($inhabilitado->tokens()->count())->toBe(0);
});

test('usuario con rol pendiente puede elegir rol valido una sola vez via api', function () {
    mockSocialiteToken('google', 'token-nuevo', [
        'id' => 'google-rol-1',
        'name' => 'Nuevo Usuario',
        'email' => 'nuevo.rol@example.com',
    ]);

    $loginResponse = $this->postJson('/api/auth/google', ['token' => 'token-nuevo'])
        ->assertOk();

    $token = $loginResponse->json('token');

    $this->withToken($token)
        ->postJson('/api/auth/rol', ['rol' => 'admin'])
        ->assertStatus(422)
        ->assertJsonValidationErrors(['rol']);

    auth()->forgetGuards();

    $this->withToken($token)
        ->postJson('/api/auth/rol', ['rol' => User::ROL_COMPRADOR])
        ->assertOk()
        ->assertJsonPath('user.rol', User::ROL_COMPRADOR);

    $user = User::where('email', 'nuevo.rol@example.com')->firstOrFail();
    expect($user->rol)->toBe(User::ROL_COMPRADOR);
    expect($user->rol_pendiente)->toBeFalse();

    auth()->forgetGuards();

    $this->withToken($token)
        ->postJson('/api/auth/rol', ['rol' => User::ROL_PRODUCTOR])
        ->assertStatus(403)
        ->assertJson([
            'code' => 'rol_ya_asignado',
        ]);
});

test('aplica rate limiting en endpoint de login social', function () {
    mockSocialiteToken('google', 'token-rate-limit', null, new RuntimeException('Invalid token'));

    for ($i = 0; $i < 10; $i++) {
        $this->postJson('/api/auth/google', ['token' => 'token-rate-limit'])
            ->assertStatus(401);
    }

    $this->postJson('/api/auth/google', ['token' => 'token-rate-limit'])
        ->assertStatus(429)
        ->assertJson([
            'code' => 'demasiados_intentos',
        ]);
});
